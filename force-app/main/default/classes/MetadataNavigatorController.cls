public with sharing class MetadataNavigatorController {
    @AuraEnabled
    public static String searchSelectedMetadata(String queryText,String queryType,Id expectedGenerationId,String expectedIdentityKey) {
        MetadataUsageEvidence.validateSelection(expectedGenerationId,expectedIdentityKey,queryType=='ObjectUsage'?'Object':'CustomField',queryText);
        return JSON.serialize(searchMetadata(queryText,queryType));
    }
    @AuraEnabled
    public static MetadataTargetPage getMetadataTargets(String kind,String objectApiName,String queryText,Id expectedGenerationId,String cursor,Integer pageSize) {
        return MetadataUsageEvidence.findTargets(kind,objectApiName,queryText,expectedGenerationId,cursor,pageSize);
    }
    @AuraEnabled
    public static SearchResponse getEvidenceSearchPage(String kind,String alias,String cursor) {
        MetadataSearchService.SearchFilterResult result=MetadataSearchService.evidencePage(kind,alias,cursor,null,null);
        SearchResponse response=new SearchResponse(); response.queryText=alias; response.queryType=kind=='Object'?'ObjectUsage':'FieldUsage';
        response.summary=result.evidenceMessage; response.impactLevel='Unknown'; response.matchCount=result.rows.size(); response.rows=result.rows;
        attachEvidence(response,result); return response;
    }
    /*
     * This controller connects the LWC to the backend services.
     */

    public class RefreshResponse {
        @AuraEnabled public String status;
        @AuraEnabled public String warningSummary;
        @AuraEnabled public Integer indexedItems;
        @AuraEnabled public Integer indexedSuccessCount;
        @AuraEnabled public Integer indexedErrorCount;
        @AuraEnabled public Integer usageRelationships;
        @AuraEnabled public Integer usageSuccessCount;
        @AuraEnabled public Integer usageErrorCount;
        @AuraEnabled public Boolean retentionCleanupApplied;
        @AuraEnabled public Boolean snapshotSaved;
        @AuraEnabled public List<String> messages;

        public RefreshResponse() {
            this.messages = new List<String>();
        }
    }

    public class SearchResponse {
        @AuraEnabled public String evidenceStatus;
        @AuraEnabled public Id evidenceGenerationId;
        @AuraEnabled public Boolean paused;
        @AuraEnabled public Datetime lastVerified;
        @AuraEnabled public String nextCursor;
        @AuraEnabled public String queryText;
        @AuraEnabled public String queryType;
        @AuraEnabled public Integer matchCount;
        @AuraEnabled public String impactLevel;
        @AuraEnabled public String summary;
        @AuraEnabled public Id assessmentId;
        @AuraEnabled public List<MetadataSearchService.SearchResultRow> rows;
    }

    @AuraEnabled
    public static RefreshResponse refreshMetadataIndex() {
        MetadataExtractionOrchestrator.RefreshRunResult refreshResult =
            new MetadataExtractionOrchestrator().refreshMetadata('Current Sandbox');

        RefreshResponse response = new RefreshResponse();
        response.status = refreshResult.status;
        response.warningSummary = refreshResult.warningSummary;
        response.indexedItems = refreshResult.indexedItems + refreshResult.indexedSkippedCount;
        response.indexedSuccessCount = refreshResult.indexedItems;
        response.indexedErrorCount = refreshResult.indexedSkippedCount;
        response.usageRelationships = refreshResult.usageRelationships + refreshResult.usageSkippedCount;
        response.usageSuccessCount = refreshResult.usageRelationships;
        response.usageErrorCount = refreshResult.usageSkippedCount;
        response.retentionCleanupApplied = refreshResult.retentionCleanupApplied;
        response.snapshotSaved = refreshResult.snapshotSaved;
        response.messages.addAll(refreshResult.messages);
        return response;
    }

    @AuraEnabled
    public static SearchResponse searchMetadata(String queryText, String queryType) {
        if (String.isBlank(queryText)) {
            throw new AuraHandledException('Please enter a field or object API name.');
        }

        if (String.isBlank(queryType)) {
            throw new AuraHandledException('Please choose a query type.');
        }

        MetadataSearchService searchService = new MetadataSearchService();
        MetadataImpactAnalysisService impactService = new MetadataImpactAnalysisService(searchService);

        SearchResponse response = new SearchResponse();
        response.queryText = queryText;
        response.queryType = queryType;

        if (queryType == 'FieldUsage') {
            MetadataSearchService.SearchFilterResult filtered=searchService.searchFieldUsageDetailed(queryText,null,null);
            MetadataImpactAnalysisService.ImpactSummaryResult summaryResult =
                impactService.analyzeFieldUsage(filtered.rows,queryText);
            response.matchCount = summaryResult.matchCount;
            response.impactLevel = summaryResult.impactLevel;
            response.summary = summaryResult.summary;
            response.assessmentId = summaryResult.assessmentId;
            response.rows = filtered.rows;
            attachEvidence(response,filtered);
            return response;
        }

        if (queryType == 'ObjectUsage') {
            MetadataSearchService.SearchFilterResult filtered=searchService.searchObjectUsageDetailed(queryText,null,null);
            MetadataImpactAnalysisService.ImpactSummaryResult summaryResult =
                impactService.analyzeObjectUsage(filtered.rows,queryText);
            response.matchCount = summaryResult.matchCount;
            response.impactLevel = summaryResult.impactLevel;
            response.summary = summaryResult.summary;
            response.assessmentId = summaryResult.assessmentId;
            response.rows = filtered.rows;
            attachEvidence(response,filtered);
            return response;
        }

        throw new AuraHandledException('Unsupported query type. Use FieldUsage or ObjectUsage.');
    }
    private static void attachEvidence(SearchResponse response,MetadataSearchService.SearchFilterResult result) {
        response.evidenceStatus=result.evidenceStatus; response.evidenceGenerationId=result.evidenceGenerationId;
        response.paused=result.paused; response.lastVerified=result.lastVerified; response.nextCursor=result.nextCursor;
        if(result.evidenceStatus!=null) response.summary=result.evidenceMessage;
        if(result.evidenceStatus!=null&&result.evidenceStatus!='VerifiedEvidence') response.matchCount=null;
    }
}
