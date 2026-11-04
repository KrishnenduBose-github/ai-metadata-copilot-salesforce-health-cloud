import { createElement } from 'lwc';
import Workspace from 'c/aiMetadataCopilotWorkspace';
import search from '@salesforce/apex/AiMetadataCopilotController.searchMetadataDirectFiltered';
import health from '@salesforce/apex/AiMetadataCopilotController.checkHealth';
import deployment from '@salesforce/apex/AiMetadataCopilotController.getDeploymentWorkspaceState';
import nextPage from '@salesforce/apex/AiMetadataCopilotController.getEvidenceSearchPage';

jest.mock('@salesforce/apex/AiMetadataCopilotController.refreshMetadataIndex', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.searchMetadata', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.searchMetadataDirect', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.searchMetadataDirectFiltered', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.analyzeImpact', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.analyzeImpactDirect', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.getDependencyGraph', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.runSecurityAudit', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.runSecurityAuditDirect', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.compareEnvironments', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.getDeploymentWorkspaceState', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.captureDeploymentSnapshot', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.captureAndCompareDeployment', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.runOptimizationScan', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.checkHealth', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.getEvidenceSearchPage', () => ({ default: jest.fn() }), { virtual: true });

const settle = async () => { await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); };
afterEach(() => { document.body.innerHTML = ''; jest.clearAllMocks(); });

async function query(response) {
    health.mockResolvedValue({}); deployment.mockResolvedValue({ schemaReady: true, snapshots: [] });
    search.mockResolvedValue(response);
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace });
    document.body.appendChild(element);
    await settle();
    element.shadowRoot.querySelector('[data-field="searchQueryText"]').value = 'Account.Sample__c';
    [...element.shadowRoot.querySelectorAll('lightning-button')].find(item => item.label === 'Search').dispatchEvent(new CustomEvent('click'));
    await settle();
    return element;
}

it('uses captured relationship keys for evidence rows while retaining existing result columns', async () => {
    const element = await query({ severity: 'Unknown', summary: 'Published evidence', matchedComponents: [{ rowKey: 'evidence-key', usageId: null }], sourceTypeCounts: [], usageTypeCounts: [] });
    const table = element.shadowRoot.querySelector('lightning-datatable');
    expect(table.keyField).toBe('rowKey');
    expect(table.data[0].rowKey).toBe('evidence-key');
    expect(table.columns.some(column => column.fieldName === 'metadataName')).toBe(true);
});

it('does not describe restricted evidence as a zero-usage result', async () => {
    const element = await query({ severity: 'Unknown', evidenceStatus: 'Restricted', summary: 'Evidence access is restricted.', matchedComponents: [], sourceTypeCounts: [], usageTypeCounts: [] });
    expect(element.shadowRoot.querySelector('.empty-state').textContent).toBe('Evidence access is restricted.');
    expect(element.shadowRoot.querySelector('lightning-datatable')).toBeNull();
});

it('labels empty verified pages with unknown relevant coverage', async () => {
    const element = await query({ severity: 'Unknown', evidenceStatus: 'VerifiedEvidence', summary: 'Published evidence', matchedComponents: [], sourceTypeCounts: [], usageTypeCounts: [] });
    expect(element.shadowRoot.querySelector('.empty-state').textContent).toContain('coverage remains unknown');
});

it('appends a continuation only from the pinned generation and query scope', async () => {
    const element = await query({ severity: 'Unknown', evidenceStatus: 'VerifiedEvidence', evidenceGenerationId: 'generation-1',
        nextCursor: 'signed-cursor', normalizedQueryType: 'FieldUsage', normalizedQueryText: 'Account.Sample__c',
        matchedComponents: [{ rowKey: 'first' }], sourceTypeCounts: [], usageTypeCounts: [] });
    nextPage.mockResolvedValue({ evidenceStatus: 'VerifiedEvidence', evidenceGenerationId: 'generation-1', nextCursor: null, matchedComponents: [{ rowKey: 'second' }] });
    element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(new CustomEvent('loadmore'));
    await settle();
    expect(nextPage).toHaveBeenCalledWith({ kind: 'CustomField', alias: 'Account.Sample__c', cursor: 'signed-cursor', sourceTypes: [], usageTypes: [] });
    expect(element.shadowRoot.querySelector('lightning-datatable').data.map(row => row.rowKey)).toEqual(['first', 'second']);
});

it('never merges a different generation into existing rows', async () => {
    const element = await query({ severity: 'Unknown', evidenceStatus: 'VerifiedEvidence', evidenceGenerationId: 'generation-1',
        nextCursor: 'signed-cursor', normalizedQueryType: 'FieldUsage', normalizedQueryText: 'Account.Sample__c',
        matchedComponents: [{ rowKey: 'first' }], sourceTypeCounts: [], usageTypeCounts: [] });
    nextPage.mockResolvedValue({ evidenceStatus: 'VerifiedEvidence', evidenceGenerationId: 'generation-2', matchedComponents: [{ rowKey: 'second' }] });
    element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(new CustomEvent('loadmore'));
    await settle();
    expect(element.shadowRoot.querySelector('lightning-datatable').data.map(row => row.rowKey)).toEqual(['first']);
    expect(element.shadowRoot.textContent).toContain('Evidence generation changed');
});

it.each(['page', 'restricted', 'error'])('ignores an obsolete %s response after a new search in the same generation', async outcome => {
    const response = { severity: 'Unknown', evidenceStatus: 'VerifiedEvidence', evidenceGenerationId: 'generation-1',
        nextCursor: 'cursor-a', normalizedQueryType: 'FieldUsage', normalizedQueryText: 'Account.Sample__c',
        matchedComponents: [{ rowKey: 'a' }], sourceTypeCounts: [], usageTypeCounts: [] };
    const element = await query(response);
    let resolvePage; let rejectPage;
    nextPage.mockImplementation(() => new Promise((resolve, reject) => { resolvePage = resolve; rejectPage = reject; }));
    element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(new CustomEvent('loadmore'));
    search.mockResolvedValue({ ...response, normalizedQueryText: 'Contact.Other__c', nextCursor: null, matchedComponents: [{ rowKey: 'b' }] });
    element.shadowRoot.querySelector('[data-field="searchQueryText"]').value = 'Contact.Other__c';
    [...element.shadowRoot.querySelectorAll('lightning-button')].find(item => item.label === 'Search').dispatchEvent(new CustomEvent('click'));
    await settle();
    if (outcome === 'error') rejectPage(new Error('obsolete failure'));
    else resolvePage(outcome === 'restricted' ? { evidenceStatus: 'Restricted', summary: 'obsolete restriction' }
        : { ...response, nextCursor: null, matchedComponents: [{ rowKey: 'a2' }] });
    await settle();
    expect(element.shadowRoot.querySelector('lightning-datatable').data.map(row => row.rowKey)).toEqual(['b']);
    expect(element.shadowRoot.textContent).not.toContain('obsolete');
});

it('updates the visible paused status when loading a verified continuation', async () => {
    const response = { severity: 'Unknown', evidenceStatus: 'VerifiedEvidence', evidenceGenerationId: 'generation-1',
        nextCursor: 'cursor-a', summary: 'Published evidence', normalizedQueryType: 'FieldUsage', normalizedQueryText: 'Account.Sample__c',
        matchedComponents: [{ rowKey: 'a' }], sourceTypeCounts: [], usageTypeCounts: [] };
    const element = await query(response);
    nextPage.mockResolvedValue({ ...response, nextCursor: null, paused: true, summary: 'Paused: last verified yesterday.', matchedComponents: [{ rowKey: 'a2' }] });
    element.shadowRoot.querySelector('lightning-datatable').dispatchEvent(new CustomEvent('loadmore'));
    await settle();
    expect(element.shadowRoot.textContent).toContain('Paused: last verified yesterday.');
    expect(element.shadowRoot.querySelector('lightning-datatable').data.map(row => row.rowKey)).toEqual(['a', 'a2']);
});

it('shows unknown diagnostic counts when verified evidence is unavailable', async () => {
    health.mockResolvedValueOnce({ indexedItemCount: null, usageRecordCount: null, snapshotCount: 1 });
    const element = await query({ severity: 'Unknown', evidenceStatus: 'Unavailable', summary: 'No published evidence',
        matchedComponents: [], sourceTypeCounts: [], usageTypeCounts: [] });
    expect(element.shadowRoot.textContent).toContain('Items: Unknown | Relationships: Unknown | Snapshots: 1');
});
