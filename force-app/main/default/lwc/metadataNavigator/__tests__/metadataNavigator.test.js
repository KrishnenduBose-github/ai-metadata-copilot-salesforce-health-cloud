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

afterEach(() => { document.body.innerHTML = ''; jest.clearAllMocks(); });

async function query(rows) {
    search.mockResolvedValue({ rows, summary: 'Evidence scope', impactLevel: 'Unknown', matchCount: rows.length });
    const element = createElement('c-metadata-navigator', { is: MetadataNavigator });
    document.body.appendChild(element);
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

it('reports queued refresh as asynchronous rather than completed', async () => {
    refresh.mockResolvedValue({ status: 'Queued', indexedSuccessCount: 0, usageSuccessCount: 0, warningSummary: 'Refresh is asynchronous.' });
    const element = createElement('c-metadata-navigator', { is: MetadataNavigator });
    document.body.appendChild(element);
    button(element, 'Refresh Metadata Index').dispatchEvent(new CustomEvent('click'));
    await settle();
    expect(element.shadowRoot.textContent).toContain('Queued');
    expect(element.shadowRoot.textContent).toContain('Refresh is asynchronous.');
    expect(element.shadowRoot.textContent).not.toContain('Success:');
});
