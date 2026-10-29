// Read-only G0 probe: one GET through the configured Named Credential. No DML.
HttpRequest request = new HttpRequest();
request.setEndpoint('callout:SalesforceTooling/services/data/v61.0/query/?q=SELECT+Id+FROM+Organization');
request.setMethod('GET');
request.setTimeout(30000);
try {
    HttpResponse response = new Http().send(request);
    System.debug(LoggingLevel.ERROR, 'EVIDENCE_PREFLIGHT_HTTP=' + response.getStatusCode());
    if (response.getStatusCode() == 200) {
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
        List<Object> records = (List<Object>) body.get('records');
        Boolean matches = records != null && records.size() == 1
            && String.valueOf(((Map<String, Object>) records[0]).get('Id'))
                == String.valueOf(UserInfo.getOrganizationId());
        System.debug(LoggingLevel.ERROR, 'EVIDENCE_PREFLIGHT_ORG_MATCH=' + matches);
    }
} catch (System.CalloutException ex) {
    System.debug(LoggingLevel.ERROR, 'EVIDENCE_PREFLIGHT_CALLOUT_UNAVAILABLE');
}
