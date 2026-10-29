public with sharing class UnusedMetadataScanner {
    public List<AiMetadataCopilotModels.OptimizationFindingRow> scan() {
        MetadataLogger.warn('UnusedMetadataScanner', 'Unused candidates are unavailable: legacy coverage is unverified.');
        return new List<AiMetadataCopilotModels.OptimizationFindingRow>();
    }
}
