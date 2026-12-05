public with sharing class MetadataAiInsightService {
    private static final String NAMED_CREDENTIAL = 'callout:MetadataAiProvider';
    private static final String DEFAULT_MODEL = 'gemini-3.5-flash-lite';
    private static final String DEFAULT_PROVIDER_FORMAT = 'OpenAICompatible';
    private static final Integer MAX_REQUEST_CHARS = 16000;
    private static final Integer MAX_QUESTION_CHARS = 300;
    private static final Integer MAX_CONTEXT_CHARS = 12000;
    private static final Integer MAX_ANSWER_CHARS = 12000;
    private static final Integer MAX_ITEMS = 25;
    private static final Integer MAX_GRAPH_NODES = 30;
    private static final Integer MAX_GRAPH_EDGES = 40;

    private static final Set<String> ALLOWED_TABS = new Set<String>{'Search', 'Impact', 'Security', 'Optimize'};
    private static final Set<String> ALLOWED_PRESETS = new Set<String>{
        'ExecutiveSummary', 'ChangeRisk', 'RegressionTests', 'SecurityRemediation', 'CustomQuestion'
    };
    private static final Set<String> ALLOWED_FORMATS = new Set<String>{'OpenAICompatible', 'Anthropic'};

    public static String generateInsight(String requestJson) {
        MetadataEvidenceAuthorization.requireMetadataAction();

        if (String.isBlank(requestJson) || requestJson.length() > MAX_REQUEST_CHARS) {
            return serializeError('AI_INVALID_REQUEST', 'AI insight request is missing or exceeds the allowed size.');
        }

        Map<String, Object> input;
        try {
            Object decoded = JSON.deserializeUntyped(requestJson);
            if (!(decoded instanceof Map<String, Object>)) {
                return serializeError('AI_INVALID_REQUEST', 'AI insight request must be a JSON object.');
            }
            input = (Map<String, Object>) decoded;
        } catch (System.JSONException malformed) {
            return serializeError('AI_INVALID_REQUEST', 'AI insight request could not be parsed.');
        }

        for (String key : new List<String>{'tab', 'preset', 'providerFormat', 'model', 'userQuestion', 'targetKind', 'targetName', 'rootKey'}) {
            if (input.containsKey(key) && input.get(key) != null && !(input.get(key) instanceof String)) {
                return serializeError('AI_INVALID_REQUEST', 'AI insight request contains a value with an unsupported type.');
            }
        }

        String tab = trimToNull(stringValue(input.get('tab')));
        String preset = trimToNull(stringValue(input.get('preset')));
        if (preset == null) preset = 'ExecutiveSummary';
        if (!ALLOWED_TABS.contains(tab) || !ALLOWED_PRESETS.contains(preset)) {
            return serializeError('AI_INVALID_REQUEST', 'Unsupported workspace tab or insight preset.');
        }

        String providerFormat = trimToNull(stringValue(input.get('providerFormat')));
        if (providerFormat == null) providerFormat = DEFAULT_PROVIDER_FORMAT;
        if (!ALLOWED_FORMATS.contains(providerFormat)) {
            return serializeError('AI_INVALID_REQUEST', 'Unsupported AI provider format.');
        }

        String model = trimToNull(stringValue(input.get('model')));
        if (model == null) model = DEFAULT_MODEL;
        if (model.length() > 80 || !Pattern.matches('[A-Za-z0-9._:/-]{2,80}', model)) {
            return serializeError('AI_INVALID_REQUEST', 'Invalid AI model identifier.');
        }

        String userQuestion = trimToNull(stringValue(input.get('userQuestion')));
        if (userQuestion != null && userQuestion.length() > MAX_QUESTION_CHARS) {
            return serializeError('AI_INVALID_REQUEST', 'Custom question must be 300 characters or fewer.');
        }
        if (preset == 'CustomQuestion' && userQuestion == null) {
            return serializeError('AI_INVALID_REQUEST', 'Enter a short, read-only question about the metadata evidence.');
        }

        AiGuardrailService guardrails = new AiGuardrailService();
        if (userQuestion != null) {
            guardrails.validateReadOnlyPrompt(userQuestion);
            if (containsLikelyPersonalData(userQuestion)) {
                return serializeError('AI_INVALID_REQUEST', 'Questions containing contact details or record identifiers are not sent to an AI provider. Ask about metadata names only.');
            }
            userQuestion = redactSensitiveText(guardrails, userQuestion);
        }

        Boolean evidenceConfigured = MetadataEvidenceCapture.configured();
        Map<String, Object> grounded = buildGroundedContext(tab, input, guardrails, evidenceConfigured);
        if (grounded.containsKey('errorCode')) {
            return serializeError((String) grounded.get('errorCode'), (String) grounded.get('message'));
        }

        String systemPrompt = buildSystemPrompt();
        String userPrompt = buildUserPrompt(tab, preset, userQuestion, grounded);
        return invokeProvider(providerFormat, model, systemPrompt, userPrompt, (String) grounded.get('groundingSummary'));
    }

    private static Map<String, Object> buildGroundedContext(
        String tab,
        Map<String, Object> input,
        AiGuardrailService guardrails,
        Boolean evidenceConfigured
    ) {
        Map<String, Object> context = new Map<String, Object>{
            'tab' => tab,
            'evidenceConfigured' => evidenceConfigured,
            'rules' => new Map<String, Object>{
                'textMatchAndAmbiguousAreProvisional' => true,
                'dynamicAndUnsupportedCoverageIsUnknown' => true,
                'excludedGoalAndMetricFieldsAreUnknown' => true,
                'impactCompletenessUnusedMetadataComplianceAndDeletionSafetyAreNeverCertified' => true
            }
        };

        if (evidenceConfigured) {
            MetadataUsageEvidence.RunStatus status = MetadataUsageEvidence.status();
            context.put('evidenceStatus', new Map<String, Object>{
                'status' => status.status,
                'paused' => status.paused,
                'currentGenerationId' => status.currentGenerationId,
                'lastVerified' => status.lastVerified
            });
        } else {
            context.put('evidenceStatus', new Map<String, Object>{'status' => 'Unconfigured', 'coverage' => 'Unknown'});
        }

        if (tab == 'Search') return groundSearch(input, context, evidenceConfigured);
        if (tab == 'Impact') return groundImpact(input, context, evidenceConfigured);
        if (tab == 'Security') return groundSecurity(input, context, guardrails);
        return groundOptimize(input, context, guardrails, evidenceConfigured);
    }

    private static Map<String, Object> groundSearch(
        Map<String, Object> input,
        Map<String, Object> context,
        Boolean evidenceConfigured
    ) {
        String targetName = trimToNull(stringValue(input.get('targetName')));
        String requestedKind = trimToNull(stringValue(input.get('targetKind')));
        if (String.isBlank(targetName) || targetName.length() > 255) {
            return failure('AI_TARGET_REQUIRED', 'Run a Search query first so AI insights can be grounded in a metadata target.');
        }

        String kind;
        if (requestedKind == 'Object' || requestedKind == 'ObjectUsage') kind = 'Object';
        else if (requestedKind == 'CustomField' || requestedKind == 'FieldUsage') kind = 'CustomField';
        else return failure('AI_INVALID_REQUEST', 'Choose an object or custom field Search result.');

        if (!isValidTargetName(targetName, kind == 'CustomField', true)) {
            return failure('AI_INVALID_REQUEST', 'The Search target must be an object or field API name.');
        }

        List<Object> references = new List<Object>();
        String resultStatus;
        String coverage = 'Unknown';
        String groundingSummary;
        List<String> warnings = new List<String>();

        if (evidenceConfigured) {
            MetadataEvidenceReader.Result result = MetadataUsageEvidence.whereUsed(kind, targetName, null, MAX_ITEMS, null, null);
            resultStatus = result.status;
            coverage = safeText(result.coverage, 80);
            for (MetadataEvidenceReader.Hit hit : result.rows) {
                if (hit == null || hit.source == null || hit.target == null) continue;
                references.add(new Map<String, Object>{
                    'sourceName' => safeText(hit.source.qualifiedName, 255),
                    'sourceKind' => safeText(hit.source.kind, 80),
                    'targetName' => safeText(hit.target.qualifiedName, 255),
                    'targetKind' => safeText(hit.target.kind, 80),
                    'confidence' => safeText(hit.confidence, 40),
                    'rule' => safeText(hit.rule, 80),
                    'location' => safeText(hit.location, 120)
                });
            }
            groundingSummary = 'Grounded in verified generation ' + safeText(String.valueOf(result.generationId), 40)
                + ' (' + references.size() + ' reference(s) inspected; coverage: ' + safeText(coverage, 80) + ').';
            if (!result.pageComplete) warnings.add('Only the returned evidence page was inspected.');
            if (result.paused == true) warnings.add('Evidence refresh is paused; the published generation is unchanged.');
        } else {
            MetadataSearchService searchService = new MetadataSearchService();
            MetadataSearchService.SearchFilterResult legacy = kind == 'Object'
                ? searchService.searchObjectUsageDetailed(targetName, null, null)
                : searchService.searchFieldUsageDetailed(targetName, null, null);
            resultStatus = String.isBlank(legacy.evidenceStatus) ? 'LegacyUnverified' : legacy.evidenceStatus;
            Integer limitCount = Math.min(MAX_ITEMS, legacy.rows.size());
            for (Integer i = 0; i < limitCount; i++) {
                MetadataSearchService.SearchResultRow row = legacy.rows[i];
                if (row == null) continue;
                references.add(new Map<String, Object>{
                    'sourceName' => safeText(row.sourceMetadataName, 255),
                    'sourceKind' => safeText(row.sourceMetadataType, 80),
                    'targetKey' => safeText(row.targetKey, 255),
                    'usageType' => safeText(row.usageType, 80),
                    'confidence' => safeText(row.confidence, 40)
                });
            }
            warnings.add('Legacy history is unverified; evidence coverage is Unknown.');
            groundingSummary = 'Grounded in legacy unverified history (' + references.size()
                + ' row(s) inspected; coverage is Unknown).';
        }

        context.put('targetKind', kind);
        context.put('targetName', targetName);
        context.put('resultStatus', safeText(resultStatus, 80));
        context.put('coverage', coverage);
        context.put('references', references);
        context.put('warnings', warnings);
        context.put('groundingSummary', groundingSummary);
        return context;
    }

    private static Map<String, Object> groundImpact(
        Map<String, Object> input,
        Map<String, Object> context,
        Boolean evidenceConfigured
    ) {
        String rootKey = trimToNull(stringValue(input.get('rootKey')));
        if (String.isBlank(rootKey)) {
            String targetName = trimToNull(stringValue(input.get('targetName')));
            String requestedKind = trimToNull(stringValue(input.get('targetKind')));
            if (requestedKind != null && !new Set<String>{'Object', 'ObjectUsage', 'CustomField', 'FieldUsage'}.contains(requestedKind)) {
                return failure('AI_INVALID_REQUEST', 'Choose an object or custom field Impact result.');
            }
            String kind = requestedKind == 'Object' || requestedKind == 'ObjectUsage' ? 'Object' : 'CustomField';
            if (!String.isBlank(targetName) && isValidTargetName(targetName, kind == 'CustomField', true)) {
                rootKey = kind + ':' + targetName;
            }
        }

        if (!isValidRootKey(rootKey)) {
            return failure('AI_TARGET_REQUIRED', 'Run an Impact analysis first so AI insights can be grounded in a dependency graph.');
        }

        AiMetadataCopilotModels.DependencyGraphResponse graph = evidenceConfigured
            ? MetadataUsageEvidence.explore(rootKey, 2, 'Both', null, false)
            : new DependencyGraphService().build(rootKey, 2, 'Both', null, false);

        List<Object> nodes = new List<Object>();
        if (graph != null && graph.nodes != null) {
            Integer limitNodes = Math.min(MAX_GRAPH_NODES, graph.nodes.size());
            for (Integer i = 0; i < limitNodes; i++) {
                AiMetadataCopilotModels.DependencyGraphNode node = graph.nodes[i];
                if (node == null) continue;
                nodes.add(new Map<String, Object>{
                    'key' => safeText(node.key, 255),
                    'apiName' => safeText(node.apiName, 255),
                    'type' => safeText(node.metadataType, 80),
                    'category' => safeText(node.category, 80),
                    'depth' => node.depth,
                    'direction' => safeText(node.direction, 40),
                    'confidence' => safeText(node.confidence, 40)
                });
            }
        }

        List<Object> edges = new List<Object>();
        if (graph != null && graph.edges != null) {
            Integer limitEdges = Math.min(MAX_GRAPH_EDGES, graph.edges.size());
            for (Integer i = 0; i < limitEdges; i++) {
                AiMetadataCopilotModels.DependencyGraphEdge edge = graph.edges[i];
                if (edge == null) continue;
                edges.add(new Map<String, Object>{
                    'source' => safeText(edge.sourceKey, 255),
                    'target' => safeText(edge.targetKey, 255),
                    'relationship' => safeText(edge.relationshipType, 80),
                    'direction' => safeText(edge.direction, 40),
                    'confidence' => safeText(edge.confidence, 40)
                });
            }
        }

        List<String> warnings = graph == null || graph.warnings == null
            ? new List<String>()
            : safeTextList(graph.warnings, 8, 200);
        if (!evidenceConfigured) warnings.add('Graph context uses legacy unverified history; coverage is Unknown.');
        context.put('rootKey', rootKey);
        context.put('directDependencyCount', graph == null ? 0 : graph.directDependencyCount);
        context.put('transitiveDependencyCount', graph == null ? 0 : graph.transitiveDependencyCount);
        context.put('graphComplete', graph != null && graph.complete == true);
        context.put('warnings', warnings);
        context.put('nodes', nodes);
        context.put('edges', edges);
        context.put('groundingSummary', 'Grounded in dependency graph for ' + rootKey + ' (' + nodes.size()
            + ' node(s), ' + edges.size() + ' edge(s) inspected; graph completeness: '
            + String.valueOf(graph != null && graph.complete == true) + ').');
        return context;
    }

    private static Map<String, Object> groundSecurity(
        Map<String, Object> input,
        Map<String, Object> context,
        AiGuardrailService guardrails
    ) {
        String targetScope = trimToNull(stringValue(input.get('targetName')));
        if (String.isBlank(targetScope) || targetScope.length() > 255) {
            return failure('AI_TARGET_REQUIRED', 'Run a Security audit first so AI insights can be grounded in a field or object scope.');
        }
        if (!isValidTargetName(targetScope, true, true)) {
            return failure('AI_INVALID_REQUEST', 'Security insights require an object or qualified object.field API name.');
        }

        AiMetadataCopilotModels.SecurityAuditRequest request =
            new MetadataNormalizationService().normalizeSecurityRequest(targetScope);
        if (String.isBlank(request.objectApiName) || request.objectApiName.length() > 255
            || !Pattern.matches('[A-Za-z][A-Za-z0-9_]*', request.objectApiName)) {
            return failure('AI_INVALID_REQUEST', 'The Security target could not be resolved to an object API name.');
        }
        if (!String.isBlank(request.fieldApiName)
            && !Pattern.matches('[A-Za-z][A-Za-z0-9_]*', request.fieldApiName)) {
            return failure('AI_INVALID_REQUEST', 'The Security target could not be resolved to a field API name.');
        }

        SensitiveDataClassificationService classifier = new SensitiveDataClassificationService();
        FieldAccessAuditService fieldAudit = new FieldAccessAuditService();
        PermissionSetExposureService permissionSetService = new PermissionSetExposureService();
        ProfileExposureService profileService = new ProfileExposureService();
        SharingRiskService sharingService = new SharingRiskService();

        List<SensitiveDataClassificationService.SensitiveTarget> targets =
            classifier.getSensitiveTargets(request.objectApiName, request.fieldApiName);
        List<Object> findings = new List<Object>();
        Integer totalFindings = 0;

        for (SensitiveDataClassificationService.SensitiveTarget target : targets) {
            if (String.isBlank(target.fieldApiName)) continue;
            List<FieldPermissions> permissions = fieldAudit.findFieldPermissions(target.objectApiName, target.fieldApiName);
            List<AiMetadataCopilotModels.SecurityFindingRow> rows = new List<AiMetadataCopilotModels.SecurityFindingRow>();
            rows.addAll(permissionSetService.buildPermissionSetFindings(permissions, null, target.sensitivityLevel));
            rows.addAll(profileService.buildProfileFindings(permissions, target.sensitivityLevel));
            rows.addAll(sharingService.buildSharingFindings(
                target.objectApiName, target.fieldApiName, target.sensitivityLevel, permissions.size()
            ));
            totalFindings += rows.size();

            for (AiMetadataCopilotModels.SecurityFindingRow row : rows) {
                if (findings.size() >= MAX_ITEMS) break;
                if (row == null) continue;
                String fieldName = String.isBlank(row.fieldApiName) ? request.fieldApiName : row.fieldApiName.substringAfter('.');
                findings.add(new Map<String, Object>{
                    'findingType' => safeText(row.findingType, 60),
                    'severity' => safeText(row.severity, 30),
                    'objectApiName' => safeText(row.objectApiName, 255),
                    'fieldApiName' => safeText(fieldName, 255),
                    'permissionArtifact' => safeText(redactSensitiveText(guardrails, row.permissionArtifact), 120),
                    'summary' => safeText(redactSensitiveText(guardrails, row.summary), 200)
                });
            }
            if (findings.size() >= MAX_ITEMS) break;
        }

        context.put('scope', targetScope);
        context.put('resolvedObject', request.objectApiName);
        context.put('resolvedField', request.fieldApiName);
        context.put('sensitivityLevels', sensitivityLevels(targets));
        context.put('totalFindings', totalFindings);
        context.put('findings', findings);
        context.put('complianceNote', 'FieldPermissions evidence alone does not certify compliance or sharing safety.');
        context.put('groundingSummary', 'Grounded in a read-only FieldPermissions audit (' + totalFindings
            + ' finding(s), ' + findings.size() + ' inspected; 0 DML).');
        context.put('warnings', new List<String>{'Empty findings do not certify compliance or prove that sharing is safe.'});
        return context;
    }

    private static Map<String, Object> groundOptimize(
        Map<String, Object> input,
        Map<String, Object> context,
        AiGuardrailService guardrails,
        Boolean evidenceConfigured
    ) {
        MetadataHealthService.HealthStatus health = MetadataHealthService.check();
        context.put('health', new Map<String, Object>{
            'isHealthy' => health.isHealthy,
            'indexedItemCount' => health.indexedItemCount,
            'usageRecordCount' => health.usageRecordCount,
            'lastRefreshStatus' => safeText(health.lastSuccessfulRefreshStatus, 80),
            'warnings' => safeTextList(health.warnings, 5, 200)
        });

        MetadataEvidenceReader.Result unused = evidenceConfigured
            ? MetadataUsageEvidence.unusedCandidates()
            : null;
        context.put('unusedCandidatesStatus', unused == null ? 'CoverageUnknown' : safeText(unused.status, 80));
        context.put('unusedCandidatesMessage', unused == null
            ? 'Unused candidates remain unavailable while relevant metadata coverage is Unknown.'
            : safeText(unused.message, 240));

        List<Object> findings = new List<Object>();
        Object rawSummary = input.get('optimizeSummary');
        if (rawSummary != null && !(rawSummary instanceof List<Object>)) {
            return failure('AI_INVALID_REQUEST', 'Optimization findings must be a list of bounded summary records.');
        }
        if (rawSummary instanceof List<Object>) {
            List<Object> rawRows = (List<Object>) rawSummary;
            Integer limitRows = Math.min(MAX_ITEMS, rawRows.size());
            for (Integer i = 0; i < limitRows; i++) {
                if (!(rawRows[i] instanceof Map<String, Object>)) continue;
                Map<String, Object> row = (Map<String, Object>) rawRows[i];
                String metadataKey = safeMetadataKey(stringValue(row.get('metadataKey')));
                String findingType = safeIdentifier(stringValue(row.get('findingType')), 60);
                String severity = safeIdentifier(stringValue(row.get('severity')), 30);
                String summary = safeText(redactSensitiveText(guardrails, stringValue(row.get('summary'))), 200);
                if (containsSourceOrPayloadText(summary) || containsLikelyPersonalData(summary)
                    || containsSensitiveMetadataName(metadataKey)) continue;
                findings.add(new Map<String, Object>{
                    'findingType' => findingType,
                    'severity' => severity,
                    'metadataKey' => metadataKey,
                    'summary' => summary
                });
            }
            if (rawRows.size() > MAX_ITEMS) context.put('optimizationFindingsTruncated', true);
        }

        context.put('findings', findings);
        context.put('groundingSummary', 'Grounded in optimization findings (' + findings.size()
            + ' sanitized finding(s) inspected) and org evidence health; unused candidates remain CoverageUnknown.');
        context.put('warnings', new List<String>{'Unused metadata cannot be declared safe to delete while relevant coverage is Unknown.'});
        return context;
    }

    private static String buildSystemPrompt() {
        return 'You are a Salesforce Health Cloud metadata and release-risk advisor. Answer only from the supplied evidence.\n'
            + 'TextMatch and Ambiguous evidence are provisional and never confirmed structural dependencies.\n'
            + 'Coverage for dynamic Apex, unsupported metadata types, and Goal.OrigGoalId__c and Metric.OrigMetricId__c is Unknown.\n'
            + 'Never certify impact completeness, unused metadata, compliance, or deletion safety.\n'
            + 'FieldPermissions evidence alone is not a compliance certification. Do not invent names or permissions.\n'
            + 'The input contains metadata evidence only. Never infer or request patient records, PHI, source bodies, Flow XML, or stored payloads.\n'
            + 'Be concise, separate observations from recommendations, and state uncertainty plainly.';
    }

    private static String buildUserPrompt(String tab, String preset, String userQuestion, Map<String, Object> grounded) {
        String task;
        if (preset == 'ChangeRisk') {
            task = 'Analyze change risk. Separate confirmed structural evidence from provisional references and list concrete review steps.';
        } else if (preset == 'RegressionTests') {
            task = 'Create a prioritized regression-test checklist and rollback review grounded only in the observed metadata.';
        } else if (preset == 'SecurityRemediation') {
            task = 'Explain the observed exposure and propose least-privilege remediation. Do not certify compliance.';
        } else if (preset == 'CustomQuestion') {
            task = 'Answer this read-only question using only the grounded metadata evidence: ' + userQuestion;
        } else {
            task = 'Provide an executive summary with business impact, technical risk, evidence limits, and three next steps.';
        }

        String contextJson = boundedContextJson(grounded);
        String prompt = 'Workspace tab: ' + tab + '\nTask: ' + task;
        if (preset != 'CustomQuestion' && !String.isBlank(userQuestion)) {
            prompt += '\nAdditional focus: ' + userQuestion;
        }
        return prompt + '\n\nBounded Salesforce metadata evidence (it may be truncated):\n' + contextJson;
    }

    @TestVisible
    private static String boundedContextJson(Map<String, Object> grounded) {
        Map<String, Object> bounded = new Map<String, Object>();
        bounded.putAll(grounded);
        for (String listKey : new List<String>{'edges', 'nodes', 'references', 'findings'}) {
            if (grounded.get(listKey) instanceof List<Object>) {
                List<Object> values = new List<Object>();
                values.addAll((List<Object>) grounded.get(listKey));
                bounded.put(listKey, values);
            }
        }
        bounded.put('contextTruncated', false);
        String contextJson = JSON.serialize(bounded);

        for (String listKey : new List<String>{'edges', 'nodes', 'references', 'findings'}) {
            if (!(bounded.get(listKey) instanceof List<Object>)) continue;
            List<Object> values = (List<Object>) bounded.get(listKey);
            while (contextJson.length() > MAX_CONTEXT_CHARS && !values.isEmpty()) {
                values.remove(values.size() - 1);
                bounded.put('contextTruncated', true);
                contextJson = JSON.serialize(bounded);
            }
            if (contextJson.length() <= MAX_CONTEXT_CHARS) break;
        }

        if (contextJson.length() > MAX_CONTEXT_CHARS) {
            Map<String, Object> compact = new Map<String, Object>{
                'tab' => grounded.get('tab'),
                'evidenceStatus' => grounded.get('evidenceStatus'),
                'rules' => grounded.get('rules'),
                'contextTruncated' => true,
                'notice' => 'Evidence was shortened to fit the request limit.'
            };
            return JSON.serialize(compact);
        }
        return contextJson;
    }

    private static String invokeProvider(
        String providerFormat,
        String model,
        String systemPrompt,
        String userPrompt,
        String groundingSummary
    ) {
        HttpRequest request = new HttpRequest();
        request.setMethod('POST');
        request.setHeader('Content-Type', 'application/json');
        request.setTimeout(30000);

        if (providerFormat == 'Anthropic') {
            request.setEndpoint(NAMED_CREDENTIAL + '/v1/messages');
            request.setHeader('anthropic-version', '2023-06-01');
            request.setBody(JSON.serialize(new Map<String, Object>{
                'model' => model,
                'max_tokens' => 700,
                'temperature' => 0.2,
                'system' => systemPrompt,
                'messages' => new List<Object>{new Map<String, Object>{'role' => 'user', 'content' => userPrompt}}
            }));
        } else {
            request.setEndpoint(NAMED_CREDENTIAL + '/chat/completions');
            request.setBody(JSON.serialize(new Map<String, Object>{
                'model' => model,
                'temperature' => 0.2,
                'max_tokens' => 700,
                'messages' => new List<Object>{
                    new Map<String, Object>{'role' => 'system', 'content' => systemPrompt},
                    new Map<String, Object>{'role' => 'user', 'content' => userPrompt}
                }
            }));
        }

        HttpResponse response;
        try {
            response = new Http().send(request);
        } catch (System.CalloutException unavailable) {
            return serializeError('AI_PROVIDER_UNAVAILABLE',
                'Live AI is not configured or reachable. Configure MetadataAiProvider, or use a grounded brief with Claude Web or ChatGPT Web.');
        }

        if (response == null) return serializeError('AI_INVALID_RESPONSE', 'The AI provider returned an empty response.');
        Integer statusCode = response.getStatusCode();
        if (statusCode < 200 || statusCode >= 300) {
            return serializeError('AI_HTTP_' + String.valueOf(statusCode),
                'The AI provider returned HTTP ' + String.valueOf(statusCode) + '. Check the provider setup, quota, and model.');
        }

        String answer = extractAnswer(providerFormat, response.getBody());
        if (String.isBlank(answer)) {
            return serializeError('AI_INVALID_RESPONSE', 'The AI provider response did not contain readable text.');
        }

        return JSON.serialize(new Map<String, Object>{
            'available' => true,
            'providerFormat' => providerFormat,
            'model' => model,
            'answer' => safeAnswer(answer, MAX_ANSWER_CHARS),
            'groundingSummary' => safeText(groundingSummary, 500),
            'warnings' => new List<String>{
                'Advisory only. TextMatch and Ambiguous evidence remain provisional; relevant coverage remains Unknown; this does not certify impact completeness, compliance, or deletion safety.'
            },
            'errorCode' => null
        });
    }

    private static String extractAnswer(String providerFormat, String responseBody) {
        if (String.isBlank(responseBody) || responseBody.length() > 100000) return null;
        try {
            Object decoded = JSON.deserializeUntyped(responseBody);
            if (!(decoded instanceof Map<String, Object>)) return null;
            Map<String, Object> payload = (Map<String, Object>) decoded;

            if (providerFormat == 'Anthropic') {
                if (!(payload.get('content') instanceof List<Object>)) return null;
                List<String> parts = new List<String>();
                for (Object item : (List<Object>) payload.get('content')) {
                    if (!(item instanceof Map<String, Object>)) continue;
                    Object part = ((Map<String, Object>) item).get('text');
                    if (part instanceof String && !String.isBlank((String) part)) parts.add((String) part);
                }
                return parts.isEmpty() ? null : String.join(parts, '\n');
            }

            if (!(payload.get('choices') instanceof List<Object>)) return null;
            List<Object> choices = (List<Object>) payload.get('choices');
            if (choices.isEmpty() || !(choices[0] instanceof Map<String, Object>)) return null;
            Object message = ((Map<String, Object>) choices[0]).get('message');
            if (!(message instanceof Map<String, Object>)) return null;
            Object content = ((Map<String, Object>) message).get('content');
            return content instanceof String ? (String) content : null;
        } catch (System.JSONException malformed) {
            return null;
        }
    }

    private static Boolean isValidRootKey(String rootKey) {
        if (String.isBlank(rootKey) || rootKey.length() > 255 || !rootKey.contains(':')) return false;
        String kind = rootKey.substringBefore(':');
        String name = rootKey.substringAfter(':');
        if (kind == 'Object') return isValidTargetName(name, false, false);
        if (kind == 'CustomField') return isValidTargetName(name, true, false);
        return false;
    }

    private static Boolean isValidTargetName(String value, Boolean fieldAllowed, Boolean simpleAllowed) {
        if (String.isBlank(value) || value.length() > 255) return false;
        if (fieldAllowed && simpleAllowed) {
            return Pattern.matches('[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)?', value);
        }
        if (fieldAllowed) return Pattern.matches('[A-Za-z][A-Za-z0-9_]*\\.[A-Za-z][A-Za-z0-9_]*', value);
        return Pattern.matches('[A-Za-z][A-Za-z0-9_]*', value);
    }

    private static Boolean containsLikelyPersonalData(String value) {
        if (String.isBlank(value)) return false;
        List<String> patterns = new List<String>{
            '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}',
            '\\b[0-9]{3}-[0-9]{2}-[0-9]{4}\\b',
            '\\+?[0-9][0-9 ()\\-\\.]{5,}[0-9]'
        };
        for (String expression : patterns) {
            if (Pattern.compile(expression).matcher(value).find()) return true;
        }
        return false;
    }

    private static Boolean containsSourceOrPayloadText(String value) {
        if (String.isBlank(value)) return false;
        String lowered = value.toLowerCase();
        for (String marker : new List<String>{
            '<?xml', '<flow', 'public class ', 'private class ', 'trigger ', 'system.debug', '@istest',
            'continuation__c', 'worker_token__c', 'payload__c', 'metadata body', 'apex body'
        }) {
            if (lowered.contains(marker)) return true;
        }
        return false;
    }

    private static Boolean containsSensitiveMetadataName(String value) {
        if (String.isBlank(value)) return false;
        String lowered = value.toLowerCase();
        return lowered.contains('continuation__c') || lowered.contains('worker_token__c') || lowered.contains('payload__c');
    }

    private static String safeMetadataKey(String value) {
        String clean = safeText(value, 120);
        if (String.isBlank(clean) || !Pattern.matches('[A-Za-z][A-Za-z0-9_]*:[A-Za-z][A-Za-z0-9_.]*', clean)) return '';
        return clean;
    }

    private static String safeIdentifier(String value, Integer maxLength) {
        String clean = safeText(value, maxLength);
        return Pattern.matches('[A-Za-z][A-Za-z0-9_]*', clean) ? clean : '';
    }

    private static List<String> sensitivityLevels(List<SensitiveDataClassificationService.SensitiveTarget> targets) {
        List<String> values = new List<String>();
        for (SensitiveDataClassificationService.SensitiveTarget target : targets) {
            if (target != null && !String.isBlank(target.sensitivityLevel) && values.size() < 10) {
                String value = safeIdentifier(target.sensitivityLevel, 30);
                if (!String.isBlank(value) && !values.contains(value)) values.add(value);
            }
        }
        return values;
    }

    private static List<String> safeTextList(List<String> values, Integer maxItems, Integer maxLength) {
        List<String> result = new List<String>();
        if (values == null) return result;
        for (String value : values) {
            if (result.size() >= maxItems) break;
            String clean = safeText(value, maxLength);
            if (!String.isBlank(clean)) result.add(clean);
        }
        return result;
    }

    private static Map<String, Object> failure(String errorCode, String message) {
        return new Map<String, Object>{'errorCode' => errorCode, 'message' => message};
    }

    private static String serializeError(String errorCode, String message) {
        return JSON.serialize(new Map<String, Object>{
            'available' => false,
            'errorCode' => errorCode,
            'message' => message,
            'warnings' => new List<String>()
        });
    }

    private static String stringValue(Object value) {
        return value instanceof String ? (String) value : null;
    }

    private static String trimToNull(String value) {
        return String.isBlank(value) ? null : value.trim();
    }

    private static String safeText(String value, Integer maxLength) {
        if (String.isBlank(value)) return '';
        String clean = value.replace('\r', ' ').replace('\n', ' ').replace('\t', ' ').trim();
        return clean.length() <= maxLength ? clean : clean.substring(0, maxLength);
    }

    private static String safeAnswer(String value, Integer maxLength) {
        if (String.isBlank(value)) return '';
        String clean = value.replace('\r\n', '\n').replace('\r', '\n').replace('\t', ' ').trim();
        return clean.length() <= maxLength ? clean : clean.substring(0, maxLength);
    }

    private static String redactSensitiveText(AiGuardrailService guardrails, String value) {
        if (String.isBlank(value)) return value;
        String redacted = guardrails.redactSensitiveWording(value);
        redacted = redacted.replaceAll('(?i)patient\\s+value', 'patient field');
        redacted = redacted.replaceAll('(?i)claim\\s+amount\\s+value', 'claim field');
        return redacted;
    }
}
