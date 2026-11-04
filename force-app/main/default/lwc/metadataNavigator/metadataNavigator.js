import { LightningElement } from 'lwc';
import refreshMetadataIndex from '@salesforce/apex/MetadataNavigatorController.refreshMetadataIndex';
import searchMetadata from '@salesforce/apex/MetadataNavigatorController.searchMetadata';
import getEvidenceSearchPage from '@salesforce/apex/MetadataNavigatorController.getEvidenceSearchPage';

export default class MetadataNavigator extends LightningElement {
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
        return this.refreshStatus === 'Success' ? 'message success-message' : 'message warning-message';
    }

    columns = [
        { label: 'Source Name', fieldName: 'sourceMetadataName' },
        { label: 'Source Type', fieldName: 'sourceMetadataType' },
        { label: 'Usage Type', fieldName: 'usageType' },
        { label: 'Matched Text', fieldName: 'matchText' },
        { label: 'Target Key', fieldName: 'targetKey' },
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
        this.isLoading = true;
        this.errorMessage = '';
        this.refreshMessage = '';
        this.warningMessage = '';

        try {
            const result = await refreshMetadataIndex();
            this.refreshStatus = result.status || 'Unavailable';
            this.refreshMessage =
                `${this.refreshStatus}: indexed `
                + result.indexedSuccessCount
                + ' item(s), stored '
                + result.usageSuccessCount
                + ' usage relationship(s).';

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
            const queryText = this.queryText ? this.queryText.trim() : '';
            const result = await searchMetadata({
                queryText,
                queryType: this.queryType
            });
            if (requestId !== this.searchRequestId) return;
            this.evidenceStatus = result.evidenceStatus;
            this.nextCursor = result.nextCursor;
            this.evidenceGenerationId = result.evidenceGenerationId;
            this.queryScope = { alias: queryText, kind: (result.queryType || this.queryType) === 'ObjectUsage' ? 'Object' : 'CustomField' };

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
        } finally {
            if (requestId === this.searchRequestId) this.isLoading = false;
        }
    }
    async handleLoadMore(event) {
        if (this.loadingPage || !this.nextCursor || !this.queryScope) return;
        const table = event.target;
        const requestId = this.searchRequestId;
        this.loadingPage = true;
        table.isLoading = true;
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
        finally { if (requestId === this.searchRequestId) { this.loadingPage = false; table.isLoading = false; } }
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
