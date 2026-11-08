@IsTest
private class MetadataSnapshotStagesTest {
    private static final String SOURCE_ID='01p000000000001AAA';
    private static final String CALLBACK='707000000000001AAA';
    private static final String TOKEN='unit-worker-token';
    @TestSetup static void permissions() {
        User actor=MetadataCopilotTestDataFactory.createEvidenceViewer();
        List<PermissionSetAssignment> assignments=new List<PermissionSetAssignment>();
        for(PermissionSet permission:[SELECT Id FROM PermissionSet WHERE Name IN
            ('AI_Metadata_Copilot_Admin','AI_Metadata_Copilot_User','AI_Metadata_Snapshot_Viewer')])
            assignments.add(new PermissionSetAssignment(AssigneeId=actor.Id,PermissionSetId=permission.Id));
        insert assignments;
        PermissionSet assessmentWriter=new PermissionSet(Name='SnapshotTestAssessmentWriter',Label='Snapshot Test Assessment Writer');
        insert assessmentWriter;
        insert new ObjectPermissions(ParentId=assessmentWriter.Id,SObjectType='Deployment_Assessment__c',PermissionsRead=true,PermissionsCreate=true);
        List<FieldPermissions> fields=new List<FieldPermissions>();
        for(String field:new List<String>{'Assessment_Key__c','Source_Environment__c','Target_Environment__c','Summary__c','Readiness_Score__c','Severity__c'})
            fields.add(new FieldPermissions(ParentId=assessmentWriter.Id,SObjectType='Deployment_Assessment__c',
                Field='Deployment_Assessment__c.'+field,PermissionsRead=true,PermissionsEdit=true));
        insert fields;
        insert new PermissionSetAssignment(AssigneeId=actor.Id,PermissionSetId=assessmentWriter.Id);
    }
    private class Fixture {
        Id runId;
        String stage;
        String body;
    }
    private static Map<String,Object> summary() {
        return new Map<String,Object>{'Id'=>SOURCE_ID,'Name'=>'SnapshotExample','NamespacePrefix'=>null,
            'Status'=>'Active','LastModifiedDate'=>'2026-11-08T00:00:00.000Z'};
    }
    private static Map<String,Object> definition(String body) {
        Map<String,Object> value=summary(); value.remove('Status'); value.put('Body',body); return value;
    }
    private static Map<String,Object> policy() {
        return new Map<String,Object>{'format'=>MetadataSnapshotCodec.VERSION,'maxSources'=>512,'rowBudget'=>96,'maxReadinessAgeSeconds'=>3600};
    }
    private static Fixture fixture(String stage,String body,Boolean changedReceipt) {
        MetadataRetentionService.storageMaximumMb=100; MetadataRetentionService.storageUsedMb=0;
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Evidence_Control__c> evidence=[SELECT Id FROM Metadata_Evidence_Control__c WHERE Org_Id__c=:orgId];
        if(evidence.isEmpty()) insert new Metadata_Evidence_Control__c(Org_Id__c=orgId,Enabled__c=false,Paused__c=true,
            Storage_Reserve_KB__c=1024,Reserved_KB__c=0);
        List<Metadata_Snapshot_Control__c> controls=[SELECT Id,Fence__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId];
        Metadata_Snapshot_Control__c control;
        if(controls.isEmpty()) {
            control=new Metadata_Snapshot_Control__c(Org_Id__c=orgId,Policy_Version__c='unit-stages-only',Policy__c=JSON.serialize(policy()),
                Heartbeat_Timeout_Seconds__c=600,Queue_Timeout_Seconds__c=3600,Storage_Reserve_KB__c=1024);
            insert control;
        } else control=controls[0];
        MetadataSnapshotLifecycle.State state=new MetadataSnapshotLifecycle.State(); state.policyJson=JSON.serialize(policy()); state.label='Unit snapshot';
        state.sourceCount=stage=='ENUMERATE'?0:1;
        state.included=new Set<String>{'VERIFY','PUBLISH'}.contains(stage)?1:0;
        if(state.sourceCount>0) state.counts=new Map<String,Integer>{'ApexClass'=>1,'Flow'=>0,'CustomField'=>0};
        Metadata_Snapshot_Run__c run=new Metadata_Snapshot_Run__c(Run_Key__c=EncodingUtil.convertToHex(Crypto.generateAesKey(256)),
            Org_Id__c=orgId,Control__c=control.Id,Status__c='Queued',Stage__c=stage,Job_Id__c=CALLBACK,
            Worker_Token__c=TOKEN,Fence__c=control.Fence__c==null?1:control.Fence__c+1,
            Requested_By__c=UserInfo.getUserId(),Principal_Id__c=UserInfo.getUserId(),Started_At__c=System.now(),Heartbeat_At__c=System.now(),
            Policy_Digest__c=MetadataSnapshotCodec.digest(state.policy()),Cleanup_State__c='NotNeeded');
        MetadataEvidenceModel.Identity identity=MetadataEvidenceModel.normalize(orgId,'ApexClass',summary(),definition(body),null);
        identity.key=MetadataSnapshotCodec.identityKey(identity);
        Map<String,Object> item=new Map<String,Object>{'identity'=>JSON.deserializeUntyped(JSON.serialize(identity)),
            'definitionDigest'=>MetadataSnapshotCodec.digest(definition(body)),'summaryDigest'=>MetadataSnapshotCodec.digest(summary()),
            'checksum'=>MetadataSnapshotCodec.definitionHash('ApexClass',summary(),definition(body)),'excerpt'=>MetadataSnapshotCodec.excerpt('ApexClass',definition(body))};
        item.put('entryDigest',MetadataSnapshotCodec.digest(item));
        Map<String,Object> manifest=new Map<String,Object>{'format'=>MetadataSnapshotCodec.VERSION,'policy'=>state.policy(),'counts'=>state.counts,
            'principal'=>UserInfo.getUserId(),'orgId'=>orgId,'sourceApiVersion'=>MetadataToolingApiClient.sourceApiVersion(),
            'identityVersion'=>'snapshot-identity-v1','checksumVersion'=>'snapshot-definition-sha256-v1','canonicalizationVersion'=>'snapshot-json-v1','excerptCharacters'=>512};
        Map<String,Object> content=new Map<String,Object>{'Inventory'=>new Map<String,Object>{'kind'=>'ApexClass','summary'=>summary()},'Items'=>item,
            'Revalidation'=>new Map<String,Object>{'sourceId'=>SOURCE_ID,'definitionDigest'=>MetadataSnapshotCodec.digest(definition(changedReceipt?body+' drift':body)),
                'summaryDigest'=>MetadataSnapshotCodec.digest(summary())},'Manifest'=>manifest,
            'Coverage'=>new Map<String,Object>{'status'=>'Complete','excluded'=>new List<Object>(),'negativeClaimsAllowed'=>false}};
        List<String> kinds=stage=='ENUMERATE'?new List<String>():stage=='CAPTURE'?new List<String>{'Inventory'}:
            new List<String>{'Inventory','Items','Revalidation','Manifest','Coverage'};
        List<Metadata_Snapshot_Part__c> parts=new List<Metadata_Snapshot_Part__c>();
        MetadataSnapshotLifecycle.writing=true;
        try {
            insert run;
            for(String kind:kinds) {
                String payload=MetadataSnapshotCodec.pack(new List<Object>{content.get(kind)},59998)[0];
                parts.add(new Metadata_Snapshot_Part__c(Run__c=run.Id,Org_Id__c=orgId,Part_Kind__c=kind,Sequence__c=0,
                    Part_Key__c=MetadataSnapshotCodec.digest(new List<Object>{MetadataSnapshotCodec.VERSION,orgId,'Run',run.Run_Key__c,kind,0}),
                    Payload__c=payload,Payload_Digest__c=MetadataEvidenceModel.digest(payload),Entry_Count__c=1,
                    Payload_Characters__c=payload.length(),Payload_Bytes__c=Blob.valueOf(payload).size(),Format_Version__c=MetadataSnapshotCodec.VERSION));
            }
            if(!parts.isEmpty()) insert parts;
            state.rowsUsed=parts.size()+1; run.Continuation__c=JSON.serialize(state); run.Inserted_Rows__c=state.rowsUsed;
            run.Source_Count__c=state.sourceCount;
            if(stage=='PUBLISH') {
                run.Status__c='Verifying'; run.Part_Count__c=parts.size(); run.Content_Root__c=MetadataSnapshotCodec.root(parts);
                run.Manifest_Digest__c=MetadataSnapshotCodec.digest(manifest);
                run.Inventory_Root__c=MetadataSnapshotCodec.digest(new Map<String,Object>{SOURCE_ID=>MetadataSnapshotCodec.digest(summary())});
                run.Definition_Root__c=MetadataSnapshotCodec.digest(new Map<String,Object>{SOURCE_ID=>MetadataSnapshotCodec.digest(definition(body))});
            }
            update run;
            control.Active_Run__c=run.Id; control.Fence__c=run.Fence__c; control.Enabled__c=true; control.Paused__c=false;
            control.Reserved_KB__c=(96-state.rowsUsed)*2; update control;
        } finally { MetadataSnapshotLifecycle.writing=false; }
        Fixture result=new Fixture(); result.runId=run.Id; result.stage=stage; result.body=body; return result;
    }
    private class SourceMock implements HttpCalloutMock {
        private String body;
        SourceMock(String body) { this.body=body; }
        public HttpResponse respond(HttpRequest request) {
            HttpResponse response=new HttpResponse(); response.setStatusCode(200);
            String endpoint=EncodingUtil.urlDecode(request.getEndpoint(),'UTF-8');
            if(endpoint.endsWith('/userinfo')) response.setBody(JSON.serialize(new Map<String,Object>{'user_id'=>UserInfo.getUserId(),'organization_id'=>UserInfo.getOrganizationId()}));
            else if(endpoint.contains('/describe')) {
                String kind=endpoint.substringBefore('/describe').substringAfterLast('/');
                response.setBody(JSON.serialize(new Map<String,Object>{'name'=>kind,'queryable'=>true}));
            } else {
                List<Object> records=new List<Object>();
                if(endpoint.contains('FROM Organization')) records.add(new Map<String,Object>{'Id'=>UserInfo.getOrganizationId()});
                else if(endpoint.contains('FROM UserPermissionAccess')) records.add(new Map<String,Object>{'PermissionsViewSetup'=>true});
                else if(endpoint.contains('FROM ApexClass')) records.add(endpoint.contains(' WHERE Id = ')?definition(body):summary());
                response.setBody(JSON.serialize(new Map<String,Object>{'done'=>true,'totalSize'=>records.size(),'records'=>records}));
            }
            return response;
        }
    }
    private class Phase implements Queueable,Database.AllowsCallouts {
        private Fixture fixture; private String expectedFailure;
        Phase(Fixture fixture,String expectedFailure) { this.fixture=fixture; this.expectedFailure=expectedFailure; }
        public void execute(QueueableContext context) {
            try {
                Metadata_Snapshot_Part__c work=new Metadata_Snapshot_Part__c(Sequence__c=0);
                if(fixture.stage=='CAPTURE') work.Payload__c=JSON.serialize(MetadataSnapshotLifecycle.entries(fixture.runId,'Inventory'));
                MetadataSnapshotLifecycle.execute(fixture.runId,fixture.stage,CALLBACK,TOKEN,work);
                System.assertEquals(null,expectedFailure,'The expected verification rejection did not happen.');
            } catch(MetadataSnapshotCodec.SnapshotException rejected) {
                System.assertEquals(expectedFailure,rejected.getMessage());
                MetadataSnapshotLifecycle.fail(fixture.runId,CALLBACK,rejected.getMessage());
            }
        }
    }
    private static void phase(Fixture fixture,String expectedFailure) {
        Test.setMock(HttpCalloutMock.class,new SourceMock(fixture.body));
        Test.startTest(); System.enqueueJob(new Phase(fixture,expectedFailure)); Test.stopTest();
    }
    private static void publish(Fixture fixture) {
        MetadataSnapshotLifecycle.execute(fixture.runId,'PUBLISH',CALLBACK.substring(0,15),TOKEN,new Metadata_Snapshot_Part__c(Sequence__c=0));
    }
    @IsTest static void enumerationRetainsInventoryAndPrincipal() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Fixture current=fixture('ENUMERATE','complete body',false); phase(current,null);
            Metadata_Snapshot_Run__c run=[SELECT Principal_Id__c,Source_Count__c,Status__c FROM Metadata_Snapshot_Run__c WHERE Id=:current.runId];
            System.assertEquals(UserInfo.getUserId(),run.Principal_Id__c); System.assertEquals(1,run.Source_Count__c);
            System.assertEquals('Capturing',run.Status__c); System.assertEquals(1,MetadataSnapshotLifecycle.entries(run.Id,'Inventory').size());
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot__c]);
        }
    }
    @IsTest static void capturePersistsFullHashWithBoundedExcerpt() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            String body='x'.repeat(3100)+' important tail'; Fixture current=fixture('CAPTURE',body,false); phase(current,null);
            Map<String,Object> item=(Map<String,Object>)MetadataSnapshotLifecycle.entries(current.runId,'Items')[0];
            System.assertEquals(MetadataSnapshotCodec.definitionHash('ApexClass',summary(),definition(body)),item.get('checksum'));
            System.assertEquals(512,((String)item.get('excerpt')).length()); System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot__c]);
        }
    }
    @IsTest static void verificationThenPublicationProtectsPartsAndHeaders() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Fixture current=fixture('VERIFY','complete body',false); phase(current,null);
            Metadata_Snapshot_Run__c run=[SELECT Content_Root__c,Part_Count__c,Manifest_Digest__c FROM Metadata_Snapshot_Run__c WHERE Id=:current.runId];
            System.assertNotEquals(null,run.Content_Root__c); System.assertEquals(5,run.Part_Count__c);
            MetadataSnapshotLifecycle.writing=true;
            try { run.Stage__c='PUBLISH'; update run; } finally { MetadataSnapshotLifecycle.writing=false; }
            publish(current);
            AiMetadataCopilotModels.DeploymentCaptureResponse receipt=MetadataSnapshotLifecycle.status(run.Id);
            System.assertEquals(true,receipt.saved); System.assertEquals(true,receipt.verified);
            System.assertEquals(1,MetadataSnapshotReader.read(receipt.snapshot.snapshotKey).versions.size());
            Metadata_Snapshot_Part__c part=[SELECT Id,Payload__c FROM Metadata_Snapshot_Part__c WHERE Run__c=:run.Id LIMIT 1];
            part.Payload__c='[]';
            try { update part; System.assert(false); } catch(DmlException expected) { System.assertEquals('FIELD_CUSTOM_VALIDATION_EXCEPTION',expected.getDmlStatusCode(0)); }
            Metadata_Snapshot__c header=[SELECT Id,Summary__c FROM Metadata_Snapshot__c WHERE Snapshot_Key__c=:receipt.snapshot.snapshotKey];
            header.Summary__c='tampered';
            try { update header; System.assert(false); } catch(DmlException expected) { System.assertEquals('FIELD_CUSTOM_VALIDATION_EXCEPTION',expected.getDmlStatusCode(0)); }
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Component_Version__c]);
        }
    }
    @IsTest static void definitionDriftPreservesPreviousPublishedBaseline() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Fixture baseline=fixture('PUBLISH','baseline body',false); publish(baseline);
            Id previous=[SELECT Current_Snapshot__c FROM Metadata_Snapshot_Control__c LIMIT 1].Current_Snapshot__c;
            Fixture changed=fixture('VERIFY','current body',true); phase(changed,'SNAPSHOT_SOURCE_CHANGED');
            Metadata_Snapshot_Control__c control=[SELECT Current_Snapshot__c,Active_Run__c,Paused__c,Reserved_KB__c FROM Metadata_Snapshot_Control__c LIMIT 1];
            System.assertEquals(previous,control.Current_Snapshot__c); System.assertEquals(null,control.Active_Run__c);
            System.assertEquals(true,control.Paused__c); System.assertEquals(0,control.Reserved_KB__c);
            System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Snapshot_Run__c WHERE Id=:changed.runId].Status__c);
            System.assertEquals(1,[SELECT COUNT() FROM Metadata_Snapshot__c]);
        }
    }
    @IsTest static void publicationRejectsChangedPartManifest() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Fixture current=fixture('PUBLISH','complete body',false);
            MetadataSnapshotLifecycle.writing=true;
            try { update new Metadata_Snapshot_Run__c(Id=current.runId,Content_Root__c=MetadataSnapshotCodec.digest('wrong')); }
            finally { MetadataSnapshotLifecycle.writing=false; }
            phase(current,'SNAPSHOT_PUBLICATION_BLOCKED');
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot__c]);
        }
    }
    @IsTest static void staleCallbackCannotPublishOrReleaseCurrentOwner() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Fixture current=fixture('PUBLISH','complete body',false); String stale='707000000000002AAA';
            try { MetadataSnapshotLifecycle.execute(current.runId,'PUBLISH',stale,'stale-token',new Metadata_Snapshot_Part__c(Sequence__c=0)); System.assert(false); }
            catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('SNAPSHOT_OWNERSHIP_LOST',expected.getMessage()); }
            MetadataSnapshotLifecycle.fail(current.runId,stale);
            System.assertEquals(current.runId,[SELECT Active_Run__c FROM Metadata_Snapshot_Control__c LIMIT 1].Active_Run__c);
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot__c]);
        }
    }
    private class Compare implements Queueable,Database.AllowsCallouts {
        private String source; private String target; private Boolean lowStorage;
        Compare(String source,String target,Boolean lowStorage) { this.source=source; this.target=target; this.lowStorage=lowStorage; }
        public void execute(QueueableContext context) {
            MetadataRetentionService.storageMaximumMb=lowStorage?5:100; MetadataRetentionService.storageUsedMb=lowStorage?4:0;
            AiMetadataCopilotModels.DeploymentCompareRequest request=new AiMetadataCopilotModels.DeploymentCompareRequest();
            request.sourceSnapshotKey=source; request.targetSnapshotKey=target;
            AiMetadataCopilotModels.DeploymentCompareResponse result=new DeploymentRiskAssessmentService().assess(request);
            System.assertEquals(true,result.comparisonReady); System.assertEquals(1,result.changedCount);
            System.assertEquals(!lowStorage,result.assessmentSaved);
            System.assertEquals(0,[SELECT COUNT() FROM Deployment_Finding__c]);
            if(!lowStorage) {
                Deployment_Assessment__c assessment=[SELECT Source_Snapshot__c,Target_Snapshot__c FROM Deployment_Assessment__c WHERE Assessment_Key__c=:result.assessmentKey];
                System.assertNotEquals(assessment.Source_Snapshot__c,assessment.Target_Snapshot__c);
                System.assertEquals(1,[SELECT COUNT() FROM Metadata_Snapshot_Part__c WHERE Assessment__c=:assessment.Id]);
            } else System.assert(result.blockerCodes.contains('ASSESSMENT_STORAGE_BLOCKED'));
        }
    }
    private static void compare(Boolean lowStorage) {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            String prefix='x'.repeat(3100);
            Fixture source=fixture('PUBLISH',prefix+'one',false); publish(source);
            Fixture target=fixture('PUBLISH',prefix+'two',false); publish(target);
            String sourceKey=[SELECT Run_Key__c FROM Metadata_Snapshot_Run__c WHERE Id=:source.runId].Run_Key__c;
            String targetKey=[SELECT Run_Key__c FROM Metadata_Snapshot_Run__c WHERE Id=:target.runId].Run_Key__c;
            Test.setMock(HttpCalloutMock.class,new SourceMock(target.body));
            Test.startTest(); System.enqueueJob(new Compare(sourceKey,targetKey,lowStorage)); Test.stopTest();
        }
    }
    @IsTest static void comparisonSavesPackedFindingsAndProtectedReferences() { compare(false); }
    @IsTest static void lowStorageDoesNotDiscardCalculatedComparison() { compare(true); }
}
