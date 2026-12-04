@IsTest
private class MetadataEvidenceStagingTest {
    @TestSetup static void actors() {
        User actor=MetadataCopilotTestDataFactory.createEvidenceViewer();
        insert new PermissionSetAssignment(AssigneeId=actor.Id,PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Copilot_Admin'].Id);
        User outsider=actor.clone(false,false,false,false); outsider.LastName='PackedStagingOutsider';
        outsider.Username=EncodingUtil.convertToHex(Crypto.generateAesKey(128))+'@packed.example.invalid'; insert outsider;
    }
    private static Metadata_Evidence_Generation__c generation() {
        MetadataRetentionService.storageMaximumMb=20;
        MetadataRetentionService.storageUsedMb=1;
        Metadata_Evidence_Control__c control=new Metadata_Evidence_Control__c(Org_Id__c=UserInfo.getOrganizationId(),Enabled__c=true,Paused__c=false,
            Scope_Version__c=MetadataEvidenceModel.VERSION,Policy_Version__c='packed-test',Policy__c='{}',Fence__c=1,Storage_Reserve_KB__c=1024);
        insert control;
        Metadata_Evidence_Run__c evidenceRun=new Metadata_Evidence_Run__c(Run_Key__c=MetadataEvidenceModel.digest('packed'),Org_Id__c=UserInfo.getOrganizationId(),
            Control__c=control.Id,Status__c='Collecting',Stage__c='ENUMERATE',Fence__c=1,Requested_By__c=UserInfo.getUserId());
        MetadataEvidenceCapture.writing=true;
        try {
            insert evidenceRun;
            Metadata_Evidence_Generation__c result=new Metadata_Evidence_Generation__c(Generation_Key__c=MetadataEvidenceModel.digest('packed-generation'),
                Org_Id__c=UserInfo.getOrganizationId(),Run__c=evidenceRun.Id,Status__c='Staging',Schema_Version__c=MetadataEvidenceModel.VERSION,
                Rule_Version__c=MetadataEvidenceCapture.RULE_VERSION);
            insert result; return result;
        } finally { MetadataEvidenceCapture.writing=false; }
    }
    private static Map<String,Object> summary(Integer index) {
        String suffix=String.valueOf(index);
        return new Map<String,Object>{'Id'=>'01p'+'000000000000'.substring(suffix.length())+suffix,'Name'=>'Example'+index,
            'NamespacePrefix'=>null,'LastModifiedDate'=>'2026-11-07T00:00:00.000Z'};
    }
    private static void save(List<Metadata_Evidence_Part__c> rows) {
        MetadataEvidenceCapture.writing=true; try { upsert rows; } finally { MetadataEvidenceCapture.writing=false; }
    }
    @IsTest static void appendsShortToolingPagesWithoutLosingOrDuplicatingSources() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Evidence_Generation__c generation=generation();
            List<Object> first=new List<Object>(); for(Integer index=1;index<=5;index++) first.add(summary(index));
            save(new MetadataEvidenceStaging(generation.Id,128).append('ApexClass',first));
            MetadataEvidenceStaging next=new MetadataEvidenceStaging(generation.Id,128);
            Metadata_Evidence_Part__c original=next.pages()[0]; String digest=original.Payload_Digest__c;
            List<Object> second=new List<Object>(); for(Integer index=6;index<=10;index++) second.add(summary(index));
            List<Metadata_Evidence_Part__c> changed=next.append('ApexClass',second);
            System.assertEquals(digest,next.expectedDigests.get(original.Id)); save(changed);
            MetadataEvidenceStaging stored=new MetadataEvidenceStaging(generation.Id,128);
            System.assertEquals(2,stored.pages().size()); System.assertEquals(10,stored.receipts().size());
            Set<String> names=new Set<String>();
            for(MetadataEvidenceStaging.Receipt receipt:stored.receipts()) names.add((String)((Map<String,Object>)receipt.value.get('summary')).get('Name'));
            System.assertEquals(10,names.size()); System.assert(names.contains('Example10'));
        }
    }
    @IsTest static void aSourceCannotAppearOnTwoToolingPages() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Evidence_Generation__c generation=generation();
            save(new MetadataEvidenceStaging(generation.Id,128).append('ApexClass',new List<Object>{summary(1)}));
            Integer writes=Limits.getDmlStatements(); Boolean denied=false;
            try { new MetadataEvidenceStaging(generation.Id,128).append('ApexClass',new List<Object>{summary(1)}); }
            catch(MetadataEvidenceStaging.StagingException expected) { denied=true; }
            System.assert(denied); System.assertEquals(writes,Limits.getDmlStatements());
        }
    }
    @IsTest static void oversizedReceiptsAreRejectedBeforeWriting() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Evidence_Generation__c generation=generation(); Map<String,Object> receipt=summary(1);
            receipt.put('unexpected','x'.repeat(60001)); Integer writes=Limits.getDmlStatements(); Boolean denied=false;
            try { new MetadataEvidenceStaging(generation.Id,128).append('ApexClass',new List<Object>{receipt}); }
            catch(MetadataEvidencePacking.PackingException expected) { denied=true; }
            System.assert(denied); System.assertEquals(writes,Limits.getDmlStatements());
            System.assertEquals(0,[SELECT COUNT() FROM Metadata_Evidence_Part__c]);
        }
    }
    @IsTest static void malformedPageCountsCannotYieldPartialReceipts() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Evidence_Generation__c generation=generation();
            List<Metadata_Evidence_Part__c> pages=new MetadataEvidenceStaging(generation.Id,128).append('ApexClass',new List<Object>{summary(1)});
            pages[0].Entry_Count__c=2; save(pages); Boolean denied=false;
            try { new MetadataEvidenceStaging(generation.Id,128).receipts(); }
            catch(MetadataEvidenceStaging.StagingException expected) { denied=true; }
            System.assert(denied);
        }
    }
    @IsTest static void packedStreamsPreserveSourceGroupAndObservationIdentity() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Evidence_Generation__c generation=generation();
            MetadataEvidenceStaging staging=new MetadataEvidenceStaging(generation.Id,128);
            List<Metadata_Evidence_Part__c> pages=staging.append('ApexClass',new List<Object>{summary(1),summary(2)});
            List<Object> values=(List<Object>)JSON.deserializeUntyped(pages[0].Payload__c);
            List<MetadataEvidenceModel.Identity> sources=new List<MetadataEvidenceModel.Identity>();
            Integer index=1;
            for(Object raw:values) {
                Map<String,Object> receipt=(Map<String,Object>)raw;
                MetadataEvidenceModel.Identity identity=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'ApexClass',null,'Example'+index++,null);
                identity.sourceId=(String)((Map<String,Object>)receipt.get('summary')).get('Id'); sources.add(identity);
                receipt.put('identity',identity); receipt.put('phase','analyzed'); receipt.put('fingerprint','a'.repeat(64));
            }
            staging.replacePage(pages[0],values); save(pages);
            MetadataEvidenceModel.Identity target=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,'Metadata_Item__c',null);
            Metadata_Evidence_Part__c owner=MetadataEvidencePacking.part(generation.Id,generation.Generation_Key__c,'Work','owners:0',null,0,
                new List<Object>{new Map<String,Object>{'identity'=>target,'phase'=>'owner'}});
            owner.Metadata_Kind__c='Object'; save(new List<Metadata_Evidence_Part__c>{owner});
            MetadataEvidenceModel.Observation observation=MetadataEvidenceModel.observe(sources[0],new Map<String,Object>{'Body'=>'Metadata_Item__c;'},
                MetadataEvidenceModel.aliases(new List<MetadataEvidenceModel.Identity>{target}))[0];
            Metadata_Evidence_Part__c work=MetadataEvidencePacking.part(generation.Id,generation.Generation_Key__c,'Work',pages[0].Source_Key__c,null,1,
                new List<Object>{new Map<String,Object>{'type'=>'observation','observation'=>observation,'group'=>sources[0].key}});
            work.Metadata_Kind__c='ApexClass'; save(new List<Metadata_Evidence_Part__c>{work});
            MetadataEvidenceStaging stored=new MetadataEvidenceStaging(generation.Id,128);
            System.assertEquals(1,stored.verifyObservationWork());
            System.assertEquals(2,stored.groupEntries(sources[0].key).size()); System.assertEquals(1,stored.groupEntries(sources[1].key).size());
        }
    }
    @IsTest static void anotherUserCannotInspectRawStagingWithSetupAlone() {
        Id generationId;
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) { generationId=generation().Id; }
        User outsider=[SELECT Id FROM User WHERE LastName='PackedStagingOutsider' LIMIT 1];
        System.runAs(outsider) {
            Integer queries=Limits.getQueries(); Boolean denied=false;
            try { new MetadataEvidenceStaging(generationId,128).receipts(); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { denied=true; }
            System.assert(denied); System.assertEquals(queries,Limits.getQueries());
        }
    }
    @IsTest static void nativeOwnersArePackedOnceAndExceptionsDoNotConsumeOwnerSlots() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Evidence_Generation__c generation=generation(); List<Object> summaries=new List<Object>();
            Map<String,MetadataEvidenceModel.Identity> owners=new Map<String,MetadataEvidenceModel.Identity>();
            Integer ordinal=1;
            for(String name:new List<String>{'Account','Case','Contact','Contract','Lead','Opportunity','Task','User','Goal','Metric'}) {
                Map<String,Object> field=summary(ordinal++); field.put('Id',((String)field.get('Id')).replace('01p','00N'));
                field.put('TableEnumOrId',name); summaries.add(field);
                if(name!='Goal'&&name!='Metric') owners.put(name,MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,name,null));
            }
            save(new MetadataEvidenceStaging(generation.Id,128).append('CustomField',summaries));
            List<MetadataEvidenceCoverage.Pin> exclusions=new List<MetadataEvidenceCoverage.Pin>();
            Integer index=9;
            for(String name:new List<String>{'Goal.OrigGoalId__c','Metric.OrigMetricId__c'}) {
                MetadataEvidenceCoverage.Pin pin=new MetadataEvidenceCoverage.Pin(); pin.fullName=name;
                pin.sourceId=((String)summary(index++).get('Id')).replace('01p','00N'); pin.summaryDigest='a'.repeat(64); pin.definitionDigest='b'.repeat(64); exclusions.add(pin);
            }
            List<Metadata_Evidence_Part__c> pages=new MetadataEvidenceStaging(generation.Id,128).mergeOwners(owners,exclusions);
            System.assertEquals(1,pages.size()); System.assertEquals(8,pages[0].Entry_Count__c); save(pages);
            System.assertEquals(0,new MetadataEvidenceStaging(generation.Id,128).mergeOwners(owners,exclusions).size());
            owners.get('Account').label='Changed owner'; Boolean denied=false;
            try { new MetadataEvidenceStaging(generation.Id,128).mergeOwners(owners,exclusions); }
            catch(MetadataEvidenceStaging.StagingException expected) { denied=true; }
            System.assert(denied,'A previously captured owner fact cannot be overwritten.');
        }
    }
    @IsTest static void aPlannerCannotAdmitARequestWithAnIncompleteProof() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            generation(); Boolean denied=false;
            Metadata_Evidence_Control__c control=[SELECT Id,Policy__c,Heartbeat_Timeout_Seconds__c,Queue_Timeout_Seconds__c FROM Metadata_Evidence_Control__c LIMIT 1];
            control.Policy__c='{"maxItems":32,"maxStagingRows":128}'; control.Heartbeat_Timeout_Seconds__c=3600; control.Queue_Timeout_Seconds__c=3600;
            update control;
            Integer runs=[SELECT COUNT() FROM Metadata_Evidence_Run__c];
            try { MetadataEvidenceCapture.request(); }
            catch(MetadataEvidenceCapture.CaptureException expected) { denied=true; System.assertEquals('EVIDENCE_PLANNER_REQUIRED',expected.getMessage()); }
            System.assert(denied); System.assertEquals(runs,[SELECT COUNT() FROM Metadata_Evidence_Run__c]);
        }
    }
}
