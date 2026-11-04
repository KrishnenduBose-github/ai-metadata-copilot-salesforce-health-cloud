@IsTest
private class MetadataEvidenceRetrievalTest {
    private class ResponseMock implements HttpCalloutMock {
        private String body;
        private Integer status;

        ResponseMock(String body, Integer status) {
            this.body = body;
            this.status = status;
        }

        public HttpResponse respond(HttpRequest request) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(status);
            response.setBody(body);
            return response;
        }
    }

    @IsTest
    static void missingContinuationCannotBeAcceptedAsAValidPage() {
        Test.setMock(HttpCalloutMock.class, new ResponseMock(
            '{"totalSize":2,"done":false,"records":[{"Id":"01p000000000001AAA"}]}', 200
        ));
        Boolean rejected = false;
        try {
            new MetadataToolingApiClient().runQuery('SELECT Id FROM ApexClass');
        } catch (MetadataToolingApiClient.ToolingApiException expected) {
            rejected = true;
        }
        System.assert(rejected, 'A nonterminal page without a continuation is incomplete.');
    }

    private class TwoPageMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            System.assertEquals('batchSize=200', request.getHeader('Sforce-Query-Options'));
            System.assertEquals('GET', request.getMethod());
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            if (request.getEndpoint().contains('/tooling/query/?q=')) {
                response.setBody('{"totalSize":2,"done":false,"nextRecordsUrl":"/services/data/v61.0/tooling/query/01gExample-1","records":[{"Id":"first"}]}');
            } else {
                System.assertEquals('callout:SalesforceTooling/services/data/v61.0/tooling/query/01gExample-1', request.getEndpoint());
                response.setBody('{"totalSize":2,"done":true,"records":[{"Id":"second"}]}');
            }
            return response;
        }
    }

    private class CalloutFailureMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            throw new System.CalloutException('SECRET_TOKEN sensitive response');
        }
    }

    @IsTest
    static void boundedQueriesExposeEachPageWithoutFlatteningTheInventory() {
        Test.setMock(HttpCalloutMock.class, new TwoPageMock());
        MetadataToolingApiClient client = new MetadataToolingApiClient();
        MetadataToolingApiClient.ToolingQueryResult first = client.runBoundedQuery('SELECT Id FROM ApexClass', null);
        System.assertEquals(false, first.done);
        System.assertEquals(1, first.records.size());
        MetadataToolingApiClient.ToolingQueryResult last = client.runBoundedQuery(null, first.nextRecordsUrl);
        System.assertEquals(true, last.done);
        System.assertEquals('second', ((Map<String, Object>) last.records[0]).get('Id'));
        System.assertEquals(2, Limits.getCallouts());
    }

    @IsTest
    static void unsafeContinuationIsRejectedBeforeAnyCallout() {
        List<String> unsafe = new List<String>{
            'https://other.example/services/data/v61.0/tooling/query/abc-1',
            '//other.example/services/data/v61.0/tooling/query/abc-1',
            '/services/data/v68.0/tooling/query/abc-1',
            '/services/data/v61.0/query/abc-1',
            '/services/data/v61.0/tooling/query/../abc-1',
            '/services/data/v61.0/tooling/query/abc-1?token=SECRET',
            '/services/data/v61.0/tooling/query/abc-1#fragment',
            '/services/data/v61.0/tooling/query/abc%2fdef-1',
            '/services/data/v61.0/tooling/query/abc-1/extra', ''
        };
        for (String continuation : unsafe) {
            Boolean rejected = false;
            try {
                new MetadataToolingApiClient().runBoundedQuery(null, continuation);
            } catch (MetadataToolingApiClient.ToolingApiException expected) {
                System.assertEquals('TOOLING_INVALID_CONTINUATION', expected.getMessage());
                rejected = true;
            }
            System.assert(rejected, 'An unsafe continuation must never be followed.');
        }
        System.assertEquals(0, Limits.getCallouts());
    }

    @IsTest
    static void malformedResponseIsNotAnEmptyCompletePage() {
        for (String body : new List<String>{
            'not JSON SECRET_TOKEN', 'null', '[]', '{}',
            '{"totalSize":true,"done":true,"records":[]}',
            '{"totalSize":0,"done":"true","records":[]}',
            '{"totalSize":0,"done":true,"records":{}}',
            '{"totalSize":-1,"done":true,"records":[]}',
            '{"totalSize":0,"done":true,"records":[{}]}',
            '{"totalSize":1,"done":true,"records":[null]}',
            '{"totalSize":1,"done":true,"records":[42]}',
            '{"totalSize":0,"done":true,"nextRecordsUrl":4,"records":[]}'
        }) {
            assertQueryRejected(body, 200, 'TOOLING_INVALID_RESPONSE');
        }
    }

    @IsTest
    static void terminalPageCannotRetainAnUnconsumedContinuation() {
        assertQueryRejected('{"totalSize":0,"done":true,"nextRecordsUrl":"/services/data/v61.0/tooling/query/abc-1","records":[]}',
            200, 'TOOLING_UNEXPECTED_CONTINUATION');
    }

    @IsTest
    static void emptyCompleteQueryRemainsValidForLegacyCallers() {
        Test.setMock(HttpCalloutMock.class, new ResponseMock('{"totalSize":0,"done":true,"records":[]}', 200));
        MetadataToolingApiClient.ToolingQueryResult result = new MetadataToolingApiClient().runQuery('SELECT Id FROM ApexClass');
        System.assertEquals(true, result.done);
        System.assertEquals(0, result.records.size());
        System.assertEquals('v61.0', MetadataToolingApiClient.sourceApiVersion());
    }

    @IsTest
    static void sourceBodiesAndTokensNeverAppearInToolingErrors() {
        for (Integer status : new List<Integer>{401, 403, 429, 500}) {
            assertQueryRejected('SECRET_TOKEN private source body', status, 'TOOLING_HTTP_' + status);
        }
        Test.setMock(HttpCalloutMock.class, new CalloutFailureMock());
        Boolean rejected = false;
        try {
            new MetadataToolingApiClient().runQuery('SELECT Id FROM ApexClass');
        } catch (MetadataToolingApiClient.ToolingApiException expected) {
            System.assertEquals('TOOLING_CALLOUT_FAILED', expected.getMessage());
            rejected = true;
        }
        System.assert(rejected);
    }

    @IsTest
    static void boundedQueriesRejectOversizedPages() {
        List<Object> records = new List<Object>();
        for (Integer index = 0; index < 201; index++) {
            records.add(new Map<String, Object>{'Id' => String.valueOf(index)});
        }
        Test.setMock(HttpCalloutMock.class, new ResponseMock(JSON.serialize(new Map<String, Object>{
            'totalSize' => 201, 'done' => true, 'records' => records
        }), 200));
        Boolean rejected = false;
        try {
            new MetadataToolingApiClient().runBoundedQuery('SELECT Id FROM ApexClass', null);
        } catch (MetadataToolingApiClient.ToolingApiException expected) {
            System.assertEquals('TOOLING_PAGE_LIMIT', expected.getMessage());
            rejected = true;
        }
        System.assert(rejected);
    }

    @IsTest
    static void organizationProbeRequiresExactlyOneOrganizationId() {
        Test.setMock(HttpCalloutMock.class, new ResponseMock(JSON.serialize(new Map<String, Object>{
            'totalSize' => 1, 'done' => true, 'records' => new List<Object>{new Map<String, Object>{'Id' => UserInfo.getOrganizationId()}}
        }), 200));
        System.assertEquals(String.valueOf(UserInfo.getOrganizationId()), new MetadataToolingApiClient().readOrganizationId());
        for (String body : new List<String>{
            '{"totalSize":0,"done":true,"records":[]}',
            '{"totalSize":1,"done":true,"records":[{"Id":"not an org"}]}'
        }) {
            Test.setMock(HttpCalloutMock.class, new ResponseMock(body, 200));
            Boolean rejected = false;
            try {
                new MetadataToolingApiClient().readOrganizationId();
            } catch (MetadataToolingApiClient.ToolingApiException expected) {
                System.assertEquals('TOOLING_ORG_UNVERIFIABLE', expected.getMessage());
                rejected = true;
            }
            System.assert(rejected);
        }
    }

    @IsTest
    static void blankQueryIsRejectedBeforeCallout() {
        Boolean rejected = false;
        try {
            new MetadataToolingApiClient().runQuery('  ');
        } catch (MetadataToolingApiClient.ToolingApiException expected) {
            rejected = true;
        }
        System.assert(rejected);
        System.assertEquals(0, Limits.getCallouts());
    }

    private static void assertQueryRejected(String body, Integer status, String message) {
        Test.setMock(HttpCalloutMock.class, new ResponseMock(body, status));
        Boolean rejected = false;
        try {
            new MetadataToolingApiClient().runQuery('SELECT Id FROM ApexClass');
        } catch (MetadataToolingApiClient.ToolingApiException expected) {
            System.assertEquals(message, expected.getMessage());
            rejected = true;
        }
        System.assert(rejected, 'Invalid source responses must not be accepted.');
    }
}
