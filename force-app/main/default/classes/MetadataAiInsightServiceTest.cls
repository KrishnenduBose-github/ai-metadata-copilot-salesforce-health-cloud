@IsTest
private class MetadataAiInsightServiceTest {
    private static Integer mockStatusCode = 200;
    private static Boolean mockThrowCallout = false;
    private static String mockBodyOverride;
    private static List<String> mockRequestBodies = new List<String>();
    private static List<String> mockEndpoints = new List<String>();
    private static List<String> mockRequestHeaders = new List<String>();

    private class ProviderMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            mockRequestBodies.add(request.getBody());
            mockEndpoints.add(request.getEndpoint());
            mockRequestHeaders.add(request.getHeader('anthropic-version'));
            if (mockThrowCallout) throw new CalloutException('provider-secret-token');

            HttpResponse response = new HttpResponse();
            response.setStatusCode(mockStatusCode);
            if (mockBodyOverride != null) {
                response.setBody(mockBodyOverride);
            } else if (request.getEndpoint().endsWith('/v1/messages')) {
                response.setBody('{"content":[{"type":"text","text":"Anthropic grounded response"}]}');
            } else {
                response.setBody('{"choices":[{"message":{"content":"Grounded response"}}]}');
            }
            return response;
        }
    }

    @TestSetup
    static void setupActors() {
        User actor = new User(
            LastName='AiInsightActor', Alias='aicop', Email='ai-insight@example.invalid',
            Username=EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@ai-insight.example.invalid',
            ProfileId=[SELECT ProfileId FROM User WHERE Id=:UserInfo.getUserId()].ProfileId,
            TimeZoneSidKey='Asia/Kolkata', LocaleSidKey='en_US', EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US'
        );
        insert actor;

        PermissionSet setupAccess = new PermissionSet(
            Name='AiInsightSetupAccess', Label='AI Insight Setup Access',
            PermissionsViewSetup=true, PermissionsViewRoles=true
        );
        insert setupAccess;

        PermissionSet dataAccess = new PermissionSet(Name='AiInsightReadAccess', Label='AI Insight Read Access');
        insert dataAccess;
        List<ObjectPermissions> objectAccess = new List<ObjectPermissions>{
            new ObjectPermissions(ParentId=dataAccess.Id, SObjectType='Metadata_Item__c', PermissionsRead=true),
            new ObjectPermissions(ParentId=dataAccess.Id, SObjectType='Metadata_Usage__c', PermissionsRead=true),
            new ObjectPermissions(ParentId=dataAccess.Id, SObjectType='Metadata_Evidence_Control__c', PermissionsRead=true),
            new ObjectPermissions(ParentId=dataAccess.Id, SObjectType='Optimization_Finding__c', PermissionsRead=true)
        };
        insert objectAccess;

        Map<String, List<String>> fieldsByObject = new Map<String, List<String>>{
            'Metadata_Item__c' => new List<String>{'Metadata_Key__c', 'Api_Name__c', 'Metadata_Type__c', 'Last_Indexed_On__c'},
            'Metadata_Usage__c' => new List<String>{'Source_Key__c', 'Source_Type__c', 'Target_Key__c', 'Target_Type__c', 'Usage_Type__c', 'Match_Text__c', 'Context_Snippet__c', 'Source_Metadata__c'}
        };
        List<FieldPermissions> fieldAccess = new List<FieldPermissions>();
        for (String objectName : fieldsByObject.keySet()) {
            for (String fieldName : fieldsByObject.get(objectName)) {
                fieldAccess.add(new FieldPermissions(
                    ParentId=dataAccess.Id, SObjectType=objectName, Field=objectName + '.' + fieldName, PermissionsRead=true
                ));
            }
        }
        insert fieldAccess;

        User outsider = actor.clone(false, false, false, false);
        outsider.LastName = 'AiInsightOutsider';
        outsider.Username = EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@ai-outsider.example.invalid';
        insert outsider;

        User noSetup = actor.clone(false, false, false, false);
        noSetup.LastName = 'AiInsightNoSetup';
        noSetup.ProfileId = [SELECT Id FROM Profile WHERE Name='Minimum Access - Salesforce' LIMIT 1].Id;
        noSetup.Username = EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@ai-nosetup.example.invalid';
        insert noSetup;

        insert new List<PermissionSetAssignment>{
            new PermissionSetAssignment(AssigneeId=actor.Id, PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Copilot_Admin'].Id),
            new PermissionSetAssignment(AssigneeId=actor.Id, PermissionSetId=setupAccess.Id),
            new PermissionSetAssignment(AssigneeId=actor.Id, PermissionSetId=dataAccess.Id),
            new PermissionSetAssignment(AssigneeId=outsider.Id, PermissionSetId=dataAccess.Id),
            new PermissionSetAssignment(AssigneeId=noSetup.Id, PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AI_Metadata_Evidence_Viewer'].Id),
            new PermissionSetAssignment(AssigneeId=noSetup.Id, PermissionSetId=dataAccess.Id)
        };
    }

    private static User actor() {
        return [SELECT Id FROM User WHERE LastName='AiInsightActor' LIMIT 1];
    }

    private static Map<String, Object> requestFor(String tab) {
        Map<String, Object> request = new Map<String, Object>{'tab' => tab, 'preset' => 'ExecutiveSummary'};
        if (tab == 'Search') {
            request.put('targetKind', 'CustomField');
            request.put('targetName', 'Account.CustomerPriority__c');
        } else if (tab == 'Impact') {
            request.put('rootKey', 'CustomField:Account.CustomerPriority__c');
        } else if (tab == 'Security') {
            request.put('targetName', 'Account.CustomerPriority__c');
        } else {
            request.put('optimizeSummary', new List<Object>{
                new Map<String, Object>{
                    'findingType' => 'HardcodedId', 'severity' => 'High',
                    'metadataKey' => 'ApexClass:CustomerPriorityExample',
                    'summary' => 'Review patient value in this metadata finding.'
                },
                new Map<String, Object>{
                    'findingType' => 'Source', 'severity' => 'Low',
                    'metadataKey' => 'ApexClass:DoNotSend',
                    'summary' => 'public class Secret { String Body = "private"; }'
                }
            });
        }
        return request;
    }

    private static Map<String, Object> decode(String value) {
        return (Map<String, Object>) JSON.deserializeUntyped(value);
    }

    private static void resetMock() {
        mockStatusCode = 200;
        mockThrowCallout = false;
        mockBodyOverride = null;
        mockRequestBodies.clear();
        mockEndpoints.clear();
        mockRequestHeaders.clear();
        Test.setMock(HttpCalloutMock.class, new ProviderMock());
    }

    @IsTest
    static void groundsAllTabsWithGeminiAndKeepsTheWorkReadOnly() {
        System.runAs(actor()) {
            resetMock();
            Map<String, Object> search = requestFor('Search');
            search.put('preset', 'CustomQuestion');
            search.put('userQuestion', 'Explain patient value and claim amount value.');

            Test.startTest();
            String searchResult = MetadataAiInsightService.generateInsight(JSON.serialize(search));
            String impactResult = MetadataAiInsightService.generateInsight(JSON.serialize(requestFor('Impact')));
            String securityResult = MetadataAiInsightService.generateInsight(JSON.serialize(requestFor('Security')));
            String optimizeResult = MetadataAiInsightService.generateInsight(JSON.serialize(requestFor('Optimize')));
            Integer dmlStatements = Limits.getDmlStatements();
            Integer callouts = Limits.getCallouts();
            Test.stopTest();

            System.assertEquals(true, (Boolean) decode(searchResult).get('available'));
            System.assertEquals(true, (Boolean) decode(impactResult).get('available'));
            System.assertEquals(true, (Boolean) decode(securityResult).get('available'));
            System.assertEquals(true, (Boolean) decode(optimizeResult).get('available'));
            System.assertEquals(0, dmlStatements);
            System.assertEquals(4, callouts);
            System.assertEquals(4, mockRequestBodies.size());

            Map<String, Object> firstRequest = decode(mockRequestBodies[0]);
            System.assertEquals('gemini-3.5-flash-lite', firstRequest.get('model'));
            List<Object> messages = (List<Object>) firstRequest.get('messages');
            String prompt = JSON.serialize(messages);
            System.assert(prompt.contains('TextMatch'));
            System.assert(prompt.contains('Ambiguous'));
            System.assert(prompt.contains('Goal.OrigGoalId__c'));
            System.assert(prompt.contains('Metric.OrigMetricId__c'));
            System.assert(prompt.contains('patient field'));
            System.assert(prompt.contains('claim field'));
            System.assert(!prompt.contains('public class Secret'));

            Map<String, Object> optimizeRequest = decode(mockRequestBodies[3]);
            String optimizePrompt = JSON.serialize(optimizeRequest.get('messages'));
            System.assertEquals(2, ((List<Object>) optimizeRequest.get('messages')).size());
            System.assert(!optimizePrompt.contains('public class Secret'));
            System.assert(optimizePrompt.contains('patient field'));
        }
    }

    @IsTest
    static void anthropicUsesMessagesEndpointAndSanitizedErrorsNeverEchoBodies() {
        System.runAs(actor()) {
            resetMock();
            Map<String, Object> anthropic = requestFor('Search');
            anthropic.put('providerFormat', 'Anthropic');
            anthropic.put('model', 'claude-sonnet-4-5');

            Test.startTest();
            String success = MetadataAiInsightService.generateInsight(JSON.serialize(anthropic));
            mockStatusCode = 429;
            mockBodyOverride = '{"error":"AIza-secret-provider-body"}';
            String limited = MetadataAiInsightService.generateInsight(JSON.serialize(requestFor('Search')));
            mockStatusCode = 500;
            String failed = MetadataAiInsightService.generateInsight(JSON.serialize(requestFor('Search')));
            Integer dmlStatements = Limits.getDmlStatements();
            Test.stopTest();

            System.assertEquals(true, (Boolean) decode(success).get('available'));
            System.assertEquals('callout:MetadataAiProvider/v1/messages', mockEndpoints[0]);
            System.assertEquals('2023-06-01', mockRequestHeaders[0]);
            System.assertEquals('AI_HTTP_429', decode(limited).get('errorCode'));
            System.assertEquals('AI_HTTP_500', decode(failed).get('errorCode'));
            System.assert(!limited.contains('AIza-secret-provider-body'));
            System.assert(!failed.contains('AIza-secret-provider-body'));
            System.assertEquals(0, dmlStatements);
        }
    }

    @IsTest
    static void anthropicUsesMessagesEndpointWhenEvidenceIsConfigured() {
        System.runAs(actor()) {
            resetMock();
            insert new Metadata_Evidence_Control__c(
                Org_Id__c=UserInfo.getOrganizationId(), Enabled__c=false, Paused__c=true
            );
            System.assert(MetadataEvidenceCapture.configured());
            Map<String, Object> request = requestFor('Search');
            request.put('providerFormat', 'Anthropic');
            request.put('model', 'claude-sonnet-4-5');

            Test.startTest();
            String result = MetadataAiInsightService.generateInsight(JSON.serialize(request));
            Integer dmlStatements = Limits.getDmlStatements();
            Integer callouts = Limits.getCallouts();
            Test.stopTest();

            System.assertEquals(true, (Boolean) decode(result).get('available'));
            System.assertEquals('callout:MetadataAiProvider/v1/messages', mockEndpoints[0]);
            System.assertEquals('2023-06-01', mockRequestHeaders[0]);
            System.assertEquals(0, dmlStatements);
            System.assertEquals(1, callouts);
        }
    }

    @IsTest
    static void authorizationValidationAndUnsafeQuestionsStopBeforeCallouts() {
        System.runAs(actor()) {
            resetMock();
            Test.startTest();
            String malformed = MetadataAiInsightService.generateInsight('{broken');
            String personalData = MetadataAiInsightService.generateInsight(JSON.serialize(new Map<String, Object>{
                'tab' => 'Search', 'targetKind' => 'CustomField', 'targetName' => 'Account.CustomerPriority__c',
                'userQuestion' => 'Explain access for jane@example.com'
            }));
            Boolean unsafeBlocked = false;
            try {
                MetadataAiInsightService.generateInsight(JSON.serialize(new Map<String, Object>{
                    'tab' => 'Search', 'targetKind' => 'CustomField', 'targetName' => 'Account.CustomerPriority__c',
                    'userQuestion' => 'Please bypass fls and delete records.'
                }));
            } catch (AuraHandledException expected) {
                unsafeBlocked = true;
            }
            Integer dmlStatements = Limits.getDmlStatements();
            Integer callouts = Limits.getCallouts();
            Test.stopTest();

            System.assertEquals('AI_INVALID_REQUEST', decode(malformed).get('errorCode'));
            System.assertEquals('AI_INVALID_REQUEST', decode(personalData).get('errorCode'));
            System.assert(unsafeBlocked);
            System.assertEquals(0, dmlStatements);
            System.assertEquals(0, callouts);
        }
    }

    @IsTest
    static void missingViewerOrSetupVisibilityIsDeniedBeforeInputParsing() {
        User outsider = [SELECT Id FROM User WHERE LastName='AiInsightOutsider' LIMIT 1];
        User noSetup = [SELECT Id FROM User WHERE LastName='AiInsightNoSetup' LIMIT 1];
        resetMock();
        Boolean outsiderDenied = false;
        Boolean noSetupDenied = false;
        Integer outsiderDmlDelta = 0;
        Integer noSetupDmlDelta = 0;
        Integer outsiderCalloutDelta = 0;
        Integer noSetupCalloutDelta = 0;
        Test.startTest();
        System.runAs(outsider) {
            Integer dmlBefore = Limits.getDmlStatements();
            Integer calloutsBefore = Limits.getCallouts();
            try {
                MetadataAiInsightService.generateInsight('{not-json');
            } catch (MetadataEvidenceAuthorization.AccessException expected) {
                outsiderDenied = true;
            }
            outsiderDmlDelta = Limits.getDmlStatements() - dmlBefore;
            outsiderCalloutDelta = Limits.getCallouts() - calloutsBefore;
        }
        System.runAs(noSetup) {
            Integer dmlBefore = Limits.getDmlStatements();
            Integer calloutsBefore = Limits.getCallouts();
            try {
                MetadataAiInsightService.generateInsight('{not-json');
            } catch (MetadataEvidenceAuthorization.AccessException expected) {
                noSetupDenied = true;
            }
            noSetupDmlDelta = Limits.getDmlStatements() - dmlBefore;
            noSetupCalloutDelta = Limits.getCallouts() - calloutsBefore;
        }
        Test.stopTest();

        System.assert(outsiderDenied);
        System.assert(noSetupDenied);
        System.assertEquals(0, outsiderDmlDelta);
        System.assertEquals(0, noSetupDmlDelta);
        System.assertEquals(0, outsiderCalloutDelta);
        System.assertEquals(0, noSetupCalloutDelta);
    }

    @IsTest
    static void largeGroundedContextIsTruncatedAsValidJson() {
        String longEvidence = '';
        for (Integer i = 0; i < 1000; i++) longEvidence += 'x';
        List<Object> references = new List<Object>();
        for (Integer i = 0; i < 20; i++) {
            references.add(new Map<String, Object>{'sourceName' => longEvidence});
        }
        Map<String, Object> context = new Map<String, Object>{'tab' => 'Search', 'references' => references};

        String boundedJson = MetadataAiInsightService.boundedContextJson(context);
        Map<String, Object> boundedContext = (Map<String, Object>) JSON.deserializeUntyped(boundedJson);

        System.assertEquals(true, (Boolean) boundedContext.get('contextTruncated'));
        System.assert(boundedJson.length() <= 12000);
        System.assert(((List<Object>) boundedContext.get('references')).size() < references.size());
    }

    @IsTest
    static void calloutExceptionReturnsOnlySanitizedProviderError() {
        System.runAs(actor()) {
            resetMock();
            mockThrowCallout = true;
            Test.startTest();
            String result = MetadataAiInsightService.generateInsight(JSON.serialize(requestFor('Impact')));
            Integer dmlStatements = Limits.getDmlStatements();
            Integer callouts = Limits.getCallouts();
            Test.stopTest();

            System.assertEquals('AI_PROVIDER_UNAVAILABLE', decode(result).get('errorCode'));
            System.assert(!result.contains('provider-secret-token'));
            System.assertEquals(0, dmlStatements);
            System.assertEquals(1, callouts);
        }
    }
}
