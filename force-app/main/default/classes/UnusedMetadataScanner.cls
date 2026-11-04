public with sharing class UnusedMetadataScanner {
    public List<AiMetadataCopilotModels.OptimizationFindingRow> scan() {
        if(MetadataEvidenceCapture.configured()) {
            MetadataEvidenceReader.Result result=MetadataUsageEvidence.unusedCandidates();
            MetadataLogger.warn('UnusedMetadataScanner',result.message);
            return new List<AiMetadataCopilotModels.OptimizationFindingRow>();
        }
        MetadataLogger.warn('UnusedMetadataScanner', 'Unused candidates are unavailable: legacy coverage is unverified.');
        return new List<AiMetadataCopilotModels.OptimizationFindingRow>();
    }
}
