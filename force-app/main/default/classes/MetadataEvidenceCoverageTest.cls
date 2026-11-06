@IsTest
private class MetadataEvidenceCoverageTest {
    private static Map<String,Object> summary(String id,String owner,String developer) {
        return new Map<String,Object>{'Id'=>id,'TableEnumOrId'=>owner,'DeveloperName'=>developer,'NamespacePrefix'=>null};
    }
    private static Map<String,Object> definition(String name) {
        return new Map<String,Object>{'FullName'=>name,'Metadata'=>new Map<String,Object>{'label'=>'Original identifier'}};
    }
    private static MetadataEvidenceCoverage.Pin pin(String id,String name) {
        MetadataEvidenceCoverage.Pin result=new MetadataEvidenceCoverage.Pin(); result.sourceId=id; result.fullName=name;
        result.summaryDigest=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(summary(id,name.substringBefore('.'),name.substringAfter('.').removeEnd('__c'))));
        result.definitionDigest=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(definition(name))); return result;
    }
    private static List<MetadataEvidenceCoverage.Pin> pins() {
        return new List<MetadataEvidenceCoverage.Pin>{pin('00N000000000001','Goal.OrigGoalId__c'),pin('00N000000000002','Metric.OrigMetricId__c')};
    }
    @IsTest static void exactPinsMatchAndOtherFieldsRemainStrict() {
        List<MetadataEvidenceCoverage.Pin> approved=pins();
        System.assertEquals('Goal.OrigGoalId__c',MetadataEvidenceCoverage.match(approved,'CustomField',
            summary('00N000000000001','Goal','OrigGoalId'),definition('Goal.OrigGoalId__c')).fullName);
        System.assertEquals(null,MetadataEvidenceCoverage.match(approved,'CustomField',summary('00N000000000003','Other','Example'),definition('Other.Example__c')));
        System.assertEquals(null,MetadataEvidenceCoverage.match(approved,'ApexClass',new Map<String,Object>(),new Map<String,Object>()));
        System.assertEquals(0,Limits.getDmlStatements());
    }
    @IsTest static void recreatedAndChangedDefinitionsCannotUseException() {
        List<MetadataEvidenceCoverage.Pin> approved=pins();
        for(Integer scenario=0;scenario<3;scenario++) {
            Map<String,Object> source=summary(scenario==0?'00N000000000003':'00N000000000001','Goal','OrigGoalId');
            Map<String,Object> body=definition('Goal.OrigGoalId__c');
            if(scenario==1) body.put('changed',true);
            if(scenario==2) source.put('NamespacePrefix','foreign');
            Boolean denied=false;
            try { MetadataEvidenceCoverage.match(approved,'CustomField',source,body); }
            catch(MetadataEvidenceCoverage.CoverageException expected) { denied=true; }
            System.assert(denied,'Changed exception source must fail: '+scenario);
        }
    }
    @IsTest static void exceptionPolicyIsOrgBoundAndExact() {
        Map<String,Object> config=new Map<String,Object>{'exceptionOrgId'=>UserInfo.getOrganizationId(),
            'exceptionVersion'=>MetadataEvidenceCoverage.POLICY_VERSION,'ownerExceptions'=>pins()};
        System.assertEquals(2,MetadataEvidenceCoverage.policy(config,UserInfo.getOrganizationId()).size());
        Boolean denied=false;
        try { MetadataEvidenceCoverage.policy(config,'00D000000000001'); }
        catch(MetadataEvidenceCoverage.CoverageException expected) { denied=true; }
        System.assert(denied);
        List<MetadataEvidenceCoverage.Pin> invalid=pins(); invalid[1].fullName='Account.Other__c';
        denied=false;
        try { MetadataEvidenceCoverage.validate(invalid); }
        catch(MetadataEvidenceCoverage.CoverageException expected) { denied=true; }
        System.assert(denied);
        System.assertEquals(0,MetadataEvidenceCoverage.policy(new Map<String,Object>(),UserInfo.getOrganizationId()).size());
    }
}
