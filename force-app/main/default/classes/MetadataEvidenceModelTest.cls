@IsTest
private class MetadataEvidenceModelTest {
    private static String orgId() { return UserInfo.getOrganizationId(); }

    @IsTest
    static void identitiesSeparateKindNamespaceOrgAndFlowVersion() {
        Set<String> keys = new Set<String>{
            MetadataEvidenceModel.identity(orgId(),'Object',null,'Account',null).key,
            MetadataEvidenceModel.identity(orgId(),'ApexClass',null,'Account',null).key,
            MetadataEvidenceModel.identity(orgId(),'ApexClass','pkg','pkg.Account',null).key,
            MetadataEvidenceModel.identity('00D000000000001','Object',null,'Account',null).key,
            MetadataEvidenceModel.identity(orgId(),'Flow',null,'Example',1).key,
            MetadataEvidenceModel.identity(orgId(),'Flow',null,'Example',2).key
        };
        System.assertEquals(6,keys.size());
        System.assertEquals(MetadataEvidenceModel.identity(orgId(),'Object',null,'Account',null).key,
            MetadataEvidenceModel.identity(orgId(),'Object','','Account',null).key);
    }

    @IsTest
    static void objectsCannotBeFieldProxiesAndFieldsRequireOwners() {
        Boolean rejected=false;
        try { MetadataEvidenceModel.identity(orgId(),'Object',null,'Account.Name',null); }
        catch(MetadataEvidenceModel.EvidenceException expected) { rejected=true; }
        System.assert(rejected);
        rejected=false;
        try { MetadataEvidenceModel.normalize(orgId(),'CustomField',new Map<String,Object>(),
            new Map<String,Object>{'FullName'=>'Account.Sample__c'},null); }
        catch(MetadataEvidenceModel.EvidenceException expected) { rejected=true; }
        System.assert(rejected);
        MetadataEvidenceModel.Identity owner=MetadataEvidenceModel.identity(orgId(),'Object',null,'Account',null);
        MetadataEvidenceModel.Identity field=MetadataEvidenceModel.normalize(orgId(),'CustomField',
            new Map<String,Object>{'Id'=>'00N000000000001','NamespacePrefix'=>null},
            new Map<String,Object>{'FullName'=>'Account.Sample__c'},owner);
        System.assertEquals(owner.key,field.ownerKey);
    }

    @IsTest
    static void repeatedTextRemainsTextAndDistinctLocationsSurvive() {
        MetadataEvidenceModel.Identity source=MetadataEvidenceModel.identity(orgId(),'ApexClass',null,'Example',null);
        MetadataEvidenceModel.Identity target=MetadataEvidenceModel.identity(orgId(),'CustomField',null,'Account.Sample__c',null);
        List<MetadataEvidenceModel.Observation> observations=MetadataEvidenceModel.observe(source,
            new Map<String,Object>{'Body'=>'Account.Sample__c; Account.Sample__c;'},
            MetadataEvidenceModel.aliases(new List<MetadataEvidenceModel.Identity>{source,target}));
        Integer matches=0;
        for(MetadataEvidenceModel.Observation observation:observations) {
            if(observation.targetKey==target.key) { matches++; System.assertEquals('TextMatch',observation.classification); }
        }
        System.assertEquals(2,matches);
    }

    @IsTest
    static void variableQualifiedFieldsRetainTextConfidenceAndAmbiguity() {
        MetadataEvidenceModel.Identity source=MetadataEvidenceModel.identity(orgId(),'ApexClass',null,'Example',null);
        MetadataEvidenceModel.Identity account=MetadataEvidenceModel.identity(orgId(),'CustomField',null,'Account.Sample__c',null);
        MetadataEvidenceModel.Identity contact=MetadataEvidenceModel.identity(orgId(),'CustomField',null,'Contact.Sample__c',null);
        Map<String,List<MetadataEvidenceModel.Identity>> catalog=MetadataEvidenceModel.aliases(
            new List<MetadataEvidenceModel.Identity>{account,contact});
        List<MetadataEvidenceModel.Observation> observations=MetadataEvidenceModel.observe(source,
            new Map<String,Object>{'Body'=>'record.Sample__c = value;'},catalog);
        System.assertEquals(1,observations.size());
        System.assertEquals('Ambiguous',observations[0].classification);
        System.assertEquals(null,observations[0].targetKey);
        System.assertEquals(2,observations[0].candidates.size());
        observations=MetadataEvidenceModel.observe(source,new Map<String,Object>{'Body'=>'Account.Sample__c;'},catalog);
        System.assertEquals(1,observations.size(),'An exact qualified field must not add other owners.');
        System.assertEquals(account.key,observations[0].targetKey);
        System.assertEquals('TextMatch',observations[0].classification);
        observations=MetadataEvidenceModel.observe(source,new Map<String,Object>{'Body'=>'record.Sample__c;'},
            MetadataEvidenceModel.aliases(new List<MetadataEvidenceModel.Identity>{contact}));
        System.assertEquals(1,observations.size());
        System.assertEquals(contact.key,observations[0].targetKey);
        System.assertEquals('TextMatch',observations[0].classification);
    }

    @IsTest
    static void ambiguousAliasesNeverChooseTheFirstTarget() {
        MetadataEvidenceModel.Identity source=MetadataEvidenceModel.identity(orgId(),'ApexClass',null,'Example',null);
        List<MetadataEvidenceModel.Identity> items=new List<MetadataEvidenceModel.Identity>{
            MetadataEvidenceModel.identity(orgId(),'CustomField',null,'Account.Sample__c',null),
            MetadataEvidenceModel.identity(orgId(),'CustomField',null,'Contact.Sample__c',null)
        };
        List<MetadataEvidenceModel.Observation> observations=MetadataEvidenceModel.observe(source,
            new Map<String,Object>{'Body'=>'Sample__c;'},MetadataEvidenceModel.aliases(items));
        System.assertEquals(1,observations.size());
        System.assertEquals('Ambiguous',observations[0].classification);
        System.assertEquals(null,observations[0].targetKey);
        System.assertEquals(2,observations[0].candidates.size());
    }

    @IsTest
    static void fieldLookupAndFlowElementsProvideSpecificStructuralRules() {
        MetadataEvidenceModel.Identity account=MetadataEvidenceModel.identity(orgId(),'Object',null,'Account',null);
        MetadataEvidenceModel.Identity field=MetadataEvidenceModel.identity(orgId(),'CustomField',null,'Account.Sample__c',null);
        Map<String,List<MetadataEvidenceModel.Identity>> aliases=MetadataEvidenceModel.aliases(
            new List<MetadataEvidenceModel.Identity>{account,field});
        MetadataEvidenceModel.Identity lookup=MetadataEvidenceModel.identity(orgId(),'CustomField',null,'Contact.Account__c',null);
        List<MetadataEvidenceModel.Observation> observations=MetadataEvidenceModel.observe(lookup,
            new Map<String,Object>{'Metadata'=>new Map<String,Object>{'referenceTo'=>'Account'}},aliases);
        System.assertEquals('Structural',observations[0].classification);
        MetadataEvidenceModel.Identity flow=MetadataEvidenceModel.identity(orgId(),'Flow',null,'Example',1);
        observations=MetadataEvidenceModel.observe(flow,new Map<String,Object>{'Metadata'=>new Map<String,Object>{
            'recordLookups'=>new List<Object>{new Map<String,Object>{'object'=>'Account',
                'filters'=>new List<Object>{new Map<String,Object>{'field'=>'Sample__c'}}}}
        }},aliases);
        System.assertEquals(2,observations.size());
        for(MetadataEvidenceModel.Observation observation:observations) System.assertEquals('Structural',observation.classification);
    }

    @IsTest
    static void fullCanonicalMaterialAndNamespaceAreRetained() {
        MetadataEvidenceModel.Identity item=MetadataEvidenceModel.normalize(orgId(),'Flow',
            new Map<String,Object>{'Definition'=>new Map<String,Object>{'DeveloperName'=>'Example','NamespacePrefix'=>'pkg'},
                'VersionNumber'=>2,'Id'=>'301000000000001'},new Map<String,Object>(),null);
        System.assertEquals('pkg__Example',item.qualifiedName);
        System.assertEquals(2,item.flowVersion);
        System.assert(MetadataEvidenceModel.canonical(item).contains('pkg__Example'));
        Boolean rejected=false;
        try { MetadataEvidenceModel.normalize(orgId(),'Flow',new Map<String,Object>{'Definition'=>new Map<String,Object>()},
            new Map<String,Object>(),null); }
        catch(MetadataEvidenceModel.EvidenceException expected) { rejected=true; }
        System.assert(rejected);
    }

    @IsTest
    static void packingRoundTripsOverflowAndRejectsTamperingOrOversizedEntries() {
        List<Object> entries=new List<Object>{'a'.repeat(35000),'b'.repeat(35000),'last'};
        List<String> parts=MetadataEvidencePacking.pack(entries);
        System.assertEquals(2,parts.size());
        List<Object> decoded=new List<Object>();
        for(String payload:parts) decoded.addAll(MetadataEvidencePacking.unpack(payload,MetadataEvidenceModel.digest(payload)));
        System.assertEquals(entries,decoded);
        Boolean rejected=false;
        try { MetadataEvidencePacking.unpack(parts[0]+' ',MetadataEvidenceModel.digest(parts[0])); }
        catch(MetadataEvidencePacking.PackingException expected) { rejected=true; }
        System.assert(rejected);
        rejected=false;
        try { MetadataEvidencePacking.pack(new List<Object>{'x'.repeat(60000)}); }
        catch(MetadataEvidencePacking.PackingException expected) { rejected=true; }
        System.assert(rejected);
    }
}
