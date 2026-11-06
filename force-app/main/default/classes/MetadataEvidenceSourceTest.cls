@IsTest
private class MetadataEvidenceSourceTest {
    private class SourceMock implements HttpCalloutMock {
        private String scenario;
        private String kind;
        SourceMock(String scenario, String kind) {
            this.scenario = scenario;
            this.kind = kind;
        }

        public HttpResponse respond(HttpRequest request) {
            String endpoint = EncodingUtil.urlDecode(request.getEndpoint(), 'UTF-8');
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            if (endpoint.endsWith('/services/oauth2/userinfo')) {
                if (scenario == 'principalDenied') { response.setStatusCode(403); response.setBody('sensitive denied body'); return response; }
                response.setBody(JSON.serialize(new Map<String,Object>{'user_id'=>scenario=='principalChanged'?'005000000000001':String.valueOf(UserInfo.getUserId()),
                    'organization_id'=>String.valueOf(UserInfo.getOrganizationId())}));
                return response;
            }
            if (endpoint.contains('FROM Organization')) {
                String orgId = scenario == 'foreignOrg' ? '00D000000000001' : String.valueOf(UserInfo.getOrganizationId());
                response.setBody(JSON.serialize(new Map<String, Object>{
                    'totalSize' => 1, 'done' => true, 'records' => new List<Object>{new Map<String, Object>{'Id' => orgId}}
                }));
                return response;
            }
            if(endpoint.contains('FROM EntityDefinition')) {
                if(scenario=='unresolvedOwner'||(scenario=='canonicalOwner'
                    &&!endpoint.contains('DurableId = \'01I000000000001\''))) {
                    response.setBody('{"totalSize":0,"done":true,"records":[]}');
                    return response;
                }
                response.setBody(JSON.serialize(new Map<String,Object>{'totalSize'=>1,'done'=>true,
                    'records'=>new List<Object>{new Map<String,Object>{'DurableId'=>'01I000000000001',
                    'QualifiedApiName'=>scenario=='namespacedOwner'||scenario=='canonicalOwner'?'pkg__Visit__c':'Account',
                    'NamespacePrefix'=>scenario=='namespacedOwner'||scenario=='canonicalOwner'?'pkg':null}}}));
                return response;
            }
            System.assertEquals('batchSize=200', request.getHeader('Sforce-Query-Options'));
            if (endpoint.contains(' WHERE Id = ')) {
                Map<String, Object> definition = summary(kind, 1);
                definition.put('FullName', 'CapturedDefinition');
                definition.put('Metadata', new Map<String, Object>{'label' => 'Captured'});
                definition.put('Body', 'x'.repeat(5001));
                if (scenario == 'missingDefinition') {
                    definition.put('Body', null);
                    definition.put('Metadata', null);
                }
                if (scenario == 'wrongDefinition') {
                    definition.put('Id', sourceId(kind, 2));
                }
                response.setBody(JSON.serialize(new Map<String, Object>{
                    'totalSize' => 1, 'done' => true, 'records' => new List<Object>{definition}
                }));
                return response;
            }
            Integer page = endpoint.endsWith('-1') ? 2 : endpoint.endsWith('-2') ? 3 : 1;
            Map<String, Object> record = summary(kind, page);
            List<Object> records = new List<Object>{record};
            Integer total = scenario == 'drift' && page > 1 ? 4 : 3;
            Boolean done = page == 3 || (scenario == 'shortTerminal' && page == 2);
            String next = '/services/data/v61.0/tooling/query/01gExample-' + page;
            if (scenario == 'duplicate') {
                records.add(record);
                next = '/services/data/v61.0/tooling/query/01gExample-2';
            }
            if (scenario == 'missingName') record.put('Name', null);
            if (scenario == 'invalidId') record.put('Id', '001000000000001');
            if (scenario == 'badOffset') next = '/services/data/v61.0/tooling/query/01gExample-2';
            if (scenario == 'changedLocator' && page == 2) next = '/services/data/v61.0/tooling/query/OtherQuery-2';
            if (scenario == 'empty') {
                records.clear();
                total = 0;
                done = true;
            }
            if (scenario == 'emptyNonterminal') records.clear();
            Map<String, Object> body = new Map<String, Object>{'totalSize' => total, 'done' => done, 'records' => records};
            if (!done) body.put('nextRecordsUrl', next);
            response.setBody(JSON.serialize(body));
            return response;
        }
    }

    private static String sourceId(String kind, Integer index) {
        String prefix = kind == 'ApexClass' ? '01p' : kind == 'Flow' ? '301' : '00N';
        return prefix + '00000000000' + index;
    }

    private static Map<String, Object> summary(String kind, Integer index) {
        return new Map<String, Object>{
            'Id' => sourceId(kind, index), 'Name' => 'Example' + index,
            'NamespacePrefix' => null, 'DeveloperName' => 'Example' + index,
            'TableEnumOrId' => 'Account', 'LastModifiedDate' => '2026-11-04T00:00:00.000Z',
            'DefinitionId' => '300000000000001',
            'Definition' => new Map<String, Object>{'DeveloperName' => 'Example', 'NamespacePrefix' => null},
            'VersionNumber' => index, 'Status' => 'Active'
        };
    }

    @IsTest
    static void resumesAllPagesForEachSupportedKindWithoutClaimingRelationshipCoverage() {
        for (String kind : new List<String>{'ApexClass', 'Flow', 'CustomField'}) {
            Test.setMock(HttpCalloutMock.class, new SourceMock('normal', kind));
            MetadataEvidenceSource source = new MetadataEvidenceSource();
            MetadataEvidenceSource.SourcePage page = source.readPage(kind, null);
            System.assertEquals(false, page.enumerationFinished);
            System.assertEquals(1, page.rowsRead);
            MetadataEvidenceSource.Cursor saved = (MetadataEvidenceSource.Cursor) JSON.deserialize(
                JSON.serialize(page.next), MetadataEvidenceSource.Cursor.class
            );
            page = source.readPage(kind, saved);
            System.assertEquals(1, saved.rowsRead, 'Reading a page must not advance its input receipt.');
            System.assertEquals(2, page.rowsRead);
            page = source.readPage(kind, page.next);
            System.assertEquals(true, page.enumerationFinished);
            System.assertEquals(null, page.next);
            System.assertEquals(3, page.rowsRead);
            System.assertEquals(3, page.pagesRead);
            System.assertEquals('Unknown', page.relationshipCoverage);
        }
        System.assertEquals(27, Limits.getCallouts());
        System.assertEquals(0, Limits.getDmlStatements());
    }

    @IsTest
    static void trulyEmptyEnumerationIsDifferentFromUnavailableEvidence() {
        Test.setMock(HttpCalloutMock.class, new SourceMock('empty', 'ApexClass'));
        MetadataEvidenceSource.SourcePage page = new MetadataEvidenceSource().readPage('ApexClass', null);
        System.assertEquals(true, page.enumerationFinished);
        System.assertEquals(0, page.rowsRead);
        System.assertEquals('Unknown', page.relationshipCoverage);
    }

    @IsTest
    static void changedOrUnverifiablePrincipalCannotContinueOrReadDefinitions() {
        Test.setMock(HttpCalloutMock.class, new SourceMock('normal','ApexClass'));
        MetadataEvidenceSource.Cursor cursor=new MetadataEvidenceSource().readPage('ApexClass',null).next;
        for(String scenario:new List<String>{'principalChanged','principalDenied'}) {
            Test.setMock(HttpCalloutMock.class,new SourceMock(scenario,'ApexClass'));
            Boolean rejected=false;
            try { new MetadataEvidenceSource(cursor.principalId).readPage('ApexClass',cursor); }
            catch(Exception expected) {
                System.assert(!expected.getMessage().contains('sensitive')); rejected=true;
            }
            System.assert(rejected);
            rejected=false;
            try { new MetadataEvidenceSource(cursor.principalId).readDefinition('ApexClass',sourceId('ApexClass',1)); }
            catch(Exception expected) { rejected=true; }
            System.assert(rejected);
        }
    }

    @IsTest
    static void missingMalformedDuplicateAndNonprogressPagesAreRejected() {
        for (String scenario : new List<String>{'duplicate', 'missingName', 'invalidId', 'badOffset', 'emptyNonterminal'}) {
            Test.setMock(HttpCalloutMock.class, new SourceMock(scenario, 'ApexClass'));
            Boolean rejected = false;
            try {
                new MetadataEvidenceSource().readPage('ApexClass', null);
            } catch (MetadataEvidenceSource.SourceException expected) {
                rejected = true;
            }
            System.assert(rejected, 'Malformed or nonprogress pages cannot certify enumeration.');
        }
    }

    @IsTest
    static void driftShortTerminalAndChangedLocatorCannotFinishEnumeration() {
        for (String scenario : new List<String>{'drift', 'shortTerminal', 'changedLocator'}) {
            Test.setMock(HttpCalloutMock.class, new SourceMock(scenario, 'ApexClass'));
            MetadataEvidenceSource source = new MetadataEvidenceSource();
            MetadataEvidenceSource.SourcePage first = source.readPage('ApexClass', null);
            Boolean rejected = false;
            try {
                source.readPage('ApexClass', first.next);
            } catch (MetadataEvidenceSource.SourceException expected) {
                rejected = true;
            }
            System.assert(rejected, 'Changed or incomplete source inventory must fail.');
        }
    }

    @IsTest
    static void foreignCredentialOrgIsRejectedBeforeReadingMetadata() {
        Test.setMock(HttpCalloutMock.class, new SourceMock('foreignOrg', 'ApexClass'));
        Boolean rejected = false;
        try {
            new MetadataEvidenceSource().readPage('ApexClass', null);
        } catch (MetadataEvidenceSource.SourceException expected) {
            System.assertEquals('EVIDENCE_SOURCE_ORG_MISMATCH', expected.getMessage());
            rejected = true;
        }
        System.assert(rejected);
        System.assertEquals(1, Limits.getCallouts());
    }

    @IsTest
    static void unsupportedKindCannotIssueAQuery() {
        Boolean rejected = false;
        try {
            new MetadataEvidenceSource().readPage('Contact', null);
        } catch (MetadataEvidenceSource.SourceException expected) {
            System.assertEquals('EVIDENCE_UNSUPPORTED_KIND', expected.getMessage());
            rejected = true;
        }
        System.assert(rejected);
        System.assertEquals(0, Limits.getCallouts());
    }

    @IsTest
    static void cursorCannotMoveBetweenKindsVersionsOrOrgs() {
        Test.setMock(HttpCalloutMock.class, new SourceMock('normal', 'ApexClass'));
        MetadataEvidenceSource source = new MetadataEvidenceSource();
        MetadataEvidenceSource.Cursor cursor = source.readPage('ApexClass', null).next;
        for (String change : new List<String>{'kind', 'version', 'org'}) {
            MetadataEvidenceSource.Cursor changed = (MetadataEvidenceSource.Cursor) JSON.deserialize(JSON.serialize(cursor), MetadataEvidenceSource.Cursor.class);
            if (change == 'kind') changed.metadataKind = 'Flow';
            if (change == 'version') changed.apiVersion = 'v68.0';
            if (change == 'org') changed.orgId = '00D000000000001AAA';
            Boolean rejected = false;
            try {
                source.readPage('ApexClass', changed);
            } catch (MetadataEvidenceSource.SourceException expected) {
                rejected = true;
            }
            System.assert(rejected);
        }
    }

    @IsTest
    static void readsFullApexAndSingleRecordFlowAndFieldDefinitions() {
        for (String kind : new List<String>{'ApexClass', 'Flow', 'CustomField'}) {
            Test.setMock(HttpCalloutMock.class, new SourceMock('normal', kind));
            Map<String, Object> record = new MetadataEvidenceSource().readDefinition(kind, sourceId(kind, 1));
            if (kind == 'ApexClass') {
                System.assertEquals(5001, ((String) record.get('Body')).length());
            } else {
                System.assert(record.get('Metadata') instanceof Map<String, Object>);
            }
        }
        System.assertEquals(0, Limits.getDmlStatements());
    }

    @IsTest
    static void unavailableOrWrongDefinitionIsNotAnEmptyDefinition() {
        for (String kind : new List<String>{'ApexClass', 'Flow', 'CustomField'}) {
            for (String scenario : new List<String>{'missingDefinition', 'wrongDefinition'}) {
                Test.setMock(HttpCalloutMock.class, new SourceMock(scenario, kind));
                Boolean rejected = false;
                try {
                    new MetadataEvidenceSource().readDefinition(kind, sourceId(kind, 1));
                } catch (MetadataEvidenceSource.SourceException expected) {
                    rejected = true;
                }
                System.assert(rejected);
            }
        }
    }
    @IsTest
    static void customOwnerIdFormsResolveCanonicallyAndMissingOwnersRemainBlocked() {
        Test.setMock(HttpCalloutMock.class,new SourceMock('canonicalOwner','CustomField'));
        MetadataEvidenceSource source=new MetadataEvidenceSource();
        String nativeId=String.valueOf((Id)'01I000000000001');
        System.assertEquals(18,nativeId.length());
        MetadataEvidenceModel.Identity longForm=source.readFieldOwner(nativeId);
        MetadataEvidenceModel.Identity shortForm=source.readFieldOwner('01I000000000001');
        System.assertEquals('pkg__Visit__c',longForm.qualifiedName);
        System.assertEquals(shortForm.key,longForm.key);
        Test.setMock(HttpCalloutMock.class,new SourceMock('unresolvedOwner','CustomField'));
        Boolean rejected=false;
        try { source.readFieldOwner('Goal'); }
        catch(MetadataEvidenceSource.SourceException expected) {
            System.assertEquals('EVIDENCE_FIELD_OWNER_UNRESOLVED',expected.getMessage()); rejected=true;
        }
        System.assert(rejected,'An absent authoritative owner must not become an inferred identity.');
        System.assertEquals(0,Limits.getDmlStatements());
    }

    private class MetadataFieldBindingMock implements HttpCalloutMock {
        private Boolean wrongId;
        MetadataFieldBindingMock(Boolean wrongId) { this.wrongId=wrongId; }
        public HttpResponse respond(HttpRequest request) {
            String endpoint=EncodingUtil.urlDecode(request.getEndpoint(),'UTF-8');
            if(!endpoint.contains('FROM FieldDefinition')) return new SourceMock('normal','CustomField').respond(request);
            System.assert(endpoint.contains('EntityDefinition.QualifiedApiName = \'Agent_Action_Config__mdt\''));
            HttpResponse response=new HttpResponse(); response.setStatusCode(200);
            response.setBody(JSON.serialize(new Map<String,Object>{'done'=>true,'totalSize'=>1,'records'=>new List<Object>{
                new Map<String,Object>{'QualifiedApiName'=>'Action_Name__c','DurableId'=>'01I000000000001.'+(wrongId?'00N000000000002':'00N000000000001')}}}));
            return response;
        }
    }
    @IsTest static void customMetadataAliasRequiresAuthoritativeNativeFieldBinding() {
        MetadataEvidenceModel.Identity owner=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,'Agent_Action_Config__mdt',null);
        Map<String,Object> summary=new Map<String,Object>{'Id'=>'00N000000000001','NamespacePrefix'=>null};
        Map<String,Object> definition=new Map<String,Object>{'Id'=>'00N000000000001','FullName'=>'Agent_Action_Config__c.Action_Name__c'};
        Test.setMock(HttpCalloutMock.class,new MetadataFieldBindingMock(false));
        Map<String,Object> canonical=new MetadataEvidenceSource().canonicalFieldDefinition(summary,definition,owner);
        System.assertEquals('Agent_Action_Config__mdt.Action_Name__c',canonical.get('FullName'));
        System.assertEquals('Agent_Action_Config__c.Action_Name__c',definition.get('FullName'),'Fingerprint input must remain unchanged.');
        System.assertEquals('Agent_Action_Config__mdt.Action_Name__c',MetadataEvidenceModel.normalize(UserInfo.getOrganizationId(),'CustomField',summary,canonical,owner).qualifiedName);
        Test.setMock(HttpCalloutMock.class,new MetadataFieldBindingMock(true));
        Boolean denied=false;
        try { new MetadataEvidenceSource().canonicalFieldDefinition(summary,definition,owner); }
        catch(MetadataEvidenceSource.SourceException expected) { denied=true; }
        System.assert(denied,'Recreated or unrelated fields cannot use a name-only alias.');
        System.assertEquals(0,Limits.getDmlStatements());
    }
    @IsTest static void unrelatedOwnerNamesCannotUseTheCustomMetadataAlias() {
        MetadataEvidenceModel.Identity owner=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',null,'Agent_Action_Config__mdt',null);
        Integer calls=Limits.getCallouts(); Boolean denied=false;
        try { new MetadataEvidenceSource().canonicalFieldDefinition(new Map<String,Object>{'Id'=>'00N000000000001'},
            new Map<String,Object>{'FullName'=>'Other__c.Action_Name__c'},owner); }
        catch(MetadataEvidenceSource.SourceException expected) { denied=true; }
        System.assert(denied); System.assertEquals(calls,Limits.getCallouts());
    }
    @IsTest
    static void realOwnersAreResolvedForNativeNamesAndNamespacedObjectIds() {
        Test.setMock(HttpCalloutMock.class,new SourceMock('normal','CustomField'));
        MetadataEvidenceModel.Identity account=new MetadataEvidenceSource().readFieldOwner('Account');
        System.assertEquals('Object',account.kind); System.assertEquals('Account',account.qualifiedName);
        Test.setMock(HttpCalloutMock.class,new SourceMock('namespacedOwner','CustomField'));
        MetadataEvidenceModel.Identity custom=new MetadataEvidenceSource().readFieldOwner('01I000000000001');
        System.assertEquals('pkg',custom.namespacePrefix); System.assertEquals('pkg__Visit__c',custom.qualifiedName);
        System.assertNotEquals(account.key,custom.key);
        Boolean rejected=false;
        try { new MetadataEvidenceSource().readFieldOwner('Account\' OR Id != null'); }
        catch(MetadataEvidenceSource.SourceException expected) { rejected=true; }
        System.assert(rejected);
    }
}
