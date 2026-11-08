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
    private static User actor() { return [SELECT Id FROM User WHERE LastName='EvidenceTestActor' LIMIT 1]; }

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
                  'packedPlan'=>new Map<String,Object>{'model'=>'packed-staging-proposal-v1','status'=>'COMPLETE_READ_ONLY_PLAN',
                      'fitsCandidateBudget'=>true,'admittedRows'=>130,'rowCap'=>400,'identityVersion'=>MetadataEvidenceModel.VERSION,
                      'policyDigest'=>MetadataEvidenceCapture.planPolicyDigest(new List<MetadataEvidenceCoverage.Pin>()),
                      'sourceCount'=>1,'inventoryRoot'=>'a'.repeat(64),'definitionRoot'=>'b'.repeat(64),'catalogRoot'=>'c'.repeat(64),
                      'counts'=>new Map<String,Integer>{'ApexClass'=>1,'Flow'=>0,'CustomField'=>0}}}),
            Storage_Reserve_KB__c=1024,Heartbeat_Timeout_Seconds__c=3600,Queue_Timeout_Seconds__c=3600);
        insert record; return record;
    }
    private static Fixture fixture(String stage) {
        return fixture(stage,null);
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
        for(Metadata_Evidence_Part__c row:parts) fixture.state.verified.put(row.Part_Key__c,row.Payload_Digest__c);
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
            insert parts; for(Metadata_Evidence_Part__c part:parts) fixture.state.verified.put(part.Part_Key__c,part.Payload_Digest__c);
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
            fixture.state.verified.clear(); fixture.state.identities=0; fixture.state.observations=0; fixture.state.relationships=0;
            MetadataEvidenceCapture.writing=true;
            try { fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); fixture.evidenceRun.Counters__c=null; update fixture.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            Metadata_Evidence_Part__c row=[SELECT Id FROM Metadata_Evidence_Part__c WHERE Generation__c=:fixture.generation.Id AND Part_Kind__c='Item'];
            execute(fixture,row);
            Metadata_Evidence_Run__c evidenceRun=[SELECT Continuation__c,Counters__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id];
            MetadataEvidenceCapture.State state=(MetadataEvidenceCapture.State)JSON.deserialize(evidenceRun.Continuation__c,MetadataEvidenceCapture.State.class);
            System.assertEquals(1,state.identities); System.assertEquals(1,state.observations); System.assertEquals(1,state.verified.size());
            System.assertNotEquals(null,evidenceRun.Counters__c);
        }
    }

    @IsTest
    static void publicationRejectsMissingVerificationReceipts() {
        System.runAs(actor()) {
            Fixture fixture=fixture('PUBLISH'); golden(fixture);
            fixture.state.verified.clear();
            MetadataEvidenceCapture.writing=true;
            try { fixture.evidenceRun.Continuation__c=JSON.serialize(fixture.state); update fixture.evidenceRun; }
            finally { MetadataEvidenceCapture.writing=false; }
            Test.startTest(); System.enqueueJob(new Scope(fixture,fixture.evidenceRun,true)); Test.stopTest();
            System.assertEquals('Incomplete',[SELECT Status__c FROM Metadata_Evidence_Run__c WHERE Id=:fixture.evidenceRun.Id].Status__c);
            System.assertEquals(null,[SELECT Current_Generation__c FROM Metadata_Evidence_Control__c WHERE Id=:fixture.control.Id].Current_Generation__c);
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
            if(receipt.Id!=null) { coverage.add(receipt); fixture.state.verified.put(receipt.Part_Key__c,receipt.Payload_Digest__c); }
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
            control.Storage_Reserve_KB__c=OrgLimits.getMap().get('DataStorageMB').getLimit()*1024+1024; update control;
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
            fixture.state.verified.put(updated.Part_Key__c,updated.Payload_Digest__c); fixture.state.verified.put(index.Part_Key__c,index.Payload_Digest__c);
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
}
