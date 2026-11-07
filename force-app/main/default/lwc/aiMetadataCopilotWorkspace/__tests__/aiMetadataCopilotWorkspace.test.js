jest.mock('@salesforce/customPermission/Metadata_Copilot_Administrator', () => ({ default: true }), { virtual: true });
import { createElement } from 'lwc';
import Workspace from 'c/aiMetadataCopilotWorkspace';
import search from '@salesforce/apex/AiMetadataCopilotController.searchMetadataDirectFiltered';
import health from '@salesforce/apex/AiMetadataCopilotController.checkHealth';
import deployment from '@salesforce/apex/AiMetadataCopilotController.getDeploymentWorkspaceState';
import nextPage from '@salesforce/apex/AiMetadataCopilotController.getEvidenceSearchPage';
import selectedSearch from '@salesforce/apex/AiMetadataCopilotController.searchMetadataSelected';
import impact from '@salesforce/apex/AiMetadataCopilotController.analyzeImpactSelected';
jest.mock('@salesforce/apex/AiMetadataCopilotController.searchMetadataSelected', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.analyzeImpactSelected', () => ({ default: jest.fn() }), { virtual: true });
import refresh from '@salesforce/apex/AiMetadataCopilotController.refreshMetadataIndex';
import targets from '@salesforce/apex/MetadataNavigatorController.getMetadataTargets';
jest.mock('@salesforce/apex/MetadataNavigatorController.getMetadataTargets', () => ({ default: jest.fn() }), { virtual: true });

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
    element.shadowRoot.querySelector('[data-tab="search"]').click();
    await settle();
    element.shadowRoot.querySelector('lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'simple' } }));
    await settle();
    element.shadowRoot.querySelector('[data-field="searchQueryText"]').value = 'Account.Sample__c';
    [...element.shadowRoot.querySelectorAll('lightning-button')].find(item => item.label === 'Search').dispatchEvent(new CustomEvent('click'));
    await settle();
    return element;
}

it('starts on the guided Home screen and never runs work when navigating', async () => {
    health.mockResolvedValue({});
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace });
    document.body.appendChild(element); await settle();
    expect(element.shadowRoot.querySelector('lightning-tabset').activeTabValue).toBe('home');
    expect(element.shadowRoot.querySelectorAll('.task-card')).toHaveLength(6);
    expect(deployment).not.toHaveBeenCalled();
    element.shadowRoot.querySelector('[data-tab="impact"]').click(); await settle();
    expect(element.shadowRoot.querySelector('lightning-tabset').activeTabValue).toBe('impact');
    expect(impact).not.toHaveBeenCalled(); expect(refresh).not.toHaveBeenCalled(); expect(search).not.toHaveBeenCalled();
});

it('loads the selected picker from tab activation without requiring event bubbling', async () => {
    health.mockResolvedValue({});
    targets.mockResolvedValue({ status: 'Available', generationId: 'generation-1', options: [] });
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace });
    document.body.appendChild(element); await settle();
    const tabs = element.shadowRoot.querySelector('lightning-tabset');
    for (const value of ['search', 'impact', 'search']) {
        const tab = [...element.shadowRoot.querySelectorAll('lightning-tab')].find(item => item.value === value);
        tab.dispatchEvent(new CustomEvent('active')); await settle();
        expect(tabs.activeTabValue).toBe(value);
        expect(element.shadowRoot.querySelector(`c-metadata-target-picker[data-picker="${value}"]`)).not.toBeNull();
    }
    expect(search).not.toHaveBeenCalled(); expect(impact).not.toHaveBeenCalled(); expect(refresh).not.toHaveBeenCalled();
});

it('hands the completed selected target to Impact without running it or using a later draft', async () => {
    health.mockResolvedValue({});
    targets.mockImplementation(({ kind }) => Promise.resolve({ status: 'Available', generationId: 'generation-1', paused: false,
        options: kind === 'Object' ? [{ key: 'object-1', kind, label: 'Account', qualifiedName: 'Account' }]
            : [{ key: 'field-1', kind, label: 'Priority', qualifiedName: 'Account.Priority__c', ownerName: 'Account' }] }));
    selectedSearch.mockResolvedValue(JSON.stringify({ evidenceStatus: 'VerifiedEvidence', evidenceGenerationId: 'generation-1',
        normalizedQueryText: 'Account.Priority__c', normalizedQueryType: 'FieldUsage', matchedComponents: [], sourceTypeCounts: [], usageTypeCounts: [] }));
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace });
    document.body.appendChild(element); await settle();
    element.shadowRoot.querySelector('[data-tab="search"]').click(); await settle();
    const picker = element.shadowRoot.querySelector('c-metadata-target-picker');
    const target = { key: 'field-1', kind: 'CustomField', qualifiedName: 'Account.Priority__c', ownerName: 'Account', generationId: 'generation-1' };
    picker.dispatchEvent(new CustomEvent('targetchange', { detail: target })); await settle();
    [...element.shadowRoot.querySelectorAll('lightning-button')].find(item => item.label === 'Search').click(); await settle();
    expect(selectedSearch).toHaveBeenCalledWith({ queryText: target.qualifiedName, queryType: 'FieldUsage', sourceMetadataTypes: [], usageTypes: [], expectedGenerationId: 'generation-1', expectedIdentityKey: 'field-1' });
    picker.dispatchEvent(new CustomEvent('targetchange', { detail: { ...target, qualifiedName: 'Contact.Other__c' } }));
    [...element.shadowRoot.querySelectorAll('lightning-button')].find(item => item.label === 'Explore impact for this target').click(); await settle();
    expect(element.shadowRoot.querySelector('c-metadata-target-picker').value).toEqual(target);
    expect(impact).not.toHaveBeenCalled();
});

it('keeps failed health checks unknown instead of inventing zero counts', async () => {
    health.mockRejectedValue(new Error('Health unavailable'));
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace });
    document.body.appendChild(element); await settle();
    expect(element.shadowRoot.querySelector('.header-health').textContent).toContain('Items: Unknown');
    expect(element.shadowRoot.querySelector('.header-health').textContent).not.toContain('Items: 0');
});

it('coalesces deployment navigation reads while preserving explicit capture actions', async () => {
    health.mockResolvedValue({}); let finish;
    deployment.mockImplementation(() => new Promise(resolve => { finish = resolve; }));
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace });
    document.body.appendChild(element); await settle();
    element.shadowRoot.querySelector('[data-tab="deployment"]').click();
    const tab = [...element.shadowRoot.querySelectorAll('lightning-tab')].find(item => item.value === 'deployment');
    tab.dispatchEvent(new CustomEvent('active')); await settle();
    expect(deployment).toHaveBeenCalledTimes(1);
    finish({ snapshots: [], setupMessage: 'Choose an eligible baseline.' }); await settle();
    expect(element.shadowRoot.querySelector('.deploy-status').textContent).toContain('eligible baseline');
});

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

it('never treats an empty legacy result as verified absence of usage', async () => {
    const element = await query({ severity: 'Unknown', summary: 'Historical query', matchedComponents: [], sourceTypeCounts: [], usageTypeCounts: [] });
    expect(element.shadowRoot.querySelector('.empty-state').textContent).toContain('Historical coverage is unverified');
    expect(element.shadowRoot.querySelector('.empty-state').textContent).toContain('does not establish absence');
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
