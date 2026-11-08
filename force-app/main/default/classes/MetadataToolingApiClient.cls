public with sharing class MetadataToolingApiClient {
    /*
     * Beginner-friendly note:
     * This class calls the Salesforce Tooling API by using a Named Credential.
     * This is the safer and more reliable approach for LWC-driven Apex because
     * Lightning session IDs do not have REST API access.
     */

    public class ToolingQueryResult {
        public Integer totalSize;
        public Boolean done;
        public String nextRecordsUrl;
        public List<Object> records;
    }

    public class ToolingApiException extends Exception {}

    @TestVisible
    private static final String NAMED_CREDENTIAL = 'callout:SalesforceTooling';

    @TestVisible
    private static final String API_VERSION = 'v61.0';

    public virtual ToolingQueryResult runQuery(String toolingSoql) {
        return sendQuery(queryEndpoint(toolingSoql), false);
    }

    // One page per invocation; durable orchestration owns continuation receipts.
    public virtual ToolingQueryResult runBoundedQuery(String toolingSoql, String nextRecordsUrl) {
        String endpoint;
        if (nextRecordsUrl == null) {
            endpoint = queryEndpoint(toolingSoql);
        } else {
            validateContinuation(nextRecordsUrl);
            endpoint = NAMED_CREDENTIAL + nextRecordsUrl;
        }
        ToolingQueryResult result = sendQuery(endpoint, true);
        if (result.records.size() > 200) {
            throw new ToolingApiException('TOOLING_PAGE_LIMIT');
        }
        return result;
    }

    public static String sourceApiVersion() {
        return API_VERSION;
    }
    public virtual void verifyMetadataAccess() {
        ToolingQueryResult access=sendQuery(NAMED_CREDENTIAL+'/services/data/'+API_VERSION
            +'/query/?q='+EncodingUtil.urlEncode('SELECT PermissionsViewSetup FROM UserPermissionAccess LIMIT 2','UTF-8'),false);
        if(!access.done||access.totalSize!=1||access.records.size()!=1
            ||((Map<String,Object>)access.records[0]).get('PermissionsViewSetup')!=true)
            throw new ToolingApiException('TOOLING_VISIBILITY_UNVERIFIABLE');
        for(String kind:new List<String>{'ApexClass','Flow','CustomField'}) {
            Object decoded;
            try { decoded=JSON.deserializeUntyped(sendGet(NAMED_CREDENTIAL+'/services/data/'+API_VERSION+'/tooling/sobjects/'+kind+'/describe',false).getBody()); }
            catch(System.JSONException malformed) { throw new ToolingApiException('TOOLING_VISIBILITY_UNVERIFIABLE'); }
            if(!(decoded instanceof Map<String,Object>)||((Map<String,Object>)decoded).get('name')!=kind
                ||((Map<String,Object>)decoded).get('queryable')!=true) throw new ToolingApiException('TOOLING_VISIBILITY_UNVERIFIABLE');
        }
    }

    public virtual String readOrganizationId() {
        ToolingQueryResult organization = sendQuery(
            NAMED_CREDENTIAL + '/services/data/' + API_VERSION
                + '/query/?q=SELECT+Id+FROM+Organization', false
        );
        if (!organization.done || organization.totalSize != 1 || organization.records.size() != 1) {
            throw new ToolingApiException('TOOLING_ORG_UNVERIFIABLE');
        }
        Object orgId = ((Map<String, Object>) organization.records[0]).get('Id');
        if (!(orgId instanceof String) || !Pattern.matches('00D[A-Za-z0-9]{12}([A-Za-z0-9]{3})?', (String) orgId)) {
            throw new ToolingApiException('TOOLING_ORG_UNVERIFIABLE');
        }
        return (String) orgId;
    }

    public virtual String readPrincipalId(String expectedOrgId) {
        Object decoded;
        try {
            decoded = JSON.deserializeUntyped(sendGet(NAMED_CREDENTIAL + '/services/oauth2/userinfo', false).getBody());
        } catch (System.JSONException malformed) {
            throw new ToolingApiException('TOOLING_PRINCIPAL_UNVERIFIABLE');
        }
        if (!(decoded instanceof Map<String,Object>)) throw new ToolingApiException('TOOLING_PRINCIPAL_UNVERIFIABLE');
        Map<String,Object> identity = (Map<String,Object>) decoded;
        Object userId = identity.get('user_id');
        Object orgId = identity.get('organization_id');
        if (!(userId instanceof String) || !Pattern.matches('005[A-Za-z0-9]{12}([A-Za-z0-9]{3})?', (String)userId)
            || !(orgId instanceof String) || !Pattern.matches('00D[A-Za-z0-9]{12}([A-Za-z0-9]{3})?', (String)orgId)
            || String.valueOf((Id)(String)orgId) != expectedOrgId) {
            throw new ToolingApiException('TOOLING_PRINCIPAL_UNVERIFIABLE');
        }
        return String.valueOf((Id)(String)userId);
    }

    private static String queryEndpoint(String toolingSoql) {
        validateQuery(toolingSoql);
        return NAMED_CREDENTIAL + '/services/data/' + API_VERSION
            + '/tooling/query/?q=' + EncodingUtil.urlEncode(toolingSoql, 'UTF-8');
    }

    private static ToolingQueryResult sendQuery(String endpoint, Boolean bounded) {
        return parseResponse(sendGet(endpoint, bounded));
    }

    private static HttpResponse sendGet(String endpoint, Boolean bounded) {
        HttpRequest request = new HttpRequest();
        request.setEndpoint(endpoint);
        request.setMethod('GET');
        request.setHeader('Content-Type', 'application/json');
        if (bounded) {
            request.setHeader('Sforce-Query-Options', 'batchSize=200');
        }
        request.setTimeout(120000);

        Http http = new Http();
        HttpResponse response;

        try {
            response = http.send(request);
        } catch (System.CalloutException calloutError) {
            throw new ToolingApiException('TOOLING_CALLOUT_FAILED');
        }

        if (response == null) throw new ToolingApiException('TOOLING_INVALID_RESPONSE');
        if (response.getStatusCode() < 200 || response.getStatusCode() >= 300) {
            throw new ToolingApiException('TOOLING_HTTP_' + response.getStatusCode());
        }
        return response;
    }

    private static void validateQuery(String toolingSoql) {
        if (String.isBlank(toolingSoql)) {
            throw new ToolingApiException('Tooling SOQL query cannot be blank.');
        }
    }

    private static ToolingQueryResult parseResponse(HttpResponse response) {
        if (response == null) {
            throw new ToolingApiException('TOOLING_INVALID_RESPONSE');
        }
        Integer statusCode = response.getStatusCode();

        if (statusCode < 200 || statusCode >= 300) {
            throw new ToolingApiException('TOOLING_HTTP_' + statusCode);
        }
        Object decoded;
        try {
            decoded = JSON.deserializeUntyped(response.getBody());
        } catch (System.JSONException malformed) {
            throw new ToolingApiException('TOOLING_INVALID_RESPONSE');
        }
        if (!(decoded instanceof Map<String, Object>)) {
            throw new ToolingApiException('TOOLING_INVALID_RESPONSE');
        }
        Map<String, Object> rawResult = (Map<String, Object>) decoded;
        if (!(rawResult.get('totalSize') instanceof Integer)
            || !(rawResult.get('done') instanceof Boolean)
            || !(rawResult.get('records') instanceof List<Object>)) {
            throw new ToolingApiException('TOOLING_INVALID_RESPONSE');
        }

        ToolingQueryResult result = new ToolingQueryResult();
        result.totalSize = (Integer) rawResult.get('totalSize');
        result.done = (Boolean) rawResult.get('done');
        Object continuation = rawResult.get('nextRecordsUrl');
        if (continuation != null && !(continuation instanceof String)) {
            throw new ToolingApiException('TOOLING_INVALID_RESPONSE');
        }
        result.nextRecordsUrl = (String) continuation;
        result.records = (List<Object>) rawResult.get('records');
        if (result.totalSize < 0 || result.records.size() > result.totalSize) {
            throw new ToolingApiException('TOOLING_INVALID_RESPONSE');
        }
        for (Object record : result.records) {
            if (!(record instanceof Map<String, Object>)) {
                throw new ToolingApiException('TOOLING_INVALID_RESPONSE');
            }
        }
        if (!result.done) {
            validateContinuation(result.nextRecordsUrl);
        } else if (continuation != null) {
            throw new ToolingApiException('TOOLING_UNEXPECTED_CONTINUATION');
        }
        return result;
    }

    private static void validateContinuation(String nextRecordsUrl) {
        String route = '/services/data/' + API_VERSION.replace('.', '\\.')
            + '/tooling/query/[A-Za-z0-9]{1,128}-[0-9]{1,10}';
        if (nextRecordsUrl == null || !Pattern.matches(route, nextRecordsUrl)) {
            throw new ToolingApiException('TOOLING_INVALID_CONTINUATION');
        }
    }
}
