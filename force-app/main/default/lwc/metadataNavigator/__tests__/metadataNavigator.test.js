import refreshState from '@salesforce/apex/AiMetadataCopilotController.getEvidenceStatus';
import cancelPreparation from '@salesforce/apex/AiMetadataCopilotController.cancelRefreshPreparation';
jest.mock('@salesforce/apex/AiMetadataCopilotController.getEvidenceStatus', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.cancelRefreshPreparation', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/customPermission/Metadata_Copilot_Administrator', () => ({ default: true }), { virtual: true });
import { createElement } from 'lwc';
import MetadataNavigator from 'c/metadataNavigator';
import search from '@salesforce/apex/MetadataNavigatorController.searchMetadata';
import refresh from '@salesforce/apex/MetadataNavigatorController.refreshMetadataIndex';
import nextPage from '@salesforce/apex/MetadataNavigatorController.getEvidenceSearchPage';

jest.mock('@salesforce/apex/MetadataNavigatorController.searchMetadata', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/MetadataNavigatorController.refreshMetadataIndex', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/MetadataNavigatorController.getEvidenceSearchPage', () => ({ default: jest.fn() }), { virtual: true });

const settle = async () => { await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); };
const button = (element, label) => [...element.shadowRoot.querySelectorAll('lightning-button')].find(item => item.label === label);

afterEach(() => { document.body.innerHTML = ''; jest.useRealTimers(); jest.clearAllMocks(); });

async function query(rows) {
    search.mockResolvedValue({ rows, summary: 'Evidence scope', impactLevel: 'Unknown', matchCount: rows.length });
    const element = createElement('c-metadata-navigator', { is: MetadataNavigator });
    document.body.appendChild(element);
    element.shadowRoot.querySelector('lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'manual' } }));
    await settle();
    const input = element.shadowRoot.querySelector('[data-field="queryText"]');
    expect(input.label).toBe('API Name');
    input.value = 'Account.Sample__c';
    input.dispatchEvent(new CustomEvent('change'));
    button(element, 'Run Search').dispatchEvent(new CustomEvent('click'));
    await settle();
    return element;
}

it('keeps legacy row identity and existing search parameters', async () => {
    const element = await query([{ usageId: 'a00000000000001', rowKey: 'a00000000000001' }]);
    expect(search).toHaveBeenCalledWith({ queryText: 'Account.Sample__c', queryType: 'FieldUsage' });
    const table = element.shadowRoot.querySelector('lightning-datatable');
    expect(table.keyField).toBe('rowKey');
    expect(table.data[0].usageId).toBe('a00000000000001');
});

it('renders captured evidence with a stable key without inventing a legacy Usage record', async () => {
    const element = await query([{ usageId: null, rowKey: 'captured-relationship', evidenceGenerationId: 'generation' }]);
    const table = element.shadowRoot.querySelector('lightning-datatable');
    expect(table.data[0].rowKey).toBe('captured-relationship');
    expect(table.data[0].usageId).toBeNull();
});

it('supports explicit keyboard submission in manual mode', async () => {
    const element = await query([]); search.mockClear();
    const input = element.shadowRoot.querySelector('[data-field="queryText"]'); input.value = 'Contact.Priority__c';
    input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' })); await settle();
    expect(search).toHaveBeenCalledTimes(1);
    expect(search).toHaveBeenCalledWith({ queryText: 'Contact.Priority__c', queryType: 'FieldUsage' });
});

it('reports queued refresh as asynchronous rather than completed', async () => {
    refresh.mockResolvedValue({ status: 'Queued', indexedSuccessCount: 0, usageSuccessCount: 0, warningSummary: 'Refresh is asynchronous.' });
    const element = createElement('c-metadata-navigator', { is: MetadataNavigator });
    document.body.appendChild(element);
    await settle();
    element.shadowRoot.querySelector('c-metadata-target-picker').dispatchEvent(new CustomEvent('catalogstate', { detail: { status: 'Available', paused: false } }));
    await settle();
    button(element, 'Refresh Metadata Index').dispatchEvent(new CustomEvent('click'));
    await settle();
    expect(element.shadowRoot.textContent).toContain('Queued');
    expect(element.shadowRoot.textContent).toContain('Refresh is asynchronous.');
    expect(element.shadowRoot.textContent).not.toContain('Success:');
});

it.each(['page', 'restricted', 'error'])('ignores an obsolete %s after a new search in the same generation', async outcome => {
    const response = { evidenceStatus: 'VerifiedEvidence', evidenceGenerationId: 'generation-1', nextCursor: 'cursor-a',
        queryType: 'FieldUsage', summary: 'Search A', rows: [{ rowKey: 'a' }], matchCount: 1 };
    search.mockResolvedValueOnce(response);
    const element = await query(response.rows);
    let resolvePage; let rejectPage;
    nextPage.mockImplementation(() => new Promise((resolve, reject) => { resolvePage = resolve; rejectPage = reject; }));
    element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(new CustomEvent('loadmore'));
    search.mockResolvedValue({ ...response, summary: 'Search B', nextCursor: null, rows: [{ rowKey: 'b' }] });
    element.shadowRoot.querySelector('[data-field="queryText"]').value = 'Contact.Other__c';
    button(element, 'Run Search').dispatchEvent(new CustomEvent('click'));
    await settle();
    if (outcome === 'error') rejectPage(new Error('obsolete failure'));
    else resolvePage(outcome === 'restricted' ? { evidenceStatus: 'Restricted', summary: 'obsolete restriction' }
        : { ...response, nextCursor: null, rows: [{ rowKey: 'a2' }] });
    await settle();
    expect(element.shadowRoot.querySelector('lightning-datatable').data.map(row => row.rowKey)).toEqual(['b']);
    expect(element.shadowRoot.textContent).toContain('Search B');
    expect(element.shadowRoot.textContent).not.toContain('obsolete');
});

it('updates the visible paused status when loading a verified continuation', async () => {
    const response = { evidenceStatus: 'VerifiedEvidence', evidenceGenerationId: 'generation-1', nextCursor: 'cursor-a',
        queryType: 'FieldUsage', summary: 'Published evidence', rows: [{ rowKey: 'a' }], matchCount: 1 };
    search.mockResolvedValueOnce(response);
    const element = await query(response.rows);
    nextPage.mockResolvedValue({ ...response, nextCursor: null, paused: true, summary: 'Paused: last verified yesterday.', rows: [{ rowKey: 'a2' }] });
    element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(new CustomEvent('loadmore'));
    await settle();
    expect(element.shadowRoot.textContent).toContain('Paused: last verified yesterday.');
    expect(element.shadowRoot.querySelector('lightning-datatable').data.map(row => row.rowKey)).toEqual(['a', 'a2']);
});

it('joins managed refresh status without starting work and supports cancellation', async () => {
    jest.useFakeTimers();
    refreshState.mockResolvedValue({ preparing: true, paused: false, status: 'Preparing', preparationStage: 'Planning', preparationMessage: 'Planning refresh. Current metadata remains available.' });
    const element = createElement('c-metadata-navigator', { is: MetadataNavigator }); document.body.appendChild(element); await settle();
    element.shadowRoot.querySelector('c-metadata-target-picker').dispatchEvent(new CustomEvent('catalogstate', { detail: { paused: false, status: 'Available' } })); await settle();
    expect(button(element, 'Refresh Metadata Index').disabled).toBe(true);
    expect(element.shadowRoot.textContent).toContain('Planning refresh.'); expect(refresh).not.toHaveBeenCalled();
    refreshState.mockResolvedValue({ preparing: false, paused: false, status: 'Published', preparationStage: 'Cancelled', preparationMessage: 'Preparation cancelled.' });
    button(element, 'Cancel preparation').click(); await settle(); await settle();
    expect(cancelPreparation).toHaveBeenCalledTimes(1); expect(refresh).not.toHaveBeenCalled();
    const calls = refreshState.mock.calls.length; element.remove(); jest.advanceTimersByTime(15000); await settle();
    expect(refreshState).toHaveBeenCalledTimes(calls);
});
