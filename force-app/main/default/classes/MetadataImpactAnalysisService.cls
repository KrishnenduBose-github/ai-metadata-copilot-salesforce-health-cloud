public with sharing class MetadataImpactAnalysisService {
    /*
     * This service turns search results into a simple readable summary
     * and stores it in Impact_Assessment__c.
     */

    public class ImpactSummaryResult {
        @AuraEnabled public String queryText;
        @AuraEnabled public String queryType;
        @AuraEnabled public Integer matchCount;
        @AuraEnabled public String impactLevel;
        @AuraEnabled public String summary;
        @AuraEnabled public Id assessmentId;
    }

    private MetadataSearchService searchService;

    public MetadataImpactAnalysisService() {
        this(new MetadataSearchService());
    }

    public MetadataImpactAnalysisService(MetadataSearchService searchService) {
        this.searchService = searchService;
    }

    public ImpactSummaryResult analyzeFieldUsage(String fieldApiName) {
        List<MetadataSearchService.SearchResultRow> rows = searchService.searchFieldUsage(fieldApiName);
        return buildAndStoreSummary(fieldApiName, 'FieldUsage', rows);
    }

    public ImpactSummaryResult analyzeFieldUsage(
        List<MetadataSearchService.SearchResultRow> rows,
        String fieldApiName
    ) {
        return buildAndStoreSummary(fieldApiName, 'FieldUsage', rows);
    }

    public ImpactSummaryResult analyzeObjectUsage(String objectApiName) {
        List<MetadataSearchService.SearchResultRow> rows = searchService.searchObjectUsage(objectApiName);
        return buildAndStoreSummary(objectApiName, 'ObjectUsage', rows);
    }

    public ImpactSummaryResult analyzeObjectUsage(
        List<MetadataSearchService.SearchResultRow> rows,
        String objectApiName
    ) {
        return buildAndStoreSummary(objectApiName, 'ObjectUsage', rows);
    }

    private static ImpactSummaryResult buildAndStoreSummary(
        String queryText,
        String queryType,
        List<MetadataSearchService.SearchResultRow> rows
    ) {
        Integer matchCount = rows == null ? 0 : rows.size();

        ImpactSummaryResult result = new ImpactSummaryResult();
        result.queryText = queryText;
        result.queryType = queryType;
        result.matchCount = matchCount;
        result.impactLevel = calculateImpactLevel(matchCount);
        result.summary = buildSummaryText(queryText, queryType, rows, result.impactLevel);

        Impact_Assessment__c assessment = persistSummary(
            queryText,
            queryType,
            result.summary,
            result.impactLevel,
            matchCount
        );
        result.assessmentId = assessment == null ? null : assessment.Id;
        return result;
    }

    private static Impact_Assessment__c persistSummary(
        String queryText,
        String queryType,
        String summary,
        String impactLevel,
        Integer matchCount
    ) {
        Impact_Assessment__c existing = findReusableAssessment(queryText, queryType);
        if (existing != null && existing.Summary__c == summary
            && existing.Impact_Level__c == impactLevel && existing.Match_Count__c == matchCount) {
            return existing;
        }
        if (!Schema.sObjectType.Impact_Assessment__c.isCreateable()
            || !MetadataRetentionService.reserveRecords(1)) {
            MetadataLogger.warn('MetadataImpactAnalysisService', 'Assessment was not saved: insufficient storage or create access.');
            return null;
        }
        Impact_Assessment__c assessment = new Impact_Assessment__c(
            Query_Text__c = queryText,
            Query_Type__c = queryType,
            Summary__c = summary,
            Impact_Level__c = impactLevel,
            Match_Count__c = matchCount
        );
        insert assessment;
        return assessment;
    }

    private static Impact_Assessment__c findReusableAssessment(String queryText, String queryType) {
        if (!Schema.sObjectType.Impact_Assessment__c.isAccessible()) {
            return null;
        }
        List<Impact_Assessment__c> assessments = [
            SELECT Id, Query_Text__c, Query_Type__c, Summary__c, Impact_Level__c, Match_Count__c
            FROM Impact_Assessment__c
            WHERE Query_Text__c = :queryText
              AND Query_Type__c = :queryType
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];

        return assessments.isEmpty() ? null : assessments[0];
    }

    private static String calculateImpactLevel(Integer matchCount) {
        if (matchCount >= 10) {
            return 'High';
        }

        if (matchCount >= 4) {
            return 'Medium';
        }

        return 'Low';
    }

    private static String buildSummaryText(
        String queryText,
        String queryType,
        List<MetadataSearchService.SearchResultRow> rows,
        String impactLevel
    ) {
        Integer matchCount = rows == null ? 0 : rows.size();

        String summary =
            queryType
            + ' search for '
            + queryText
            + ' found '
            + String.valueOf(matchCount)
            + ' matching usage relationship(s). '
            + 'Impact level: '
            + impactLevel
            + '.';

        if (matchCount == 0) {
            return summary + ' No matches were observed in legacy, unverified history. Coverage is unknown; this does not establish absence of usage.';
        }

        List<String> examples = new List<String>();
        Integer limitSize = Math.min(3, rows.size());

        for (Integer index = 0; index < limitSize; index++) {
            MetadataSearchService.SearchResultRow row = rows[index];
            examples.add(
                row.sourceMetadataType
                + ' '
                + row.sourceMetadataName
                + ' references '
                + row.matchText
            );
        }

        return summary + ' Example dependencies: ' + String.join(examples, '; ') + '.';
    }
}
