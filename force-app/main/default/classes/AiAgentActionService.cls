public with sharing class AiAgentActionService {
    public AiMetadataCopilotModels.MetadataSearchResponse searchEvidencePage(String kind,String alias,String cursor,
        List<String> sourceTypes,List<String> usageTypes) {
        MetadataSearchService.SearchFilterResult result=MetadataSearchService.evidencePage(kind,alias,cursor,sourceTypes,usageTypes);
        AiMetadataCopilotModels.MetadataSearchResponse response=new AiMetadataCopilotModels.MetadataSearchResponse();
        response.normalizedQueryText=alias; response.normalizedQueryType=kind=='Object'?'ObjectUsage':'FieldUsage';
        response.summary=result.evidenceMessage; response.explanation=result.evidenceMessage;
        response.evidenceStatus=result.evidenceStatus; response.evidenceGenerationId=result.evidenceGenerationId;
        response.paused=result.paused; response.lastVerified=result.lastVerified; response.nextCursor=result.nextCursor;
        response.matchedComponents=new AiPromptGroundingService().buildGroundedComponents(result.rows);
        response.sourceTypeCounts=toFilterCounts(result.sourceTypeCounts); response.usageTypeCounts=toFilterCounts(result.usageTypeCounts);
        response.severity='Unknown'; response.recommendations=new List<String>{'Review relevant coverage before drawing usage conclusions.'};
        response.indexedCoverage=new List<String>{'ApexClass','Flow','CustomField'};
        return response;
    }
    @TestVisible
    private MetadataNormalizationService normalizationService;
    @TestVisible
    private MetadataSearchService searchService;
    @TestVisible
    private MetadataImpactAnalysisService metadataImpactAnalysisService;
    @TestVisible
    private MetadataExplainabilityService explainabilityService;
    @TestVisible
    private AiPromptGroundingService promptGroundingService;
    @TestVisible
    private AiGuardrailService guardrailService;
    @TestVisible
    private AiResponseFormatter responseFormatter;

    public AiAgentActionService() {
        this(
            new MetadataNormalizationService(),
            new MetadataSearchService(),
            new MetadataExplainabilityService(),
            new AiPromptGroundingService(),
            new AiGuardrailService(),
            new AiResponseFormatter()
        );
    }

    @TestVisible
    private AiAgentActionService(
        MetadataNormalizationService normalizationService,
        MetadataSearchService searchService,
        MetadataExplainabilityService explainabilityService,
        AiPromptGroundingService promptGroundingService,
        AiGuardrailService guardrailService,
        AiResponseFormatter responseFormatter
    ) {
        this.normalizationService = normalizationService;
        this.searchService = searchService;
        this.explainabilityService = explainabilityService;
        this.promptGroundingService = promptGroundingService;
        this.guardrailService = guardrailService;
        this.responseFormatter = responseFormatter;
        this.metadataImpactAnalysisService = new MetadataImpactAnalysisService(this.searchService);
    }

    public AiMetadataCopilotModels.MetadataSearchResponse searchMetadata(
        AiMetadataCopilotModels.MetadataSearchRequest request
    ) {
        MetadataLogger.info('AiAgentActionService', 'searchMetadata invoked.');
        AiMetadataCopilotModels.NaturalLanguageInterpretation interpretation;

        if (String.isBlank(request.queryText)) {
            if (String.isBlank(request.userPrompt)) {
                return emptySearchResponse('No search input provided.');
            }
            guardrailService.validateReadOnlyPrompt(request.userPrompt);
            interpretation = new NaturalLanguageResolutionService().resolve(request.userPrompt, 'Search');
            if (interpretation.isAmbiguous == true) {
                return emptySearchResponse(
                    'More than one metadata item matched your question. Choose one of the suggested targets and try again.',
                    interpretation
                );
            }
            if (String.isBlank(interpretation.targetApiName)) {
                return emptySearchResponse(interpretation.reason, interpretation);
            }
            request.queryText = interpretation.targetApiName;
            request.queryType = interpretation.queryType;
        } else {
            guardrailService.validateReadOnlyPrompt(request.queryText);
        }

        if (String.isBlank(request.queryText)) {
            MetadataLogger.warn('AiAgentActionService', 'Normalization could not extract a metadata token.');
            return emptySearchResponse('Could not identify a metadata token in your query. Try an explicit API name like Account.Industry or Patient_Status__c.');
        }

        MetadataSearchService.SearchFilterResult searchResult = 'ObjectUsage' == request.queryType
            ? searchService.searchObjectUsageDetailed(
                request.queryText,
                request.sourceMetadataTypes,
                request.usageTypes
            )
            : searchService.searchFieldUsageDetailed(
                request.queryText,
                request.sourceMetadataTypes,
                request.usageTypes
            );
        List<MetadataSearchService.SearchResultRow> rows = searchResult.rows;
        List<AiMetadataCopilotModels.MatchedComponent> components =
            promptGroundingService.buildGroundedComponents(rows);

        AiMetadataCopilotModels.MetadataSearchResponse response =
            new AiMetadataCopilotModels.MetadataSearchResponse();
        response.normalizedQueryText = request.queryText;
        response.normalizedQueryType = request.queryType;
        response.matchedComponents = components;
        response.score = responseFormatter.toScore(rows.size(), 10, 100);
        response.severity = responseFormatter.severityFromScore(response.score);
        response.summary = buildSearchSummaryMessage(request, rows.size());
        response.explanation = explainabilityService.buildSearchExplanation(components)
            + ' Legacy, unverified history; relevant coverage is unknown and refresh is paused.';
        response.recommendations = explainabilityService.buildSearchRecommendations(
            request.queryType,
            rows.size()
        );
        response.interpretation = interpretation;
        response.sourceTypeCounts = toFilterCounts(searchResult.sourceTypeCounts);
        response.usageTypeCounts = toFilterCounts(searchResult.usageTypeCounts);
        response.indexedCoverage = new List<String>{ 'ApexClass', 'Flow', 'CustomField' };
        if(searchResult.evidenceStatus!=null) {
            response.evidenceStatus=searchResult.evidenceStatus; response.evidenceGenerationId=searchResult.evidenceGenerationId;
            response.paused=searchResult.paused; response.lastVerified=searchResult.lastVerified; response.nextCursor=searchResult.nextCursor;
            response.summary=searchResult.evidenceMessage;
            response.explanation=searchResult.evidenceMessage+' Counts describe the returned page; evidence does not establish deletion safety.';
            response.score=null; response.severity='Unknown';
            response.recommendations=new List<String>{'Review relevant coverage and provenance before drawing impact or unused conclusions.'};
        }

        MetadataLogger.info('AiAgentActionService', 'searchMetadata completed.');
        return response;
    }

    private static String buildSearchSummaryMessage(
        AiMetadataCopilotModels.MetadataSearchRequest request,
        Integer matchCount
    ) {
        String target = String.isBlank(request.queryText) ? request.userPrompt : request.queryText;
        if (matchCount == 0) {
            return 'No relationships observed in legacy, unverified history for "' + target + '". Coverage is unknown; this does not establish absence of usage.';
        }
        return 'Found ' + String.valueOf(matchCount) + ' historical metadata relationship(s) for "' + target + '".';
    }

    public AiMetadataCopilotModels.ImpactAnalysisResponse analyzeImpact(
        AiMetadataCopilotModels.ImpactAnalysisRequest request
    ) {
        MetadataLogger.info('AiAgentActionService', 'analyzeImpact invoked.');
        AiMetadataCopilotModels.NaturalLanguageInterpretation interpretation;

        if (String.isBlank(request.queryText)) {
            if (String.isBlank(request.userPrompt)) {
                return emptyImpactResponse('No impact analysis input provided.');
            }
            interpretation = new NaturalLanguageResolutionService().resolve(request.userPrompt, 'Impact');
            if (interpretation.isAmbiguous == true) {
                return emptyImpactResponse(
                    'More than one metadata item matched your question. Choose one of the suggested targets and try again.',
                    interpretation
                );
            }
            if (String.isBlank(interpretation.targetApiName)) {
                return emptyImpactResponse(interpretation.reason, interpretation);
            }
            request.queryText = interpretation.targetApiName;
            request.queryType = interpretation.queryType;
        }

        if (String.isBlank(request.queryText)) {
            MetadataLogger.warn('AiAgentActionService', 'Normalization could not extract an impact token.');
            return emptyImpactResponse('Could not identify a metadata token for impact analysis. Use explicit API name syntax.');
        }

        MetadataSearchService.SearchFilterResult impactSearch='ObjectUsage'==request.queryType
            ?searchService.searchObjectUsageDetailed(request.queryText,null,null)
            :searchService.searchFieldUsageDetailed(request.queryText,null,null);
        if(impactSearch.evidenceStatus!=null&&impactSearch.evidenceStatus!='VerifiedEvidence') return emptyImpactResponse(impactSearch.evidenceMessage,interpretation);
        List<MetadataSearchService.SearchResultRow> rows=impactSearch.rows;
        MetadataImpactAnalysisService.ImpactSummaryResult summaryResult = 'ObjectUsage' == request.queryType
            ? metadataImpactAnalysisService.analyzeObjectUsage(rows, request.queryText)
            : metadataImpactAnalysisService.analyzeFieldUsage(rows, request.queryText);
        List<AiMetadataCopilotModels.MatchedComponent> impactedComponents =
            promptGroundingService.buildGroundedComponents(rows);

        AiMetadataCopilotModels.ImpactAnalysisResponse response =
            new AiMetadataCopilotModels.ImpactAnalysisResponse();
        response.summary = summaryResult.summary;
        response.severity = summaryResult.impactLevel;
        response.score = responseFormatter.toScore(rows.size(), 12, 100);
        response.explanation = rows.isEmpty()
            ? 'No matches observed for "' + request.queryText + '" in legacy history; coverage is unknown.'
            : explainabilityService.buildSearchExplanation(impactedComponents);
        response.explanation += ' Legacy, unverified history; impact coverage is unknown and refresh is paused.';
        if (summaryResult.assessmentId == null) {
            response.explanation += ' This assessment was not saved because storage or create access is unavailable.';
        }
        response.impactedComponents = impactedComponents;
        response.assessmentId = summaryResult.assessmentId;
        response.deploymentCautions = explainabilityService.buildImpactRecommendations(summaryResult.impactLevel);
        response.regressionTestAreas = new RegressionTestRecommendationService().buildImpactAreas(
            request.queryText,
            impactedComponents
        );
        response.interpretation = interpretation;
        response.dependencyGraph = new DependencyGraphService().buildForQuery(
            request.queryText,
            request.queryType,
            2,
            'Both',
            null,
            false
        );
        if(MetadataEvidenceCapture.configured()) {
            response.summary=summaryResult.summary; response.severity='Unknown'; response.score=null;
            response.explanation='Impact uses the same published evidence generation as Search. Relevant coverage remains unknown; this is not an impact-complete or deletion-safe result.';
            response.deploymentCautions=new List<String>{'Review dynamic and unsupported reference coverage before change.'};
        }

        MetadataLogger.info('AiAgentActionService', 'analyzeImpact completed.');
        return response;
    }

    public AiMetadataCopilotModels.ImpactAnalysisResponse analyzeImpactPreview(
        AiMetadataCopilotModels.ImpactAnalysisRequest request
    ) {
        MetadataEvidenceAuthorization.requireMetadataAction();
        if (request == null) request = new AiMetadataCopilotModels.ImpactAnalysisRequest();
        AiMetadataCopilotModels.NaturalLanguageInterpretation interpretation;

        if (String.isBlank(request.queryText)) {
            if (String.isBlank(request.userPrompt)) {
                AiMetadataCopilotModels.ImpactAnalysisResponse empty = emptyImpactResponse('No impact analysis input provided.');
                empty.explanation += ' Read-only preview; nothing was saved.';
                return empty;
            }
            guardrailService.validateReadOnlyPrompt(request.userPrompt);
            interpretation = new NaturalLanguageResolutionService().resolve(request.userPrompt, 'Impact');
            if (interpretation.isAmbiguous == true) {
                AiMetadataCopilotModels.ImpactAnalysisResponse empty = emptyImpactResponse(
                    'More than one metadata item matched your question. Choose one of the suggested targets and try again.',
                    interpretation
                );
                empty.explanation += ' Read-only preview; nothing was saved.';
                return empty;
            }
            if (String.isBlank(interpretation.targetApiName)) {
                AiMetadataCopilotModels.ImpactAnalysisResponse empty = emptyImpactResponse(interpretation.reason, interpretation);
                empty.explanation += ' Read-only preview; nothing was saved.';
                return empty;
            }
            request.queryText = interpretation.targetApiName;
            request.queryType = interpretation.queryType;
        } else {
            guardrailService.validateReadOnlyPrompt(request.queryText);
        }

        if (String.isBlank(request.queryText)) {
            AiMetadataCopilotModels.ImpactAnalysisResponse empty = emptyImpactResponse(
                'Could not identify a metadata token for impact analysis. Use explicit API name syntax.'
            );
            empty.explanation += ' Read-only preview; nothing was saved.';
            return empty;
        }

        if (String.isBlank(request.queryType)) request.queryType = 'FieldUsage';
        MetadataSearchService.SearchFilterResult impactSearch = 'ObjectUsage' == request.queryType
            ? searchService.searchObjectUsageDetailed(request.queryText, null, null)
            : searchService.searchFieldUsageDetailed(request.queryText, null, null);
        if (impactSearch.evidenceStatus != null && impactSearch.evidenceStatus != 'VerifiedEvidence') {
            AiMetadataCopilotModels.ImpactAnalysisResponse empty = emptyImpactResponse(impactSearch.evidenceMessage, interpretation);
            empty.deploymentCautions = new List<String>{
                'Usage coverage is not verified; do not treat this preview as deployment or deletion approval.'
            };
            empty.rollbackChecklist = new RollbackChecklistService().buildChecklist(
                new List<AiMetadataCopilotModels.DeploymentFindingRow>()
            );
            empty.regressionTestAreas = new List<String>{
                'Validate affected metadata references against current verified coverage.'
            };
            empty.explanation += ' Read-only preview; nothing was saved.';
            return empty;
        }

        List<MetadataSearchService.SearchResultRow> rows = impactSearch.rows;
        MetadataImpactAnalysisService.ImpactSummaryResult summaryResult = 'ObjectUsage' == request.queryType
            ? metadataImpactAnalysisService.previewObjectUsage(rows, request.queryText)
            : metadataImpactAnalysisService.previewFieldUsage(rows, request.queryText);
        List<AiMetadataCopilotModels.MatchedComponent> impactedComponents =
            promptGroundingService.buildGroundedComponents(rows);

        AiMetadataCopilotModels.ImpactAnalysisResponse response =
            new AiMetadataCopilotModels.ImpactAnalysisResponse();
        response.summary = summaryResult.summary;
        response.severity = summaryResult.impactLevel;
        response.score = responseFormatter.toScore(rows.size(), 12, 100);
        response.explanation = rows.isEmpty()
            ? 'No matches observed for "' + request.queryText + '"; coverage is unknown.'
            : explainabilityService.buildSearchExplanation(impactedComponents);
        response.explanation += ' Usage coverage remains unknown; this result does not establish deployment or deletion safety.';
        response.impactedComponents = impactedComponents;
        response.assessmentId = null;
        response.deploymentCautions = explainabilityService.buildImpactRecommendations(summaryResult.impactLevel);
        response.rollbackChecklist = new RollbackChecklistService().buildChecklist(
            new List<AiMetadataCopilotModels.DeploymentFindingRow>()
        );
        response.regressionTestAreas = new RegressionTestRecommendationService().buildImpactAreas(
            request.queryText,
            impactedComponents
        );
        response.interpretation = interpretation;
        response.dependencyGraph = new DependencyGraphService().buildForQuery(
            request.queryText,
            request.queryType,
            2,
            'Both',
            null,
            false
        );
        if (MetadataEvidenceCapture.configured()) {
            response.severity = 'Unknown';
            response.score = null;
            response.explanation = 'Impact uses the same published evidence generation as Search. '
                + 'Relevant coverage remains unknown; this is not an impact-complete or deletion-safe result.';
            response.deploymentCautions = new List<String>{'Review dynamic and unsupported reference coverage before change.'};
        }
        response.explanation += ' Read-only preview; no assessment or evidence reference was saved.';
        return response;
    }

    private static AiMetadataCopilotModels.MetadataSearchResponse emptySearchResponse(String message) {
        return emptySearchResponse(message, null);
    }

    private static AiMetadataCopilotModels.MetadataSearchResponse emptySearchResponse(
        String message,
        AiMetadataCopilotModels.NaturalLanguageInterpretation interpretation
    ) {
        AiMetadataCopilotModels.MetadataSearchResponse empty =
            new AiMetadataCopilotModels.MetadataSearchResponse();
        empty.normalizedQueryType = 'FieldUsage';
        empty.matchedComponents = new List<AiMetadataCopilotModels.MatchedComponent>();
        empty.score = null;
        empty.severity = 'Unknown';
        empty.summary = message;
        empty.explanation = 'Use Direct API Name mode with explicit field or object names for reliable results.';
        empty.recommendations = new List<String>{
            'Use an exact API name ending with __c for custom fields.',
            'Search by Object.Field format (e.g. Account.Industry).',
            'Legacy refresh is paused; stored results are unverified history.'
        };
        empty.sourceTypeCounts = new List<AiMetadataCopilotModels.FilterCount>();
        empty.usageTypeCounts = new List<AiMetadataCopilotModels.FilterCount>();
        empty.indexedCoverage = new List<String>{ 'ApexClass', 'Flow', 'CustomField' };
        empty.interpretation = interpretation;
        return empty;
    }

    private static List<AiMetadataCopilotModels.FilterCount> toFilterCounts(Map<String, Integer> counts) {
        List<AiMetadataCopilotModels.FilterCount> result = new List<AiMetadataCopilotModels.FilterCount>();
        for (String value : counts.keySet()) {
            AiMetadataCopilotModels.FilterCount count = new AiMetadataCopilotModels.FilterCount();
            count.value = value;
            count.label = value;
            count.count = counts.get(value);
            result.add(count);
        }
        return result;
    }

    private static AiMetadataCopilotModels.ImpactAnalysisResponse emptyImpactResponse(String message) {
        return emptyImpactResponse(message, null);
    }

    private static AiMetadataCopilotModels.ImpactAnalysisResponse emptyImpactResponse(
        String message,
        AiMetadataCopilotModels.NaturalLanguageInterpretation interpretation
    ) {
        AiMetadataCopilotModels.ImpactAnalysisResponse empty =
            new AiMetadataCopilotModels.ImpactAnalysisResponse();
        empty.summary = message;
        empty.severity = 'Unknown';
        empty.score = null;
        empty.explanation = 'Use Direct API Name mode with explicit field or object names for reliable results.';
        empty.impactedComponents = new List<AiMetadataCopilotModels.MatchedComponent>();
        empty.deploymentCautions = new List<String>();
        empty.regressionTestAreas = new List<String>();
        empty.interpretation = interpretation;
        return empty;
    }

    public AiMetadataCopilotModels.SecurityAuditResponse runSecurityAudit(
        AiMetadataCopilotModels.SecurityAuditRequest request
    ) {
        if (String.isBlank(request.objectApiName) && String.isBlank(request.fieldApiName)) {
            request = normalizationService.normalizeSecurityRequest(request.userPrompt);
        }

        return new SecurityAuditOrchestrator().runAudit(request);
    }

    public AiMetadataCopilotModels.SecurityAuditResponse runSecurityAuditPreview(String promptText) {
        MetadataEvidenceAuthorization.requireMetadataAction();
        String normalizedPrompt = String.isBlank(promptText) ? null : promptText.trim();
        if (normalizedPrompt != null) guardrailService.validateReadOnlyPrompt(normalizedPrompt);
        AiMetadataCopilotModels.SecurityAuditRequest request =
            normalizationService.normalizeSecurityRequest(normalizedPrompt);
        AiMetadataCopilotModels.SecurityAuditResponse response =
            new SecurityAuditOrchestrator().runAuditPreview(request);
        response.explanation += ' FieldPermissions alone do not prove effective access or compliance. '
            + 'This read-only preview was not saved.';
        response.recommendations.add('Validate effective access, sharing, integrations, and applicable compliance controls separately.');
        return response;
    }

    public AiMetadataCopilotModels.DeploymentCompareResponse compareEnvironments(
        AiMetadataCopilotModels.DeploymentCompareRequest request
    ) {
        return new DeploymentRiskAssessmentService().assess(request);
    }

    public AiMetadataCopilotModels.DocumentationResponse generateDocumentation(
        AiMetadataCopilotModels.DocumentationRequest request
    ) {
        if (request.requestType == 'ReleaseNote') {
            return new ReleaseNoteGenerationService().generateReleaseNote(request);
        }

        return new MetadataDocumentationService().generate(request);
    }

    public AiMetadataCopilotModels.OptimizationScanResponse runOptimizationScan(
        AiMetadataCopilotModels.OptimizationScanRequest request
    ) {
        MetadataEvidenceAuthorization.requireMetadataAction();
        MetadataToolingApiClient client = new MetadataToolingApiClient();
        List<AiMetadataCopilotModels.OptimizationFindingRow> findings = scanOptimizationFindings(client);

        List<String> persistenceWarnings = persistOptimizationFindings(findings);

        AiMetadataCopilotModels.OptimizationScanResponse response =
            new AiMetadataCopilotModels.OptimizationScanResponse();
        response.findings = findings;
        response.persistenceWarnings = persistenceWarnings;
        response.score = responseFormatter.toScore(findings.size(), 10, 100);
        response.severity = responseFormatter.severityFromScore(response.score);
        response.summary = 'Optimization scanner found ' + String.valueOf(findings.size()) + ' issue(s).';
        response.explanation = findings.isEmpty()
            ? 'No grounded optimization findings were detected in this scan.'
            : 'Findings use legacy unverified history and freshly extracted Apex/Flow excerpts.';
        response.explanation += ' Unused candidates are unavailable until relevant verified coverage exists.';
        if(MetadataEvidenceCapture.configured()) response.explanation+=' Other scanner findings use separate fresh extraction and are not published usage evidence.';
        if (!persistenceWarnings.isEmpty()) {
            response.explanation += ' ' + String.join(persistenceWarnings, ' ');
        }
        return response;
    }

    public AiMetadataCopilotModels.OptimizationScanResponse runOptimizationPreview() {
        MetadataEvidenceAuthorization.requireMetadataAction();
        MetadataToolingApiClient client = new MetadataToolingApiClient();
        List<AiMetadataCopilotModels.OptimizationFindingRow> findings = scanOptimizationFindings(client);

        AiMetadataCopilotModels.OptimizationScanResponse response =
            new AiMetadataCopilotModels.OptimizationScanResponse();
        response.findings = findings;
        response.persistenceWarnings = new List<String>();
        response.score = responseFormatter.toScore(findings.size(), 10, 100);
        response.severity = responseFormatter.severityFromScore(response.score);
        response.summary = 'Optimization scanner found ' + String.valueOf(findings.size()) + ' issue(s).';
        response.explanation = findings.isEmpty()
            ? 'No grounded optimization findings were detected in this scan.'
            : 'Findings use legacy unverified history and freshly extracted Apex/Flow excerpts.';
        response.explanation += ' Unused candidates are unavailable until relevant verified coverage exists.';
        if (MetadataEvidenceCapture.configured()) {
            response.explanation += ' Other scanner findings use separate fresh extraction and are not published usage evidence.';
        }
        response.explanation += ' Read-only preview; no optimization findings were saved.';
        return response;
    }

    private List<AiMetadataCopilotModels.OptimizationFindingRow> scanOptimizationFindings(
        MetadataToolingApiClient client
    ) {
        if (String.valueOf((Id)client.readOrganizationId()) != String.valueOf(UserInfo.getOrganizationId())) {
            throw new MetadataEvidenceAuthorization.AccessException('EVIDENCE_SOURCE_ORG_MISMATCH');
        }
        List<MetadataExtractionService.ExtractedMetadataItem> extractedItems =
            new MetadataExtractionService(client).extractAllSupportedMetadata();
        List<AiMetadataCopilotModels.OptimizationFindingRow> findings =
            new List<AiMetadataCopilotModels.OptimizationFindingRow>();
        findings.addAll(new UnusedMetadataScanner().scan());
        findings.addAll(new DuplicateFlowScanner().scan(extractedItems));
        findings.addAll(new TriggerRiskScanner().scan(extractedItems));
        findings.addAll(new HardcodedIdScanner().scan(extractedItems));
        return findings;
    }

    private List<String> persistOptimizationFindings(
        List<AiMetadataCopilotModels.OptimizationFindingRow> findings
    ) {
        List<String> warnings = new List<String>();
        if (findings.isEmpty()) {
            return warnings;
        }
        if (!MetadataEvidenceAuthorization.canReadFields(Schema.sObjectType.Optimization_Finding__c,new List<String>{'Finding_Key__c'})
            || !MetadataEvidenceAuthorization.canCreateFields(Schema.sObjectType.Optimization_Finding__c,
                new List<String>{'Finding_Key__c','Finding_Type__c','Severity__c','Metadata_Key__c','Summary__c','Recommendation__c','Status__c'})) {
            warnings.add('Optimization results were not saved because read/create or field access is unavailable.');
            return warnings;
        }
        Map<String, Optimization_Finding__c> recordsByKey = new Map<String, Optimization_Finding__c>();
        for (AiMetadataCopilotModels.OptimizationFindingRow finding : findings) {
            String fingerprint = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(
                JSON.serialize(new List<String>{finding.findingType, finding.severity, finding.metadataKey,
                    finding.summary, finding.recommendation})
            )));
            String findingKey = 'Optimization:v1:' + fingerprint;
            recordsByKey.put(findingKey, new Optimization_Finding__c(
                Finding_Key__c = findingKey,
                Finding_Type__c = finding.findingType,
                Severity__c = finding.severity,
                Metadata_Key__c = finding.metadataKey,
                Summary__c = finding.summary,
                Recommendation__c = finding.recommendation,
                Status__c = 'Open'
            ));
        }
        Set<String> keys = recordsByKey.keySet();
        for (Optimization_Finding__c existing : [
            SELECT Finding_Key__c FROM Optimization_Finding__c WHERE Finding_Key__c IN :keys WITH USER_MODE
        ]) {
            // Existing findings, including reviewed/closed findings, stay unchanged.
            recordsByKey.remove(existing.Finding_Key__c);
        }
        if (recordsByKey.isEmpty()) {
            return warnings;
        }
        if (!MetadataRetentionService.reserveRecords(recordsByKey.size())) {
            warnings.add('Optimization results were not saved because safe storage headroom is unavailable.');
            return warnings;
        }
        for (Database.SaveResult result : Database.insert(recordsByKey.values(), false, AccessLevel.USER_MODE)) {
            if (!result.isSuccess()) {
                for (Database.Error error : result.getErrors()) {
                    warnings.add('An optimization finding was not saved (' + String.valueOf(error.getStatusCode()) + ').');
                }
            }
        }
        return warnings;
    }

}
