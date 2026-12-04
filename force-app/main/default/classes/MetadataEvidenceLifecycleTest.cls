@IsTest
private class MetadataEvidenceLifecycleTest {
    @TestSetup
    static void permissions() {
        User actor=new User(LastName='EvidenceTestActor',Alias='evtest',Email='evidence@example.invalid',
            Username=EncodingUtil.convertToHex(Crypto.generateAesKey(128))+'@evidence.example.invalid',
            ProfileId=[SELECT ProfileId FROM User WHERE Id=:UserInfo.getUserId()].ProfileId,
            TimeZoneSidKey='Asia/Kolkata',LocaleSidKey='en_US',EmailEncodingKey='UTF-8',LanguageLocaleKey='en_US');
        insert actor;
        insert new PermissionSetAssignment(AssigneeId=actor.Id,PermissionSetId=
            [SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Copilot_Admin'].Id);
        PermissionSet catalogFieldReader=new PermissionSet(Name='EvidenceTestCatalogReader',Label='Evidence Test Catalog Reader');
        insert catalogFieldReader;
        insert new ObjectPermissions(ParentId=catalogFieldReader.Id,SObjectType='Metadata_Item__c',PermissionsRead=true);
        insert new FieldPermissions(ParentId=catalogFieldReader.Id,SObjectType='Metadata_Item__c',Field='Metadata_Item__c.Metadata_Key__c',PermissionsRead=true);
        insert new FieldPermissions(ParentId=catalogFieldReader.Id,SObjectType='Metadata_Item__c',Field='Metadata_Item__c.Api_Name__c',PermissionsRead=true);
        insert new PermissionSetAssignment(AssigneeId=actor.Id,PermissionSetId=catalogFieldReader.Id);
        User viewer=actor.clone(false,false,false,false); viewer.Username=EncodingUtil.convertToHex(Crypto.generateAesKey(128))+'@viewer.example.invalid';
        viewer.LastName='EvidenceTestViewer'; insert viewer;
        insert new PermissionSetAssignment(AssigneeId=viewer.Id,PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Evidence_Viewer'].Id);
        User outsider=actor.clone(false,false,false,false); outsider.Username=EncodingUtil.convertToHex(Crypto.generateAesKey(128))+'@outsider.example.invalid';
        outsider.LastName='EvidenceTestOutsider'; insert outsider;
        User noSetup=actor.clone(false,false,false,false);
        noSetup.ProfileId=[SELECT Id FROM Profile WHERE Name='Minimum Access - Salesforce' LIMIT 1].Id;
        noSetup.Username=EncodingUtil.convertToHex(Crypto.generateAesKey(128))+'@nosetup.example.invalid';
        noSetup.LastName='EvidenceTestNoSetup'; insert noSetup;
        insert new PermissionSetAssignment(AssigneeId=noSetup.Id,PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Evidence_Viewer'].Id);
        User scoped=noSetup.clone(false,false,false,false);
        scoped.Username=EncodingUtil.convertToHex(Crypto.generateAesKey(128))+'@scoped.example.invalid';
        scoped.LastName='EvidenceTestScoped'; insert scoped;
        PermissionSet setupReader=new PermissionSet(Name='EvidenceTestSetupReader',Label='Evidence Test Setup Reader',
            PermissionsViewSetup=true,PermissionsViewRoles=true);
        insert setupReader;
        insert new List<PermissionSetAssignment>{
            new PermissionSetAssignment(AssigneeId=scoped.Id,PermissionSetId=setupReader.Id),
            new PermissionSetAssignment(AssigneeId=scoped.Id,PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Evidence_Viewer'].Id)};
        insert new List<ObjectPermissions>{
            new ObjectPermissions(ParentId=setupReader.Id,SObjectType='Metadata_Item__c',PermissionsRead=true),
            new ObjectPermissions(ParentId=setupReader.Id,SObjectType='Optimization_Finding__c',PermissionsRead=true,PermissionsCreate=true)};
        List<FieldPermissions> fields=new List<FieldPermissions>();
        for(String name:new List<String>{'Metadata_Key__c','Metadata_Type__c','Api_Name__c','Developer_Name__c','Object_API_Name__c','Field_API_Name__c'}) {
            fields.add(new FieldPermissions(ParentId=setupReader.Id,SObjectType='Metadata_Item__c',Field='Metadata_Item__c.'+name,PermissionsRead=true));
        }
        for(String name:new List<String>{'Finding_Key__c','Finding_Type__c','Severity__c','Metadata_Key__c','Recommendation__c','Status__c'}) {
            fields.add(new FieldPermissions(ParentId=setupReader.Id,SObjectType='Optimization_Finding__c',Field='Optimization_Finding__c.'+name,
                PermissionsRead=true,PermissionsEdit=true));
        }
        insert fields;
    }
    private static User actor() {
        MetadataRetentionService.storageMaximumMb=20;
        MetadataRetentionService.storageUsedMb=1;
        return [SELECT Id FROM User WHERE LastName='EvidenceTestActor' LIMIT 1];
    }

    @IsTest
    static void viewerIntentDoesNotGrantSetupVisibility() {
        User noSetup=[SELECT Id FROM User WHERE LastName='EvidenceTestNoSetup' LIMIT 1];
        System.runAs(noSetup) {
            System.assert(!MetadataEvidenceAuthorization.hasSetupVisibility());
            Boolean denied=false;
            try { AiMetadataCopilotController.runOptimizationScan(MetadataCopilotTestDataFactory.optimizationRequest()); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { denied=true; }
            System.assert(denied); System.assertEquals(0,Limits.getCallouts());
        }
    }

    @IsTest
    static void documentationRejectsMissingFieldReadAccess() {
        User scoped=[SELECT Id FROM User WHERE LastName='EvidenceTestScoped' LIMIT 1];
        System.runAs(scoped) {
            System.assert(MetadataEvidenceAuthorization.hasSetupVisibility());
            System.assert(Schema.sObjectType.Metadata_Item__c.isAccessible());
            System.assert(!Metadata_Item__c.Status__c.getDescribe().isAccessible());
            Boolean denied=false;
            try { AiMetadataCopilotController.generateDocumentation(MetadataCopilotTestDataFactory.documentationRequest('ApexClass:Denied')); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { denied=true; }
            System.assert(denied); System.assertEquals(0,Limits.getCallouts());
        }
    }

    @IsTest
    static void viewerWithoutTheOrgShareCannotStartMetadataExtraction() {
        System.runAs(actor()) { control(); }
        User scoped=[SELECT Id FROM User WHERE LastName='EvidenceTestScoped' LIMIT 1];
        System.runAs(scoped) {
            System.assert(FeatureManagement.checkPermission('View_Metadata_Evidence'));
            System.assert(MetadataEvidenceAuthorization.hasSetupVisibility());
            Boolean denied=false;
            try { AiMetadataCopilotController.runOptimizationScan(MetadataCopilotTestDataFactory.optimizationRequest()); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { denied=true; }
            System.assert(denied); System.assertEquals(0,Limits.getCallouts());
        }
    }

    @IsTest
    static void optimizationDoesNotWriteFieldsTheViewerCannotCreate() {
        User scoped=[SELECT Id FROM User WHERE LastName='EvidenceTestScoped' LIMIT 1];
        System.runAs(scoped) {
            System.assert(Schema.sObjectType.Optimization_Finding__c.isCreateable());
            System.assert(!Optimization_Finding__c.Summary__c.getDescribe().isCreateable());
            Test.setMock(HttpCalloutMock.class,new SourceMock());
            Test.startTest();
            AiMetadataCopilotModels.OptimizationScanResponse response=AiMetadataCopilotController.runOptimizationScan(
                MetadataCopilotTestDataFactory.optimizationRequest());
            Test.stopTest();
            System.assert(!response.findings.isEmpty());
            System.assert(!response.persistenceWarnings.isEmpty());
            System.assertEquals(0,[SELECT COUNT() FROM Optimization_Finding__c]);
        }
    }

    @IsTest
    static void optimizationRejectsAForeignCredentialOrgBeforeExtraction() {
        System.runAs(actor()) {
            Test.setMock(HttpCalloutMock.class,new SourceMock('00D000000000001'));
            Test.startTest();
            Boolean denied=false;
            try { AiMetadataCopilotController.runOptimizationScan(MetadataCopilotTestDataFactory.optimizationRequest()); }
            catch(MetadataEvidenceAuthorization.AccessException expected) {
                System.assertEquals('EVIDENCE_SOURCE_ORG_MISMATCH',expected.getMessage()); denied=true;
            }
            System.assert(denied); System.assertEquals(1,Limits.getCallouts());
            Test.stopTest();
            System.assertEquals(0,[SELECT COUNT() FROM Optimization_Finding__c]);
        }
    }

    @IsTest
    static void unauthorizedMetadataActionsStopBeforeCalloutsOrWrites() {
        User outsider=[SELECT Id FROM User WHERE LastName='EvidenceTestOutsider' LIMIT 1];
        System.runAs(outsider) {
            Test.setMock(HttpCalloutMock.class,new SourceMock());
            Boolean denied=false;
            try { AiMetadataCopilotController.runOptimizationScan(MetadataCopilotTestDataFactory.optimizationRequest()); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { denied=true; }
            System.assert(denied,'Optimization requires the metadata viewer intent before extraction.');
            denied=false;
            try { AiMetadataCopilotController.generateDocumentation(
                MetadataCopilotTestDataFactory.documentationRequest('ApexClass:Denied')); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { denied=true; }
            System.assert(denied,'Documentation requires the metadata viewer intent before reading history.');
            System.assertEquals(0,Limits.getCallouts());
            System.assertEquals(0,[SELECT COUNT() FROM Documentation_Request__c]);
            System.assertEquals(0,[SELECT COUNT() FROM Optimization_Finding__c]);
        }
    }

    @IsTest
    static void configuredReserveAppliesToEveryGeneratedWriter() {
        System.runAs(actor()) {
            Metadata_Evidence_Control__c control=control(); control.Storage_Reserve_KB__c=3072; update control;
            fixture('ENUMERATE',control);
            MetadataRetentionService.storageMaximumMb=5; MetadataRetentionService.storageUsedMb=1;
            System.assertEquals(true,MetadataRetentionService.canStoreRecords(384));
            System.assertEquals(false,MetadataRetentionService.canStoreRecords(385));
            System.assertEquals(true,MetadataRetentionService.reserveRecords(384));
            System.assertEquals(false,MetadataRetentionService.reserveRecords(1));
        }
    }

    @IsTest
    static void captureAdmissionReservesRunAndGenerationHeaders() {
        System.runAs(actor()) {
            Metadata_Evidence_Control__c control=control();
            MetadataRetentionService.storageMaximumMb=5; MetadataRetentionService.storageUsedMb=3.75;
            Boolean denied=false;
            try { MetadataUsageEvidence.requestRefresh(); }
            catch(MetadataEvidenceCapture.CaptureException expected) { denied=true; System.assertEquals('EVIDENCE_STORAGE_BLOCKED',expected.getMessage()); }
            System.assert(denied); System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Run__c]);
            MetadataRetentionService.storageUsedMb=1;
            MetadataUsageEvidence.requestRefresh();
            Decimal reserved=[SELECT Reserved_KB__c FROM Metadata_Evidence_Control__c WHERE Id=:control.Id].Reserved_KB__c;
            MetadataUsageEvidence.pause();
            System.assertEquals(256,reserved,'The committed Run and Generation are charged to the high-water ledger; only 128 future Parts remain reserved.');
        }
    }

    @IsTest
    static void diagnosticsUseCompatiblePublishedEvidenceAndRemainTruthfulWhilePaused() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture);
            MetadataRetentionService.storageMaximumMb=5; MetadataRetentionService.storageUsedMb=1;
            MetadataCopilotTestDataFactory.createFullScenario();
            MetadataHealthService.HealthStatus unavailable=AiMetadataCopilotController.checkHealth();
            System.assertEquals(false,unavailable.isHealthy);
            System.assertEquals(null,unavailable.indexedItemCount);
            System.assertEquals(null,unavailable.usageRecordCount);
            execute(fixture,fixture.evidenceRun);
            MetadataHealthService.HealthStatus published=AiMetadataCopilotController.checkHealth();
            System.assertEquals(true,published.isHealthy);
            System.assertEquals(2,published.indexedItemCount);
            System.assertEquals(1,published.usageRecordCount);
            System.assertEquals('Published',published.lastSuccessfulRefreshStatus);
            MetadataUsageEvidence.pause();
            MetadataHealthService.HealthStatus paused=AiMetadataCopilotController.checkHealth();
            System.assertEquals(true,paused.isHealthy);
            System.assertEquals(2,paused.indexedItemCount);
            System.assert(String.join(paused.warnings,' ').contains('Paused'));
        }
    }
    @IsTest
    static void nativeJobIdFormsShareOwnershipAndReleaseOnFailure() {
        System.runAs(actor()) {
            Fixture fixture=fixture('ENUMERATE');
            String callback=jobId();
            System.assertEquals(18,callback.length());
            MetadataEvidenceCapture.writing=true;
            try { fixture.evidenceRun.Job_Id__c=callback.substring(0,15); update fixture.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            List<SObject> work=MetadataEvidenceCapture.workItems(fixture.evidenceRun.Id,'ENUMERATE',callback);
            System.assertEquals(1,work.size());
            MetadataEvidenceCapture.fail(fixture.evidenceRun.Id,callback,
                new MetadataEvidenceCapture.CaptureException('EVIDENCE_TEST_FAILURE'));
            Metadata_Evidence_Run__c ended=[SELECT Status__c,Failure_Code__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            System.assertEquals('Incomplete',ended.Status__c);
            System.assertEquals('EVIDENCE_TEST_FAILURE',ended.Failure_Code__c);
            Metadata_Evidence_Control__c released=[SELECT Active_Run__c,Reserved_KB__c FROM Metadata_Evidence_Control__c WHERE Id=:fixture.control.Id];
            System.assertEquals(null,released.Active_Run__c);
            System.assertEquals(0,released.Reserved_KB__c);
        }
    }

    private class Fixture {
        Metadata_Evidence_Control__c control;
        Metadata_Evidence_Run__c evidenceRun;
        Metadata_Evidence_Generation__c generation;
        MetadataEvidenceCapture.State state;
        MetadataEvidenceModel.Identity source;
        MetadataEvidenceModel.Identity target;
    }
    private class Context implements Database.BatchableContext {
        public Id getJobId() { return '707000000000001'; }
        public Id getChildJobId() { return null; }
    }
    private static String jobId() { return String.valueOf((Id)'707000000000001'); }
    private class Scope implements Queueable,Database.AllowsCallouts {
        private Id runId;
        private String stage;
        private SObject row;
        private Boolean guarded;
        Scope(Fixture fixture,SObject row,Boolean guarded) {
            runId=fixture.evidenceRun.Id; stage=fixture.evidenceRun.Stage__c; this.row=row; this.guarded=guarded;
        }
        public void execute(QueueableContext context) {
            if(guarded) new MetadataEvidenceBatch(runId,stage).execute(new Context(),new List<SObject>{row});
            else MetadataEvidenceCapture.executeWork(runId,stage,row,jobId());
        }
    }
    private static Metadata_Evidence_Control__c control() {
        Metadata_Evidence_Control__c record=new Metadata_Evidence_Control__c(Org_Id__c=UserInfo.getOrganizationId(),
            Enabled__c=true,Paused__c=false,Fence__c=0,Scope_Version__c=MetadataEvidenceModel.VERSION,
              Policy_Version__c='test-v1',Policy__c=JSON.serialize(new Map<String,Object>{'maxItems'=>32,'maxStagingRows'=>128,
                  'packedPlan'=>new Map<String,Object>{'model'=>'packed-staging-proposal-v2','status'=>'COMPLETE_READ_ONLY_PLAN',
                      'fitsCandidateBudget'=>true,'admittedRows'=>130,'rowCap'=>400,'identityVersion'=>MetadataEvidenceModel.VERSION,
                      'verificationReceiptFormat'=>MetadataEvidenceCapture.VERIFICATION_RECEIPT_FORMAT,
                      'verifiedPartAllowance'=>30,'stateCharacters'=>6656,
                      'policyDigest'=>MetadataEvidenceCapture.planPolicyDigest(new List<MetadataEvidenceCoverage.Pin>()),
                      'sourceCount'=>1,'inventoryRoot'=>'a'.repeat(64),'definitionRoot'=>'b'.repeat(64),'catalogRoot'=>'c'.repeat(64),
                      'counts'=>new Map<String,Integer>{'ApexClass'=>1,'Flow'=>0,'CustomField'=>0}}}),
            Storage_Reserve_KB__c=1024,Heartbeat_Timeout_Seconds__c=3600,Queue_Timeout_Seconds__c=3600);
        insert record; return record;
    }
    private static Fixture fixture(String stage) {
        return fixture(stage,null);
    }
    private class ReconciliationFixture {
        public Fixture capture;
        public List<Id> ids=new List<Id>();
        public String digest;
    }
    private static ReconciliationFixture reconciliationFixture(Integer count) {
        ReconciliationFixture result=new ReconciliationFixture(); result.capture=fixture('VERIFY');
        List<Metadata_Evidence_Part__c> parts=new List<Metadata_Evidence_Part__c>();
        for(Integer n=0;n<count;n++) parts.add(MetadataEvidencePacking.part(result.capture.generation.Id,result.capture.generation.Generation_Key__c,
            'Work','reconciliation-test',null,n,new List<Object>{n}));
        MetadataEvidenceCapture.writing=true;
        try { insert parts; } finally { MetadataEvidenceCapture.writing=false; }
        for(Metadata_Evidence_Part__c part:parts) result.ids.add(part.Id);
        MetadataUsageEvidence.pause();
        MetadataEvidenceFailedStaging.Batch batch=MetadataEvidenceFailedStaging.preview(result.capture.generation.Id);
        MetadataEvidenceFailedStaging.removeReviewedBatch(result.capture.generation.Id,batch.digest); result.digest=batch.digest;
        MetadataStorageBudget.reconciliationUsedMb=2; MetadataStorageBudget.reconciliationLimitMb=5;
        MetadataStorageBudget.recordMeasuredFloor(3714);
        MetadataStorageBudget.reconciliationNow=System.now(); return result;
    }
    @IsTest static void reconciliationRequiresStableMeasurementsAndNeverRestartsRefresh() {
        System.runAs(actor()) {
            Fixture f=fixture('VERIFY');
            Metadata_Evidence_Part__c part=MetadataEvidencePacking.part(f.generation.Id,f.generation.Generation_Key__c,
                'Work','reconciliation-test',null,0,new List<Object>{1});
            MetadataEvidenceCapture.writing=true;
            try { insert part; } finally { MetadataEvidenceCapture.writing=false; }
            MetadataUsageEvidence.pause();
            MetadataEvidenceFailedStaging.Batch batch=MetadataEvidenceFailedStaging.preview(f.generation.Id);
            MetadataEvidenceFailedStaging.removeReviewedBatch(f.generation.Id,batch.digest);
            MetadataStorageBudget.reconciliationUsedMb=2;
            MetadataStorageBudget.reconciliationLimitMb=5;
            MetadataStorageBudget.recordMeasuredFloor(3714);
            MetadataRetentionService.storageMaximumMb=5; MetadataRetentionService.storageUsedMb=2;
            System.assertEquals(false,MetadataRetentionService.canStoreEvidenceRecords(332,1024),'The stale floor must reproduce the blocked refresh.');
            MetadataStorageBudget.reconciliationNow=System.now();
            MetadataStorageBudget.ReconciliationReview first=MetadataStorageBudget.observeReconciliation(new List<Id>{part.Id},batch.digest);
            try { MetadataStorageBudget.reconcile(first.observationId,first.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_MEASUREMENT_WINDOW',expected.getMessage()); }
            MetadataStorageBudget.reconciliationNow=MetadataStorageBudget.reconciliationNow.addMinutes(15);
            Test.startTest();
            Integer queries=Limits.getQueries();
            MetadataStorageBudget.ReconciliationReview applied=MetadataStorageBudget.reconcile(first.observationId,first.digest);
            System.assert(Limits.getQueries()-queries<=50,'Reconciliation must leave at least half the synchronous query budget available.');
            System.assertEquals(3076,applied.floorKb,'Two audit rows and 1 MB measurement headroom are additional to the reserve.');
            System.assertEquals(3076,MetadataEvidenceCapture.storagePolicy(false).accountedKb);
            System.assertEquals(true,MetadataRetentionService.canStoreEvidenceRecords(332,1024),'Reconciliation restores admission only with additional measurement headroom and the existing reserve.');
            System.assertEquals(true,MetadataUsageEvidence.status().paused);
            System.assertEquals(null,MetadataUsageEvidence.status().runId);
            System.assertEquals(false,MetadataStorageBudget.hasSnapshotReading(f.control.Id));
            try { MetadataStorageBudget.reconcile(first.observationId,first.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_ALREADY_APPLIED',expected.getMessage()); }
            Test.stopTest();
        }
    }
    @IsTest static void reconciliationRejectsChangedMeasurementsDigestAndExpiry() {
        System.runAs(actor()) {
            ReconciliationFixture f=reconciliationFixture(1);
            MetadataStorageBudget.ReconciliationReview first=MetadataStorageBudget.observeReconciliation(f.ids,f.digest);
            MetadataStorageBudget.reconciliationNow=MetadataStorageBudget.reconciliationNow.addMinutes(15);
            Test.startTest();
            MetadataStorageBudget.reconciliationUsedMb=2.1;
            try { MetadataStorageBudget.reconcile(first.observationId,first.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_MEASUREMENT_CHANGED',expected.getMessage()); }
            MetadataStorageBudget.reconciliationUsedMb=2;
            try { MetadataStorageBudget.reconcile(first.observationId,'0'.repeat(64)); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_PROOF_INVALID',expected.getMessage()); }
            MetadataStorageBudget.reconciliationNow=MetadataStorageBudget.reconciliationNow.addMinutes(46);
            try { MetadataStorageBudget.reconcile(first.observationId,first.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_MEASUREMENT_WINDOW',expected.getMessage()); }
            System.assertEquals(3716,MetadataEvidenceCapture.storagePolicy(false).accountedKb);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Storage_Reconciliation__c]);
            Test.stopTest();
        }
    }
    @IsTest static void reconciliationRejectsAnInterveningAdmittedWrite() {
        System.runAs(actor()) {
            ReconciliationFixture f=reconciliationFixture(1);
            MetadataStorageBudget.ReconciliationReview first=MetadataStorageBudget.observeReconciliation(f.ids,f.digest);
            MetadataStorageBudget.reconciliationNow=MetadataStorageBudget.reconciliationNow.addMinutes(15);
            Test.startTest();
            MetadataStorageBudget.charge(1);
            try { MetadataStorageBudget.reconcile(first.observationId,first.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_STATE_CHANGED',expected.getMessage()); }
            System.assertEquals(3718,MetadataEvidenceCapture.storagePolicy(false).accountedKb);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Storage_Reconciliation__c]);
            Test.stopTest();
        }
    }
    @IsTest static void reconciliationRequiresPausedUnreservedEvidenceAndSnapshots() {
        System.runAs(actor()) {
            ReconciliationFixture f=reconciliationFixture(1);
            Test.startTest();
            Metadata_Evidence_Control__c control=new Metadata_Evidence_Control__c(Id=f.capture.control.Id,Paused__c=false); update control;
            try { MetadataStorageBudget.observeReconciliation(f.ids,f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_REQUIRES_IDLE_PAUSE',expected.getMessage()); }
            control.Paused__c=true; control.Reserved_KB__c=2;
            MetadataEvidenceCapture.writing=true; try { update control; } finally { MetadataEvidenceCapture.writing=false; }
            try { MetadataStorageBudget.observeReconciliation(f.ids,f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_REQUIRES_IDLE_PAUSE',expected.getMessage()); }
            control.Reserved_KB__c=0;
            MetadataEvidenceCapture.writing=true; try { update control; } finally { MetadataEvidenceCapture.writing=false; }
            Metadata_Snapshot_Control__c snapshot=new Metadata_Snapshot_Control__c(Org_Id__c=UserInfo.getOrganizationId(),
                Enabled__c=false,Paused__c=true,Reserved_KB__c=0,Storage_Reserve_KB__c=1024); insert snapshot;
            snapshot.Paused__c=false; update snapshot;
            try { MetadataStorageBudget.observeReconciliation(f.ids,f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_REQUIRES_IDLE_PAUSE',expected.getMessage()); }
            snapshot.Paused__c=true; snapshot.Reserved_KB__c=2;
            MetadataSnapshotLifecycle.writing=true; try { update snapshot; } finally { MetadataSnapshotLifecycle.writing=false; }
            try { MetadataStorageBudget.observeReconciliation(f.ids,f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_REQUIRES_IDLE_PAUSE',expected.getMessage()); }
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Storage_Reconciliation__c]);
            Test.stopTest();
        }
    }
    @IsTest static void reconciliationRejectsIncompleteProofAndUnauditedWrites() {
        Id observationId; String digest;
        System.runAs(actor()) {
            ReconciliationFixture f=reconciliationFixture(2);
            Test.startTest();
            try { MetadataStorageBudget.observeReconciliation(new List<Id>{f.ids[0]},f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_CLEANUP_PROOF',expected.getMessage()); }
            try { MetadataStorageBudget.observeReconciliation(new List<Id>{f.ids[0],f.ids[0]},f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_CLEANUP_PROOF',expected.getMessage()); }
            try { MetadataStorageBudget.observeReconciliation(new List<Id>{UserInfo.getUserId()},f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_CLEANUP_PROOF',expected.getMessage()); }
            MetadataStorageBudget.ReconciliationReview first=MetadataStorageBudget.observeReconciliation(f.ids,f.digest);
            observationId=first.observationId; digest=first.digest;
            Metadata_Storage_Reconciliation__c receipt=[SELECT Id,Reconciliation_Key__c,Org_Id__c,Stage__c,Proof_Digest__c,Proof__c,Floor_KB__c,Measured_At__c
                FROM Metadata_Storage_Reconciliation__c WHERE Id=:observationId];
            receipt.Floor_KB__c=0;
            System.assertEquals(false,Database.update(receipt,false).isSuccess());
            System.assertEquals(false,Database.delete(receipt,false).isSuccess());
            Metadata_Storage_Reconciliation__c forged=receipt.clone(false,false,false,false); forged.Reconciliation_Key__c='f'.repeat(64);
            System.assertEquals(false,Database.insert(forged,false).isSuccess());
            System.assertEquals(false,Database.update(new Metadata_Evidence_Control__c(Id=f.capture.control.Id,Storage_High_Water_KB__c=1),false).isSuccess());
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Storage_Reconciliation__c]);
            Test.stopTest();
        }
        User viewer=[SELECT Id FROM User WHERE LastName='EvidenceTestViewer' LIMIT 1];
        System.runAs(viewer) {
            try { MetadataStorageBudget.observeReconciliation(new List<Id>{observationId},digest); System.assert(false); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { System.assertEquals('EVIDENCE_ADMIN_REQUIRED',expected.getMessage()); }
            try { MetadataStorageBudget.reconcile(observationId,digest); System.assert(false); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { System.assertEquals('EVIDENCE_ADMIN_REQUIRED',expected.getMessage()); }
        }
    }
    @IsTest static void reconciliationRollsBackTheAuditChargeWhenInventoryOverflows() {
        System.runAs(actor()) {
            ReconciliationFixture f=reconciliationFixture(1);
            Fixture overflow=fixture('ENUMERATE',f.capture.control);
            List<Metadata_Evidence_Part__c> parts=new List<Metadata_Evidence_Part__c>();
            for(Integer n=0;n<1001;n++) parts.add(MetadataEvidencePacking.part(overflow.generation.Id,overflow.generation.Generation_Key__c,
                'Work','overflow-test',null,n,new List<Object>{n}));
            MetadataEvidenceCapture.writing=true;
            try { insert parts; } finally { MetadataEvidenceCapture.writing=false; }
            MetadataUsageEvidence.pause();
            Decimal before=MetadataEvidenceCapture.storagePolicy(false).accountedKb;
            Test.startTest();
            try { MetadataStorageBudget.observeReconciliation(f.ids,f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_INVENTORY_BOUND',expected.getMessage()); }
            System.assertEquals(before,MetadataEvidenceCapture.storagePolicy(false).accountedKb,'A failed observation must roll back its audit charge.');
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Storage_Reconciliation__c]);
            System.assertEquals(1001,[SELECT COUNT() FROM Metadata_Evidence_Part__c]);
            Test.stopTest();
        }
    }
    @IsTest static void reconciliationRejectsInsufficientHeadroomBeforeAnyWrite() {
        System.runAs(actor()) {
            ReconciliationFixture f=reconciliationFixture(1);
            Test.startTest();
            Integer writes=Limits.getDmlStatements();
            MetadataStorageBudget.reconciliationUsedMb=3;
            try { MetadataStorageBudget.observeReconciliation(f.ids,f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_NO_SAFE_REDUCTION',expected.getMessage()); }
            MetadataStorageBudget.reconciliationLimitMb=0;
            try { MetadataStorageBudget.observeReconciliation(f.ids,f.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_STORAGE_UNAVAILABLE',expected.getMessage()); }
            System.assertEquals(writes,Limits.getDmlStatements());
            System.assertEquals(3714,MetadataEvidenceCapture.storagePolicy(false).accountedKb);
            Test.stopTest();
        }
    }
    @IsTest static void failedStagingCleanupIsBoundedAndPreservesDurableHistory() {
        System.runAs(actor()) {
            Fixture f=fixture('VERIFY');
            List<Metadata_Evidence_Part__c> parts=new List<Metadata_Evidence_Part__c>();
            for(Integer n=0;n<26;n++) parts.add(MetadataEvidencePacking.part(f.generation.Id,f.generation.Generation_Key__c,
                'Work','cleanup-test',null,n,new List<Object>{n}));
            MetadataEvidenceCapture.writing=true;
            try { insert parts; } finally { MetadataEvidenceCapture.writing=false; }
            MetadataUsageEvidence.pause();
            Metadata_Evidence_Control__c beforeCleanup=[SELECT Storage_High_Water_KB__c,Reserved_KB__c,Paused__c,Current_Generation__c,Previous_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:f.control.Id];
            MetadataEvidenceFailedStaging.Batch first=MetadataEvidenceFailedStaging.preview(f.generation.Id);
            System.assertEquals(false,Database.delete(parts[0],false).isSuccess(),'Direct deletion must remain blocked.');
            System.assertEquals(25,first.rows);
            System.assertEquals(25,MetadataEvidenceFailedStaging.removeReviewedBatch(f.generation.Id,first.digest));
            MetadataEvidenceFailedStaging.Batch last=MetadataEvidenceFailedStaging.preview(f.generation.Id);
            System.assertEquals(1,last.rows);
            try { MetadataEvidenceFailedStaging.removeReviewedBatch(f.generation.Id,first.digest); System.assert(false); }
            catch(MetadataEvidenceFailedStaging.CleanupException expected) { System.assertEquals('CLEANUP_REVIEW_CHANGED',expected.getMessage()); }
            System.assertEquals(1,MetadataEvidenceFailedStaging.removeReviewedBatch(f.generation.Id,last.digest));
            System.assertEquals(0,MetadataEvidenceFailedStaging.preview(f.generation.Id).rows);
            System.assertEquals('Incomplete',MetadataUsageEvidence.history()[0].status);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Generation__c WHERE Id=:f.generation.Id]);
            System.assertEquals(beforeCleanup,[SELECT Storage_High_Water_KB__c,Reserved_KB__c,Paused__c,Current_Generation__c,Previous_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:f.control.Id],
                'Cleanup must not credit storage, release the pause or change publication.');
        }
    }
    @IsTest static void failedStagingCleanupRejectsViewersAndReferencedHistory() {
        Id generationId;
        System.runAs(actor()) {
            Fixture f=fixture('VERIFY'); generationId=f.generation.Id;
            MetadataUsageEvidence.pause();
            MetadataEvidenceCapture.writing=true;
            try {
                insert new Metadata_Evidence_Reference__c(Generation__c=generationId,Org_Id__c=UserInfo.getOrganizationId(),
                    Parent_Kind__c='ImpactAssessment',Parent_Record_Id__c=String.valueOf(f.evidenceRun.Id),
                    Reference_Key__c=MetadataEvidenceModel.digest('cleanup-protected-reference'));
            } finally { MetadataEvidenceCapture.writing=false; }
            try { MetadataEvidenceFailedStaging.preview(generationId); System.assert(false); }
            catch(MetadataEvidenceFailedStaging.CleanupException expected) { System.assertEquals('CLEANUP_PROTECTED_GENERATION',expected.getMessage()); }
        }
        User viewer=[SELECT Id FROM User WHERE LastName='EvidenceTestViewer' LIMIT 1];
        System.runAs(viewer) {
            try { MetadataEvidenceFailedStaging.preview(generationId); System.assert(false); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { System.assertNotEquals(null,expected.getMessage()); }
            try { MetadataEvidenceFailedStaging.removeReviewedBatch(generationId,'unreviewed'); System.assert(false); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { System.assertNotEquals(null,expected.getMessage()); }
        }
    }
    @IsTest static void failedStagingCleanupRejectsPublishedAndActiveGenerations() {
        System.runAs(actor()) {
            Fixture f=fixture('PUBLISH'); golden(f);
            try { MetadataEvidenceFailedStaging.preview(f.generation.Id); System.assert(false); }
            catch(MetadataEvidenceFailedStaging.CleanupException expected) { System.assertEquals('CLEANUP_REQUIRES_IDLE_PAUSE',expected.getMessage()); }
            execute(f,f.evidenceRun);
            MetadataUsageEvidence.pause();
            try { MetadataEvidenceFailedStaging.preview(f.generation.Id); System.assert(false); }
            catch(MetadataEvidenceFailedStaging.CleanupException expected) { System.assertEquals('CLEANUP_PROTECTED_GENERATION',expected.getMessage()); }
            System.assertEquals(f.generation.Id,MetadataUsageEvidence.status().currentGenerationId);
        }
    }
    private static Fixture fixture(String stage,Metadata_Evidence_Control__c existing) {
        Fixture result=new Fixture(); result.control=existing==null?control():existing;
        Decimal fence=(result.control.Fence__c==null?0:result.control.Fence__c)+1;
        result.source=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'ApexClass',null,'Example',null);
        result.source.sourceId='01p000000000001';
        result.target=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,'Metadata_Item__c',null);
        result.state=new MetadataEvidenceCapture.State();
        result.state.principalId=UserInfo.getUserId();
        result.state.maxItems=32; result.state.maxRows=128; result.state.sourceCount=1;
        result.state.counts=new Map<String,Integer>{'ApexClass'=>1,'Flow'=>0,'CustomField'=>0};
        result.evidenceRun=new Metadata_Evidence_Run__c(Run_Key__c=MetadataEvidenceModel.digest(stage),Org_Id__c=UserInfo.getOrganizationId(),
            Control__c=result.control.Id,Status__c='Collecting',Stage__c=stage,Fence__c=fence,Job_Id__c=jobId(),
            Requested_By__c=UserInfo.getUserId(),Worker_Token__c='a'.repeat(64),Started_At__c=System.now(),Heartbeat_At__c=System.now());
        MetadataEvidenceCapture.writing=true;
        try {
            insert result.evidenceRun;
            result.generation=new Metadata_Evidence_Generation__c(Generation_Key__c=MetadataEvidenceModel.digest('generation:'+stage),
                Org_Id__c=UserInfo.getOrganizationId(),Run__c=result.evidenceRun.Id,Status__c='Staging',
                Schema_Version__c=MetadataEvidenceModel.VERSION,Rule_Version__c=MetadataEvidenceCapture.RULE_VERSION);
            insert result.generation;
            result.evidenceRun.Generation__c=result.generation.Id; result.evidenceRun.Continuation__c=JSON.serialize(result.state); update result.evidenceRun;
            result.control.Active_Run__c=result.evidenceRun.Id; result.control.Fence__c=fence; result.control.Reserved_KB__c=256; update result.control;
        } finally { MetadataEvidenceCapture.writing=false; }
        Test.setMock(HttpCalloutMock.class,new SourceMock());
        return result;
    }
    private static Map<String,Object> summary() {
        return new Map<String,Object>{'Id'=>'01p000000000001','Name'=>'Example','NamespacePrefix'=>null,
            'LastModifiedDate'=>'2026-11-04T00:00:00.000Z','Status'=>'Active'};
    }
    private static Map<String,Object> definition() {
        Map<String,Object> value=summary(); value.put('Body','Metadata_Item__c;'); return value;
    }
    private class SourceMock implements HttpCalloutMock {
        private Boolean fullPage=false;
        private String credentialOrg;
        SourceMock() {}
        SourceMock(Boolean fullPage) { this.fullPage=fullPage; }
        SourceMock(String credentialOrg) { this.credentialOrg=credentialOrg; }
        public HttpResponse respond(HttpRequest request) {
            HttpResponse response=new HttpResponse(); response.setStatusCode(200);
            String endpoint=EncodingUtil.urlDecode(request.getEndpoint(),'UTF-8');
            if(endpoint.endsWith('/services/oauth2/userinfo')) {
                response.setBody(JSON.serialize(new Map<String,Object>{'user_id'=>UserInfo.getUserId(),'organization_id'=>UserInfo.getOrganizationId()}));
                return response;
            }
            List<Object> records=new List<Object>();
            if(endpoint.contains('FROM Organization')) records.add(new Map<String,Object>{'Id'=>credentialOrg==null?UserInfo.getOrganizationId():credentialOrg});
            else if(endpoint.contains('FROM ApexClass')) {
                if(fullPage&&!endpoint.contains(' WHERE Id = ')) {
                    for(Integer index=1;index<=200;index++) records.add(pageSummary(index));
                } else {
                    Map<String,Object> captured=endpoint.contains(' WHERE Id = ')||endpoint.contains('Body')?definition():summary();
                    if(endpoint.contains('Body')&&!endpoint.contains(' WHERE Id = ')) captured.put('Body','String value = \'001000000000001AAA\';');
                    records.add(captured);
                }
            }
            response.setBody(JSON.serialize(new Map<String,Object>{'totalSize'=>records.size(),'done'=>true,'records'=>records}));
            return response;
        }
    }
    private static Map<String,Object> pageSummary(Integer index) {
        Map<String,Object> result=summary();
        String suffix=String.valueOf(index);
        result.put('Id','01p'+'000000000000'.substring(suffix.length())+suffix);
        result.put('Name','Example'+index);
        return result;
    }

    @IsTest
    static void recountsFullPageWithinWorkerQueryBudget() {
        System.runAs(actor()) {
            Fixture fixture=fixture('RECOUNT');
            fixture.state.maxItems=256; fixture.state.maxRows=512; fixture.state.sourceCount=200; fixture.state.rowsUsed=200;
            fixture.state.counts.put('ApexClass',200);
            List<Object> summaries=new List<Object>();
            for(Integer index=1;index<=200;index++) {
                Map<String,Object> summary=pageSummary(index);
                summaries.add(summary);
            }
            MetadataEvidenceStaging staging=new MetadataEvidenceStaging(fixture.generation.Id,fixture.state.maxRows);
            List<Metadata_Evidence_Part__c> rows=staging.append('ApexClass',summaries);
            for(Metadata_Evidence_Part__c row:rows) {
                List<Object> values=(List<Object>)JSON.deserializeUntyped(row.Payload__c);
                for(Object raw:values) ((Map<String,Object>)raw).put('phase','revalidated');
                MetadataEvidenceStaging.encodeReceiptPage(row,values);
            }
            MetadataEvidenceCapture.writing=true;
            try { insert rows; fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            Test.setMock(HttpCalloutMock.class,new SourceMock(true));
            Test.startTest(); System.enqueueJob(new Scope(fixture,fixture.evidenceRun,false)); Test.stopTest();
            Metadata_Evidence_Run__c completed=[SELECT Continuation__c,Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            System.assertNotEquals('Incomplete',completed.Status__c);
            MetadataEvidenceCapture.State state=(MetadataEvidenceCapture.State)JSON.deserialize(completed.Continuation__c,MetadataEvidenceCapture.State.class);
            System.assertEquals(1,state.kind); System.assertEquals(200,state.sourceCount);
            List<Metadata_Evidence_Part__c> saved=[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id];
            System.assertEquals(25,saved.size()); Integer checked=0;
            for(Metadata_Evidence_Part__c row:saved) {
                for(Object raw:MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)) {
                    System.assertEquals('recounted',((Map<String,Object>)raw).get('phase')); checked++;
                }
            }
            System.assertEquals(200,checked);
        }
    }
    private static Metadata_Evidence_Part__c work(Fixture fixture,String phase) {
        Map<String,Object> value=new Map<String,Object>{'summary'=>summary(),'phase'=>phase,'identity'=>fixture.source,
            'fingerprint'=>MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(definition()))};
        Metadata_Evidence_Part__c row=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,
            'Work',fixture.source.key,null,0,new List<Object>{value});
        row.Part_Key__c=MetadataEvidenceModel.digest(JSON.serialize(new List<Object>{fixture.generation.Generation_Key__c,'ApexClass',String.valueOf((Id)'01p000000000001')}));
        row.Metadata_Kind__c='ApexClass';
        MetadataEvidenceCapture.writing=true;
        try { insert row; } finally { MetadataEvidenceCapture.writing=false; }
        return row;
    }
    private static void owner(Fixture fixture) {
        Metadata_Evidence_Part__c row=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,
            'Work',fixture.target.key,null,0,new List<Object>{new Map<String,Object>{'identity'=>fixture.target,'phase'=>'owner'}});
        row.Metadata_Kind__c='Object'; MetadataEvidenceCapture.writing=true;
        try { insert row; } finally { MetadataEvidenceCapture.writing=false; }
    }
    private static Map<String,Object> stored(Metadata_Evidence_Part__c row) {
        row=[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c WHERE Id=:row.Id];
        return (Map<String,Object>)MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)[0];
    }
    private static void execute(Fixture fixture,SObject row) {
        Test.startTest(); System.enqueueJob(new Scope(fixture,row,false)); Test.stopTest();
    }
    private static void golden(Fixture fixture) {
        golden(fixture,new List<MetadataEvidenceModel.Identity>());
    }
    private static void golden(Fixture fixture,List<MetadataEvidenceModel.Identity> extra) {
        golden(fixture,extra,true);
    }
    private static void golden(Fixture fixture,List<MetadataEvidenceModel.Identity> extra,Boolean seal) {
        work(fixture,'recounted'); owner(fixture);
        MetadataEvidenceModel.Observation observation=MetadataEvidenceModel.observe(fixture.source,definition(),
            MetadataEvidenceModel.aliases(new List<MetadataEvidenceModel.Identity>{fixture.target}))[0];
        List<Metadata_Evidence_Part__c> parts=new List<Metadata_Evidence_Part__c>{
            MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'Item',fixture.source.key,null,0,
                new List<Object>{new Map<String,Object>{'type'=>'identity','identity'=>fixture.source,'group'=>fixture.source.key},
                    new Map<String,Object>{'type'=>'observation','observation'=>observation}}),
            MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'ObjectCatalog',fixture.target.key,null,0,
                new List<Object>{new Map<String,Object>{'type'=>'identity','identity'=>fixture.target,'group'=>fixture.target.key}}),
            MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'IncomingIndex',null,fixture.target.key.substring(0,1),0,
                new List<Object>{new Map<String,Object>{'source'=>fixture.source.key,'target'=>fixture.target.key,'group'=>fixture.source.key,
                    'confidence'=>'TextMatch','relationship'=>MetadataEvidenceModel.digest(fixture.source.key+':'+fixture.target.key),
                    'rule'=>'Apex.Text','location'=>'body:0'}})
        };
        List<MetadataEvidenceModel.Identity> members=new List<MetadataEvidenceModel.Identity>{fixture.source,fixture.target};
        for(MetadataEvidenceModel.Identity identity:extra) {
            members.add(identity);
            Map<String,Object> value=new Map<String,Object>{'identity'=>identity,'phase'=>'recounted'};
            if(identity.kind!='Object') {
                value.put('summary',new Map<String,Object>{'Id'=>identity.sourceId,'TableEnumOrId'=>identity.qualifiedName.substringBefore('.'),
                    'DeveloperName'=>identity.qualifiedName.substringAfter('.').removeEnd('__c'),'NamespacePrefix'=>identity.namespacePrefix,
                    'LastModifiedDate'=>'2026-11-04T00:00:00.000Z'});
                value.put('fingerprint',MetadataEvidenceModel.digest(MetadataEvidenceModel.captured(identity)));
            }
            Metadata_Evidence_Part__c receipt=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,
                'Work',identity.key,null,0,new List<Object>{value});
            receipt.Metadata_Kind__c=identity.kind;
            MetadataEvidenceCapture.writing=true;
            try { insert receipt; } finally { MetadataEvidenceCapture.writing=false; }
            parts.add(MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,
                identity.kind=='Object'?'ObjectCatalog':'Item',identity.key,null,0,
                new List<Object>{new Map<String,Object>{'type'=>'identity','identity'=>identity,'group'=>identity.key}}));
            if(identity.kind!='Object') fixture.state.sourceCount++;
        }
        Map<String,List<Object>> names=new Map<String,List<Object>>();
        for(MetadataEvidenceModel.Identity identity:members) {
            for(String alias:new List<String>{identity.qualifiedName,identity.key}) {
                String bucket=MetadataEvidenceModel.digest(alias).substring(0,1);
                if(!names.containsKey(bucket)) names.put(bucket,new List<Object>());
                names.get(bucket).add(new Map<String,Object>{'alias'=>alias,'identity'=>identity,'group'=>identity.key});
            }
        }
        for(String bucket:names.keySet()) parts.add(MetadataEvidencePacking.part(fixture.generation.Id,
            fixture.generation.Generation_Key__c,'NameIndex',null,bucket,0,names.get(bucket)));
        fixture.state.identities=members.size(); fixture.state.observations=1; fixture.state.relationships=1;
        fixture.state.kind=3;
        for(Integer index=0;index<16;index++) fixture.state.verifiedBuckets.add('0123456789abcdef'.substring(index,index+1));
        addVerifiedParts(fixture.state,parts);
        List<String> identities=new List<String>(); for(MetadataEvidenceModel.Identity member:members) identities.add(member.key); identities.sort();
        fixture.evidenceRun.Counters__c=JSON.serialize(new Map<String,Object>{'identities'=>EncodingUtil.base64Encode(EncodingUtil.convertFromHex(String.join(identities,'')))});
        fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state);
        MetadataEvidenceCapture.writing=true;
        try { insert parts; update fixture.evidenceRun; }
        finally { MetadataEvidenceCapture.writing=false; }
        if(seal) sealSourceProof(fixture);
    }
    private static void sealSourceProof(Fixture fixture) {
        sealSourceProof(fixture,true);
    }
    private static void sealSourceProof(Fixture fixture,Boolean persist) {
        MetadataEvidenceStaging staging=new MetadataEvidenceStaging(fixture.generation.Id,fixture.state.maxRows);
        fixture.state.plannedInventoryRoot=staging.inventoryRoot(); fixture.state.plannedDefinitionRoot=staging.definitionRoot();
        List<String> keys=new List<String>(); for(MetadataEvidenceModel.Identity item:staging.catalog()) keys.add(item.key); keys.sort();
        fixture.state.plannedCatalogRoot=MetadataEvidenceModel.digest(JSON.serialize(keys));
        fixture.state.plannedSourceCount=fixture.state.sourceCount; fixture.state.workObservationCount=fixture.state.observations;
        Map<String,Integer> counts=new Map<String,Integer>{'ApexClass'=>0,'Flow'=>0,'CustomField'=>0};
        for(MetadataEvidenceStaging.Receipt receipt:staging.receipts()) if(receipt.kind!='Object') counts.put(receipt.kind,counts.get(receipt.kind)+1);
        fixture.state.counts=counts; fixture.state.plannedCounts=counts.clone();
        Integer sequence=0; List<Metadata_Evidence_Part__c> parts=new List<Metadata_Evidence_Part__c>();
        if(persist) for(String payload:MetadataEvidencePacking.pack(staging.verificationEntries())) parts.add(MetadataEvidencePacking.part(fixture.generation.Id,
            fixture.generation.Generation_Key__c,'Coverage','source-verification',null,sequence++,(List<Object>)JSON.deserializeUntyped(payload)));
        // A publication fixture seals these receipts once; production seals them at recount.
        MetadataEvidenceCapture.writing=true;
        try {
            insert parts; addVerifiedParts(fixture.state,parts);
            fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun;
        } finally { MetadataEvidenceCapture.writing=false; }
    }

    @IsTest
    static void catalogPagesAreAuthorizedScopedAndDoNotWrite() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH');
            MetadataEvidenceModel.Identity field=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'CustomField',null,'Metadata_Item__c.Metadata_Key__c',null);
            field.ownerKey=fixture.target.key;
            field.sourceId=[SELECT DurableId FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName='Metadata_Item__c'
                AND QualifiedApiName='Metadata_Key__c' LIMIT 1].DurableId.substringAfterLast('.');
            field.label='Metadata key';
            golden(fixture,new List<MetadataEvidenceModel.Identity>{
                MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,'Account',null),
                MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,'Contact',null),field});
            execute(fixture,fixture.evidenceRun);
            Integer writes=Limits.getDmlStatements();
            MetadataTargetPage first=MetadataNavigatorController.getMetadataTargets('Object',null,'',null,null,1);
            System.assertEquals('Available',first.status); System.assertEquals('Account',first.options[0].qualifiedName);
            System.assertEquals(Account.SObjectType.getDescribe().getLabel(),first.options[0].label);
            System.assertNotEquals(null,first.nextCursor);
            MetadataTargetPage second=MetadataNavigatorController.getMetadataTargets('Object',null,'',first.generationId,first.nextCursor,1);
            System.assertEquals('Contact',second.options[0].qualifiedName);
            MetadataTargetPage last=MetadataNavigatorController.getMetadataTargets('Object',null,'',first.generationId,second.nextCursor,1);
            System.assertEquals('Metadata_Item__c',last.options[0].qualifiedName); System.assertEquals(null,last.nextCursor);
            System.assertEquals(Metadata_Item__c.SObjectType.getDescribe().getLabel(),last.options[0].label);
            Integer queries=Limits.getQueries();
            MetadataTargetPage fields=MetadataNavigatorController.getMetadataTargets('CustomField','Metadata_Item__c','metadata key',first.generationId,null,20);
            System.assertEquals('Available',fields.status); System.assertEquals(1,fields.options.size());
            System.assertEquals(field.qualifiedName,fields.options[0].qualifiedName); System.assertEquals('Metadata_Item__c',fields.options[0].ownerName);
            System.assert(Limits.getQueries()-queries<20); System.assertEquals(writes,Limits.getDmlStatements());
            MetadataTargetPage changed=MetadataNavigatorController.getMetadataTargets('Object',null,'',fixture.evidenceRun.Id,null,20);
            System.assertEquals('GenerationChanged',changed.status); System.assertEquals(0,changed.options.size());
            MetadataTargetPage wrongFilter=MetadataNavigatorController.getMetadataTargets('Object',null,'contact',first.generationId,first.nextCursor,1);
            System.assertNotEquals('Available',wrongFilter.status); System.assertEquals(0,wrongFilter.options.size());
        }
    }

    @IsTest
    static void catalogUnavailableAndRestrictedNeverFallBackToLegacy() {
        System.runAs(actor()) {
            control(); MetadataUsageEvidence.pause();
            MetadataTargetPage page=MetadataNavigatorController.getMetadataTargets('Object',null,'',null,null,20);
            System.assertEquals('Unavailable',page.status); System.assert(page.paused); System.assertEquals(0,page.options.size());
            System.assertEquals('InvalidRequest',MetadataNavigatorController.getMetadataTargets('ApexClass',null,'',null,null,20).status);
        }
        User outsider=[SELECT Id FROM User WHERE LastName='EvidenceTestOutsider' LIMIT 1];
        System.runAs(outsider) {
            MetadataTargetPage page=MetadataNavigatorController.getMetadataTargets('Object',null,'',null,null,20);
            System.assertEquals('Restricted',page.status); System.assertEquals(0,page.options.size()); System.assertEquals(null,page.generationId);
        }
    }

    @IsTest
    static void catalogHidesDeniedAndRecreatedFieldsAndRejectsTamperedSelections() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH');
            MetadataEvidenceModel.Identity hidden=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'CustomField',null,'Metadata_Item__c.Status__c',null);
            hidden.ownerKey=fixture.target.key;
            hidden.sourceId=[SELECT DurableId FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName='Metadata_Item__c'
                AND QualifiedApiName='Status__c' LIMIT 1].DurableId.substringAfterLast('.');
            MetadataEvidenceModel.Identity replaced=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'CustomField',null,'Metadata_Item__c.Api_Name__c',null);
            replaced.ownerKey=fixture.target.key; replaced.sourceId='00N000000000001';
            golden(fixture,new List<MetadataEvidenceModel.Identity>{hidden,replaced,
                MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,'Account',null)});
            execute(fixture,fixture.evidenceRun);
            MetadataTargetPage fields=MetadataNavigatorController.getMetadataTargets('CustomField','Metadata_Item__c','',null,null,20);
            System.assertEquals('Available',fields.status); System.assertEquals(0,fields.options.size());
            MetadataTargetPage objects=MetadataNavigatorController.getMetadataTargets('Object',null,'',null,null,1);
            System.assertNotEquals(null,objects.nextCursor);
            MetadataTargetPage tampered=MetadataNavigatorController.getMetadataTargets('Object',null,'',objects.generationId,objects.nextCursor+'0',1);
            System.assertNotEquals('Available',tampered.status); System.assertEquals(0,tampered.options.size());
            Integer writes=Limits.getDmlStatements(); Boolean denied=false;
            try { MetadataNavigatorController.searchSelectedMetadata('Metadata_Item__c','ObjectUsage',fixture.evidenceRun.Id,fixture.target.key); }
            catch(AuraHandledException expected) { denied=true; }
            System.assert(denied); System.assertEquals(writes,Limits.getDmlStatements());
            MetadataUsageEvidence.pause();
            MetadataTargetPage paused=MetadataNavigatorController.getMetadataTargets('Object',null,'',null,null,20);
            System.assertEquals('Available',paused.status); System.assert(paused.paused); System.assertNotEquals(null,paused.lastVerified);
        }
    }

    @IsTest
    static void selectedActionsUseTheValidatedCatalogIdentityWithoutChangingLegacySignatures() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture); execute(fixture,fixture.evidenceRun);
            MetadataNavigatorController.SearchResponse selected=(MetadataNavigatorController.SearchResponse)JSON.deserialize(
                MetadataNavigatorController.searchSelectedMetadata('Metadata_Item__c','ObjectUsage',fixture.generation.Id,fixture.target.key),
                MetadataNavigatorController.SearchResponse.class);
            System.assertEquals(fixture.generation.Id,selected.evidenceGenerationId);
            System.assertEquals('VerifiedEvidence',selected.evidenceStatus); System.assertEquals(1,selected.rows.size());
            AiMetadataCopilotModels.MetadataSearchResponse search=(AiMetadataCopilotModels.MetadataSearchResponse)JSON.deserialize(
                AiMetadataCopilotController.searchMetadataSelected('Metadata_Item__c','ObjectUsage',fixture.generation.Id,fixture.target.key,null,null),
                AiMetadataCopilotModels.MetadataSearchResponse.class);
            System.assertEquals(fixture.generation.Id,search.evidenceGenerationId);
            AiMetadataCopilotModels.ImpactAnalysisResponse result=(AiMetadataCopilotModels.ImpactAnalysisResponse)JSON.deserialize(
                AiMetadataCopilotController.analyzeImpactSelected('Metadata_Item__c','ObjectUsage',fixture.generation.Id,fixture.target.key),
                AiMetadataCopilotModels.ImpactAnalysisResponse.class);
            System.assertEquals('Unknown',result.severity); System.assertEquals(false,result.dependencyGraph.complete);
        }
    }

    @IsTest
    static void catalogCursorCannotMoveBetweenAuthorizedUsers() {
        String cursor; Id generation;
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH');
            golden(fixture,new List<MetadataEvidenceModel.Identity>{MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,'Account',null)});
            execute(fixture,fixture.evidenceRun);
            MetadataTargetPage page=MetadataNavigatorController.getMetadataTargets('Object',null,'',null,null,1);
            cursor=page.nextCursor; generation=page.generationId;
            System.assertNotEquals(null,cursor);
        }
        User viewer=[SELECT Id FROM User WHERE LastName='EvidenceTestViewer' LIMIT 1];
        System.runAs(viewer) {
            MetadataTargetPage replay=MetadataNavigatorController.getMetadataTargets('Object',null,'',generation,cursor,1);
            System.assertNotEquals('Available',replay.status); System.assertEquals(0,replay.options.size());
            MetadataTargetPage own=MetadataNavigatorController.getMetadataTargets('Object',null,'',null,null,1);
            System.assertEquals('Available',own.status);
            String serialized=JSON.serialize(own);
            System.assert(!serialized.contains('"sourceId":')); System.assert(!serialized.contains('"cursorKey":'));
            System.assert(!serialized.contains('a'.repeat(64)));
        }
    }

    @IsTest
    static void refreshRejectsStaleOrMisstatedReceiptPlansBeforeQueueing() {
        System.runAs(actor()) {
            Metadata_Evidence_Control__c control=control();
            Map<String,Object> policy=(Map<String,Object>)JSON.deserializeUntyped(control.Policy__c);
            Map<String,Object> plan=(Map<String,Object>)policy.get('packedPlan');
            for(String field:new List<String>{'model','stateCharacters'}) {
                Object original=plan.get(field);
                if(field=='model') plan.put(field,'packed-staging-proposal-v1');
                else plan.put(field,4096);
                control.Policy__c=JSON.serialize(policy); update control;
                try {
                    MetadataUsageEvidence.requestRefresh();
                    System.assert(false,'An incompatible verification plan must not queue a run.');
                } catch(MetadataEvidenceCapture.CaptureException expected) {
                    System.assertEquals('EVIDENCE_PLANNER_REQUIRED',expected.getMessage());
                }
                plan.put(field,original);
            }
            System.assertEquals(null,MetadataUsageEvidence.status().runId);
        }
    }

    @IsTest
    static void authorizedRequestsJoinOneRunAndPauseFencesIt() {
        System.runAs(actor()) {
        Metadata_Evidence_Control__c control=control();
        Id first=MetadataEvidenceCapture.request();
        System.assertEquals(first,MetadataEvidenceCapture.request());
        System.assertEquals('Queued',MetadataUsageEvidence.status().status);
        MetadataUsageEvidence.pause();
        System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:first].Status__c);
        control=[SELECT Active_Run__c,Current_Generation__c,Reserved_KB__c,Paused__c FROM Metadata_Evidence_Control__c WHERE Id=:control.Id];
        System.assertEquals(null,control.Active_Run__c); System.assertEquals(null,control.Current_Generation__c);
        System.assertEquals(0,control.Reserved_KB__c); System.assertEquals(true,control.Paused__c);
        System.assertEquals(1,MetadataUsageEvidence.history().size());
        }
    }
    @IsTest
    static void enumerationPersistsEveryKindAndDurablePageState() {
        System.runAs(actor()) {
        Fixture fixture=fixture('ENUMERATE');
        fixture.state.sourceCount=0;
        MetadataEvidenceCapture.writing=true;
        try { fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun; }
        finally { MetadataEvidenceCapture.writing=false; }
        execute(fixture,fixture.evidenceRun);
        System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='Work']);
        System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='Coverage']);
        Metadata_Evidence_Run__c run=[SELECT Continuation__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
        MetadataEvidenceCapture.State state=(MetadataEvidenceCapture.State)JSON.deserialize(run.Continuation__c,MetadataEvidenceCapture.State.class);
        System.assertEquals(1,state.kind); System.assertEquals(1,state.sourceCount);
        }
    }
    @IsTest
    static void normalizingAndRevalidationKeepCapturedIdentityAndFingerprint() {
        System.runAs(actor()) {
        Fixture fixture=fixture('NORMALIZE'); Metadata_Evidence_Part__c row=work(fixture,'enumerated');
        execute(fixture,row);
        System.assertEquals('normalized',stored(row).get('phase'));
        System.assertNotEquals(null,stored(row).get('fingerprint'));
        }
    }
    @IsTest
    static void observationsArePackedSeparatelyAndDoNotStoreSourceBodies() {
        System.runAs(actor()) {
        Fixture fixture=fixture('ANALYZE'); Metadata_Evidence_Part__c row=work(fixture,'normalized'); owner(fixture);
        execute(fixture,row);
        System.assertEquals('analyzed',stored(row).get('phase'));
        List<Metadata_Evidence_Part__c> observations=[SELECT Payload__c FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Sequence__c>0];
        System.assertEquals(1,observations.size());
        System.assert(observations[0].Payload__c.contains('TextMatch'));
        System.assert(!observations[0].Payload__c.contains('Metadata_Item__c;'));
        }
    }
    @IsTest
    static void compactionCreatesLosslessSourceScopedParts() {
        System.runAs(actor()) {
        Fixture fixture=fixture('COMPACT'); Metadata_Evidence_Part__c row=work(fixture,'analyzed');
        execute(fixture,row);
        Metadata_Evidence_Part__c compact=[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='Item'];
        System.assertEquals(1,MetadataEvidencePacking.unpack(compact.Payload__c,compact.Payload_Digest__c).size());
        }
    }
    @IsTest
    static void revalidationAndMembershipCheckRequireOriginalSources() {
        System.runAs(actor()) {
        Fixture fixture=fixture('REVALIDATE'); Metadata_Evidence_Part__c row=work(fixture,'analyzed');
        execute(fixture,row);
        System.assertEquals('revalidated',stored(row).get('phase'));
        }
    }
    @IsTest
    static void expiredWorkerFailsWithoutPublishingOrReusingItsGeneration() {
        System.runAs(actor()) {
        Fixture fixture=fixture('NORMALIZE'); Metadata_Evidence_Part__c row=work(fixture,'enumerated');
        MetadataEvidenceCapture.writing=true;
        try { fixture.evidenceRun.Heartbeat_At__c=System.now().addHours(-2); update fixture.evidenceRun; }
        finally { MetadataEvidenceCapture.writing=false; }
        Test.startTest(); System.enqueueJob(new Scope(fixture,row,true)); Test.stopTest();
        System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id].Status__c);
        System.assertEquals(null,[SELECT Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:fixture.control.Id].Current_Generation__c);
        System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Generation__c WHERE Id=:fixture.generation.Id].Status__c);
        }
    }
    @IsTest
    static void directMutationCannotPublishEvidenceOrDeleteDurableHistory() {
        System.runAs(actor()) {
        Fixture fixture=fixture('NORMALIZE');
        Database.SaveResult result=Database.update(new Metadata_Evidence_Generation__c(Id=fixture.generation.Id,Status__c='Published'),false);
        System.assertEquals(false,result.isSuccess());
        Database.DeleteResult deletion=Database.delete(fixture.evidenceRun,false);
        System.assertEquals(false,deletion.isSuccess());
        result=Database.update(new Metadata_Evidence_Control__c(Id=fixture.control.Id,Current_Generation__c=fixture.generation.Id),false);
        System.assertEquals(false,result.isSuccess());
        }
    }
    @IsTest
    static void missingVerifiedGenerationNeverFallsBackToLegacyResults() {
        System.runAs(actor()) {
        control(); MetadataCopilotTestDataFactory.createFullScenario();
        MetadataSearchService.SearchFilterResult result=new MetadataSearchService().searchObjectUsageDetailed('Metadata_Item__c',null,null);
        System.assertEquals('Unavailable',result.evidenceStatus); System.assertEquals(0,result.rows.size());
        System.assertEquals('Unavailable',MetadataUsageEvidence.unusedCandidates().status);
        }
    }
    @IsTest
    static void incompleteStageCannotAdvance() {
        System.runAs(actor()) {
        Fixture fixture=fixture('NORMALIZE'); work(fixture,'enumerated');
        Boolean rejected=false;
        try { MetadataEvidenceCapture.advance(fixture.evidenceRun.Id,'NORMALIZE',jobId()); }
        catch(MetadataEvidenceCapture.CaptureException expected) { rejected=true; }
        System.assert(rejected);
        }
    }

    @IsTest
    static void publicationSealsOneGenerationAndSupportsSignedReadOnlyPagination() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture);
            execute(fixture,fixture.evidenceRun);
            System.assertEquals('Published',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id].Status__c);
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='Work']);
            MetadataEvidenceReader.Result result=MetadataUsageEvidence.whereUsed('Object','metadata_item__c',null,1,null,null);
            System.assertEquals('VerifiedEvidence',result.status,result.message);
            System.assertEquals(1,result.rows.size());
            System.assertEquals('TextMatch',result.rows[0].confidence);
            System.assertEquals(null,result.nextCursor);
            String queryKey=MetadataEvidenceModel.digest(JSON.serialize(new List<Object>{'Object','metadata_item__c',new List<String>(),new List<String>(),UserInfo.getUserId()}));
            String payload=EncodingUtil.base64Encode(Blob.valueOf(JSON.serialize(new List<Object>{fixture.generation.Id,queryKey,1})));
            String cursor=payload+'.'+EncodingUtil.convertToHex(Crypto.generateMac('hmacSHA256',Blob.valueOf(payload),EncodingUtil.convertFromHex('a'.repeat(64))));
            MetadataEvidenceReader.Result next=MetadataUsageEvidence.whereUsed('Object','metadata_item__c',cursor,1,null,null);
            System.assertEquals(0,next.rows.size()); System.assertEquals(true,next.pageComplete);
            MetadataEvidenceReader.Result tampered=MetadataUsageEvidence.whereUsed('Object','metadata_item__c',cursor+'0',1,null,null);
            System.assertEquals('Unavailable',tampered.status);
            MetadataUsageEvidence.pause();
            MetadataEvidenceReader.Result paused=MetadataUsageEvidence.whereUsed('Object','metadata_item__c',null,100,null,null);
            System.assertEquals('VerifiedEvidence',paused.status);
            System.assert(paused.paused); System.assert(paused.message.contains('Paused:'));
            System.assert(paused.message.contains('last verified'));
            System.assertEquals('CoverageUnknown',MetadataUsageEvidence.unusedCandidates().status);
        }
    }

    @IsTest
    static void indexGenerationUsesOnlyCapturedObservationsAndVerifiesMembership() {
        System.runAs(actor()) {
            Fixture fixture=fixture('INDEX'); golden(fixture);
            String emptyBucket='f';
            // Rebuild one bucket that contains no golden row, then independently verify it.
            List<Metadata_Evidence_Part__c> existing=[SELECT Bucket__c FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c IN ('NameIndex','IncomingIndex')];
            Set<String> occupied=new Set<String>(); for(Metadata_Evidence_Part__c row:existing) occupied.add(row.Bucket__c);
            for(Integer index=0;index<16;index++) {
                String candidate='0123456789abcdef'.substring(index,index+1);
                if(!occupied.contains(candidate)) { emptyBucket=candidate; break; }
            }
            execute(fixture,new Metadata_Evidence_Part__c(Bucket__c=emptyBucket));
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='IncomingIndex' AND Bucket__c=:emptyBucket]);
        }
    }

    @IsTest
    static void readbackVerificationChecksIdentityAndRetainsAReceipt() {
        System.runAs(actor()) {
            Fixture fixture=fixture('VERIFY'); golden(fixture);
            fixture.state.verified=''; fixture.state.identities=0; fixture.state.observations=0; fixture.state.relationships=0;
            MetadataEvidenceCapture.writing=true;
            try { fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); fixture.evidenceRun.Counters__c=null; update fixture.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            Metadata_Evidence_Part__c row=[SELECT Id FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='Item'];
            execute(fixture,row);
            Metadata_Evidence_Run__c evidenceRun=[SELECT Continuation__c,Counters__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            MetadataEvidenceCapture.State state=(MetadataEvidenceCapture.State)JSON.deserialize(evidenceRun.Continuation__c,MetadataEvidenceCapture.State.class);
            System.assertEquals(1,state.identities); System.assertEquals(1,state.observations); System.assertEquals(1,state.verificationReceipts().size());
            System.assertNotEquals(null,evidenceRun.Counters__c);
        }
    }

    private static void addVerifiedParts(MetadataEvidenceCapture.State state,List<Metadata_Evidence_Part__c> parts) {
        Map<String,String> receipts=state.verificationReceipts();
        for(Metadata_Evidence_Part__c part:parts) receipts.put(part.Part_Key__c,part.Payload_Digest__c);
        state.setVerificationReceipts(receipts);
    }

    @IsTest
    static void workerCanResumeVerificationWithMoreThanTwoHundredPartReceipts() {
        System.runAs(actor()) {
            Fixture fixture=fixture('VERIFY');
            fixture.state.maxRows=328;
            List<Metadata_Evidence_Part__c> parts=new List<Metadata_Evidence_Part__c>();
            for(Integer ordinal=0;ordinal<225;ordinal++) {
                Metadata_Evidence_Part__c part=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,
                    'Coverage','test-verification',null,ordinal,new List<Object>{new Map<String,Object>{'ordinal'=>ordinal}});
                parts.add(part);
            }
            Metadata_Evidence_Part__c unverified=parts.remove(224);
            addVerifiedParts(fixture.state,parts);
            parts.add(unverified);
            MetadataEvidenceCapture.writing=true;
            try {
                insert parts;
                fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun;
            } finally { MetadataEvidenceCapture.writing=false; }
            System.assertEquals(225,MetadataEvidenceCapture.workItems(fixture.evidenceRun.Id,'VERIFY',jobId()).size(),
                'The worker must be able to claim a large verification run within the existing continuation limit.');
            MetadataEvidenceCapture.executeWork(fixture.evidenceRun.Id,'VERIFY',unverified,jobId());
            Metadata_Evidence_Run__c resumed=[SELECT Continuation__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            MetadataEvidenceCapture.State saved=(MetadataEvidenceCapture.State)JSON.deserialize(resumed.Continuation__c,MetadataEvidenceCapture.State.class);
            System.assertEquals(unverified.Payload_Digest__c,saved.verificationReceipts().get(unverified.Part_Key__c));
        }
    }

    @IsTest
    static void publicationRejectsMissingVerificationReceipts() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture);
            fixture.state.verified='';
            MetadataEvidenceCapture.writing=true;
            try { fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            Test.startTest(); System.enqueueJob(new Scope(fixture,fixture.evidenceRun,true)); Test.stopTest();
            System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id].Status__c);
            System.assertEquals(null,[SELECT Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:fixture.control.Id].Current_Generation__c);
        }
    }

    @IsTest
    static void publicationRejectsCorruptOrMismatchedVerificationReceipts() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture);
            Map<String,String> receipts=fixture.state.verificationReceipts();
            String key=new List<String>(receipts.keySet())[0];
            String pair=key+receipts.get(key);
            String duplicate=EncodingUtil.base64Encode(EncodingUtil.convertFromHex(pair+pair));
            String truncated=EncodingUtil.base64Encode(EncodingUtil.convertFromHex(pair.substring(0,126)));
            for(String corrupt:new List<String>{duplicate,truncated,'!invalid!'}) {
                fixture.state.verified=corrupt;
                assertPublicationReceiptRejected(fixture,'EVIDENCE_VERIFICATION_RECEIPTS_INVALID');
            }
            receipts.put(key,MetadataEvidenceModel.digest('wrong digest'));
            fixture.state.setVerificationReceipts(receipts);
            assertPublicationReceiptRejected(fixture,'EVIDENCE_VERIFICATION_INCOMPLETE');
        }
    }

    private static void assertPublicationReceiptRejected(Fixture fixture,String code) {
        MetadataEvidenceCapture.writing=true;
        try { fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun; }
        finally { MetadataEvidenceCapture.writing=false; }
        try {
            MetadataEvidenceCapture.executeWork(fixture.evidenceRun.Id,'PUBLISH',fixture.evidenceRun,jobId());
            System.assert(false,'Invalid verification receipts must not publish.');
        } catch(MetadataEvidenceCapture.CaptureException expected) {
            System.assertEquals(code,expected.getMessage());
        }
        System.assertEquals(null,[SELECT Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:fixture.control.Id].Current_Generation__c);
    }

    @IsTest
    static void publishedPackedWorkV1GenerationStillAnswersSearch() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture);
            List<Object> manifest=new List<Object>();
            for(Metadata_Evidence_Part__c part:[SELECT Part_Key__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
                WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c!='Work' ORDER BY Part_Key__c]) {
                manifest.add(new List<Object>{part.Part_Key__c,part.Payload_Digest__c});
            }
            fixture.generation.Rule_Version__c=MetadataEvidenceStaging.RULE_VERSION;
            fixture.generation.Status__c='Published'; fixture.generation.Verified_At__c=System.now();
            fixture.generation.Part_Count__c=manifest.size();
            fixture.generation.Item_Count__c=fixture.state.identities;
            fixture.generation.Relationship_Count__c=fixture.state.relationships;
            fixture.generation.Manifest_Digest__c=MetadataEvidenceModel.digest(JSON.serialize(manifest));
            fixture.control.Active_Run__c=null; fixture.control.Reserved_KB__c=0;
            fixture.control.Paused__c=true; fixture.control.Current_Generation__c=fixture.generation.Id;
            MetadataEvidenceCapture.writing=true;
            try { update fixture.generation; update fixture.control; }
            finally { MetadataEvidenceCapture.writing=false; }
            MetadataEvidenceReader.Result result=MetadataUsageEvidence.whereUsed('Object','Metadata_Item__c',null,5,null,null);
            System.assertEquals('VerifiedEvidence',result.status,result.message);
            System.assertEquals(fixture.generation.Id,result.generationId);
            System.assertEquals(true,result.paused);
            System.assertEquals(1,result.rows.size());
        }
    }
    @IsTest
    static void legacySnapshotsVersionsAndSavedAssessmentsCannotBeRewrittenOrDeleted() {
        System.runAs(actor()) {
            List<SObject> history=new List<SObject>{
                new Metadata_Item__c(Name='Protected history',Metadata_Key__c='Protected'),
                new Metadata_Usage__c(Source_Key__c='ApexClass:Protected',Target_Key__c='Object:Account'),
                new Metadata_Snapshot__c(Snapshot_Key__c='protected-snapshot',Status__c='Completed'),
                new Metadata_Component_Version__c(Version_Key__c='protected-version',Snapshot_Key__c='protected-snapshot'),
                new Impact_Assessment__c(Query_Text__c='Account',Query_Type__c='ObjectUsage'),
                new Deployment_Assessment__c(Assessment_Key__c='protected-assessment'),
                new Deployment_Finding__c(Finding_Key__c='protected-finding',Assessment_Key__c='protected-assessment')
            };
            insert history;
            for(SObject record:history) {
                System.assertEquals(false,Database.update(record.getSObjectType().newSObject((Id)record.get('Id')),false).isSuccess());
                System.assertEquals(false,Database.delete(record,false).isSuccess());
            }
        }
    }
    @IsTest
    static void savedReferencesAreIdempotentAndProtectTheirParentsAndGenerations() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture); execute(fixture,fixture.evidenceRun);
            Impact_Assessment__c parent=new Impact_Assessment__c(Query_Text__c='Metadata_Item__c',Query_Type__c='ObjectUsage'); insert parent;
            MetadataEvidenceCapture.retain(fixture.generation.Id,'ImpactAssessment',parent.Id);
            MetadataEvidenceCapture.retain(fixture.generation.Id,'ImpactAssessment',parent.Id);
            Metadata_Evidence_Reference__c reference=[SELECT Id FROM Metadata_Evidence_Reference__c WHERE Generation__c=:fixture.generation.Id];
            System.assertEquals(false,Database.delete(reference,false).isSuccess());
            System.assertEquals(false,Database.delete(parent,false).isSuccess());
            System.assertEquals(false,Database.delete(fixture.generation,false).isSuccess());
        }
    }
    @IsTest
    static void failedReplacementKeepsPublishedGenerationAndRequiresFreshRun() {
        System.runAs(actor()) {
            Fixture previous=fixture('PUBLISH'); golden(previous);
            MetadataEvidenceCapture.executeWork(previous.evidenceRun.Id,'PUBLISH',previous.evidenceRun,jobId());
            Metadata_Evidence_Control__c control=[SELECT Id,Fence__c FROM Metadata_Evidence_Control__c WHERE Id=:previous.control.Id];
            Fixture candidate=fixture('NORMALIZE',control); Metadata_Evidence_Part__c row=work(candidate,'enumerated');
            MetadataEvidenceCapture.writing=true;
            try { candidate.evidenceRun.Heartbeat_At__c=System.now().addHours(-2); update candidate.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            Test.startTest(); System.enqueueJob(new Scope(candidate,row,true)); Test.stopTest();
            System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:candidate.evidenceRun.Id].Status__c);
            System.assertEquals(previous.generation.Id,[SELECT Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:control.Id].Current_Generation__c);
            System.assertEquals('Published',[SELECT Status__c FROM Metadata_Evidence_Generation__c WHERE Id=:previous.generation.Id].Status__c);
            Id fresh=MetadataEvidenceCapture.request();
            System.assertNotEquals(candidate.evidenceRun.Id,fresh);
            System.assertEquals('Queued',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fresh].Status__c);
            // Stop the replacement before Salesforce's test runner executes its multi-job chain.
            MetadataUsageEvidence.pause();
            System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fresh].Status__c);
            System.assertEquals(previous.generation.Id,[SELECT Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:control.Id].Current_Generation__c);
        }
    }
    @IsTest
    static void viewerIntentDoesNotGrantAdministratorControls() {
        System.runAs(actor()) { control(); }
        User viewer=[SELECT Id FROM User WHERE LastName='EvidenceTestViewer' LIMIT 1];
        System.runAs(viewer) {
            System.assert(FeatureManagement.checkPermission('View_Metadata_Evidence'),'Viewer intent must be effective.');
            System.assert(MetadataEvidenceAuthorization.hasSetupVisibility(),'Viewer Setup visibility must already exist.');
            System.assertEquals('Unavailable',MetadataUsageEvidence.status().status);
            Boolean rejected=false;
            try { MetadataUsageEvidence.requestRefresh(); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { rejected=true; }
            System.assert(rejected);
            rejected=false;
            try { MetadataUsageEvidence.pause(); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { rejected=true; }
            System.assert(rejected);
            System.assertEquals(false,MetadataEvidenceAuthorization.canInspect(
                MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'CustomField',null,'Account.DoesNotExist__c',null)));
        }
    }
    @IsTest
    static void unauthorizedReaderGetsRestrictedWithoutOrgMappingsOrCounts() {
        System.runAs(actor()) { control(); }
        User outsider=[SELECT Id FROM User WHERE LastName='EvidenceTestOutsider' LIMIT 1];
        System.runAs(outsider) {
            MetadataEvidenceReader.Result result=MetadataUsageEvidence.whereUsed('Object','Account',null,100,null,null);
            System.assertEquals('Restricted',result.status); System.assertEquals(null,result.generationId);
            System.assertEquals(0,result.rows.size()); System.assertEquals(0,result.candidates.size());
            Boolean rejected=false;
            try { MetadataUsageEvidence.status(); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { rejected=true; }
            System.assert(rejected);
        }
    }
    @IsTest
    static void compactionVerificationRejectsAStoredObservationOmission() {
        System.runAs(actor()) {
            Fixture fixture=fixture('VERIFYCOMPACTION'); Metadata_Evidence_Part__c source=work(fixture,'analyzed');
            MetadataEvidenceModel.Observation observation=MetadataEvidenceModel.observe(fixture.source,definition(),
                MetadataEvidenceModel.aliases(new List<MetadataEvidenceModel.Identity>{fixture.target}))[0];
            Metadata_Evidence_Part__c scratch=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'Work',fixture.source.key,null,1,
                new List<Object>{new Map<String,Object>{'type'=>'observation','observation'=>observation}});
            Metadata_Evidence_Part__c incomplete=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'Item',fixture.source.key,null,0,
                new List<Object>{new Map<String,Object>{'type'=>'identity','identity'=>fixture.source,'group'=>fixture.source.key}});
            MetadataEvidenceCapture.writing=true;
            try { insert new List<Metadata_Evidence_Part__c>{scratch,incomplete}; }
            finally { MetadataEvidenceCapture.writing=false; }
            Test.startTest(); System.enqueueJob(new Scope(fixture,source,true)); Test.stopTest();
            Metadata_Evidence_Run__c evidenceRun=[SELECT Status__c,Failure_Code__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            System.assertEquals('Incomplete',evidenceRun.Status__c);
            System.assertEquals('EVIDENCE_COMPACTION_MEMBERSHIP_MISMATCH',evidenceRun.Failure_Code__c);
        }
    }
    @IsTest
    static void independentIndexReadbackRejectsMissingAliasContent() {
        System.runAs(actor()) {
            Fixture fixture=fixture('VERIFYINDEX'); golden(fixture);
            Metadata_Evidence_Part__c index=[SELECT Id,Bucket__c FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='NameIndex' LIMIT 1];
            MetadataEvidenceCapture.writing=true;
            try { index.Payload__c='[]'; index.Payload_Digest__c=MetadataEvidenceModel.digest('[]'); index.Entry_Count__c=0; update index; }
            finally { MetadataEvidenceCapture.writing=false; }
            Test.startTest(); System.enqueueJob(new Scope(fixture,new Metadata_Evidence_Part__c(Bucket__c=index.Bucket__c),true)); Test.stopTest();
            Metadata_Evidence_Run__c evidenceRun=[SELECT Status__c,Failure_Code__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            System.assertEquals('Incomplete',evidenceRun.Status__c);
            System.assertEquals('EVIDENCE_INDEX_MEMBERSHIP_MISMATCH',evidenceRun.Failure_Code__c);
        }
    }
    @IsTest
    static void membershipRecountUsesTheOriginalCapturedSourceSummary() {
        System.runAs(actor()) {
            Fixture fixture=fixture('RECOUNT'); Metadata_Evidence_Part__c source=work(fixture,'revalidated');
            execute(fixture,fixture.evidenceRun);
            System.assertEquals('recounted',stored(source).get('phase'));
        }
    }
    private static List<Metadata_Evidence_Part__c> addExceptions(Fixture fixture) {
        return addExceptions(fixture,false);
    }
    private static List<Metadata_Evidence_Part__c> addExceptions(Fixture fixture,Boolean omitReceipt) {
        List<Metadata_Evidence_Part__c> coverage=new List<Metadata_Evidence_Part__c>();
        Integer ordinal=1;
        for(String name:new List<String>{'Goal.OrigGoalId__c','Metric.OrigMetricId__c'}) {
            MetadataEvidenceCoverage.Pin pin=new MetadataEvidenceCoverage.Pin();
            pin.sourceId='00N00000000000'+ordinal++; pin.fullName=name;
            Map<String,Object> summary=new Map<String,Object>{'Id'=>pin.sourceId,'TableEnumOrId'=>name.substringBefore('.'),
                'DeveloperName'=>name.substringAfter('.').removeEnd('__c'),'NamespacePrefix'=>null,'LastModifiedDate'=>'2026-11-04T00:00:00.000Z'};
            pin.summaryDigest=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(summary)); pin.definitionDigest='b'.repeat(64);
            fixture.state.ownerExceptions.add(pin);
            Metadata_Evidence_Part__c work=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'Work',null,null,ordinal,
                new List<Object>{new Map<String,Object>{'phase'=>'recounted','ownerException'=>pin,'summary'=>summary,'fingerprint'=>pin.definitionDigest}});
            work.Sequence__c=0; work.Metadata_Kind__c='CustomField';
            work.Part_Key__c=MetadataEvidenceModel.digest('excluded:'+pin.sourceId);
            Metadata_Evidence_Part__c receipt=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'Coverage',pin.sourceId,null,0,
                new List<Object>{new Map<String,Object>{'type'=>'ownerException','policyVersion'=>MetadataEvidenceCoverage.POLICY_VERSION,
                    'pin'=>pin,'coverage'=>'Unknown','negativeClaimsAllowed'=>false}});
            MetadataEvidenceCapture.writing=true;
            try { insert work; if(!omitReceipt||ordinal!=2) insert receipt; } finally { MetadataEvidenceCapture.writing=false; }
            if(receipt.Id!=null) { coverage.add(receipt); addVerifiedParts(fixture.state,new List<Metadata_Evidence_Part__c>{receipt}); }
        }
        fixture.state.sourceCount+=2; fixture.state.counts.put('CustomField',2);
        MetadataEvidenceCapture.writing=true;
        try { fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun; }
        finally { MetadataEvidenceCapture.writing=false; }
        return coverage;
    }
    private class ExceptionSourceMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            String endpoint=EncodingUtil.urlDecode(request.getEndpoint(),'UTF-8');
            if(!endpoint.contains('FROM CustomField')) return new SourceMock().respond(request);
            HttpResponse response=new HttpResponse(); response.setStatusCode(200);
            response.setBody(JSON.serialize(new Map<String,Object>{'totalSize'=>1,'done'=>true,'records'=>new List<Object>{exceptionDefinition()}}));
            return response;
        }
    }
    private static Map<String,Object> exceptionSummary() {
        return new Map<String,Object>{'Id'=>'00N000000000001','DeveloperName'=>'OrigGoalId','NamespacePrefix'=>null,
            'TableEnumOrId'=>'Goal','LastModifiedDate'=>'2026-11-04T00:00:00.000Z'};
    }
    private static Map<String,Object> exceptionDefinition() {
        return new Map<String,Object>{'Id'=>'00N000000000001','FullName'=>'Goal.OrigGoalId__c',
            'LastModifiedDate'=>'2026-11-04T00:00:00.000Z','Metadata'=>new Map<String,Object>{'label'=>'Original goal'}};
    }
    private static void exceptionStage(String stage,String expectedPhase) {
        System.runAs(actor()) {
            Fixture fixture=fixture(stage);
            MetadataEvidenceCoverage.Pin pin=new MetadataEvidenceCoverage.Pin(); pin.sourceId='00N000000000001'; pin.fullName='Goal.OrigGoalId__c';
            pin.summaryDigest=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(exceptionSummary()));
            pin.definitionDigest=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(exceptionDefinition()));
            MetadataEvidenceCoverage.Pin second=new MetadataEvidenceCoverage.Pin(); second.sourceId='00N000000000002'; second.fullName='Metric.OrigMetricId__c';
            second.summaryDigest='a'.repeat(64); second.definitionDigest='b'.repeat(64);
            fixture.state.ownerExceptions=new List<MetadataEvidenceCoverage.Pin>{pin,second};
            Map<String,Object> header=new Map<String,Object>{'summary'=>exceptionSummary(),'phase'=>'enumerated'};
            if(stage!='NORMALIZE') { header.put('ownerException',pin); header.put('fingerprint',pin.definitionDigest); }
            Metadata_Evidence_Part__c row=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'Work',null,null,0,new List<Object>{header});
            row.Metadata_Kind__c='CustomField';
            MetadataEvidenceCapture.writing=true;
            try { insert row; fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            Test.setMock(HttpCalloutMock.class,new ExceptionSourceMock()); execute(fixture,row);
            Map<String,Object> result=stored(row);
            System.assertEquals(expectedPhase,result.get('phase')); System.assertEquals(null,result.get('identity'));
            System.assertNotEquals(null,result.get('ownerException'));
            System.assertEquals(stage=='NORMALIZE'?1:0,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='Coverage']);
        }
    }
    @IsTest static void normalizationPreservesAnExplicitExceptionReceipt() { exceptionStage('NORMALIZE','normalized'); }
    @IsTest static void excludedAnalysisDoesNotInventAnIdentityOrObservation() { exceptionStage('ANALYZE','analyzed'); }
    @IsTest static void excludedDefinitionIsIndependentlyRevalidated() { exceptionStage('REVALIDATE','revalidated'); }
    @IsTest static void publicationIncludesSealedUnknownExceptionsWithoutInventedIdentities() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture,new List<MetadataEvidenceModel.Identity>(),false); addExceptions(fixture); sealSourceProof(fixture);
            execute(fixture,fixture.evidenceRun);
            System.assertEquals('Published',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id].Status__c);
            MetadataEvidenceReader.Result included=MetadataUsageEvidence.whereUsed('Object','Metadata_Item__c',null,10,null,null);
            System.assertEquals('VerifiedEvidence',included.status); System.assertEquals(1,included.rows.size());
            System.assert(included.message.contains('explicitly excluded'));
            MetadataEvidenceReader.Result excluded=MetadataUsageEvidence.whereUsed('CustomField','Goal.OrigGoalId__c',null,10,null,null);
            System.assertEquals('CoverageUnknown',excluded.status); System.assertEquals(0,excluded.rows.size());
            MetadataTargetPage page=MetadataNavigatorController.getMetadataTargets('Object',null,'',null,null,20);
            System.assert(page.message.contains('coverage is Unknown'));
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='Work']);
        }
    }
    @IsTest static void missingExceptionReceiptPreventsPublication() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture,new List<MetadataEvidenceModel.Identity>(),false); addExceptions(fixture,true); sealSourceProof(fixture);
            Test.startTest(); System.enqueueJob(new Scope(fixture,fixture.evidenceRun,true)); Test.stopTest();
            System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id].Status__c);
            System.assertEquals(null,[SELECT Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:fixture.control.Id].Current_Generation__c);
        }
    }
    @IsTest static void aChangedLogicalReceiptCannotPublishWithTheOldPlan() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture);
            MetadataEvidenceStaging staging=new MetadataEvidenceStaging(fixture.generation.Id,fixture.state.maxRows);
            MetadataEvidenceStaging.Receipt source;
            for(MetadataEvidenceStaging.Receipt receipt:staging.receipts()) if(receipt.kind=='ApexClass') source=receipt;
            ((Map<String,Object>)source.value.get('summary')).put('Name','ChangedAfterPlan');
            MetadataEvidenceCapture.writing=true;
            try { update staging.replacePage(source.page,staging.entries(source.page)); } finally { MetadataEvidenceCapture.writing=false; }
            Test.startTest(); System.enqueueJob(new Scope(fixture,fixture.evidenceRun,true)); Test.stopTest();
            Metadata_Evidence_Run__c failed=[SELECT Status__c,Failure_Code__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            System.assertEquals('Incomplete',failed.Status__c); System.assertEquals('EVIDENCE_PLANNER_SOURCE_CHANGED',failed.Failure_Code__c);
            System.assertEquals(null,[SELECT Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:fixture.control.Id].Current_Generation__c);
        }
    }
    @IsTest static void missingSourceVerificationPartsCannotPublishEvenWhenCountsMatch() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture,new List<MetadataEvidenceModel.Identity>(),false); sealSourceProof(fixture,false);
            Test.startTest(); System.enqueueJob(new Scope(fixture,fixture.evidenceRun,true)); Test.stopTest();
            Metadata_Evidence_Run__c failed=[SELECT Status__c,Failure_Code__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            System.assertEquals('Incomplete',failed.Status__c); System.assertEquals('EVIDENCE_SOURCE_RECEIPT_INVALID',failed.Failure_Code__c);
            System.assertEquals(null,[SELECT Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:fixture.control.Id].Current_Generation__c);
        }
    }
    @IsTest
    static void monitorExpiresLostOwnershipWithoutStartingAReplacement() {
        System.runAs(actor()) {
            Fixture fixture=fixture('NORMALIZE');
            MetadataEvidenceCapture.writing=true;
            try { fixture.evidenceRun.Heartbeat_At__c=System.now().addHours(-2); update fixture.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            new MetadataEvidenceMonitor().execute(null);
            System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id].Status__c);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Run__c WHERE Control__c=:fixture.control.Id]);
            System.assertEquals(null,[SELECT Active_Run__c FROM Metadata_Evidence_Control__c WHERE Id=:fixture.control.Id].Active_Run__c);
        }
    }
    @IsTest
    static void graphUsesTheSameGenerationAndKeepsWeakEvidenceProvisional() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture); execute(fixture,fixture.evidenceRun);
            AiMetadataCopilotModels.DependencyGraphResponse graph=new DependencyGraphService().build('Object:Metadata_Item__c',2,'Both',null,false);
            System.assertEquals(2,graph.nodes.size()); System.assertEquals(1,graph.edges.size());
            System.assertEquals('TextMatch',graph.edges[0].confidence); System.assertEquals(false,graph.complete);
            AiMetadataCopilotModels.DependencyGraphResponse filtered=new DependencyGraphService().build('Object:Metadata_Item__c',2,'Both',null,true);
            System.assertEquals(0,filtered.edges.size()); System.assertEquals(false,filtered.complete);
            MetadataSearchService.SearchFilterResult search=new MetadataSearchService().searchObjectUsageDetailed('Metadata_Item__c',null,null);
            System.assertEquals(fixture.generation.Id,search.evidenceGenerationId);
            System.assertEquals(1,search.rows.size()); System.assertNotEquals(null,search.rows[0].rowKey); System.assertEquals(null,search.rows[0].usageId);
        }
    }
    @IsTest
    static void storageAdmissionBlocksWithoutCreatingOrDeletingEvidence() {
        System.runAs(actor()) {
            Metadata_Evidence_Control__c control=control();
            control.Storage_Reserve_KB__c=MetadataRetentionService.storageMaximumMb*1024+1024; update control;
            Boolean rejected=false;
            try { MetadataEvidenceCapture.request(); }
            catch(MetadataEvidenceCapture.CaptureException expected) { rejected=true; System.assertEquals('EVIDENCE_STORAGE_BLOCKED',expected.getMessage()); }
            System.assert(rejected); System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Run__c WHERE Control__c=:control.Id]);
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Generation__c]);
        }
    }
    @IsTest
    static void graphKeepsVisibleConnectionsWhenAnExpandedNeighborIsPrivate() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH');
            MetadataEvidenceModel.Identity owner=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,'Metadata_Evidence_Run__c',null);
            MetadataEvidenceModel.Identity hidden=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'CustomField',null,'Metadata_Evidence_Run__c.Continuation__c',null);
            hidden.ownerKey=owner.key;
            hidden.sourceId=[SELECT DurableId FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName='Metadata_Evidence_Run__c'
                AND QualifiedApiName='Continuation__c' LIMIT 1].DurableId.substringAfterLast('.');
            System.assertEquals(false,MetadataEvidenceAuthorization.canInspect(hidden));
            golden(fixture,new List<MetadataEvidenceModel.Identity>{owner,hidden},false);
            MetadataEvidenceModel.Observation observation=MetadataEvidenceModel.observe(fixture.source,
                new Map<String,Object>{'Body'=>'Metadata_Evidence_Run__c.Continuation__c'},MetadataEvidenceModel.aliases(new List<MetadataEvidenceModel.Identity>{hidden}))[0];
            Metadata_Evidence_Part__c item=[SELECT Id,Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
                WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='Item' AND Source_Key__c=:fixture.source.key];
            List<Object> content=MetadataEvidencePacking.unpack(item.Payload__c,item.Payload_Digest__c);
            content.add(new Map<String,Object>{'type'=>'observation','observation'=>observation});
            Metadata_Evidence_Part__c updated=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'Item',fixture.source.key,null,0,content);
            updated.Id=item.Id;
            String bucket=hidden.key.substring(0,1);
            List<Metadata_Evidence_Part__c> existing=[SELECT Id,Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
                WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='IncomingIndex' AND Bucket__c=:bucket AND Sequence__c=0];
            List<Object> incoming=existing.isEmpty()?new List<Object>():MetadataEvidencePacking.unpack(existing[0].Payload__c,existing[0].Payload_Digest__c);
            incoming.add(new Map<String,Object>{'source'=>fixture.source.key,'target'=>hidden.key,'group'=>fixture.source.key,
                'confidence'=>observation.classification,'relationship'=>MetadataEvidenceModel.digest(fixture.source.key+':'+hidden.key),
                'rule'=>observation.rule,'location'=>observation.location});
            Metadata_Evidence_Part__c index=MetadataEvidencePacking.part(fixture.generation.Id,fixture.generation.Generation_Key__c,'IncomingIndex',null,bucket,0,incoming);
            if(!existing.isEmpty()) index.Id=existing[0].Id;
            fixture.state.observations++; fixture.state.relationships++;
            addVerifiedParts(fixture.state,new List<Metadata_Evidence_Part__c>{updated,index});
            MetadataEvidenceCapture.writing=true;
            try { upsert new List<Metadata_Evidence_Part__c>{updated,index}; } finally { MetadataEvidenceCapture.writing=false; }
            sealSourceProof(fixture); execute(fixture,fixture.evidenceRun);
            AiMetadataCopilotModels.DependencyGraphResponse graph=new DependencyGraphService().build('Object:Metadata_Item__c',2,'Both',null,false);
            System.assertEquals(2,graph.nodes.size()); System.assertEquals(1,graph.edges.size()); System.assertEquals(false,graph.complete);
            System.assertEquals(false,JSON.serialize(graph).contains('Continuation__c'));
            System.assertEquals(false,String.join(graph.warnings,' ').contains('access is restricted'));
            Boolean corruptRejected=false;
            try { MetadataEvidenceReader.visibleHit(MetadataEvidenceReader.context(),new Map<String,Object>{'source'=>fixture.source.key,'target'=>'f'.repeat(64)}); }
            catch(MetadataEvidenceReader.ReadException invalid) { corruptRejected=true; System.assertEquals('EVIDENCE_ORPHAN_INDEX',invalid.getMessage()); }
            System.assert(corruptRejected,'Filtering must not hide a corrupt identity reference.');
        }
    }
    @IsTest
    static void incompatibleSourceVersionCannotContinueAnAdmittedRun() {
        System.runAs(actor()) {
            Fixture fixture=fixture('NORMALIZE'); Metadata_Evidence_Part__c source=work(fixture,'enumerated');
            fixture.state.apiVersion='v60.0';
            MetadataEvidenceCapture.writing=true;
            try { fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            Test.startTest(); System.enqueueJob(new Scope(fixture,source,true)); Test.stopTest();
            Metadata_Evidence_Run__c evidenceRun=[SELECT Status__c,Failure_Code__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            System.assertEquals('Incomplete',evidenceRun.Status__c); System.assertEquals('EVIDENCE_INCOMPATIBLE',evidenceRun.Failure_Code__c);
        }
    }

    private static Fixture managedFixture(String stage) {
        MetadataRefreshPreparation.dispatchJobs=false;
        Fixture f=fixture(stage);
        Metadata_Evidence_Part__c part=MetadataEvidencePacking.part(f.generation.Id,f.generation.Generation_Key__c,'Work','retention',null,0,new List<Object>{1});
        MetadataEvidenceCapture.writing=true;
        try { insert part; } finally { MetadataEvidenceCapture.writing=false; }
        MetadataUsageEvidence.pause();
        f.control=[SELECT Id,Paused__c,Fence__c,Refresh_Storage_Enabled__c,Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:f.control.Id];
        f.control.Paused__c=false; f.control.Refresh_Storage_Enabled__c=true; update f.control;
        return f;
    }
    @IsTest static void managedPreparationJoinsAndCancelsWithoutDeletingCurrentMetadata() {
        System.runAs(actor()) {
            Fixture f=managedFixture('VERIFY');
            MetadataUsageEvidence.RunStatus first=MetadataUsageEvidence.requestRefresh();
            System.assertEquals('Preparing',first.status); System.assert(first.preparing);
            String token=MetadataRefreshPreparation.read().token;
            MetadataUsageEvidence.requestRefresh(); System.assertEquals(token,MetadataRefreshPreparation.read().token);
            System.assertEquals(false,MetadataRetentionService.optionalWritesAllowed());
            try { MetadataEvidenceCapture.request(); System.assert(false); }
            catch(MetadataEvidenceCapture.CaptureException expected) { System.assertEquals('EVIDENCE_PREPARATION_ACTIVE',expected.getMessage()); }
            AiMetadataCopilotController.cancelRefreshPreparation();
            System.assertEquals('Cancelled',MetadataRefreshPreparation.read().stage);
            System.assert(MetadataRetentionService.optionalWritesAllowed());
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:f.generation.Id]);
        }
    }
    @IsTest static void managedCleanupRetiresFailedPayloadWithoutTakingStorageCredit() {
        System.runAs(actor()) {
            Fixture f=managedFixture('VERIFY'); Decimal floor=MetadataEvidenceCapture.storagePolicy(false).accountedKb;
            MetadataRefreshPreparation.request(true);
            MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read();
            MetadataRefreshPreparation.step(state.token,state.jobId,null);
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:f.generation.Id]);
            System.assertNotEquals(null,[SELECT Payload_Retired_At__c FROM Metadata_Evidence_Generation__c WHERE Id=:f.generation.Id].Payload_Retired_At__c);
            System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Generation__c WHERE Id=:f.generation.Id].Status__c);
            System.assertEquals(floor,MetadataEvidenceCapture.storagePolicy(false).accountedKb);
            MetadataRefreshPreparation.step(state.token,state.jobId,null);
            System.assertEquals('Completed',MetadataRefreshPreparation.read().stage);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Run__c]);
        }
    }
    @IsTest static void stalePreparationWorkerCannotDeleteDataOrChangePolicy() {
        System.runAs(actor()) {
            Fixture f=managedFixture('VERIFY'); MetadataRefreshPreparation.request(false);
            MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read();
            MetadataRefreshPreparation.step('stale',state.jobId,null);
            MetadataRefreshPreparation.step(state.token,'stale',null);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:f.generation.Id]);
            Database.SaveResult changed=Database.update(new Metadata_Evidence_Control__c(Id=f.control.Id,Policy__c='{}'),false);
            System.assertEquals(false,changed.isSuccess());
            MetadataRefreshPreparation.cancel();
            MetadataRefreshPreparation.step(state.token,state.jobId,null);
            System.assertEquals('Cancelled',MetadataRefreshPreparation.read().stage);
        }
    }
    @IsTest static void preparationFailureAndTimeoutReleaseMaintenanceWithoutStartingCapture() {
        System.runAs(actor()) {
            managedFixture('VERIFY'); MetadataRefreshPreparation.request(false);
            MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read();
            MetadataRefreshPreparation.failed(state.token,state.jobId,new MetadataRefreshPlan.PlanException('PLANNER_SOURCE_CHANGED'));
            System.assertEquals('Failed',MetadataRefreshPreparation.read().stage);
            System.assertEquals('PLANNER_SOURCE_CHANGED',MetadataRefreshPreparation.read().message);
            System.assertEquals(null,MetadataUsageEvidence.status().runId);
            MetadataRefreshPreparation.request(false); state=MetadataRefreshPreparation.read();
            state.startedAt=System.now().addMinutes(-61);
            MetadataRefreshPreparation.writing=true;
            try { update new Metadata_Evidence_Control__c(Id=MetadataEvidenceAuthorization.visibleControl(),Refresh_Preparation__c=JSON.serialize(state)); }
            finally { MetadataRefreshPreparation.writing=false; }
            MetadataRefreshPreparation.wake(state.token);
            System.assertEquals('Failed',MetadataRefreshPreparation.read().stage);
            System.assert(MetadataRetentionService.optionalWritesAllowed());
        }
    }
    @IsTest static void legacyRetirementRequiresExactArchivedContentAndKeepsVerifiedData() {
        System.runAs(actor()) {
            Fixture current=fixture('PUBLISH'); golden(current);
            execute(current,current.evidenceRun);
            MetadataUsageEvidence.pause();
            Metadata_Item__c item=new Metadata_Item__c(Metadata_Key__c='ApexClass:ArchiveFixture',Api_Name__c='ArchiveFixture',Metadata_Type__c='ApexClass'); insert item;
            MetadataLegacyRetirement.ArchivePage page=MetadataLegacyRetirement.review('Metadata_Item__c',new List<Id>{item.Id});
            System.assertEquals(MetadataEvidenceModel.digest(page.payload),page.digest);
            try { MetadataLegacyRetirement.removeReviewedBatch('Metadata_Item__c',new List<Id>{item.Id},'0'.repeat(64)); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RETIREMENT_REVIEW_CHANGED',expected.getMessage()); }
            System.assertEquals(false,Database.delete(item,false).isSuccess());
            Id published=MetadataUsageEvidence.status().currentGenerationId;
            System.assertEquals(1,MetadataLegacyRetirement.removeReviewedBatch('Metadata_Item__c',new List<Id>{item.Id},page.digest));
            System.assertEquals(published,MetadataUsageEvidence.status().currentGenerationId);
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Item__c WHERE Id=:item.Id]);
            System.assert([SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:published]>0);
        }
    }
    private class ManagedPlannerProbe implements Queueable,Database.AllowsCallouts {
        public void execute(QueueableContext context) {
            Map<String,Object> report=MetadataRefreshPlannerSource.collect(0,16);
            MetadataRefreshPlan planner=new MetadataRefreshPlan(); planner.append(report);
            Map<String,Object> plan=planner.finish();
            System.assertEquals(1,plan.get('sourceCount')); System.assertEquals(true,plan.get('fitsCandidateBudget'));
            System.assertEquals(MetadataEvidenceCapture.planPolicyDigest(new List<MetadataEvidenceCoverage.Pin>()),plan.get('policyDigest'));
            System.assertEquals(0,Limits.getDmlStatements());
        }
    }
    @IsTest static void managedPlannerCollectsRealSourceAndBuildsFreshPlanWithoutDml() {
        System.runAs(actor()) {
            control(); Test.setMock(HttpCalloutMock.class,new SourceMock());
            Test.startTest(); System.enqueueJob(new ManagedPlannerProbe()); Test.stopTest();
        }
    }

    @IsTest static void managedReconciliationRequiresStableProofAndRetainsReserve() {
        System.runAs(actor()) {
            managedFixture('VERIFY');
            MetadataStorageBudget.reconciliationUsedMb=2; MetadataStorageBudget.reconciliationLimitMb=5;
            MetadataStorageBudget.reconciliationNow=System.now(); MetadataStorageBudget.recordMeasuredFloor(3716);
            MetadataRetentionService.storageMaximumMb=5; MetadataRetentionService.storageUsedMb=2;
            MetadataRefreshPreparation.request(false); MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read();
            Map<String,Object> proof;
            MetadataRefreshPreparation.writing=true;
            try {
                Test.startTest(); proof=MetadataStorageBudget.observeRefresh(state.token);
                try { MetadataStorageBudget.reconcileRefresh(proof,state.token); System.assert(false); }
                catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_MEASUREMENT_WINDOW',expected.getMessage()); }
                MetadataStorageBudget.reconciliationNow=MetadataStorageBudget.reconciliationNow.addMinutes(15);
                MetadataStorageBudget.reconciliationUsedMb=3;
                try { MetadataStorageBudget.reconcileRefresh(proof,state.token); System.assert(false); }
                catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_MEASUREMENT_CHANGED',expected.getMessage()); }
                MetadataStorageBudget.reconciliationUsedMb=2;
                MetadataStorageBudget.reconcileRefresh(proof,state.token); Test.stopTest();
                System.assertEquals(3076,MetadataEvidenceCapture.storagePolicy(false).accountedKb);
                System.assertEquals(1024,MetadataEvidenceCapture.storagePolicy(false).reserveKb);
                System.assertEquals(2,[SELECT COUNT() FROM Metadata_Storage_Reconciliation__c]);
                try { MetadataStorageBudget.reconcileRefresh(proof,state.token); System.assert(false); }
                catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_PROOF_INVALID',expected.getMessage()); }
            } finally { MetadataRefreshPreparation.writing=false; }
            MetadataRefreshPreparation.cancel();
            System.assertEquals(null,MetadataUsageEvidence.status().runId);
        }
    }
    @IsTest static void managedReconciliationRejectsInventoryMutation() {
        System.runAs(actor()) {
            managedFixture('VERIFY'); MetadataStorageBudget.reconciliationUsedMb=2; MetadataStorageBudget.reconciliationLimitMb=5;
            MetadataStorageBudget.reconciliationNow=System.now(); MetadataStorageBudget.recordMeasuredFloor(3716);
            MetadataRefreshPreparation.request(false); MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read();
            MetadataRefreshPreparation.writing=true;
            try {
                Map<String,Object> proof=MetadataStorageBudget.observeRefresh(state.token);
                insert new Metadata_Item__c(Metadata_Key__c='ApexClass:Intervening',Metadata_Type__c='ApexClass',Api_Name__c='Intervening');
                MetadataStorageBudget.reconciliationNow=MetadataStorageBudget.reconciliationNow.addMinutes(15);
                Test.startTest();
                try { MetadataStorageBudget.reconcileRefresh(proof,state.token); System.assert(false); }
                catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_STATE_CHANGED',expected.getMessage()); }
                Test.stopTest(); System.assert(MetadataEvidenceCapture.storagePolicy(false).accountedKb>3076);
            } finally { MetadataRefreshPreparation.writing=false; }
        }
    }
    @IsTest static void legacyRetirementRejectsViewerAndUnsupportedObjects() {
        System.runAs(actor()) {
            control();
            try { MetadataLegacyRetirement.preview('Account',null); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RETIREMENT_OBJECT',expected.getMessage()); }
        }
        User viewer=[SELECT Id FROM User WHERE LastName='EvidenceTestViewer' LIMIT 1];
        System.runAs(viewer) {
            try { MetadataLegacyRetirement.preview('Metadata_Item__c',null); System.assert(false); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { System.assertEquals('EVIDENCE_ADMIN_REQUIRED',expected.getMessage()); }
        }
    }

    private static void seedPlanning(Fixture f) {
        MetadataRefreshPreparation.request(false); MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read(); state.stage='Planning';
        MetadataRefreshPreparation.writing=true;
        try { update new Metadata_Evidence_Control__c(Id=f.control.Id,Refresh_Preparation__c=JSON.serialize(state)); }
        finally { MetadataRefreshPreparation.writing=false; }
    }
    private class ManagedPreparationProbe implements Queueable,Database.AllowsCallouts {
        private String token; private String job; private Boolean waiting;
        ManagedPreparationProbe(Boolean waiting) { MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read(); token=state.token; job=state.jobId; this.waiting=waiting; }
        public void execute(QueueableContext context) {
            MetadataRefreshPreparation.dispatchJobs=false;
            MetadataRetentionService.storageMaximumMb=waiting?5:20; MetadataRetentionService.storageUsedMb=waiting?2:1;
            MetadataStorageBudget.reconciliationUsedMb=2; MetadataStorageBudget.reconciliationLimitMb=5;
            MetadataRefreshPreparation.step(token,job,new MetadataRefreshPlan());
            MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read();
            if(waiting) {
                System.assertEquals('WaitingForStorage',state.stage); System.assertNotEquals(null,state.nextCheckAt);
                System.assertEquals(null,MetadataUsageEvidence.status().runId); System.assertEquals(1,[SELECT COUNT() FROM Metadata_Storage_Reconciliation__c]);
                System.assertEquals(4052,MetadataEvidenceCapture.storagePolicy(false).accountedKb);
                MetadataStorageBudget.reconciliationNow=System.now().addMinutes(16);
                MetadataRefreshPreparation.step(token,job,null);
                System.assertEquals('Planning',MetadataRefreshPreparation.read().stage);
                System.assertEquals(3076,MetadataEvidenceCapture.storagePolicy(false).accountedKb);
                System.assertEquals(1024,MetadataEvidenceCapture.storagePolicy(false).reserveKb);
            } else {
                System.assertEquals('Capture',state.stage); System.assertEquals(false,MetadataUsageEvidence.status().preparing);
                System.assertNotEquals(null,MetadataUsageEvidence.status().runId);
                Map<String,Object> policy=(Map<String,Object>)JSON.deserializeUntyped([SELECT Policy__c FROM Metadata_Evidence_Control__c LIMIT 1].Policy__c);
                System.assertEquals(1,((Map<String,Object>)policy.get('packedPlan')).get('sourceCount'));
                System.assertEquals(32,policy.get('maxItems'));
            }
        }
    }
    @IsTest static void managedRefreshInstallsFreshPlanAndStartsExactlyOneCapture() {
        System.runAs(actor()) {
            Fixture f=managedFixture('VERIFY'); seedPlanning(f); Test.setMock(HttpCalloutMock.class,new SourceMock());
            Test.startTest(); System.enqueueJob(new ManagedPreparationProbe(false)); Test.stopTest();
            System.assertEquals(2,[SELECT COUNT() FROM Metadata_Evidence_Run__c]);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:f.generation.Id]);
        }
    }
    @IsTest static void managedRefreshWaitsForMeasurementsBeforeReplanning() {
        System.runAs(actor()) {
            Fixture f=managedFixture('VERIFY');
            MetadataStorageBudget.reconciliationUsedMb=2; MetadataStorageBudget.reconciliationLimitMb=5;
            MetadataStorageBudget.recordMeasuredFloor(4050); seedPlanning(f); Test.setMock(HttpCalloutMock.class,new SourceMock());
            Test.startTest(); System.enqueueJob(new ManagedPreparationProbe(true)); Test.stopTest();
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Run__c]);
        }
    }

    private static void markPublishedForRetention(Fixture f) {
        MetadataEvidenceCapture.writing=true;
        try {
            f.generation.Status__c='Published'; update f.generation;
            f.evidenceRun.Status__c='Published'; update f.evidenceRun;
            f.control.Active_Run__c=null; f.control.Reserved_KB__c=0; f.control.Current_Generation__c=f.generation.Id;
            f.control.Refresh_Storage_Enabled__c=true; update f.control;
        } finally { MetadataEvidenceCapture.writing=false; }
    }
    @IsTest static void currentAndReferencedPublishedPayloadsSurviveManagedCleanup() {
        System.runAs(actor()) {
            MetadataRefreshPreparation.dispatchJobs=false;
            Fixture old=fixture('VERIFY'); work(old,'recounted'); markPublishedForRetention(old);
            Fixture current=fixture('INDEX',old.control); work(current,'recounted'); markPublishedForRetention(current);
            Test.startTest();
            Impact_Assessment__c parent=new Impact_Assessment__c(Query_Text__c='Metadata_Item__c',Query_Type__c='ObjectUsage'); insert parent;
            MetadataEvidenceCapture.retain(old.generation.Id,'ImpactAssessment',parent.Id);
            MetadataRefreshPreparation.request(true); MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read();
            MetadataRefreshPreparation.step(state.token,state.jobId,null);
            System.assertEquals('Completed',MetadataRefreshPreparation.read().stage);
            System.assert([SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:old.generation.Id]>0);
            System.assert([SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:current.generation.Id]>0);
            Test.stopTest();
        }
    }
    @IsTest static void supersededPublishedPayloadRetiresAndRejectsFutureReferences() {
        System.runAs(actor()) {
            MetadataRefreshPreparation.dispatchJobs=false;
            Fixture old=fixture('VERIFY'); work(old,'recounted'); markPublishedForRetention(old);
            Fixture current=fixture('INDEX',old.control); work(current,'recounted'); markPublishedForRetention(current);
            Test.startTest();
            MetadataRefreshPreparation.request(true); MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read();
            MetadataRefreshPreparation.step(state.token,state.jobId,null);
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:old.generation.Id]);
            System.assert([SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:current.generation.Id]>0);
            MetadataRefreshPreparation.cancel();
            Impact_Assessment__c parent=new Impact_Assessment__c(Query_Text__c='Metadata_Item__c',Query_Type__c='ObjectUsage'); insert parent;
            try { MetadataEvidenceCapture.retain(old.generation.Id,'ImpactAssessment',parent.Id); System.assert(false); }
            catch(MetadataEvidenceCapture.CaptureException expected) { System.assertEquals('EVIDENCE_REFERENCE_UNAVAILABLE',expected.getMessage()); }
            try { MetadataEvidenceReader.context(EncodingUtil.base64Encode(Blob.valueOf(JSON.serialize(new List<Object>{String.valueOf(old.generation.Id)})))+'.'+'a'.repeat(64)); System.assert(false); }
            catch(MetadataEvidenceReader.ReadException expected) { System.assertEquals('EVIDENCE_HISTORY_RETIRED',expected.getMessage()); }
            Test.stopTest();
        }
    }

    private class ManagedCatalogMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            String endpoint=EncodingUtil.urlDecode(request.getEndpoint(),'UTF-8');
            if(endpoint.contains('FROM ApexClass')||endpoint.contains('FROM Organization')||endpoint.endsWith('/services/oauth2/userinfo'))
                return new SourceMock().respond(request);
            HttpResponse response=new HttpResponse(); response.setStatusCode(200); List<Object> records=new List<Object>();
            if(endpoint.contains('FROM EntityDefinition')) records.add(new Map<String,Object>{'DurableId'=>'01I000000000001','QualifiedApiName'=>'Metadata_Item__c','NamespacePrefix'=>null});
            else if(endpoint.contains('FROM FieldDefinition')) records.add(new Map<String,Object>{'DurableId'=>'01I000000000001.00N000000000001','QualifiedApiName'=>'Api_Name__c'});
            else if(endpoint.contains('FROM CustomField')) {
                Map<String,Object> record=new Map<String,Object>{'Id'=>'00N000000000001','DeveloperName'=>'Api_Name','NamespacePrefix'=>null,'TableEnumOrId'=>'01I000000000001','LastModifiedDate'=>'2026-11-04T00:00:00.000Z'};
                if(endpoint.contains(' WHERE Id = ')) { record.put('FullName','Metadata_Item__c.Api_Name__c'); record.put('Metadata',new Map<String,Object>{'label'=>'API Name','type'=>'Text'}); }
                records.add(record);
            } else if(endpoint.contains('FROM Flow')) {
                Map<String,Object> record=new Map<String,Object>{'Id'=>'301000000000001','DefinitionId'=>'300000000000001','VersionNumber'=>1,'Status'=>'Active',
                    'Definition'=>new Map<String,Object>{'DeveloperName'=>'Planner_Flow','NamespacePrefix'=>null},'LastModifiedDate'=>'2026-11-04T00:00:00.000Z'};
                if(endpoint.contains(' WHERE Id = ')) { record.put('FullName','Planner_Flow-1'); record.put('Metadata',new Map<String,Object>{'label'=>'Planner Flow',
                    'recordLookups'=>new List<Object>{new Map<String,Object>{'name'=>'ReadItem','object'=>'Metadata_Item__c','queriedFields'=>new List<Object>{'Api_Name__c'}}}}); }
                records.add(record);
            }
            response.setBody(JSON.serialize(new Map<String,Object>{'totalSize'=>records.size(),'done'=>true,'records'=>records})); return response;
        }
    }
    private class ManagedCatalogProbe implements Queueable,Database.AllowsCallouts {
        public void execute(QueueableContext context) {
            MetadataRefreshPlan planner=new MetadataRefreshPlan(); Map<String,Object> report=MetadataRefreshPlannerSource.collect(0,16); planner.append(report);
            Map<String,Object> plan=planner.finish(); System.assertEquals(3,plan.get('sourceCount')); System.assertEquals(4,plan.get('identities'));
            System.assertEquals(true,plan.get('fitsCandidateBudget'));
            Map<String,Integer> rows=(Map<String,Integer>)plan.get('rows'); System.assert(rows.get('ownerReceipts')>0); System.assert(rows.get('nameIndexes')>0);
            System.assertEquals(0,Limits.getDmlStatements());
        }
    }
    @IsTest static void managedPlannerBindsNativeFieldOwnersAndVersionedFlows() {
        System.runAs(actor()) {
            control(); Test.setMock(HttpCalloutMock.class,new ManagedCatalogMock());
            Test.startTest(); System.enqueueJob(new ManagedCatalogProbe()); Test.stopTest();
        }
    }
    @IsTest static void measuredWakeupAndLostContinuationRemainFencedAndCancellable() {
        System.runAs(actor()) {
            Fixture f=managedFixture('VERIFY'); MetadataRefreshPreparation.request(false);
            MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read(); state.stage='WaitingForStorage'; state.nextCheckAt=System.now().addMinutes(-1);
            MetadataRefreshPreparation.writing=true;
            try { update new Metadata_Evidence_Control__c(Id=f.control.Id,Refresh_Preparation__c=JSON.serialize(state)); }
            finally { MetadataRefreshPreparation.writing=false; }
            MetadataRefreshPreparation.wake('stale'); System.assertNotEquals(null,MetadataRefreshPreparation.read().nextCheckAt);
            MetadataRefreshPreparation.wake(state.token); System.assertEquals(null,MetadataRefreshPreparation.read().nextCheckAt);
            MetadataRefreshPreparation.wakeupFailed(state.token,new MetadataRefreshPlan.PlanException('CONTINUATION_REJECTED'));
            System.assertEquals('Failed',MetadataRefreshPreparation.read().stage); System.assert(MetadataRetentionService.optionalWritesAllowed());
        }
    }

    @IsTest static void documentationUsesVerifiedCatalogWithoutLegacyRows() {
        System.runAs(actor()) {
            Fixture f=fixture('PUBLISH'); golden(f); execute(f,f.evidenceRun);
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Item__c]);
            AiMetadataCopilotModels.DocumentationResponse response=new MetadataDocumentationService().generate(
                MetadataCopilotTestDataFactory.documentationRequest('Object:Metadata_Item__c'));
            System.assert(response.technicalSummary.contains('verified metadata catalog'));
            System.assert(response.businessSummary.contains('Unknown'));
            if(response.requestId!=null) System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Reference__c WHERE Parent_Record_Id__c=:response.requestId]);
            try { new MetadataDocumentationService().generate(MetadataCopilotTestDataFactory.documentationRequest('Unknown:Metadata_Item__c')); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('EVIDENCE_TARGET_KIND',expected.getMessage()); }
        }
    }

    @IsTest static void nativeBatchSerializesPlannerStateAndRejectsStaleOwnership() {
        System.runAs(actor()) {
            control();
            Map<String,Object> fixture=(Map<String,Object>)JSON.deserializeUntyped([SELECT Body FROM StaticResource WHERE Name='ManagedRefreshPlannerFixture'].Body.toString());
            MetadataRefreshPlan planner=new MetadataRefreshPlan(); planner.append((Map<String,Object>)fixture.get('report'));
            Test.startTest(); Id job=Database.executeBatch(new MetadataRefreshWorker('stale-owner',planner),1); Test.stopTest();
            System.assertEquals('Completed',[SELECT Status FROM AsyncApexJob WHERE Id=:job].Status);
            System.assertEquals(null,MetadataRefreshPreparation.read()); System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Run__c]);
        }
    }

    @IsTest static void nativeExpiredPreparationFailsWithoutDeletingPayloads() {
        System.runAs(actor()) {
            Fixture f=managedFixture('VERIFY'); MetadataRefreshPreparation.request(false);
            MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read(); state.startedAt=System.now().addMinutes(-61);
            Test.startTest(); Id job=Database.executeBatch(new MetadataRefreshWorker(state.token,null),1); state.jobId=job;
            MetadataRefreshPreparation.writing=true;
            try { update new Metadata_Evidence_Control__c(Id=f.control.Id,Refresh_Preparation__c=JSON.serialize(state)); }
            finally { MetadataRefreshPreparation.writing=false; }
            Test.stopTest();
            System.assertEquals('Failed',MetadataRefreshPreparation.read().stage);
            System.assertEquals('PREPARATION_TIMEOUT',MetadataRefreshPreparation.read().message);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:f.generation.Id]);
            System.assertEquals(null,MetadataUsageEvidence.status().runId);
        }
    }
    @IsTest static void scheduledContinuationHandlesFailureAndCannotUseAnotherUsersToken() {
        User viewer=[SELECT Id FROM User WHERE LastName='EvidenceTestViewer' LIMIT 1];
        System.runAs(actor()) {
            Fixture f=managedFixture('VERIFY'); MetadataRefreshPreparation.request(false);
            MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read(); state.stage='WaitingForStorage'; state.nextCheckAt=System.now().addMinutes(-1);
            MetadataRefreshPreparation.writing=true;
            try { update new Metadata_Evidence_Control__c(Id=f.control.Id,Refresh_Preparation__c=JSON.serialize(state)); }
            finally { MetadataRefreshPreparation.writing=false; }
            System.runAs(viewer) { new MetadataRefreshWakeup(state.token).execute(null); }
            System.assertEquals('WaitingForStorage',MetadataRefreshPreparation.read().stage);
            new MetadataRefreshWakeup(state.token).execute(null);
            System.assertEquals(null,MetadataRefreshPreparation.read().nextCheckAt);
            MetadataRefreshPreparation.cancel();
        }
    }

    private static Fixture retirementReady() {
        Fixture f=fixture('VERIFY'); work(f,'recounted'); markPublishedForRetention(f); MetadataUsageEvidence.pause(); return f;
    }
    @IsTest static void legacyExportIncludesRelationshipsAndRetirementRequiresChildFirstOrder() {
        System.runAs(actor()) {
            Fixture f=retirementReady();
            Metadata_Item__c item=new Metadata_Item__c(Metadata_Key__c='ApexClass:ArchiveOrder',Api_Name__c='ArchiveOrder',Metadata_Type__c='ApexClass'); insert item;
            Metadata_Usage__c usage=new Metadata_Usage__c(Usage_Key__c='archive-order',Source_Metadata__c=item.Id,Target_Metadata__c=item.Id,
                Source_Key__c='ApexClass:ArchiveOrder',Target_Key__c='ApexClass:ArchiveOrder',Usage_Type__c='UsesField',Source_Type__c='ApexClass',Target_Type__c='ApexClass'); insert usage;
            Test.startTest();
            MetadataLegacyRetirement.ArchivePage page=MetadataLegacyRetirement.preview('Metadata_Usage__c',null);
            System.assertEquals(1,page.count); System.assert(page.payload.contains(String.valueOf(item.Id)));
            System.assertEquals(0,MetadataLegacyRetirement.preview('Metadata_Usage__c',usage.Id).count);
            MetadataLegacyRetirement.ArchivePage itemPage=MetadataLegacyRetirement.review('Metadata_Item__c',new List<Id>{item.Id});
            try { MetadataLegacyRetirement.removeReviewedBatch('Metadata_Item__c',new List<Id>{item.Id},itemPage.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RETIREMENT_DEPENDENCIES',expected.getMessage()); }
            System.assertEquals(1,MetadataLegacyRetirement.removeReviewedBatch('Metadata_Usage__c',new List<Id>{usage.Id},page.digest));
            System.assertEquals(1,MetadataLegacyRetirement.removeReviewedBatch('Metadata_Item__c',new List<Id>{item.Id},itemPage.digest));
            System.assertEquals(f.generation.Id,MetadataUsageEvidence.status().currentGenerationId);
            Test.stopTest();
        }
    }
    @IsTest static void legacySnapshotRetiresOnlyAfterReviewedVersions() {
        System.runAs(actor()) {
            retirementReady();
            Metadata_Snapshot__c snapshot=new Metadata_Snapshot__c(Snapshot_Key__c='legacy-retirement',Snapshot_Type__c='EnvironmentCompare',Status__c='Completed'); insert snapshot;
            Metadata_Component_Version__c version=new Metadata_Component_Version__c(Version_Key__c='legacy-retirement:Example',Snapshot_Key__c=snapshot.Snapshot_Key__c,
                Metadata_Key__c='ApexClass:Example',Metadata_Type__c='ApexClass',Api_Name__c='Example',Checksum__c='digest'); insert version;
            Test.startTest();
            MetadataLegacyRetirement.ArchivePage page=MetadataLegacyRetirement.preview('Metadata_Snapshot__c',null);
            System.assertEquals(1,page.count);
            try { MetadataLegacyRetirement.removeReviewedBatch('Metadata_Snapshot__c',new List<Id>{snapshot.Id},page.digest); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RETIREMENT_DEPENDENCIES',expected.getMessage()); }
            MetadataLegacyRetirement.ArchivePage versions=MetadataLegacyRetirement.review('Metadata_Component_Version__c',new List<Id>{version.Id});
            System.assertEquals(1,MetadataLegacyRetirement.removeReviewedBatch('Metadata_Component_Version__c',new List<Id>{version.Id},versions.digest));
            System.assertEquals(1,MetadataLegacyRetirement.removeReviewedBatch('Metadata_Snapshot__c',new List<Id>{snapshot.Id},page.digest));
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot__c]); Test.stopTest();
        }
    }
    @IsTest static void savedSnapshotDependenciesAndInvalidBatchesRejectRetirementReview() {
        System.runAs(actor()) {
            retirementReady();
            Metadata_Snapshot__c snapshot=new Metadata_Snapshot__c(Snapshot_Key__c='referenced-legacy',Snapshot_Type__c='EnvironmentCompare',Status__c='Completed'); insert snapshot;
            insert new Deployment_Assessment__c(Assessment_Key__c='legacy-dependent',Source_Snapshot__c=snapshot.Id,Target_Snapshot__c=snapshot.Id);
            Test.startTest();
            try { MetadataLegacyRetirement.review('Metadata_Snapshot__c',new List<Id>{snapshot.Id}); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RETIREMENT_DEPENDENCIES',expected.getMessage()); }
            try { MetadataLegacyRetirement.review('Metadata_Item__c',new List<Id>()); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RETIREMENT_BATCH',expected.getMessage()); }
            try { MetadataLegacyRetirement.review('Metadata_Item__c',new List<Id>{snapshot.Id}); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RETIREMENT_OBJECT',expected.getMessage()); }
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Snapshot__c]); Test.stopTest();
        }
    }

    private class ManagedCapacityRejectionProbe implements Queueable,Database.AllowsCallouts {
        private String token; private String job;
        ManagedCapacityRejectionProbe() { MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read(); token=state.token; job=state.jobId; }
        public void execute(QueueableContext context) {
            MetadataRefreshPreparation.dispatchJobs=false;
            MetadataRetentionService.storageMaximumMb=5; MetadataRetentionService.storageUsedMb=4;
            MetadataStorageBudget.reconciliationUsedMb=4; MetadataStorageBudget.reconciliationLimitMb=5;
            try { MetadataRefreshPreparation.step(token,job,new MetadataRefreshPlan()); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('RECONCILIATION_NO_SAFE_REDUCTION',expected.getMessage()); }
            MetadataRefreshPreparation.State state=MetadataRefreshPreparation.read();
            System.assertEquals('Failed',state.stage); System.assertNotEquals(null,state.requiredKb); System.assertEquals(120,state.availableKb);
            System.assert(state.message.contains('Insufficient verified storage capacity')); System.assert(!state.message.contains('null'));
            System.assertEquals(null,MetadataUsageEvidence.status().runId); System.assertEquals(0,[SELECT COUNT() FROM Metadata_Storage_Reconciliation__c]);
        }
    }
    @IsTest static void insufficientPhysicalCapacityReportsNumbersWithoutDeletingCurrentDataOrReducingReserve() {
        System.runAs(actor()) {
            Fixture f=managedFixture('VERIFY');
            MetadataStorageBudget.reconciliationUsedMb=4; MetadataStorageBudget.reconciliationLimitMb=5;
            MetadataStorageBudget.recordMeasuredFloor(5000); seedPlanning(f); Test.setMock(HttpCalloutMock.class,new SourceMock());
            Test.startTest(); System.enqueueJob(new ManagedCapacityRejectionProbe()); Test.stopTest();
            System.assertEquals(5000,MetadataEvidenceCapture.storagePolicy(false).accountedKb);
            System.assertEquals(1024,MetadataEvidenceCapture.storagePolicy(false).reserveKb);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c=:f.generation.Id]);
        }
    }
}
