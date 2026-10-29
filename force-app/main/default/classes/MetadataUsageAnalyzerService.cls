public with sharing class MetadataUsageAnalyzerService {
    public class AnalysisResult {
        @AuraEnabled public Integer totalRelationships = 0;
        @AuraEnabled public Integer successCount = 0;
        @AuraEnabled public Integer errorCount = 0;
        @AuraEnabled public Integer skippedSourceCount = 0;
        @AuraEnabled public Map<String, Integer> skippedByType = new Map<String, Integer>();
        @AuraEnabled public String warningSummary;
        @AuraEnabled public List<String> errors = new List<String>();
    }

    public MetadataUsageAnalyzerService() {}

    public MetadataUsageAnalyzerService(MetadataExtractionService extractionService) {}

    public AnalysisResult analyzeAndStoreUsage() {
        return analyzeAndStoreUsage(null, null);
    }

    public AnalysisResult analyzeAndStoreUsage(List<MetadataExtractionService.ExtractedMetadataItem> items) {
        return analyzeAndStoreUsage(items, null);
    }

    public AnalysisResult analyzeAndStoreUsage(
        List<MetadataExtractionService.ExtractedMetadataItem> items,
        Set<String> successfulMetadataKeys
    ) {
        AnalysisResult result = new AnalysisResult();
        result.skippedSourceCount = items == null ? 0 : items.size();
        result.warningSummary = 'Legacy usage is read-only. Verified evidence capture is not yet available.';
        result.errors.add(result.warningSummary);
        return result;
    }
}
