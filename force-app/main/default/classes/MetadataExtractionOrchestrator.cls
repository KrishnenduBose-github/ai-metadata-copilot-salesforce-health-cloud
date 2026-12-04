public with sharing class MetadataExtractionOrchestrator {
    public class RefreshRunResult {
        @AuraEnabled public String snapshotKey;
        @AuraEnabled public String status;
        @AuraEnabled public String warningSummary;
        @AuraEnabled public Integer indexedItems;
        @AuraEnabled public Integer indexedSkippedCount;
        @AuraEnabled public Integer usageRelationships;
        @AuraEnabled public Integer usageSkippedCount;
        @AuraEnabled public Boolean snapshotSaved;
        @AuraEnabled public Boolean retentionCleanupApplied;
        @AuraEnabled public List<String> messages;

        public RefreshRunResult() {
            this.messages = new List<String>();
            this.status = 'Success';
            this.snapshotSaved = false;
            this.retentionCleanupApplied = false;
            this.indexedItems = 0;
            this.indexedSkippedCount = 0;
            this.usageRelationships = 0;
            this.usageSkippedCount = 0;
        }
    }

    private MetadataExtractionService extractionService;
    private MetadataIndexerService indexerService;
    private MetadataUsageAnalyzerService usageAnalyzerService;
    private MetadataSnapshotService snapshotService;

    public MetadataExtractionOrchestrator() {
        this(
            new MetadataExtractionService(),
            new MetadataIndexerService(),
            new MetadataUsageAnalyzerService(),
            new MetadataSnapshotService()
        );
    }

    public MetadataExtractionOrchestrator(
        MetadataExtractionService extractionService,
        MetadataIndexerService indexerService,
        MetadataUsageAnalyzerService usageAnalyzerService,
        MetadataSnapshotService snapshotService
    ) {
        this.extractionService = extractionService;
        this.indexerService = indexerService;
        this.usageAnalyzerService = usageAnalyzerService;
        this.snapshotService = snapshotService;
    }

    public RefreshRunResult refreshMetadata(String sourceOrgLabel) {
        RefreshRunResult result = new RefreshRunResult();
        if(MetadataEvidenceCapture.configured()) {
            MetadataUsageEvidence.RunStatus evidence=MetadataUsageEvidence.requestRefresh();
            result.status=evidence.status;
            result.warningSummary=evidence.preparing?evidence.preparationMessage:'Evidence refresh is asynchronous. Run '+evidence.runId+'. Only a verified generation can be published.';
            result.messages.add(result.warningSummary);
            return result;
        }
        result.status = 'Incomplete';
        result.warningSummary = 'Legacy refresh is paused. Existing metadata and usage are read-only, unverified history. '
            + 'A verified Evidence Generation implementation must be approved before refresh can resume.';
        result.messages.add(result.warningSummary);
        return result;
    }
}
