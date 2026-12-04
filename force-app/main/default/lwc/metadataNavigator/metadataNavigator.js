import { LightningElement } from 'lwc';
import isMetadataAdmin from '@salesforce/customPermission/Metadata_Copilot_Administrator';
import getEvidenceStatus from '@salesforce/apex/AiMetadataCopilotController.getEvidenceStatus';
import cancelRefreshPreparation from '@salesforce/apex/AiMetadataCopilotController.cancelRefreshPreparation';
import refreshMetadataIndex from '@salesforce/apex/MetadataNavigatorController.refreshMetadataIndex';
import searchMetadata from '@salesforce/apex/MetadataNavigatorController.searchMetadata';
import searchSelectedMetadata from '@salesforce/apex/MetadataNavigatorController.searchSelectedMetadata';
import { readSelectionResult } from 'c/metadataSelectionWire';
import getEvidenceSearchPage from '@salesforce/apex/MetadataNavigatorController.getEvidenceSearchPage';

export default class MetadataNavigator extends LightningElement {
    mode = 'picker';
    target;
    pickerDraft;
    catalogState;
    diagnosticsVisible = false;
    modeOptions = [{ label: 'Choose metadata', value: 'picker' }, { label: 'Enter API name', value: 'manual' }];
    get isPicker() { return this.mode === 'picker'; }
    get searchDisabled() { return this.isLoading || (this.isPicker && !this.target); }
    get isAdministrator() { return Boolean(isMetadataAdmin); }
    get canRefresh() { return Boolean(isMetadataAdmin && this.catalogState?.paused === false && this.catalogState?.status !== 'Restricted' && !this.refreshState?.preparing && !this.refreshState?.runId); }
    get refreshDisabled() { return this.isLoading || !this.canRefresh; }
    get catalogMessage() { return this.catalogState?.status === 'Available' ? 'A compatible verified catalog is available. Relevant relationship coverage remains unknown.' : 'Verified catalog unavailable or restricted. Contact your metadata administrator. No refresh is started automatically.'; }
    handleMode(event) { this.mode = event.detail.value; }
    handleTarget(event) { this.target = event.detail; }
    handleDraft(event) { this.pickerDraft = event.detail; }
    handleCatalogState(event) { this.catalogState = event.detail; }
    handleDiagnostics() { this.diagnosticsVisible = true; }
    handleQueryKey(event) {
        if (event.key === 'Enter' && !this.isLoading) { event.preventDefault(); this.handleSearch(); }
    }
    refreshState;
    refreshTimer;
    statusPollFailures = 0;
    get canCancelPreparation() { return Boolean(isMetadataAdmin && this.refreshState?.preparing); }
    connectedCallback() { this.loadRefreshStatus(); }
    disconnectedCallback() { clearTimeout(this.refreshTimer); this.searchRequestId++; }
    async loadRefreshStatus() {
        try {
            const state = await getEvidenceStatus();
            if (!this.isConnected || !state) return;
            const wasActive = this.refreshState?.preparing || this.refreshState?.runId;
            this.refreshState = state; this.statusPollFailures = 0;
            clearTimeout(this.refreshTimer);
            if (state.preparing || state.runId || wasActive || state.preparationStage === 'Failed') {
                this.refreshStatus = state.status;
                this.refreshMessage = state.preparationMessage || `${state.status}: current results change only after verified publication.`;
            }
            if (state.preparing || state.runId) this.refreshTimer = setTimeout(() => this.loadRefreshStatus(), 5000);
        } catch (error) {
            this.errorMessage = 'Refresh status could not be checked: ' + this.reduceError(error);
            if (this.isConnected && this.statusPollFailures++ < 3 && (this.refreshState?.preparing || this.refreshState?.runId))
                this.refreshTimer = setTimeout(() => this.loadRefreshStatus(), 10000);
        }
    }
    async handleCancelPreparation() {
        try { await cancelRefreshPreparation(); await this.loadRefreshStatus(); }
        catch (error) { this.errorMessage = this.reduceError(error); }
    }
    queryType = 'FieldUsage';
    queryText = '';
    summary = '';
    impactLevel = '';
    matchCount = 0;
    rows = [];
    errorMessage = '';
    refreshMessage = '';
    warningMessage = '';
    isLoading = false;
    evidenceStatus;
    refreshStatus;
    nextCursor;
    evidenceGenerationId;
    queryScope;
    loadingPage = false;
    searchRequestId = 0;
    get hasMoreRows() { return Boolean(this.nextCursor); }
    get matchCountLabel() {
        return this.evidenceStatus && this.evidenceStatus !== 'VerifiedEvidence' ? 'Unknown' : this.matchCount;
    }
    get refreshMessageClass() {
        return ['Success', 'Published'].includes(this.refreshStatus) ? 'message success-message' : 'message warning-message';
    }

    columns = [
        { label: 'Source Name', fieldName: 'sourceMetadataName' },
        { label: 'Source Type', fieldName: 'sourceMetadataType' },
        { label: 'Usage Type', fieldName: 'usageType' },
        { label: 'Matched Text', fieldName: 'matchText' },
        { label: 'Target Key', fieldName: 'targetKey' },
        { label: 'Evidence confidence', fieldName: 'confidence' },
        { label: 'Context', fieldName: 'contextSnippet' }
    ];

    queryTypeOptions = [
        { label: 'Field Usage', value: 'FieldUsage' },
        { label: 'Object Usage', value: 'ObjectUsage' }
    ];

    get hasRows() {
        return this.rows.length > 0;
    }

    get hasSummary() {
        return this.summary !== '';
    }

    handleQueryTypeChange(event) {
        this.queryType = event.detail.value;
    }

    handleQueryTextChange(event) {
        this.queryText = event.target.value;
    }

    readField(fieldName, fallbackValue) {
        const input = this.template.querySelector(`[data-field="${fieldName}"]`);
        if (input && input.value !== undefined) return input.value;
        return fallbackValue || '';
    }

    syncCurrentInputs() {
        this.queryText = this.readField('queryText', this.queryText);
        this.queryType = this.readField('queryType', this.queryType);
    }

    async handleRefresh() {
        if (!this.canRefresh || this.isLoading) return;
        this.isLoading = true;
        this.errorMessage = '';
        this.refreshMessage = '';
        this.warningMessage = '';

        try {
            const result = await refreshMetadataIndex();
            this.refreshStatus = result.status || 'Unavailable';
            await this.loadRefreshStatus();
            this.refreshMessage = this.refreshState?.preparing ? this.refreshState.preparationMessage : `${this.refreshStatus}: evidence becomes available only after verification and publication.`;

            if (result.warningSummary) {
                this.warningMessage = result.warningSummary;
            } else if (result.messages && result.messages.length > 0) {
                this.warningMessage = result.messages.join(' ');
            }
        } catch (error) {
            this.errorMessage = this.reduceError(error);
        } finally {
            this.isLoading = false;
        }
    }

    async handleSearch() {
        const requestId = ++this.searchRequestId;
        this.nextCursor = null;
        this.queryScope = null;
        this.loadingPage = false;
        const table = this.template.querySelector('lightning-datatable');
        if (table) table.isLoading = false;
        this.isLoading = true;
        this.errorMessage = '';
        this.refreshMessage = '';
        this.warningMessage = '';

        try {
            this.syncCurrentInputs();
            const queryText = this.isPicker ? this.target?.qualifiedName : (this.queryText ? this.queryText.trim() : '');
            const queryType = this.isPicker ? (this.target?.kind === 'Object' ? 'ObjectUsage' : 'FieldUsage') : this.queryType;
            if (!queryText) throw new Error('Choose metadata or enter an API name.');
            const result = this.isPicker
                ? readSelectionResult(await searchSelectedMetadata({ queryText, queryType, expectedGenerationId: this.target.generationId, expectedIdentityKey: this.target.key }))
                : await searchMetadata({ queryText, queryType });
            if (requestId !== this.searchRequestId) return;
            this.evidenceStatus = result.evidenceStatus;
            this.nextCursor = result.nextCursor;
            this.evidenceGenerationId = result.evidenceGenerationId;
            this.queryScope = { alias: queryText, kind: (result.queryType || queryType) === 'ObjectUsage' ? 'Object' : 'CustomField' };

            this.summary = result.summary || '';
            this.impactLevel = result.impactLevel || '';
            this.matchCount = result.matchCount || 0;
            this.rows = result.rows || [];
        } catch (error) {
            if (requestId !== this.searchRequestId) return;
            this.summary = '';
            this.impactLevel = '';
            this.matchCount = 0;
            this.rows = [];
            this.errorMessage = this.reduceError(error);
            if (this.isPicker) {
                this.target = null; this.pickerDraft = null;
                this.template.querySelector('c-metadata-target-picker')?.resetSelection();
            }
        } finally {
            if (requestId === this.searchRequestId) this.isLoading = false;
        }
    }
    async handleLoadMore(event) {
        if (this.loadingPage || !this.nextCursor || !this.queryScope) return;
        const table = this.template.querySelector('lightning-datatable');
        const requestId = this.searchRequestId;
        this.loadingPage = true;
        if (table) table.isLoading = true;
        try {
            const page = await getEvidenceSearchPage({ ...this.queryScope, cursor: this.nextCursor });
            if (requestId !== this.searchRequestId) return;
            if (page.evidenceStatus !== 'VerifiedEvidence') {
                this.rows = []; this.nextCursor = null; this.evidenceStatus = page.evidenceStatus; this.summary = page.summary;
                return;
            }
            if (page.evidenceGenerationId !== this.evidenceGenerationId) throw new Error('Evidence generation changed; run a fresh search.');
            const rows = new Map(this.rows.map(row => [row.rowKey, row]));
            for (const row of page.rows) rows.set(row.rowKey, row);
            this.rows = [...rows.values()]; this.matchCount = this.rows.length; this.nextCursor = page.nextCursor;
            this.summary = page.summary ?? this.summary;
        } catch (error) { if (requestId === this.searchRequestId) this.errorMessage = this.reduceError(error); }
        finally { if (requestId === this.searchRequestId) { this.loadingPage = false; if (table) table.isLoading = false; } }
    }

    reduceError(error) {
        if (error && error.body && error.body.message) {
            return error.body.message;
        }

        if (error && error.message) {
            return error.message;
        }

        return 'An unexpected error occurred.';
    }
}
