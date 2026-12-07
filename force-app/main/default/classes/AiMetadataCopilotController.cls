public with sharing class AiMetadataCopilotController {
    @AuraEnabled
    public static String generateAiInsight(String requestJson) {
        return MetadataAiInsightService.generateInsight(requestJson);
    }

    // Primitive parameters/results keep the new LWC transport compatible with LWS;
    // existing public DTO signatures remain available to their original callers.
    @AuraEnabled
    public static String searchMetadataSelected(String queryText,String queryType,Id expectedGenerationId,String expectedIdentityKey,
        List<String> sourceMetadataTypes,List<String> usageTypes) {
        MetadataUsageEvidence.validateSelection(expectedGenerationId,expectedIdentityKey,queryType=='ObjectUsage'?'Object':'CustomField',queryText);
        return JSON.serialize(searchMetadataDirectFiltered(queryText,queryType,sourceMetadataTypes,usageTypes));
    }
    @AuraEnabled
    public static String analyzeImpactSelected(String queryText,String queryType,Id expectedGenerationId,String expectedIdentityKey) {
        MetadataUsageEvidence.validateSelection(expectedGenerationId,expectedIdentityKey,queryType=='ObjectUsage'?'Object':'CustomField',queryText);
        return JSON.serialize(analyzeImpactDirect(queryText,queryType));
    }
    @AuraEnabled
    public static AiMetadataCopilotModels.MetadataSearchResponse getEvidenceSearchPage(String kind,String alias,String cursor,
        List<String> sourceTypes,List<String> usageTypes) {
        return new AiAgentActionService().searchEvidencePage(kind,alias,cursor,sourceTypes,usageTypes);
    }
    @AuraEnabled
    public static MetadataUsageEvidence.RunStatus getEvidenceStatus() { return MetadataUsageEvidence.status(); }
    @AuraEnabled
    public static List<MetadataUsageEvidence.RunStatus> getEvidenceHistory() { return MetadataUsageEvidence.history(); }
    @AuraEnabled
    public static void cancelRefreshPreparation() { MetadataRefreshPreparation.cancel(); }
    @AuraEnabled
    public static void pauseEvidence() { MetadataUsageEvidence.pause(); }
    @AuraEnabled
    public static void recoverExpiredEvidenceRun() { MetadataUsageEvidence.recoverExpiredRun(); }
    @AuraEnabled
    public static MetadataEvidenceReader.Result getEvidenceUsagePage(String kind,String alias,String cursor,Integer pageSize,
        List<String> sourceTypes,List<String> usageTypes) {
        return MetadataUsageEvidence.whereUsed(kind,alias,cursor,pageSize,sourceTypes,usageTypes);
    }
    @AuraEnabled
    public static AiMetadataCopilotModels.RefreshResponse refreshMetadataIndex() {
        MetadataExtractionOrchestrator.RefreshRunResult result =
            new MetadataExtractionOrchestrator().refreshMetadata('Current Sandbox');

        AiMetadataCopilotModels.RefreshResponse response =
            new AiMetadataCopilotModels.RefreshResponse();
        response.snapshotKey = result.snapshotKey;
        response.status = result.status;
        response.warningSummary = result.warningSummary;
        response.indexedItems = result.indexedItems;
        response.indexedSkippedCount = result.indexedSkippedCount;
        response.usageRelationships = result.usageRelationships;
        response.usageSkippedCount = result.usageSkippedCount;
        response.snapshotSaved = result.snapshotSaved;
        response.retentionCleanupApplied = result.retentionCleanupApplied;
        response.messages = result.messages;
        return response;
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.MetadataSearchResponse searchMetadata(
        AiMetadataCopilotModels.MetadataSearchRequest request
    ) {
        return new AiAgentActionService().searchMetadata(request);
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.MetadataSearchResponse searchMetadataDirect(
        String queryText,
        String queryType
    ) {
        AiMetadataCopilotModels.MetadataSearchRequest request =
            new AiMetadataCopilotModels.MetadataSearchRequest();
        request.queryText = trimToNull(queryText);
        request.queryType = trimToNull(queryType);
        return new AiAgentActionService().searchMetadata(request);
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.MetadataSearchResponse searchMetadataDirectFiltered(
        String queryText,
        String queryType,
        List<String> sourceMetadataTypes,
        List<String> usageTypes
    ) {
        AiMetadataCopilotModels.MetadataSearchRequest request =
            new AiMetadataCopilotModels.MetadataSearchRequest();
        request.queryText = trimToNull(queryText);
        request.queryType = trimToNull(queryType);
        request.sourceMetadataTypes = sourceMetadataTypes;
        request.usageTypes = usageTypes;
        return new AiAgentActionService().searchMetadata(request);
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.ImpactAnalysisResponse analyzeImpact(
        AiMetadataCopilotModels.ImpactAnalysisRequest request
    ) {
        return new AiAgentActionService().analyzeImpact(request);
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.ImpactAnalysisResponse analyzeImpactDirect(
        String queryText,
        String queryType
    ) {
        AiMetadataCopilotModels.ImpactAnalysisRequest request =
            new AiMetadataCopilotModels.ImpactAnalysisRequest();
        request.queryText = trimToNull(queryText);
        request.queryType = trimToNull(queryType);
        return new AiAgentActionService().analyzeImpact(request);
    }

    @AuraEnabled
    public static String analyzeImpactPreview(
        String queryText,
        String queryType,
        String userPrompt,
        Id expectedGenerationId,
        String expectedIdentityKey
    ) {
        MetadataEvidenceAuthorization.requireMetadataAction();
        if (expectedGenerationId != null || !String.isBlank(expectedIdentityKey)) {
            if (expectedGenerationId == null || String.isBlank(expectedIdentityKey)) {
                throw new AuraHandledException('Choose a current metadata target before previewing impact.');
            }
            MetadataUsageEvidence.validateSelection(
                expectedGenerationId,
                expectedIdentityKey,
                queryType == 'ObjectUsage' ? 'Object' : 'CustomField',
                queryText
            );
        }
        AiMetadataCopilotModels.ImpactAnalysisRequest request =
            new AiMetadataCopilotModels.ImpactAnalysisRequest();
        request.queryText = trimToNull(queryText);
        request.queryType = trimToNull(queryType);
        request.userPrompt = trimToNull(userPrompt);
        return serializeReadOnlyPreview(new AiAgentActionService().analyzeImpactPreview(request));
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.DependencyGraphResponse getDependencyGraph(
        String rootKey,
        Integer depth,
        String direction,
        List<String> metadataTypes,
        Boolean hideLowConfidence
    ) {
        return new DependencyGraphService().build(
            trimToNull(rootKey),
            depth,
            trimToNull(direction),
            metadataTypes,
            hideLowConfidence
        );
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.SecurityAuditResponse runSecurityAudit(
        AiMetadataCopilotModels.SecurityAuditRequest request
    ) {
        return new AiAgentActionService().runSecurityAudit(request);
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.SecurityAuditResponse runSecurityAuditDirect(
        String userPrompt
    ) {
        AiMetadataCopilotModels.SecurityAuditRequest request =
            new AiMetadataCopilotModels.SecurityAuditRequest();
        request.userPrompt = trimToNull(userPrompt);
        return new AiAgentActionService().runSecurityAudit(request);
    }

    @AuraEnabled
    public static String runSecurityAuditPreview(String promptText) {
        return serializeReadOnlyPreview(new AiAgentActionService().runSecurityAuditPreview(promptText));
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.DeploymentCompareResponse compareEnvironments(
        AiMetadataCopilotModels.DeploymentCompareRequest request
    ) {
        return new AiAgentActionService().compareEnvironments(request);
    }

    @AuraEnabled
    public static String compareSnapshotsPreview(String baselineSnapshotId, String targetSnapshotId) {
        AiMetadataCopilotModels.DeploymentCompareRequest request =
            new AiMetadataCopilotModels.DeploymentCompareRequest();
        request.sourceSnapshotKey = trimToNull(baselineSnapshotId);
        request.targetSnapshotKey = trimToNull(targetSnapshotId);
        return serializeReadOnlyPreview(new DeploymentRiskAssessmentService().assessPreview(request));
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.DeploymentWorkspaceState getDeploymentWorkspaceState() {
        return new DeploymentWorkspaceService().getState();
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.DeploymentCaptureResponse requestDeploymentCaptureV1(String label) {
        return MetadataSnapshotLifecycle.request(trimToNull(label));
    }
    @AuraEnabled
    public static AiMetadataCopilotModels.DeploymentCaptureHistory getDeploymentCaptureHistoryV1(Id afterRunId) {
        return MetadataSnapshotLifecycle.history(afterRunId);
    }
    @AuraEnabled
    public static AiMetadataCopilotModels.DeploymentCaptureResponse getDeploymentCaptureStatusV1(Id runId) {
        return MetadataSnapshotLifecycle.status(runId);
    }
    @AuraEnabled
    public static AiMetadataCopilotModels.DeploymentCaptureResponse restartDeploymentCaptureV1(String label) {
        return MetadataSnapshotLifecycle.restart(trimToNull(label));
    }
    @AuraEnabled
    public static void pauseDeploymentCaptureV1(Boolean emergency) {
        MetadataSnapshotLifecycle.pause(emergency==true);
    }
    @AuraEnabled
    public static AiMetadataCopilotModels.DeploymentCaptureResponse captureDeploymentSnapshot(
        String label
    ) {
        return new DeploymentWorkspaceService().captureSnapshot(trimToNull(label));
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.DeploymentCaptureResponse captureAndCompareDeployment(
        String sourceSnapshotKey,
        String currentLabel,
        String targetEnvironment
    ) {
        return new DeploymentWorkspaceService().captureAndCompare(
            trimToNull(sourceSnapshotKey),
            trimToNull(currentLabel),
            trimToNull(targetEnvironment)
        );
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.DocumentationResponse generateDocumentation(
        AiMetadataCopilotModels.DocumentationRequest request
    ) {
        return new AiAgentActionService().generateDocumentation(request);
    }

    @AuraEnabled
    public static AiMetadataCopilotModels.OptimizationScanResponse runOptimizationScan(
        AiMetadataCopilotModels.OptimizationScanRequest request
    ) {
        return new AiAgentActionService().runOptimizationScan(request);
    }

    @AuraEnabled
    public static String runOptimizationPreview() {
        return serializeReadOnlyPreview(new AiAgentActionService().runOptimizationPreview());
    }

    @AuraEnabled
    public static MetadataHealthService.HealthStatus checkHealth() {
        return MetadataHealthService.check();
    }

    private static String trimToNull(String value) {
        return String.isBlank(value) ? null : value.trim();
    }

    private static String serializeReadOnlyPreview(Object response) {
        if (Limits.getDmlStatements() != 0) {
            throw new AuraHandledException('A read-only preview attempted to save records.');
        }
        return JSON.serialize(response);
    }
}
