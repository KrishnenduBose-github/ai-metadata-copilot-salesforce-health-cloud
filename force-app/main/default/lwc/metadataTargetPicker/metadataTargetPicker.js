import { LightningElement, api } from 'lwc';
import getMetadataTargets from '@salesforce/apex/MetadataNavigatorController.getMetadataTargets';

export default class MetadataTargetPicker extends LightningElement {
    @api value;
    @api draft;
    kind = 'CustomField';
    objectName = '';
    fieldName = '';
    objectQuery = '';
    fieldQuery = '';
    objects = [];
    fields = [];
    objectCursor;
    fieldCursor;
    generationId;
    message = '';
    status;
    paused = false;
    lastVerified;
    loading = false;
    requestId = 0;
    timer;
    connected = false;
    kindOptions = [{ label: 'A custom field', value: 'CustomField' }, { label: 'An object', value: 'Object' }];

    connectedCallback() {
        this.connected = true;
        const saved = this.draft || this.value;
        if (saved) {
            this.kind = saved.kind;
            this.objectName = saved.objectName || saved.ownerName || (saved.kind === 'Object' ? saved.qualifiedName : '') || '';
            this.fieldName = saved.fieldName || (saved.kind === 'CustomField' ? saved.qualifiedName : '') || '';
            this.generationId = saved.generationId;
            this.objectQuery = saved.objectQuery || this.objectName;
            this.fieldQuery = saved.fieldQuery || '';
        }
        this.load('Object').then(() => {
            if (this.connected && this.objectName && this.isField && this.status === 'Available') this.load('CustomField');
        });
    }
    disconnectedCallback() { this.connected = false; this.requestId++; clearTimeout(this.timer); }
    get isField() { return this.kind === 'CustomField'; }
    get fieldDisabled() { return !this.objectName || this.loading || this.status !== 'Available'; }
    get hasMoreObjects() { return Boolean(this.objectCursor); }
    get hasMoreFields() { return Boolean(this.fieldCursor); }
    get showDiagnostics() { return this.status && this.status !== 'Available'; }
    get noObjects() { return !this.loading && this.status === 'Available' && this.objects.length === 0; }
    get noFields() { return !this.loading && this.status === 'Available' && this.objectName && this.isField && this.fields.length === 0; }
    get verifiedLabel() { return this.lastVerified ? new Date(this.lastVerified).toLocaleString() : 'Unknown'; }
    get objectOptions() { return this.toOptions(this.objects, this.objectName); }
    get fieldOptions() { return this.toOptions(this.fields, this.fieldName); }
    toOptions(items, selected) {
        const options = items.map(item => ({ label: item.label === item.qualifiedName ? item.label : `${item.label} (${item.qualifiedName})`, value: item.qualifiedName }));
        return options;
    }
    emitDraft() { this.dispatchEvent(new CustomEvent('draftchange', { detail: { kind: this.kind, objectName: this.objectName, fieldName: this.fieldName,
        objectQuery: this.objectQuery, fieldQuery: this.fieldQuery, generationId: this.generationId } })); }
    resetTarget() { this.fieldName = ''; this.dispatchEvent(new CustomEvent('targetchange', { detail: null })); this.emitDraft(); }
    handleKind(event) {
        this.kind = event.detail.value; this.resetTarget();
        if (this.objectName) {
            if (this.isField) this.load('CustomField');
            else this.select(this.objects.find(item => item.qualifiedName === this.objectName));
        }
    }
    handleObject(event) {
        clearTimeout(this.timer); this.requestId++;
        this.objectName = event.detail.value; this.fieldQuery = ''; this.fields = []; this.fieldCursor = null;
        this.resetTarget();
        if (this.isField) this.load('CustomField');
        else this.select(this.objects.find(item => item.qualifiedName === this.objectName));
    }
    handleField(event) { this.fieldName = event.detail.value; this.select(this.fields.find(item => item.qualifiedName === this.fieldName)); }
    select(item) {
        if (item) { this.dispatchEvent(new CustomEvent('targetchange', { detail: { ...item, generationId: this.generationId } })); this.emitDraft(); }
    }
    handleObjectQuery(event) {
        this.objectQuery = event.target.value; this.objectName = ''; this.fields = []; this.fieldCursor = null; this.resetTarget();
        this.schedule('Object');
    }
    handleFieldQuery(event) { this.fieldQuery = event.target.value; this.resetTarget(); this.schedule('CustomField'); }
    schedule(kind) { this.requestId++; clearTimeout(this.timer); this.timer = setTimeout(() => this.load(kind), 300); }
    loadMoreObjects() { this.load('Object', true); }
    loadMoreFields() { this.load('CustomField', true); }
    handleDiagnostics() { this.dispatchEvent(new CustomEvent('diagnostics')); }
    @api resetSelection() {
        clearTimeout(this.timer); this.requestId++;
        this.objectName = ''; this.objectQuery = ''; this.fieldQuery = ''; this.generationId = null;
        this.objects = []; this.fields = []; this.objectCursor = null; this.fieldCursor = null;
        this.resetTarget(); this.load('Object');
    }
    async load(kind, append = false) {
        const id = ++this.requestId;
        this.loading = true;
        try {
            const page = await getMetadataTargets({ kind, objectApiName: kind === 'CustomField' ? this.objectName : null,
                queryText: kind === 'Object' ? this.objectQuery : this.fieldQuery, expectedGenerationId: this.generationId || null,
                cursor: append ? (kind === 'Object' ? this.objectCursor : this.fieldCursor) : null, pageSize: 20 });
            if (!this.connected || id !== this.requestId) return;
            this.status = page.status; this.message = page.message; this.paused = page.paused; this.lastVerified = page.lastVerified;
            this.dispatchEvent(new CustomEvent('catalogstate', { detail: { status: page.status, paused: page.paused, lastVerified: page.lastVerified } }));
            if (page.status !== 'Available') {
                this.objects = []; this.fields = []; this.objectCursor = null; this.fieldCursor = null;
                this.objectName = ''; this.generationId = null; this.resetTarget();
                return;
            }
            this.generationId = page.generationId;
            const existing = append ? (kind === 'Object' ? this.objects : this.fields) : [];
            const merged = new Map(existing.map(item => [item.key, item]));
            for (const item of page.options) merged.set(item.key, item);
            if (kind === 'Object') { this.objects = [...merged.values()]; this.objectCursor = page.nextCursor; }
            else { this.fields = [...merged.values()]; this.fieldCursor = page.nextCursor; }
            if (this.objectName && kind === 'Object' && !this.objects.some(item => item.qualifiedName === this.objectName)) {
                this.objectName = ''; this.resetTarget();
            }
            if (this.fieldName && kind === 'CustomField' && !this.fields.some(item => item.qualifiedName === this.fieldName)) this.resetTarget();
        } catch (error) {
            if (!this.connected || id !== this.requestId) return;
            this.status = 'Unavailable'; this.message = 'The catalog could not be loaded. Check your connection or ask a metadata administrator.';
            this.dispatchEvent(new CustomEvent('catalogstate', { detail: { status: 'Unavailable', paused: null } }));
            this.objects = []; this.fields = []; this.objectName = ''; this.objectCursor = null; this.fieldCursor = null; this.generationId = null; this.resetTarget();
        } finally { if (this.connected && id === this.requestId) this.loading = false; }
    }
}
