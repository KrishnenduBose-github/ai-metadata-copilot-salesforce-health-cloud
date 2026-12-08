import { LightningElement } from 'lwc';
import isMetadataAdmin from '@salesforce/customPermission/Metadata_Copilot_Administrator';
import getEvidenceStatus from '@salesforce/apex/AiMetadataCopilotController.getEvidenceStatus';
import getEvidenceHistory from '@salesforce/apex/AiMetadataCopilotController.getEvidenceHistory';
import searchMetadataSelected from '@salesforce/apex/AiMetadataCopilotController.searchMetadataSelected';
import analyzeImpactPreview from '@salesforce/apex/AiMetadataCopilotController.analyzeImpactPreview';
import { readSelectionResult } from 'c/metadataSelectionWire';
import cancelRefreshPreparation from '@salesforce/apex/AiMetadataCopilotController.cancelRefreshPreparation';
import refreshMetadataIndex from '@salesforce/apex/AiMetadataCopilotController.refreshMetadataIndex';
import searchMetadata from '@salesforce/apex/AiMetadataCopilotController.searchMetadata';
import searchMetadataDirect from '@salesforce/apex/AiMetadataCopilotController.searchMetadataDirect';
import searchMetadataDirectFiltered from '@salesforce/apex/AiMetadataCopilotController.searchMetadataDirectFiltered';
import getEvidenceSearchPage from '@salesforce/apex/AiMetadataCopilotController.getEvidenceSearchPage';
import getDependencyGraph from '@salesforce/apex/AiMetadataCopilotController.getDependencyGraph';
import runSecurityAuditPreview from '@salesforce/apex/AiMetadataCopilotController.runSecurityAuditPreview';
import compareSnapshotsPreview from '@salesforce/apex/AiMetadataCopilotController.compareSnapshotsPreview';
import getDeploymentWorkspaceState from '@salesforce/apex/AiMetadataCopilotController.getDeploymentWorkspaceState';
import requestDeploymentCaptureV1 from '@salesforce/apex/AiMetadataCopilotController.requestDeploymentCaptureV1';
import getDeploymentCaptureStatusV1 from '@salesforce/apex/AiMetadataCopilotController.getDeploymentCaptureStatusV1';
import restartDeploymentCaptureV1 from '@salesforce/apex/AiMetadataCopilotController.restartDeploymentCaptureV1';
import runOptimizationPreview from '@salesforce/apex/AiMetadataCopilotController.runOptimizationPreview';
import checkHealth from '@salesforce/apex/AiMetadataCopilotController.checkHealth';

export default class AiMetadataCopilotWorkspace extends LightningElement {
    activeTab = 'home';
    isLoading = false;
    errorMessage = '';

    searchMode = 'picker';
    impactMode = 'picker';
    searchPrompt = '';
    impactPrompt = '';
    searchQueryText = '';
    searchQueryType = 'FieldUsage';
    searchSourceMetadataTypes = [];
    searchUsageTypes = [];
    impactQueryText = '';
    impactQueryType = 'FieldUsage';
    impactDepth = '2';
    impactDirection = 'Both';
    impactMetadataTypes = [];
    hideLowConfidence = false;
    selectedGraphNode;
    securityPrompt = '';
    safetyFilter = true;
    sourceEnvironment = 'Current Sandbox';
    targetEnvironment = 'Previous Snapshot';
    baselineLabel = 'Release Baseline';
    currentSnapshotLabel = 'Current State';
    selectedBaselineKey = '';
    selectedTargetKey = '';

    searchResponse;
    searchResultScope;
    searchRequestId = 0;
    loadingSearchPage = false;
    get hasMoreSearchResults() { return Boolean(this.searchResponse?.nextCursor); }
    async handleLoadMoreSearch(event) {
        if (this.loadingSearchPage || !this.hasMoreSearchResults || !this.searchResultScope) return;
        const table = this.template.querySelector('lightning-datatable');
        const requestId = this.searchRequestId;
        this.loadingSearchPage = true; if (table) table.isLoading = true;
        try {
            const page = await getEvidenceSearchPage({ ...this.searchResultScope, cursor: this.searchResponse.nextCursor });
            if (requestId !== this.searchRequestId) return;
            if (page.evidenceStatus !== 'VerifiedEvidence') { this.searchResponse = page; return; }
            if (page.evidenceGenerationId !== this.searchResponse.evidenceGenerationId) throw new Error('Evidence generation changed; run a fresh search.');
            const rows = new Map(this.searchResponse.matchedComponents.map(row => [row.rowKey, row]));
            for (const row of page.matchedComponents) rows.set(row.rowKey, row);
            this.searchResponse = { ...this.searchResponse, ...page, nextCursor: page.nextCursor, matchedComponents: [...rows.values()] };
        } catch (error) { if (requestId === this.searchRequestId) this.errorMessage = this.reduceError(error); }
        finally { if (requestId === this.searchRequestId) { this.loadingSearchPage = false; if (table) table.isLoading = false; } }
    }
    impactResponse;
    securityResponse;
    deploymentResponse;
    captureReceipt;
    captureTimer;
    captureRequestId = 0;
    pendingCapture;
    capturePollFailures = 0;
    optimizationResponse;
    healthStatus;
    refreshResult;
    deploymentState;

    queryTypeOptions = [
        { label: 'Field Usage', value: 'FieldUsage' },
        { label: 'Object Usage', value: 'ObjectUsage' }
    ];

    modeOptions = [
        { label: 'Pick metadata', value: 'picker' },
        { label: 'API name', value: 'simple' },
        { label: 'Ask a question', value: 'natural' }
    ];

    searchColumns = [
        { label: 'Source Name', fieldName: 'metadataName' },
        { label: 'Metadata Type', fieldName: 'metadataType' },
        { label: 'Usage Type', fieldName: 'usageType' },
        { label: 'Target', fieldName: 'metadataKey' },
        { label: 'Evidence confidence', fieldName: 'confidence' },
        { label: 'Context', fieldName: 'context' }
    ];

    securityColumns = [
        { label: 'Finding Type', fieldName: 'findingType' },
        { label: 'Severity', fieldName: 'severity' },
        { label: 'Object', fieldName: 'objectApiName' },
        { label: 'Field', fieldName: 'fieldApiName' },
        { label: 'Permission', fieldName: 'permissionArtifact' },
        { label: 'Summary', fieldName: 'summary' }
    ];

    deploymentColumns = [
        { label: 'Finding Type', fieldName: 'findingType' },
        { label: 'Severity', fieldName: 'severity' },
        { label: 'Component', fieldName: 'componentName' },
        { label: 'Summary', fieldName: 'summary' },
        { label: 'Recommendation', fieldName: 'recommendation' }
    ];

    optimizationColumns = [
        { label: 'Finding Type', fieldName: 'findingType' },
        { label: 'Severity', fieldName: 'severity' },
        { label: 'Metadata Key', fieldName: 'metadataKey' },
        { label: 'Summary', fieldName: 'summary' }
    ];

    indexedMetadataTypes = [
        { label: 'Apex', value: 'ApexClass' },
        { label: 'Flow', value: 'Flow' },
        { label: 'Custom Field', value: 'CustomField' }
    ];

    indexedUsageTypes = [
        { label: 'Uses Field', value: 'UsesField' },
        { label: 'Uses Object', value: 'UsesObject' },
        { label: 'Invokes Flow', value: 'InvokesFlow' },
        { label: 'Has Permission', value: 'HasPermission' }
    ];

    impactDepthOptions = [
        { label: '1 level', value: '1' },
        { label: '2 levels', value: '2' },
        { label: '3 levels', value: '3' }
    ];

    impactDirectionOptions = [
        { label: 'Both directions', value: 'Both' },
        { label: 'Referenced by', value: 'ReferencedBy' },
        { label: 'Depends on', value: 'DependsOn' }
    ];

    get hasSearchResults() {
        return this.searchResponse && this.searchResponse.matchedComponents && this.searchResponse.matchedComponents.length > 0;
    }

    get searchInterpretation() {
        return this.searchResponse && this.searchResponse.interpretation;
    }

    get impactInterpretation() {
        return this.impactResponse && this.impactResponse.interpretation;
    }

    get searchInterpretationText() {
        const interpretation = this.searchInterpretation;
        if (!interpretation) return '';
        if (interpretation.targetApiName) {
            return `Searching ${interpretation.queryType || 'metadata'} for ${interpretation.targetApiName} (${interpretation.resolutionMethod || 'catalog'}).`;
        }
        return interpretation.reason || 'No metadata target was resolved.';
    }

    get impactInterpretationText() {
        const interpretation = this.impactInterpretation;
        if (!interpretation) return '';
        if (interpretation.targetApiName) {
            return `Analyzing ${interpretation.queryType || 'metadata'} for ${interpretation.targetApiName} (${interpretation.resolutionMethod || 'catalog'}).`;
        }
        return interpretation.reason || 'No metadata target was resolved.';
    }

    get hasImpactResults() {
        return this.impactResponse && this.impactResponse.impactedComponents && this.impactResponse.impactedComponents.length > 0;
    }

    get searchSourceFilterOptions() {
        return this.withCounts(this.indexedMetadataTypes, this.searchResponse && this.searchResponse.sourceTypeCounts);
    }

    get searchUsageFilterOptions() {
        return this.withCounts(this.indexedUsageTypes, this.searchResponse && this.searchResponse.usageTypeCounts);
    }

    get indexedCoverageText() {
        return this.searchResponse && this.searchResponse.indexedCoverage
            ? this.searchResponse.indexedCoverage.join(', ')
            : 'ApexClass, Flow, CustomField';
    }

    get impactGraph() {
        return this.impactResponse && this.impactResponse.dependencyGraph;
    }

    get hasImpactGraph() {
        return Boolean(this.impactGraph && this.impactGraph.nodes && this.impactGraph.nodes.length > 0);
    }

    get hasImpactGuidance() {
        const response = this.impactResponse;
        return Boolean(response && (
            response.deploymentCautions?.length || response.rollbackChecklist?.length || response.regressionTestAreas?.length
        ));
    }

    get graphLevels() {
        if (!this.hasImpactGraph) return [];
        const levels = [];
        const maxDepth = this.impactGraph.maxDepth || 0;
        for (let depth = 0; depth <= maxDepth; depth += 1) {
            const nodes = this.impactGraph.nodes.filter((node) => node.depth === depth);
            if (nodes.length) levels.push({ depth, label: depth === 0 ? 'Selected metadata' : `Dependency level ${depth}`, nodes });
        }
        return levels;
    }

    get graphEdges() {
        if (!this.hasImpactGraph || !this.impactGraph.edges) return [];
        const labelByKey = new Map(this.impactGraph.nodes.map((node) => [node.key, node.label]));
        return this.impactGraph.edges.map((edge) => ({
            ...edge,
            sourceLabel: labelByKey.get(edge.sourceKey) || edge.sourceKey,
            targetLabel: labelByKey.get(edge.targetKey) || edge.targetKey
        }));
    }

    get hasSelectedGraphNode() {
        return Boolean(this.selectedGraphNode);
    }

    get selectedGraphNodeDirection() {
        return this.selectedGraphNode ? this.selectedGraphNode.direction : '';
    }

    get hasSecurityResults() {
        return this.securityResponse && this.securityResponse.findings && this.securityResponse.findings.length > 0;
    }

    get hasDeploymentResults() {
        return this.deploymentResponse && this.deploymentResponse.findings && this.deploymentResponse.findings.length > 0;
    }

    get hasPartialDeploymentCoverage() {
        return this.deploymentResponse?.comparisonReady === true && this.deploymentResponse?.coverageComplete === false;
    }

    get hasAccessRestrictedDeploymentCoverage() {
        return this.deploymentResponse?.blockerCodes?.includes('SNAPSHOT_ACCESS_RESTRICTED') === true;
    }

    get hasDeploymentComparison() {
        return this.deploymentResponse?.comparisonReady === true;
    }

    get deploymentCoverageWarningCode() {
        return this.deploymentResponse?.blockerCodes?.includes('SNAPSHOT_RESTRICTED_COVERAGE')
            ? 'SNAPSHOT_RESTRICTED_COVERAGE'
            : 'SNAPSHOT_UNKNOWN_COVERAGE';
    }

    get hasDeploymentRollbackChecklist() {
        return Boolean(this.deploymentResponse?.rollbackChecklist?.length);
    }

    get hasDeploymentTestChecklist() {
        return Boolean(this.deploymentResponse?.testChecklist?.length);
    }

    get deploymentSnapshots() {
        return this.deploymentState && this.deploymentState.snapshots
            ? this.deploymentState.snapshots
            : [];
    }

    get deploymentSnapshotOptions() {
        return this.deploymentSnapshots.map((snapshot) => ({
            label: `${snapshot.label} | ${snapshot.componentCount == null ? 'Verified metadata' : snapshot.componentCount + ' items'} | ${this.formatDate(snapshot.capturedOn)}`,
            value: snapshot.snapshotKey
        }));
    }

    get hasDeploymentSnapshots() {
        return this.deploymentSnapshots.length > 0;
    }

    get hasDeploymentPair() {
        return Boolean(this.selectedBaselineKey && this.selectedTargetKey);
    }

    get deploymentStateMessage() {
        if (!this.deploymentState) return 'Loading release snapshots...';
        const message = this.deploymentState.setupMessage || '';
        return this.deploymentState.lastVerifiedAt ? `${message} Last verified: ${this.formatDate(this.deploymentState.lastVerifiedAt)}.` : message;
    }

    get hasOptimizationResults() {
        return this.optimizationResponse && this.optimizationResponse.findings && this.optimizationResponse.findings.length > 0;
    }

    get healthSummary() {
        if (!this.healthStatus) return 'Loading...';
        return `Items: ${this.healthIndexedCount} | Relationships: ${this.healthRelationshipCount} | Snapshots: ${this.healthSnapshotCount}`;
    }
    get healthIndexedCount() { return this.healthStatus?.indexedItemCount ?? 'Unknown'; }
    get healthRelationshipCount() { return this.healthStatus?.usageRecordCount ?? 'Unknown'; }
    get healthSnapshotCount() { return this.healthStatus?.snapshotCount ?? 'Unknown'; }

    get refreshStatusClass() {
        if (!this.refreshResult) return 'alert alert-success';
        return this.refreshResult.status === 'Success' ? 'alert alert-success' : 'alert alert-warn';
    }

    get refreshSummary() {
        if (!this.refreshResult) return '';
        const status = this.refreshResult.status || 'Unavailable';
        return `${status}: evidence becomes available only after verification and publication. Check diagnostics for the latest run.`;
    }

    get refreshWarning() {
        return this.refreshResult && this.refreshResult.warningSummary ? this.refreshResult.warningSummary : '';
    }

    get isSearchSimple() { return this.searchMode === 'simple'; }
    get searchEmptyMessage() {
        if (this.searchResponse?.evidenceStatus) {
            return this.searchResponse.evidenceStatus === 'VerifiedEvidence'
                ? 'No matches observed on this page. Relevant relationship coverage remains unknown.'
                : this.searchResponse.summary;
        }
        return 'No references were returned for this query. Historical coverage is unverified; this does not establish absence of usage.';
    }
    get isImpactSimple() { return this.impactMode === 'simple'; }

    connectedCallback() { this.loadHealthStatus(); this.loadEvidenceStatus(); }
    disconnectedCallback() { clearTimeout(this.evidenceTimer); this.stopCapturePolling(); this.statusRequestId++; this.healthRequestId++; this.deploymentRequestId++; this.searchRequestId++; }
    renderedCallback() {
        if (!this.focusAfterRender) return;
        const target = this.template.querySelector(this.focusAfterRender);
        if (target) { target.focus(); this.focusAfterRender = null; }
    }

    searchTarget;
    completedSearchTarget;
    impactTarget;
    searchPickerDraft;
    impactPickerDraft;
    evidenceTimer;
    evidencePollFailures = 0;
    evidenceState;
    evidenceHistory = [];
    statusRequestId = 0;
    healthRequestId = 0;
    deploymentRequestId = 0;
    deploymentLoading = false;
    statusLoading = true;
    busyFeature;
    focusAfterRender;
    tasks = [
        { value: 'search', number: '01', title: 'Find references', description: 'Choose an object or field and see where it is referenced.', icon: 'utility:search' },
        { value: 'impact', number: '02', title: 'Explore impact', description: 'Follow connected metadata before planning a change.', icon: 'utility:hierarchy' },
        { value: 'security', number: '03', title: 'Check field exposure', description: 'Review field access and the scope of security findings.', icon: 'utility:shield' },
        { value: 'deployment', number: '04', title: 'Compare snapshots', description: 'Choose a baseline and review changes for a release.', icon: 'utility:compare' },
        { value: 'optimization', number: '05', title: 'Review optimization', description: 'Inspect code and automation findings with their limitations.', icon: 'utility:settings' },
        { value: 'admin', number: '06', title: 'Evidence diagnostics', description: 'Understand availability, verification and refresh status.', icon: 'utility:info' }
    ];
    get isSearchTab() { return this.activeTab === 'search'; }
    get isImpactTab() { return this.activeTab === 'impact'; }
    get isSearchPicker() { return this.searchMode === 'picker'; }
    get isImpactPicker() { return this.impactMode === 'picker'; }
    get isSearchNatural() { return this.searchMode === 'natural'; }
    get isImpactNatural() { return this.impactMode === 'natural'; }
    get searchPickerDisabled() { return this.isLoading || !this.searchTarget; }
    get impactPickerDisabled() { return this.isLoading || !this.impactTarget; }
    get canRequestRefresh() { return Boolean(isMetadataAdmin && this.evidenceState && this.evidenceState.paused === false && !this.evidenceState.runId && !this.evidenceState.preparing && this.evidenceState.status !== 'Restricted'); }
    get refreshDisabled() { return this.isLoading || !this.canRequestRefresh; }
    get isAdministrator() { return Boolean(isMetadataAdmin); }
    get hasActiveEvidenceRun() { return Boolean(this.evidenceState?.runId); }
    get isPreparingRefresh() { return Boolean(this.evidenceState?.preparing); }
    get canCancelPreparation() { return Boolean(isMetadataAdmin && this.isPreparingRefresh); }
    get preparationTitle() {
        return { Cleanup: 'Preparing storage', Planning: 'Planning refresh', WaitingForStorage: 'Waiting for storage measurement' }[this.evidenceState?.preparationStage] || 'Refresh preparation';
    }
    get preparationMessage() { return this.evidenceState?.preparationMessage || ''; }
    get preparationNextCheck() { return this.evidenceState?.nextCheckAt ? 'Next storage check: ' + this.formatDate(this.evidenceState.nextCheckAt) : ''; }
    get preparationCapacity() {
        return this.evidenceState?.requiredKb == null ? '' : `${this.evidenceState.requiredKb} KB required including reserve; ${this.evidenceState.availableKb} KB available before reserve.`;
    }
    get evidenceTitle() {
        if (this.statusLoading) return 'Checking evidence availability...';
        if (!this.evidenceState) return 'Evidence status unavailable';
        if (this.evidenceState.paused) return 'Evidence refresh is paused';
        return this.hasCompatibleEvidence ? 'Verified evidence is available' : 'Verified evidence is not available yet';
    }
    get hasCompatibleEvidence() { return Boolean(this.evidenceState?.currentGenerationId && this.healthStatus?.lastSuccessfulRefreshStatus === 'Published'); }
    get evidenceDescription() {
        if (this.statusLoading) return 'Checking status only. No capture or scan is started.';
        if (!this.evidenceState) return 'Check diagnostics or contact a metadata administrator. Availability could not be established.';
        if (this.evidenceState.preparing) return this.preparationMessage;
        if (this.evidenceState.runId) return 'A refresh is in progress. New evidence appears only after verification and publication.';
        return this.hasCompatibleEvidence
            ? 'Use the last compatible verified generation. Relevant relationship coverage remains unknown.'
            : 'Metadata selection needs a published generation. Review diagnostics with a metadata administrator; no legacy catalog is substituted.';
    }
    get evidenceVerifiedLabel() { return this.evidenceState?.lastVerified ? this.formatDate(this.evidenceState.lastVerified) : 'Not available'; }
    get busyMessage() { return 'Working in ' + (this.tasks.find(task => task.value === this.busyFeature)?.title || 'your workspace') + '. You can continue navigating.'; }
    get canExploreSearchTarget() { return this.searchResponse?.evidenceStatus === 'VerifiedEvidence' && Boolean(this.searchResultScope?.alias); }
    get searchTargetLabel() { return this.searchResultScope?.alias || ''; }
    get cannotSearchSelected() { return !['Object', 'CustomField'].includes(this.selectedGraphNode?.metadataType); }
    get graphViewDisabled() { return this.isLoading || !this.hasImpactGraph; }
    get compareDisabled() { return this.isLoading || !this.hasDeploymentPair; }
    get captureCurrentDisabled() { return this.captureDisabled || !this.selectedBaselineKey; }
    get captureDisabled() { return this.isLoading || this.deploymentLoading || this.captureActive || !isMetadataAdmin || this.deploymentState?.snapshotStorageReady !== true; }
    get captureActive() { return Boolean(this.captureReceipt && !['Completed', 'Incomplete'].includes(this.captureReceipt.state)); }
    get captureStatusMessage() { return this.captureReceipt?.message || ''; }
    get showCaptureRestart() {
        return Boolean(isMetadataAdmin && !this.captureActive && (this.captureReceipt?.state === 'Incomplete'
            || (this.deploymentState?.paused && this.deploymentState?.snapshotRestartReady)));
    }
    get captureRestartDisabled() {
        return this.isLoading || this.deploymentLoading || this.deploymentState?.snapshotRestartReady !== true;
    }
    get deploymentSeverityLabel() { return this.deploymentResponse?.severity || 'Unknown'; }
    get deploymentPersistenceMessage() {
        if (this.deploymentResponse?.assessmentSaved === true) return 'Assessment saved.';
        if (this.hasPartialDeploymentCoverage) return 'Observed partial comparison calculated; assessment was not saved.';
        return this.deploymentResponse?.comparisonStatus === 'Available' ? 'Comparison calculated; assessment was not saved.' : '';
    }
    get deploymentReadinessLabel() {
        if (this.deploymentResponse?.readinessScore === null || this.deploymentResponse?.readinessScore === undefined) return 'Not assessed';
        return this.deploymentResponse.readinessScore;
    }
    get deploymentReadinessMessage() {
        return { ReadinessBlocked: 'Readiness blocked', ReadinessExpired: 'Readiness expired', Assessed: 'Assessed' }[this.deploymentResponse?.readinessStatus] || 'Not assessed';
    }
    get lastRunMessage() {
        if (['Failed', 'CleanupWarning', 'Cancelled'].includes(this.evidenceState?.preparationStage)) return this.preparationMessage;
        const code = this.evidenceHistory[0]?.failureCode;
        if (code === 'EVIDENCE_FIELD_OWNER_UNRESOLVED') return 'The last refresh stopped because a metadata owner could not be verified. Review org metadata availability before authorizing a new run.';
        if (code === 'EVIDENCE_STORAGE_BLOCKED') return 'The last refresh stopped because safe storage headroom was unavailable. Current metadata is retained. Review storage preparation and capacity before starting another refresh.';
        if (code) return 'The last refresh did not publish a replacement. Review its recorded reason before authorizing a fresh run.';
        return '';
    }
    get impactEmptyMessage() { return this.impactResponse?.explanation || this.impactResponse?.summary || 'No relationships were returned. Check scope and coverage before drawing conclusions.'; }
    handleNavigate(event) { this.navigate(event.currentTarget.dataset.tab); }
    navigate(tab) { if (tab !== 'deployment') this.stopCapturePolling(); this.activeTab = tab; this.focusAfterRender = '[data-heading="' + tab + '"]'; if (tab === 'deployment') this.loadDeploymentState(); }
    handleDiagnostics() { this.navigate('admin'); }
    handleSearchTarget(event) { this.searchTarget = event.detail; }
    handleImpactTarget(event) { this.impactTarget = event.detail; }
    handleSearchDraft(event) { this.searchPickerDraft = event.detail; }
    handleImpactDraft(event) { this.impactPickerDraft = event.detail; }
    handleExploreSearchTarget() {
        if (!this.canExploreSearchTarget) return;
        this.impactMode = this.completedSearchTarget ? 'picker' : 'simple';
        this.impactTarget = this.completedSearchTarget;
        this.impactPickerDraft = null;
        this.impactQueryText = this.searchResultScope.alias;
        this.impactQueryType = this.searchResultScope.kind === 'Object' ? 'ObjectUsage' : 'FieldUsage';
        this.navigate('impact'); this.focusAfterRender = '[data-action="analyze"]';
    }
    async loadEvidenceStatus() {
        const id = ++this.statusRequestId;
        this.statusLoading = true;
        try {
            const state = await getEvidenceStatus();
            if (id !== this.statusRequestId) return;
            const wasActive = Boolean(this.evidenceState?.runId || this.evidenceState?.preparing);
            this.evidenceState = state;
            this.evidencePollFailures = 0;
            clearTimeout(this.evidenceTimer);
            if (this.isConnected && (state?.preparing || state?.runId)) {
                this.evidenceTimer = setTimeout(() => this.loadEvidenceStatus(), 5000);
            } else if (wasActive) {
                this.refreshResult = null;
                this.loadHealthStatus();
            }
            if (!state?.runId) {
                const history = await getEvidenceHistory();
                if (id === this.statusRequestId) this.evidenceHistory = history || [];
            }
        } catch (error) {
            if (id === this.statusRequestId) {
                this.errorMessage = 'Evidence status could not be checked: ' + this.reduceError(error);
                clearTimeout(this.evidenceTimer);
                if (this.isConnected && this.evidencePollFailures++ < 3 && (this.evidenceState?.preparing || this.evidenceState?.runId)) {
                    this.evidenceTimer = setTimeout(() => this.loadEvidenceStatus(), 10000);
                } else { this.evidenceState = null; this.evidenceHistory = []; }
            }
        }
        finally { if (id === this.statusRequestId) this.statusLoading = false; }
    }
    handleDirectKey(event) {
        if (event.key !== 'Enter' || this.isLoading) return;
        event.preventDefault();
        if (event.currentTarget.dataset.tool === 'impact') this.handleImpact(); else this.handleSearch();
    }

    handleCheckStatus() { this.loadHealthStatus(); this.loadEvidenceStatus(); }
    handleTabChange(event) {
        this.activeTab = event.currentTarget.value;
        if (this.activeTab !== 'deployment') this.stopCapturePolling();
        if (this.activeTab === 'deployment') this.loadDeploymentState();
    }
    handleSearchModeChange(event) { this.searchMode = this.readInput(event); }
    handleImpactModeChange(event) { this.impactMode = this.readInput(event); }

    handleSearchPromptChange(event) { this.searchPrompt = this.readInput(event); }
    handleImpactPromptChange(event) { this.impactPrompt = this.readInput(event); }
    handleSearchQueryTextChange(event) { this.searchQueryText = this.readInput(event); }
    handleSearchQueryTypeChange(event) { this.searchQueryType = this.readInput(event); }
    handleSearchSourceTypeChange(event) { this.searchSourceMetadataTypes = this.readInput(event) || []; }
    handleSearchUsageTypeChange(event) { this.searchUsageTypes = this.readInput(event) || []; }
    handleImpactQueryTextChange(event) { this.impactQueryText = this.readInput(event); }
    handleImpactQueryTypeChange(event) { this.impactQueryType = this.readInput(event); }
    handleImpactDepthChange(event) { this.impactDepth = this.readInput(event); }
    handleImpactDirectionChange(event) { this.impactDirection = this.readInput(event); }
    handleImpactMetadataTypeChange(event) { this.impactMetadataTypes = this.readInput(event) || []; }
    handleHideLowConfidenceChange(event) { this.hideLowConfidence = event.target.checked; }
    handleSecurityPromptChange(event) { this.securityPrompt = this.readInput(event); }
    handleSourceEnvChange(event) { this.sourceEnvironment = this.readInput(event); }
    handleTargetEnvChange(event) { this.targetEnvironment = this.readInput(event); }
    handleBaselineLabelChange(event) { this.baselineLabel = this.readInput(event); }
    handleCurrentSnapshotLabelChange(event) { this.currentSnapshotLabel = this.readInput(event); }
    handleBaselineChange(event) { this.pendingCapture = undefined; this.selectedBaselineKey = this.readInput(event); }
    handleTargetSnapshotChange(event) { this.selectedTargetKey = this.readInput(event); }

    readInput(event) {
        if (event && event.detail && event.detail.value !== undefined) return event.detail.value;
        return event && event.target ? event.target.value : '';
    }

    readField(fieldName, fallbackValue) {
        const input = this.template.querySelector(`[data-field="${fieldName}"]`);
        if (input && input.value !== undefined) return input.value;
        return fallbackValue || '';
    }

    syncCurrentInputs() {
        this.searchPrompt = this.readField('searchPrompt', this.searchPrompt);
        this.impactPrompt = this.readField('impactPrompt', this.impactPrompt);
        this.searchQueryText = this.readField('searchQueryText', this.searchQueryText);
        this.searchQueryType = this.readField('searchQueryType', this.searchQueryType);
        this.searchSourceMetadataTypes = this.readField('searchSourceMetadataTypes', this.searchSourceMetadataTypes);
        this.searchUsageTypes = this.readField('searchUsageTypes', this.searchUsageTypes);
        this.impactQueryText = this.readField('impactQueryText', this.impactQueryText);
        this.impactQueryType = this.readField('impactQueryType', this.impactQueryType);
        this.securityPrompt = this.readField('securityPrompt', this.securityPrompt);
        this.sourceEnvironment = this.readField('sourceEnvironment', this.sourceEnvironment);
        this.targetEnvironment = this.readField('targetEnvironment', this.targetEnvironment);
    }

    async loadHealthStatus() {
        const id = ++this.healthRequestId;
        try {
            const status = await checkHealth();
            if (id === this.healthRequestId) this.healthStatus = status;
        } catch (error) {
            if (id === this.healthRequestId) this.healthStatus = { isHealthy: false, indexedItemCount: null, usageRecordCount: null, snapshotCount: null, warnings: [this.reduceError(error)], recommendations: [] };
        }
    }

    async loadDeploymentState(force = false) {
        if (this.deploymentLoading && !force) return;
        this.deploymentLoading = true;
        const id = ++this.deploymentRequestId;
        try {
            const state = await getDeploymentWorkspaceState();
            if (id !== this.deploymentRequestId) return;
            this.deploymentState = state;
            if (state.activeRun && !this.captureTimer && this.activeTab === 'deployment') {
                this.captureReceipt = state.activeRun;
                this.scheduleCapturePoll(this.captureRequestId);
            }
            const snapshots = this.deploymentSnapshots;
            if (!this.selectedBaselineKey && snapshots.length > 0) {
                this.selectedBaselineKey = snapshots[0].snapshotKey;
            }
            if (!this.selectedTargetKey && snapshots.length > 1) {
                this.selectedTargetKey = snapshots[1].snapshotKey;
            }
        } catch (error) {
            if (id !== this.deploymentRequestId) return;
            this.deploymentState = {
                snapshotStorageReady: false,
                setupMessage: this.reduceError(error),
                snapshots: []
            };
        } finally { if (id === this.deploymentRequestId) this.deploymentLoading = false; }
    }

    async handleCancelPreparation() {
        await this.runOp(async () => { await cancelRefreshPreparation(); });
        await this.loadEvidenceStatus();
    }

    async handleRefresh() {
        if (!this.canRequestRefresh || this.isLoading) return;
        this.refreshResult = null;
        await this.runOp(async () => {
            this.refreshResult = await refreshMetadataIndex();
        });
        await this.loadHealthStatus();
        await this.loadEvidenceStatus();
    }

    async handleSearch() {
        const requestId = ++this.searchRequestId;
        this.searchResultScope = null;
        this.loadingSearchPage = false;
        const table = this.template.querySelector('lightning-datatable');
        if (table) table.isLoading = false;
        await this.runOp(async () => {
            this.syncCurrentInputs();
            const sourceTypes = [...this.searchSourceMetadataTypes];
            const usageTypes = [...this.searchUsageTypes];
            let response;
            const selection = this.isSearchPicker ? { ...this.searchTarget } : null;
            if (this.isSearchSimple || this.isSearchPicker) {
                const queryText = this.isSearchPicker ? this.searchTarget?.qualifiedName : (this.searchQueryText ? this.searchQueryText.trim() : '');
                const queryType = this.isSearchPicker ? (this.searchTarget?.kind === 'Object' ? 'ObjectUsage' : 'FieldUsage') : this.searchQueryType;
                if (!queryText) {
                    throw new Error('Enter a field or object API name.');
                }
                const parameters = {
                    queryText,
                    queryType,
                    sourceMetadataTypes: sourceTypes,
                    usageTypes
                };
                response = selection ? readSelectionResult(await searchMetadataSelected({ ...parameters,
                    expectedGenerationId: selection.generationId, expectedIdentityKey: selection.key }))
                    : await searchMetadataDirectFiltered(parameters);
            } else {
                const userPrompt = this.searchPrompt ? this.searchPrompt.trim() : '';
                if (!userPrompt) {
                    throw new Error('Enter a metadata question.');
                }
                response = await searchMetadata({
                    request: {
                        userPrompt,
                        sourceMetadataTypes: sourceTypes,
                        usageTypes
                    }
                });
            }
            if (requestId !== this.searchRequestId) return;
            this.searchResponse = response;
            this.completedSearchTarget = selection;
            this.searchResultScope = {
                kind: this.searchResponse.normalizedQueryType === 'ObjectUsage' ? 'Object' : 'CustomField',
                alias: this.searchResponse.normalizedQueryText,
                sourceTypes,
                usageTypes
            };
        }, () => {
            this.searchResponse = null;
            if (this.isSearchPicker) {
                this.searchTarget = null; this.searchPickerDraft = null;
                this.template.querySelector('[data-picker="search"]')?.resetSelection();
            }
        }, () => requestId === this.searchRequestId, true);
    }

    async handleImpact() {
        await this.runOp(async () => {
            this.syncCurrentInputs();
            let parameters;
            if (this.isImpactSimple || this.isImpactPicker) {
                const queryText = this.isImpactPicker ? this.impactTarget?.qualifiedName : (this.impactQueryText ? this.impactQueryText.trim() : '');
                const queryType = this.isImpactPicker ? (this.impactTarget?.kind === 'Object' ? 'ObjectUsage' : 'FieldUsage') : this.impactQueryType;
                if (!queryText) {
                    throw new Error('Enter a field or object API name.');
                }
                const selection = this.isImpactPicker ? this.impactTarget : null;
                parameters = {
                    queryText,
                    queryType,
                    userPrompt: null,
                    expectedGenerationId: selection?.generationId || null,
                    expectedIdentityKey: selection?.key || null
                };
            } else {
                const userPrompt = this.impactPrompt ? this.impactPrompt.trim() : '';
                if (!userPrompt) {
                    throw new Error('Enter an impact question.');
                }
                parameters = {
                    queryText: null,
                    queryType: null,
                    userPrompt,
                    expectedGenerationId: null,
                    expectedIdentityKey: null
                };
            }
            this.impactResponse = this.toReadOnlyPreview(await analyzeImpactPreview(parameters));
            this.selectedGraphNode = this.impactGraph && this.impactGraph.nodes
                ? this.impactGraph.nodes.find((node) => node.depth === 0)
                : null;
        }, () => {
            this.impactResponse = null;
            if (this.isImpactPicker) {
                this.impactTarget = null; this.impactPickerDraft = null;
                this.template.querySelector('[data-picker="impact"]')?.resetSelection();
            }
        });
    }

    toReadOnlyPreview(serializedResponse) {
        const response = typeof serializedResponse === 'string'
            ? JSON.parse(serializedResponse)
            : serializedResponse;
        if (!response || typeof response !== 'object' || Array.isArray(response)) {
            throw new Error('The preview endpoint returned an invalid response.');
        }
        return {
            ...response,
            readOnlyPreview: true,
            previewNotice: 'Read-only preview - 0 records saved'
        };
    }

    async handleGraphNodeClick(event) {
        const key = event.currentTarget && event.currentTarget.dataset
            ? event.currentTarget.dataset.key
            : '';
        this.selectedGraphNode = this.impactGraph && this.impactGraph.nodes
            ? this.impactGraph.nodes.find((node) => node.key === key)
            : null;
    }

    async handleExpandGraphNode() {
        if (!this.selectedGraphNode) return;
        await this.applyGraphSettings(this.selectedGraphNode.key);
    }

    async handleApplyGraphSettings() {
        if (!this.impactGraph || !this.impactGraph.rootKey) return;
        await this.applyGraphSettings(this.impactGraph.rootKey);
    }

    async applyGraphSettings(rootKey) {
        await this.runOp(async () => {
            this.impactResponse = {
                ...this.impactResponse,
                dependencyGraph: await getDependencyGraph({
                    rootKey,
                    depth: Number(this.impactDepth),
                    direction: this.impactDirection,
                    metadataTypes: this.impactMetadataTypes,
                    hideLowConfidence: this.hideLowConfidence
                })
            };
            this.selectedGraphNode = this.impactResponse.dependencyGraph.nodes.find((node) => node.depth === 0);
        });
    }

    handleOpenGraphNodeInSearch() {
        if (this.cannotSearchSelected) return;
        this.activeTab = 'search';
        this.searchMode = 'simple';
        this.searchQueryText = this.selectedGraphNode.apiName || this.selectedGraphNode.label;
        this.searchQueryType = this.selectedGraphNode.metadataType === 'CustomField'
            ? 'FieldUsage'
            : 'ObjectUsage';
    }

    withCounts(options, counts) {
        const countMap = new Map((counts || []).map((entry) => [entry.value, entry.count]));
        return options.map((option) => ({
            label: countMap.has(option.value) ? `${option.label} (${countMap.get(option.value)})` : option.label,
            value: option.value
        }));
    }

    async handleSecurity() {
        await this.runOp(async () => {
            this.syncCurrentInputs();
            const userPrompt = this.securityPrompt ? this.securityPrompt.trim() : '';
            if (!userPrompt) {
                throw new Error('Enter a security question or field name.');
            }
            this.securityResponse = this.toReadOnlyPreview(await runSecurityAuditPreview({ promptText: userPrompt }));
        }, () => { this.securityResponse = null; });
    }

    async handleDeploymentCompare() {
        await this.runOp(async () => {
            if (!this.selectedBaselineKey || !this.selectedTargetKey) {
                throw new Error('Choose a baseline and a current snapshot before comparing.');
            }
            this.deploymentResponse = this.toReadOnlyPreview(await compareSnapshotsPreview({
                baselineSnapshotId: this.selectedBaselineKey,
                targetSnapshotId: this.selectedTargetKey
            }));
        }, () => { this.deploymentResponse = null; });
    }

    async handleSetBaseline() {
        await this.runOp(async () => {
            const label = this.baselineLabel ? this.baselineLabel.trim() : '';
            if (!label) throw new Error('Enter a baseline label.');
            await this.beginCapture(label, { mode: 'baseline' });
        });
    }

    async handleCaptureCurrentAndCompare() {
        await this.runOp(async () => {
            if (!this.selectedBaselineKey) throw new Error('Set or choose a baseline first.');
            const label = this.currentSnapshotLabel ? this.currentSnapshotLabel.trim() : '';
            if (!label) throw new Error('Enter a current snapshot label.');
            await this.beginCapture(label, { mode: 'current', baseline: this.selectedBaselineKey });
        }, () => { this.deploymentResponse = null; });
    }

    stopCapturePolling() {
        clearTimeout(this.captureTimer);
        this.captureTimer = undefined;
        this.captureRequestId++;
        this.pendingCapture = undefined;
    }

    async handleFreshCapture() {
        if (!this.showCaptureRestart || this.captureRestartDisabled) return;
        await this.runOp(() => this.beginCapture(this.currentSnapshotLabel || this.baselineLabel, { mode: 'monitor' }, true));
    }

    async handleCheckCaptureAvailability() {
        await this.loadDeploymentState(true);
    }

    async beginCapture(label, intent, fresh = false) {
        this.stopCapturePolling();
        const id = this.captureRequestId;
        this.pendingCapture = intent;
        this.capturePollFailures = 0;
        let response;
        try {
            response = await (fresh ? restartDeploymentCaptureV1({ label }) : requestDeploymentCaptureV1({ label }));
        } catch (error) {
            if (id !== this.captureRequestId || !this.isConnected || this.activeTab !== 'deployment') return;
            this.pendingCapture = undefined;
            await this.loadDeploymentState(true);
            if (id === this.captureRequestId && this.isConnected && this.activeTab === 'deployment') throw error;
            return;
        }
        if (id !== this.captureRequestId || !this.isConnected || this.activeTab !== 'deployment') return;
        this.captureReceipt = response;
        if (!response.runId) throw new Error(response.message || 'Capture was not queued.');
        await this.acceptCaptureStatus(response, id);
    }

    scheduleCapturePoll(id) {
        clearTimeout(this.captureTimer);
        if (!this.isConnected || this.activeTab !== 'deployment' || !this.captureActive) return;
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.captureTimer = setTimeout(() => this.pollCapture(id), 2000);
    }

    async pollCapture(id) {
        this.captureTimer = undefined;
        if (id !== this.captureRequestId || !this.isConnected || this.activeTab !== 'deployment') return;
        try {
            const response = await getDeploymentCaptureStatusV1({ runId: this.captureReceipt.runId });
            if (id !== this.captureRequestId || !this.isConnected || this.activeTab !== 'deployment') return;
            this.captureReceipt = response;
            this.capturePollFailures = 0;
            await this.acceptCaptureStatus(response, id);
        } catch (error) {
            if (id !== this.captureRequestId) return;
            this.errorMessage = this.reduceError(error);
            if (++this.capturePollFailures < 3) this.scheduleCapturePoll(id);
        }
    }

    async acceptCaptureStatus(response, id) {
        if (response.state === 'Incomplete') {
            this.pendingCapture = undefined;
            this.errorMessage = response.message || 'Capture incomplete. An authorized fresh restart is required.';
            await this.loadDeploymentState(true);
            return;
        }
        if (response.state !== 'Completed') { this.scheduleCapturePoll(id); return; }
        if (!response.saved || !response.verified || !response.snapshot?.snapshotKey) throw new Error('Capture did not return a verified saved snapshot.');
        const intent = this.pendingCapture;
        this.pendingCapture = undefined;
        await this.loadDeploymentState(true);
        if (id !== this.captureRequestId || !this.isConnected || this.activeTab !== 'deployment') return;
        if (intent?.mode === 'baseline') {
            this.selectedBaselineKey = response.snapshot.snapshotKey;
            this.selectedTargetKey = '';
            this.deploymentResponse = null;
        } else if (intent?.mode === 'current' && this.selectedBaselineKey === intent.baseline) {
            this.selectedTargetKey = response.snapshot.snapshotKey;
            const comparison = this.toReadOnlyPreview(await compareSnapshotsPreview({
                baselineSnapshotId: intent.baseline,
                targetSnapshotId: response.snapshot.snapshotKey
            }));
            if (id === this.captureRequestId && this.selectedBaselineKey === intent.baseline && this.activeTab === 'deployment') this.deploymentResponse = comparison;
        }
    }

    formatDate(value) {
        if (!value) return 'unknown time';
        return new Intl.DateTimeFormat(undefined, {
            dateStyle: 'short',
            timeStyle: 'short'
        }).format(new Date(value));
    }

    async handleOptimization() {
        await this.runOp(async () => {
            this.optimizationResponse = this.toReadOnlyPreview(await runOptimizationPreview());
        }, () => { this.optimizationResponse = null; });
    }

    async runOp(operation, onError, isCurrent = () => true, allowSearchSupersede = false) {
        if (this.isLoading && (!allowSearchSupersede || this.busyFeature !== 'search' || this.activeTab !== 'search')) return;
        this.busyFeature = this.activeTab;
        this.isLoading = true;
        this.errorMessage = '';
        try {
            await operation();
        } catch (error) {
            if (!isCurrent()) return;
            if (onError) onError();
            this.errorMessage = this.reduceError(error);
        } finally {
            if (isCurrent()) this.isLoading = false;
        }
    }

    reduceError(error) {
        if (error && error.body && error.body.message) return error.body.message;
        if (error && error.message) return error.message;
        return 'An unexpected error occurred.';
    }
}
