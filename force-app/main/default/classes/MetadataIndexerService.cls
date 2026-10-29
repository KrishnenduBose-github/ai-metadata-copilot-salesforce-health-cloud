public with sharing class MetadataIndexerService {
    public class IndexingResult {
        @AuraEnabled public Integer totalItems = 0;
        @AuraEnabled public Integer successCount = 0;
        @AuraEnabled public Integer errorCount = 0;
        @AuraEnabled public Integer skippedCount = 0;
        @AuraEnabled public Boolean storageRecoveryApplied = false;
        @AuraEnabled public String warningSummary;
        @AuraEnabled public List<String> errors = new List<String>();
        public Set<String> successfulMetadataKeys = new Set<String>();
        public Set<String> failedMetadataKeys = new Set<String>();
    }

    public MetadataIndexerService() {}

    public MetadataIndexerService(MetadataExtractionService extractionService) {}

    public IndexingResult indexAllSupportedMetadata() {
        return indexMetadataItems(null);
    }

    public IndexingResult indexMetadataItems(List<MetadataExtractionService.ExtractedMetadataItem> items) {
        IndexingResult result = new IndexingResult();
        result.totalItems = items == null ? 0 : items.size();
        result.skippedCount = result.totalItems;
        result.errorCount = result.totalItems;
        result.warningSummary = 'Legacy metadata is read-only. Verified evidence capture is not yet available.';
        result.errors.add(result.warningSummary);
        return result;
    }
}
