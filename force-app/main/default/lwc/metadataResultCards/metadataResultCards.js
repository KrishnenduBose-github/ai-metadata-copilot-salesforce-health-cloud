import { LightningElement, api } from 'lwc';
export default class MetadataResultCards extends LightningElement {
    @api rows = [];
    @api columns = [];
    isNarrow = false;
    media;
    onViewportChange = event => { this.isNarrow = event.matches; };
    connectedCallback() {
        if (!window.matchMedia) return;
        this.media = window.matchMedia('(max-width: 760px)');
        this.isNarrow = this.media.matches;
        this.media.addEventListener('change', this.onViewportChange);
    }
    disconnectedCallback() { this.media?.removeEventListener('change', this.onViewportChange); }
    get cards() {
        if (!this.isNarrow) return [];
        return this.rows.map((row, index) => ({
            key: row.rowKey || `${row.metadataKey || row.targetKey || 'result'}:${index}`,
            title: row[this.columns[0]?.fieldName] || 'Metadata result',
            fields: this.columns.map(column => ({ key: column.fieldName, label: column.label, value: row[column.fieldName] ?? 'Unknown' }))
        }));
    }
}
