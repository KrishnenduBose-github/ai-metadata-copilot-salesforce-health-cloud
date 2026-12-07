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
        MetadataSearchService.SearchFilterResult result=searchService.searchFieldUsageDetailed(fieldApiName,null,null);
        if(result.evidenceStatus!=null&&result.evidenceStatus!='VerifiedEvidence') return unavailable(fieldApiName,'FieldUsage',result.evidenceMessage);
        return buildAndStoreSummary(fieldApiName, 'FieldUsage', result.rows);
    }

    public ImpactSummaryResult analyzeFieldUsage(
        List<MetadataSearchService.SearchResultRow> rows,
        String fieldApiName
    ) {
        return buildAndStoreSummary(fieldApiName, 'FieldUsage', rows);
    }

    public ImpactSummaryResult analyzeObjectUsage(String objectApiName) {
        MetadataSearchService.SearchFilterResult result=searchService.searchObjectUsageDetailed(objectApiName,null,null);
        if(result.evidenceStatus!=null&&result.evidenceStatus!='VerifiedEvidence') return unavailable(objectApiName,'ObjectUsage',result.evidenceMessage);
        return buildAndStoreSummary(objectApiName, 'ObjectUsage', result.rows);
    }

    public ImpactSummaryResult analyzeObjectUsage(
        List<MetadataSearchService.SearchResultRow> rows,
        String objectApiName
    ) {
        return buildAndStoreSummary(objectApiName, 'ObjectUsage', rows);
    }

    public ImpactSummaryResult previewFieldUsage(
        List<MetadataSearchService.SearchResultRow> rows,
        String fieldApiName
    ) {
        return buildPreviewSummary(fieldApiName, 'FieldUsage', rows);
    }

    public ImpactSummaryResult previewObjectUsage(
        List<MetadataSearchService.SearchResultRow> rows,
        String objectApiName
    ) {
        return buildPreviewSummary(objectApiName, 'ObjectUsage', rows);
    }

    private static ImpactSummaryResult buildPreviewSummary(
        String queryText,
        String queryType,
        List<MetadataSearchService.SearchResultRow> rows
    ) {
        Integer matchCount = rows == null ? 0 : rows.size();
        ImpactSummaryResult result = new ImpactSummaryResult();
        result.queryText = queryText;
        result.queryType = queryType;
        result.matchCount = matchCount;

        if (MetadataEvidenceCapture.configured()) {
            MetadataEvidenceReader.Result evidence = MetadataUsageEvidence.whereUsed(
                queryType == 'ObjectUsage' ? 'Object' : 'CustomField',
                queryText,
                null,
                100,
                null,
                null
            );
            result.matchCount = evidence.rows.size();
            result.impactLevel = 'Unknown';
            result.summary = evidence.message;
            if (evidence.status == 'VerifiedEvidence') {
                result.summary += ' Generation ' + evidence.generationKey + '; '
                    + String.valueOf(result.matchCount) + ' relationship(s) on this page. Relevant coverage remains unknown.';
            }
            return result;
        }

        result.impactLevel = calculateImpactLevel(matchCount);
        result.summary = buildSummaryText(queryText, queryType, rows, result.impactLevel);
        return result;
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
        if(MetadataEvidenceCapture.configured()) {
            MetadataEvidenceReader.Result evidence=MetadataUsageEvidence.whereUsed(queryType=='ObjectUsage'?'Object':'CustomField',queryText,null,100,null,null);
            result.matchCount=evidence.rows.size(); result.impactLevel='Unknown'; result.summary=evidence.message;
            if(evidence.status=='VerifiedEvidence') {
                result.summary+=' Generation '+evidence.generationKey+'; '+result.matchCount+' relationship(s) on this page. Relevant coverage remains unknown.';
                if(Schema.sObjectType.Impact_Assessment__c.isAccessible()&&Schema.sObjectType.Impact_Assessment__c.isCreateable()
                    &&Impact_Assessment__c.Query_Text__c.getDescribe().isCreateable()
                    &&Impact_Assessment__c.Query_Type__c.getDescribe().isCreateable()
                    &&Impact_Assessment__c.Summary__c.getDescribe().isCreateable()
                    &&Impact_Assessment__c.Impact_Level__c.getDescribe().isCreateable()
                    &&Impact_Assessment__c.Match_Count__c.getDescribe().isCreateable()) {
                    Savepoint beforeEvidenceAssessment=Database.setSavepoint();
                    try {
                        Impact_Assessment__c assessment=persistSummary(queryText,queryType,result.summary,'Unknown',result.matchCount);
                        if(assessment!=null) {
                            MetadataEvidenceCapture.retain(evidence.generationId,'ImpactAssessment',assessment.Id);
                            result.assessmentId=assessment.Id;
                        }
                    } catch(Exception failure) { Database.rollback(beforeEvidenceAssessment); throw failure; }
                } else {
                    result.summary+=' Assessment not saved: create or field access is unavailable.';
                }
            }
            return result;
        }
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
        for(Schema.SObjectField field:new List<Schema.SObjectField>{Impact_Assessment__c.Query_Text__c,
            Impact_Assessment__c.Query_Type__c,Impact_Assessment__c.Summary__c,
            Impact_Assessment__c.Impact_Level__c,Impact_Assessment__c.Match_Count__c}) {
            if(!field.getDescribe().isAccessible()) return null;
        }
        List<Impact_Assessment__c> assessments = [
            SELECT Id, Query_Text__c, Query_Type__c, Summary__c, Impact_Level__c, Match_Count__c
            FROM Impact_Assessment__c
            WHERE Query_Text__c = :queryText
              AND Query_Type__c = :queryType
            WITH USER_MODE ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];

        return assessments.isEmpty() ? null : assessments[0];
    }
    private static ImpactSummaryResult unavailable(String query,String type,String reason) {
        ImpactSummaryResult result=new ImpactSummaryResult(); result.queryText=query; result.queryType=type;
        result.impactLevel='Unknown'; result.summary=reason; return result;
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
