@IsTest
private class MetadataSnapshotLifecycleTest {
    @TestSetup static void actors() {
        User actor=MetadataCopilotTestDataFactory.createEvidenceViewer();
        insert new PermissionSetAssignment(AssigneeId=actor.Id,PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Copilot_Admin'].Id);
        insert new List<PermissionSetAssignment>{
            new PermissionSetAssignment(AssigneeId=actor.Id,PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Snapshot_Viewer'].Id),
            new PermissionSetAssignment(AssigneeId=actor.Id,PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Snapshot_Admin'].Id)};
        User reader=actor.clone(false,false,false,false);
        reader.LastName='SnapshotReadOnlyTestActor';
        reader.Username='viewer-'+actor.Username;
        insert reader;
        insert new List<PermissionSetAssignment>{
            new PermissionSetAssignment(AssigneeId=reader.Id,PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Evidence_Viewer'].Id),
            new PermissionSetAssignment(AssigneeId=reader.Id,PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Snapshot_Viewer'].Id)};
    }
    private static Metadata_Snapshot_Control__c configuration() {
        if(MetadataRetentionService.storageMaximumMb==null) {
            MetadataRetentionService.storageMaximumMb=2*storageReadingKb()/1024+10;
            MetadataRetentionService.storageUsedMb=storageReadingKb()/1024;
        }
        Metadata_Snapshot_Control__c control=new Metadata_Snapshot_Control__c(Org_Id__c=UserInfo.getOrganizationId(),
            Storage_Reserve_KB__c=1024,Heartbeat_Timeout_Seconds__c=600,Queue_Timeout_Seconds__c=3600,
            Policy_Version__c='unit-test-only',Policy__c='{"format":"snapshot-packed-v1","maxSources":512,"rowBudget":96}');
        insert control; return control;
    }
    @IsTest static void configurationDefaultsCannotActivate() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Snapshot_Control__c control=configuration();
            control=[SELECT Enabled__c,Paused__c FROM Metadata_Snapshot_Control__c WHERE Id=:control.Id];
            System.assertEquals(false,control.Enabled__c); System.assertEquals(true,control.Paused__c);
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot_Run__c]);
        }
    }
    @IsTest static void enabledWorkspaceRequiresAnUnusedStorageReading() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            configureAdmission(false);
            AiMetadataCopilotModels.DeploymentWorkspaceState state=AiMetadataCopilotController.getDeploymentWorkspaceState();
            System.assertEquals(false,state.snapshotStorageReady,'Enabling capture must not bypass the measurement gate.');
            System.assertEquals('SNAPSHOT_STORAGE_MEASUREMENT_REQUIRED',state.captureBlockerCode);
            try {
                AiMetadataCopilotController.requestDeploymentCaptureV1('Unmeasured');
                System.assert(false,'Direct capture must also require a reading.');
            } catch(MetadataSnapshotCodec.SnapshotException expected) {
                System.assertEquals('SNAPSHOT_STORAGE_MEASUREMENT_REQUIRED',expected.getMessage());
            }
        }
    }
    private static Metadata_Evidence_Control__c configureAdmission(Boolean paused) {
        MetadataRetentionService.storageUsedMb=storageReadingKb()/1024;
        MetadataRetentionService.storageMaximumMb=2*MetadataRetentionService.storageUsedMb+10;
        Metadata_Evidence_Control__c ledger=new Metadata_Evidence_Control__c(Org_Id__c=UserInfo.getOrganizationId(),
            Enabled__c=false,Paused__c=true,Storage_Reserve_KB__c=1024,Reserved_KB__c=0);
        insert ledger;
        Metadata_Snapshot_Control__c control=configuration();
        control.Enabled__c=true; control.Paused__c=paused; update control;
        return ledger;
    }
    private static Decimal storageReadingKb() {
        System.OrgLimit storage=OrgLimits.getMap().get('DataStorageMB');
        return Math.max(3,storage.getValue())*1024;
    }
    private static void setEvidenceReservation(Metadata_Evidence_Control__c ledger,Decimal reservedKb) {
        MetadataEvidenceCapture.writing=true;
        try { ledger.Reserved_KB__c=reservedKb; update ledger; }
        finally { MetadataEvidenceCapture.writing=false; }
    }
    @IsTest static void aCompetingReservationBlocksCaptureWithoutSpendingTheReading() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Evidence_Control__c ledger=configureAdmission(false);
            MetadataStorageBudget.recordMeasuredFloor(storageReadingKb());
            System.assertEquals(true,AiMetadataCopilotController.getDeploymentWorkspaceState().snapshotStorageReady);
            setEvidenceReservation(ledger,(MetadataRetentionService.storageMaximumMb - MetadataRetentionService.storageUsedMb)*1024 - 100);
            System.assertEquals('SNAPSHOT_STORAGE_BLOCKED',AiMetadataCopilotController.getDeploymentWorkspaceState().captureBlockerCode);
            try {
                AiMetadataCopilotController.requestDeploymentCaptureV1('Competing reservation');
                System.assert(false,'Direct capture must recheck current reservations.');
            } catch(MetadataSnapshotCodec.SnapshotException expected) {
                System.assertEquals('SNAPSHOT_STORAGE_BLOCKED',expected.getMessage());
            }
            setEvidenceReservation(ledger,0);
            System.assertEquals(true,AiMetadataCopilotController.getDeploymentWorkspaceState().snapshotStorageReady,
                'A blocked request must leave the reading available.');
        }
    }
    @IsTest static void oneReadingQueuesOneRunAndCannotRestartAfterFailure() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            configureAdmission(false);
            MetadataStorageBudget.recordMeasuredFloor(storageReadingKb());
            AiMetadataCopilotModels.DeploymentCaptureResponse first=AiMetadataCopilotController.requestDeploymentCaptureV1('Baseline');
            AiMetadataCopilotModels.DeploymentCaptureResponse second=AiMetadataCopilotController.requestDeploymentCaptureV1('Duplicate');
            System.assertEquals('Queued',first.state);
            System.assertEquals(first.runId,second.runId);
            System.assertEquals(true,second.joinedExistingRun);
            System.assertEquals('SNAPSHOT_CAPTURE_ACTIVE',AiMetadataCopilotController.getDeploymentWorkspaceState().captureBlockerCode);
            AiMetadataCopilotController.pauseDeploymentCaptureV1(true);
            System.assertEquals('Incomplete',AiMetadataCopilotController.getDeploymentCaptureStatusV1(first.runId).state);
            System.assertEquals('SNAPSHOT_STORAGE_MEASUREMENT_REQUIRED',AiMetadataCopilotController.getDeploymentWorkspaceState().captureBlockerCode);
            try {
                AiMetadataCopilotController.restartDeploymentCaptureV1('Fresh');
                System.assert(false,'Restart must require a new reading.');
            } catch(MetadataSnapshotCodec.SnapshotException expected) {
                System.assertEquals('SNAPSHOT_STORAGE_MEASUREMENT_REQUIRED',expected.getMessage());
            }
        }
    }
    @IsTest static void aRolledBackQueueRestoresTheReadingAndPause() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            configureAdmission(true);
            MetadataStorageBudget.recordMeasuredFloor(storageReadingKb());
            AiMetadataCopilotModels.DeploymentWorkspaceState paused=AiMetadataCopilotController.getDeploymentWorkspaceState();
            System.assertEquals('SNAPSHOT_PAUSED',paused.captureBlockerCode);
            System.assertEquals(true,paused.snapshotRestartReady);
            Savepoint before=Database.setSavepoint();
            AiMetadataCopilotModels.DeploymentCaptureResponse restarted=AiMetadataCopilotController.restartDeploymentCaptureV1('Fresh');
            System.assertEquals('Queued',restarted.state);
            Database.rollback(before);
            AiMetadataCopilotModels.DeploymentWorkspaceState restored=AiMetadataCopilotController.getDeploymentWorkspaceState();
            System.assertEquals('SNAPSHOT_PAUSED',restored.captureBlockerCode);
            System.assertEquals(true,restored.snapshotRestartReady);
            System.assertEquals(null,restored.activeRun);
        }
    }
    @IsTest static void aViewerCannotAttestToStorage() {
        User reader=[SELECT Id FROM User WHERE LastName='SnapshotReadOnlyTestActor' LIMIT 1];
        System.runAs(reader) {
            try {
                MetadataStorageBudget.recordMeasuredFloor(storageReadingKb());
                System.assert(false,'Viewer access must not grant storage attestation.');
            } catch(MetadataEvidenceAuthorization.AccessException expected) {
                System.assertEquals('EVIDENCE_ADMIN_REQUIRED',expected.getMessage());
            }
        }
    }
    @IsTest static void forgedPublicationAndRunAreRejected() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Snapshot_Control__c control=configuration();
            try {
                insert new Metadata_Snapshot_Run__c(Run_Key__c='forged',Org_Id__c=UserInfo.getOrganizationId(),Control__c=control.Id,Status__c='Completed');
                System.assert(false,'Direct terminal Run insertion must be denied.');
            } catch(DmlException expected) { System.assertEquals('FIELD_CUSTOM_VALIDATION_EXCEPTION',expected.getDmlStatusCode(0)); }
            try {
                insert new Metadata_Snapshot__c(Snapshot_Key__c='forged',Snapshot_Type__c='EnvironmentCompare',Status__c='Completed',
                    Format_Version__c=MetadataSnapshotCodec.VERSION,Org_Id__c=UserInfo.getOrganizationId());
                System.assert(false,'A header without verified owned publication must be denied.');
            } catch(DmlException expected) { System.assertEquals('FIELD_CUSTOM_VALIDATION_EXCEPTION',expected.getDmlStatusCode(0)); }
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot_Run__c]);
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot__c]);
        }
    }
    @IsTest static void legacyAndMissingSnapshotsHaveNoReadinessScore() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            configuration();
            MetadataCopilotTestDataFactory.createFullScenario();
            AiMetadataCopilotModels.DeploymentCompareRequest request=MetadataCopilotTestDataFactory.deploymentRequest();
            AiMetadataCopilotModels.DeploymentCompareResponse missing=new DeploymentRiskAssessmentService().assess(request);
            System.assertEquals(null,missing.readinessScore); System.assertEquals(false,missing.assessmentSaved);
            List<Metadata_Snapshot__c> legacy=[SELECT Snapshot_Key__c FROM Metadata_Snapshot__c LIMIT 2];
            request.sourceSnapshotKey=legacy[0].Snapshot_Key__c; request.targetSnapshotKey=legacy[1].Snapshot_Key__c;
            AiMetadataCopilotModels.DeploymentCompareResponse result=new DeploymentRiskAssessmentService().assess(request);
            System.assertEquals(null,result.readinessScore); System.assertEquals(false,result.comparisonReady);
            System.assertEquals('ReadinessBlocked',result.readinessStatus); System.assertEquals(0,result.findings.size());
        }
    }
    @IsTest static void rawPartsAndSnapshotReferencesCannotBeForged() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            configuration();
            try {
                insert new Metadata_Snapshot_Part__c(Part_Key__c='forged',Org_Id__c=UserInfo.getOrganizationId(),Part_Kind__c='Items',
                    Format_Version__c=MetadataSnapshotCodec.VERSION,Payload__c='[]');
                System.assert(false,'Unowned raw storage must be denied.');
            } catch(DmlException expected) { System.assertEquals('FIELD_CUSTOM_VALIDATION_EXCEPTION',expected.getDmlStatusCode(0)); }
        }
    }
    @IsTest static void legacyWriteEntrypointCannotQueueOrPublish() {
        MetadataSnapshotService.SnapshotResult result=new MetadataSnapshotService().saveSnapshot('EnvironmentCompare','Unverified',null,
            MetadataCopilotTestDataFactory.createExtractedItems());
        System.assertEquals(false,result.saved); System.assertEquals(null,result.runId);
        System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot__c]);
        System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot_Run__c]);
    }
    @IsTest static void snapshotReservationCannotBeSpentByEvidence() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Snapshot_Control__c control=configuration();
            MetadataSnapshotLifecycle.writing=true;
            try { control.Reserved_KB__c=512; update control; }
            finally { MetadataSnapshotLifecycle.writing=false; }
            MetadataRetentionService.storageUsedMb=storageReadingKb()/1024;
            MetadataRetentionService.storageMaximumMb=MetadataRetentionService.storageUsedMb+2;
            System.assertEquals(true,MetadataRetentionService.canStoreEvidenceRecords(255,1024));
            System.assertEquals(false,MetadataRetentionService.canStoreEvidenceRecords(256,1024),'The new Control row is charged as well as the outstanding Snapshot reservation.');
            MetadataSnapshotLifecycle.writing=true;
            try { control.Reserved_KB__c=0; update control; }
            finally { MetadataSnapshotLifecycle.writing=false; }
            System.assertEquals(true,MetadataRetentionService.canStoreEvidenceRecords(256,1024),'Safety admission must read the current reservation, not a cached diagnostic value.');
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot_Run__c]);
        }
    }
    private class VisibilityMock implements HttpCalloutMock {
        private Boolean setup;
        VisibilityMock(Boolean setup) { this.setup=setup; }
        public HttpResponse respond(HttpRequest request) {
            HttpResponse response=new HttpResponse(); response.setStatusCode(200);
            if(request.getEndpoint().contains('/query/')) response.setBody(JSON.serialize(new Map<String,Object>{'done'=>true,'totalSize'=>1,
                'records'=>new List<Object>{new Map<String,Object>{'PermissionsViewSetup'=>setup}}}));
            else response.setBody('{"name":"ApexClass","queryable":false}');
            return response;
        }
    }
    private class VisibilityProbe implements Queueable,Database.AllowsCallouts {
        private Boolean setupVisible;
        VisibilityProbe(Boolean setupVisible) { this.setupVisible=setupVisible; }
        public void execute(QueueableContext context) {
            try { new MetadataToolingApiClient().verifyMetadataAccess(); System.assert(false); }
            catch(MetadataToolingApiClient.ToolingApiException expected) { System.assertEquals('TOOLING_VISIBILITY_UNVERIFIABLE',expected.getMessage()); }
            System.assertEquals(setupVisible?2:1,Limits.getCallouts()); System.assertEquals(0,Limits.getDmlStatements());
        }
    }
    @IsTest static void principalVisibilityDoesNotBecomeEmptyCoverage() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Test.setMock(HttpCalloutMock.class,new VisibilityMock(false));
            Test.startTest(); System.enqueueJob(new VisibilityProbe(false)); Test.stopTest();
        }
    }
    @IsTest static void nonQueryableKindDoesNotBecomeEmptyCoverage() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Test.setMock(HttpCalloutMock.class,new VisibilityMock(true));
            Test.startTest(); System.enqueueJob(new VisibilityProbe(true)); Test.stopTest();
        }
    }
}
