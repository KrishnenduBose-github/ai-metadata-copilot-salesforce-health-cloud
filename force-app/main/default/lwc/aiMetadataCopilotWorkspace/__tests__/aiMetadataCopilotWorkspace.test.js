import evidenceStatus from '@salesforce/apex/AiMetadataCopilotController.getEvidenceStatus';
import cancelPreparation from '@salesforce/apex/AiMetadataCopilotController.cancelRefreshPreparation';
jest.mock('@salesforce/apex/AiMetadataCopilotController.getEvidenceStatus', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.cancelRefreshPreparation', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/customPermission/Metadata_Copilot_Administrator', () => ({ default: true }), { virtual: true });
import { createElement } from 'lwc';
import Workspace from 'c/aiMetadataCopilotWorkspace';
import search from '@salesforce/apex/AiMetadataCopilotController.searchMetadataDirectFiltered';
import health from '@salesforce/apex/AiMetadataCopilotController.checkHealth';
import deployment from '@salesforce/apex/AiMetadataCopilotController.getDeploymentWorkspaceState';
import capture from '@salesforce/apex/AiMetadataCopilotController.requestDeploymentCaptureV1';
import captureStatus from '@salesforce/apex/AiMetadataCopilotController.getDeploymentCaptureStatusV1';
import restartCapture from '@salesforce/apex/AiMetadataCopilotController.restartDeploymentCaptureV1';
import comparePreview from '@salesforce/apex/AiMetadataCopilotController.compareSnapshotsPreview';
jest.mock('@salesforce/apex/AiMetadataCopilotController.requestDeploymentCaptureV1', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.getDeploymentCaptureStatusV1', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.restartDeploymentCaptureV1', () => ({ default: jest.fn() }), { virtual: true });
import nextPage from '@salesforce/apex/AiMetadataCopilotController.getEvidenceSearchPage';
import selectedSearch from '@salesforce/apex/AiMetadataCopilotController.searchMetadataSelected';
import impact from '@salesforce/apex/AiMetadataCopilotController.analyzeImpactSelected';
import analyzeImpactPreview from '@salesforce/apex/AiMetadataCopilotController.analyzeImpactPreview';
import runSecurityAuditPreview from '@salesforce/apex/AiMetadataCopilotController.runSecurityAuditPreview';
import runOptimizationPreview from '@salesforce/apex/AiMetadataCopilotController.runOptimizationPreview';
jest.mock('@salesforce/apex/AiMetadataCopilotController.searchMetadataSelected', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.analyzeImpactSelected', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.analyzeImpactPreview', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.runSecurityAuditPreview', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.compareSnapshotsPreview', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.runOptimizationPreview', () => ({ default: jest.fn() }), { virtual: true });
import refresh from '@salesforce/apex/AiMetadataCopilotController.refreshMetadataIndex';
import targets from '@salesforce/apex/MetadataNavigatorController.getMetadataTargets';
jest.mock('@salesforce/apex/MetadataNavigatorController.getMetadataTargets', () => ({ default: jest.fn() }), { virtual: true });

jest.mock('@salesforce/apex/AiMetadataCopilotController.refreshMetadataIndex', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.searchMetadata', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.searchMetadataDirect', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.searchMetadataDirectFiltered', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.analyzeImpact', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.getDependencyGraph', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.runSecurityAudit', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.getDeploymentWorkspaceState', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.captureDeploymentSnapshot', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.captureAndCompareDeployment', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.checkHealth', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AiMetadataCopilotController.getEvidenceSearchPage', () => ({ default: jest.fn() }), { virtual: true });

const settle = async () => { await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); };
afterEach(() => { document.body.innerHTML = ''; jest.useRealTimers(); jest.clearAllMocks(); });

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

async function activateTab(element, value) {
    const tab = [...element.shadowRoot.querySelectorAll('lightning-tab')].find(item => item.value === value);
    tab.dispatchEvent(new CustomEvent('active'));
    await settle();
    return tab;
}

function expectInsightHidden(element, insightTab) {
    const insightPanel = [...element.shadowRoot.querySelectorAll('c-metadata-ai-insights-panel')]
        .find(item => item.tab === insightTab);
    expect(insightPanel).toBeUndefined();
}

function expectInsightAboveSummary(element, insightTab, summary) {
    const insightPanel = [...element.shadowRoot.querySelectorAll('c-metadata-ai-insights-panel')]
        .find(item => item.tab === insightTab);
    const resultSummary = [...element.shadowRoot.querySelectorAll('.card-summary')]
        .find(item => item.textContent.trim() === summary);
    const resultCard = resultSummary && resultSummary.closest('.card');
    expect(insightPanel).toBeDefined();
    expect(resultCard).toBeDefined();
    expect(insightPanel.compareDocumentPosition(resultCard) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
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

it('keeps each AI insight hidden until results arrive and places it before that tab results', async () => {
    health.mockResolvedValue({});
    deployment.mockResolvedValue({ schemaReady: true, snapshots: [] });
    search.mockResolvedValue({
        evidenceStatus: 'VerifiedEvidence',
        evidenceGenerationId: 'generation-1',
        normalizedQueryType: 'FieldUsage',
        normalizedQueryText: 'Account.Sample__c',
        severity: 'Low',
        summary: 'Search result',
        matchedComponents: [{ rowKey: 'apex:SampleClass', metadataType: 'ApexClass', metadataName: 'SampleClass', usageType: 'UsesField', confidence: 'Structural' }],
        sourceTypeCounts: [],
        usageTypeCounts: []
    });
    analyzeImpactPreview.mockResolvedValue(JSON.stringify({
        severity: 'Medium',
        summary: 'Impact result',
        deploymentCautions: ['Review dynamic reference coverage.'],
        rollbackChecklist: ['Keep a recent metadata snapshot before deployment.'],
        regressionTestAreas: ['Account automation'],
        impactedComponents: [{ metadataType: 'ApexClass', metadataName: 'SampleClass' }],
        dependencyGraph: {
            rootKey: 'Account.Sample__c',
            nodes: [{ key: 'root', depth: 0, metadataType: 'CustomField', apiName: 'Account.Sample__c', label: 'Account.Sample__c', category: 'Root', direction: 'Root', confidence: 'Structural', evidence: 'Captured relationship' }],
            edges: [],
            maxDepth: 0,
            directDependencyCount: 0,
            transitiveDependencyCount: 0
        }
    }));
    runSecurityAuditPreview.mockResolvedValue(JSON.stringify({ severity: 'Low', summary: 'Security result', findings: [{ summary: 'Sample access finding' }] }));
    runOptimizationPreview.mockResolvedValue(JSON.stringify({ severity: 'Low', summary: 'Optimization result', findings: [{ metadataKey: 'ApexClass:SampleClass', findingType: 'Review', severity: 'Low', summary: 'Sample finding' }] }));

    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace });
    document.body.appendChild(element);
    await settle();

    const searchTab = await activateTab(element, 'search');
    expectInsightHidden(element, 'Search');
    searchTab.querySelector('lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'simple' } }));
    await settle();
    searchTab.querySelector('[data-field="searchQueryText"]').value = 'Account.Sample__c';
    [...searchTab.querySelectorAll('lightning-button')].find(item => item.label === 'Search').click();
    await settle();
    expectInsightAboveSummary(element, 'Search', 'Search result');

    const impactTab = await activateTab(element, 'impact');
    expectInsightHidden(element, 'Impact');
    impactTab.querySelector('lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'simple' } }));
    await settle();
    impactTab.querySelector('[data-field="impactQueryText"]').value = 'Account.Sample__c';
    impactTab.querySelector('[data-action="analyze"]').click();
    await settle();
    expectInsightAboveSummary(element, 'Impact', 'Impact result');
    expect(analyzeImpactPreview).toHaveBeenCalledWith({
        queryText: 'Account.Sample__c', queryType: 'FieldUsage', userPrompt: null,
        expectedGenerationId: null, expectedIdentityKey: null
    });
    expect(element.shadowRoot.textContent).toContain('Read-only preview - 0 records saved');
    expect(element.shadowRoot.textContent).toContain('Keep a recent metadata snapshot before deployment.');
    expect(element.shadowRoot.textContent).toContain('Account automation');

    const securityTab = await activateTab(element, 'security');
    expectInsightHidden(element, 'Security');
    securityTab.querySelector('[data-field="securityPrompt"]').value = 'Account.Sample__c';
    [...securityTab.querySelectorAll('lightning-button')].find(item => item.label === 'Audit').click();
    await settle();
    expectInsightAboveSummary(element, 'Security', 'Security result');
    expect(runSecurityAuditPreview).toHaveBeenCalledWith({ promptText: 'Account.Sample__c' });

    const optimizeTab = await activateTab(element, 'optimization');
    expectInsightHidden(element, 'Optimize');
    [...optimizeTab.querySelectorAll('lightning-button')].find(item => item.label === 'Run Scan').click();
    await settle();
    expectInsightAboveSummary(element, 'Optimize', 'Optimization result');
    expect(runOptimizationPreview).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.textContent).toContain('Read-only preview - 0 records saved');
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

it('hands the completed selected target to Impact and validates it through the preview endpoint', async () => {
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
    expect(analyzeImpactPreview).not.toHaveBeenCalled();
    element.shadowRoot.querySelector('[data-tab="impact"]').click(); await settle();
    const analyzeButton = [...element.shadowRoot.querySelectorAll('lightning-button')].find(item => item.label === 'Analyze');
    analyzeButton.click(); await settle();
    expect(analyzeImpactPreview).toHaveBeenCalledWith({
        queryText: target.qualifiedName, queryType: 'FieldUsage', userPrompt: null,
        expectedGenerationId: 'generation-1', expectedIdentityKey: 'field-1'
    });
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

async function deployWorkspace(snapshots = [], state = {}) {
    deployment.mockResolvedValue({ snapshotStorageReady: true, snapshots, ...state });
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace });
    document.body.appendChild(element);
    element.shadowRoot.querySelector('[data-tab="deployment"]').click();
    await settle();
    return element;
}
const deployButton = (element, label) => [...element.shadowRoot.querySelectorAll('lightning-button')].find(button => button.label === label);

it('shows queued capture as pending and only selects a verified saved baseline', async () => {
    jest.useFakeTimers();
    capture.mockResolvedValue({ runId: 'run-1', state: 'Queued', saved: false, verified: false, message: 'Snapshot queued.' });
    const element = await deployWorkspace();
    deployButton(element, '1. Capture baseline').click(); await settle();
    expect(element.shadowRoot.textContent).toContain('Snapshot queued.');
    expect(comparePreview).not.toHaveBeenCalled();
    const snapshot = { snapshotKey: 'snapshot-1', label: 'Baseline', verified: true };
    deployment.mockResolvedValue({ snapshotStorageReady: true, snapshots: [snapshot] });
    captureStatus.mockResolvedValue({ runId: 'run-1', state: 'Completed', saved: true, verified: true, snapshot, message: 'Verified snapshot saved.' });
    jest.advanceTimersByTime(2000); await settle(); await settle();
    expect(captureStatus).toHaveBeenCalledWith({ runId: 'run-1' });
    expect([...element.shadowRoot.querySelectorAll('lightning-combobox')].find(box => box.label === 'Baseline snapshot').value).toBe('snapshot-1');
    expect(comparePreview).not.toHaveBeenCalled();
});

it('stops capture polling on navigation and disconnect', async () => {
    jest.useFakeTimers();
    capture.mockResolvedValue({ runId: 'run-2', state: 'Queued', saved: false, message: 'Queued' });
    const element = await deployWorkspace();
    deployButton(element, '1. Capture baseline').click(); await settle();
    element.shadowRoot.querySelector('[data-tab="search"]').click(); await settle();
    jest.advanceTimersByTime(10000); await settle();
    expect(captureStatus).not.toHaveBeenCalled();
    document.body.removeChild(element);
    jest.advanceTimersByTime(10000);
    expect(captureStatus).not.toHaveBeenCalled();
});

it('does not compare a capture after its baseline selection changes', async () => {
    jest.useFakeTimers();
    const snapshots = [{ snapshotKey: 'baseline-a', label: 'A' }, { snapshotKey: 'baseline-b', label: 'B' }];
    const element = await deployWorkspace(snapshots);
    capture.mockResolvedValue({ runId: 'run-3', state: 'Queued', saved: false });
    deployButton(element, '2. Capture current + compare').click(); await settle();
    [...element.shadowRoot.querySelectorAll('lightning-combobox')].find(box => box.label === 'Baseline snapshot')
        .dispatchEvent(new CustomEvent('change', { detail: { value: 'baseline-b' } }));
    captureStatus.mockResolvedValue({ runId: 'run-3', state: 'Completed', saved: true, verified: true, snapshot: { snapshotKey: 'new-target' } });
    jest.advanceTimersByTime(2000); await settle(); await settle();
    expect(comparePreview).not.toHaveBeenCalled();
});

it('allows an existing comparison while capture is blocked and leaves unknown readiness unscored', async () => {
    const element = await deployWorkspace([{ snapshotKey: 'baseline', label: 'A' }, { snapshotKey: 'target', label: 'B' }], {
        snapshotStorageReady: false, setupMessage: 'Insufficient storage for a new capture.'
    });
    expect(element.shadowRoot.textContent).toContain('Insufficient storage for a new capture.');
    expect(deployButton(element, '1. Capture baseline').disabled).toBe(true);
    expect(deployButton(element, '3. Compare selected').disabled).toBe(false);
    comparePreview.mockResolvedValue(JSON.stringify({ comparisonReady: true, comparisonStatus: 'Available', readinessScore: null,
        readinessStatus: 'ReadinessBlocked', coverageStatus: 'Unknown', findings: [], summary: 'Scoped comparison only.' }));
    deployButton(element, '3. Compare selected').click(); await settle();
    expect(comparePreview).toHaveBeenCalledWith({ baselineSnapshotId: 'baseline', targetSnapshotId: 'target' });
    expect(element.shadowRoot.textContent).toContain('Not assessed');
    expect(element.shadowRoot.textContent).toContain('Readiness blocked');
    expect(element.shadowRoot.textContent).toContain('Comparison calculated; assessment was not saved.');
    expect(element.shadowRoot.textContent).toContain('Read-only preview - 0 records saved');
    expect(element.shadowRoot.textContent).not.toContain('Readiness: 100');
});

it('renders observed component drift and advisory guidance with the restricted coverage warning', async () => {
    const element = await deployWorkspace([
        { snapshotKey: 'baseline', label: 'Demo baseline' },
        { snapshotKey: 'target', label: 'Demo release candidate' }
    ]);
    comparePreview.mockResolvedValue(JSON.stringify({
        comparisonReady: true,
        comparisonStatus: 'Available',
        readinessScore: null,
        readinessStatus: 'ReadinessBlocked',
        coverageStatus: 'Unknown',
        coverageComplete: false,
        blockerCodes: ['SNAPSHOT_RESTRICTED_COVERAGE', 'SNAPSHOT_ACCESS_RESTRICTED'],
        addedCount: 1,
        removedCount: 0,
        changedCount: 1,
        findings: [
            { findingType: 'ChangedMetadata', severity: 'Medium', metadataKey: 'key-gate', componentName: 'DemoReleaseGate', summary: 'Checksum changed.' },
            { findingType: 'MissingInSource', severity: 'Medium', metadataKey: 'key-audit', componentName: 'DemoReleaseAudit', summary: 'Only in target.' }
        ],
        rollbackChecklist: ['Include DemoReleaseGate in the backout deployment package.', 'Include DemoReleaseAudit in the backout deployment package.'],
        testChecklist: ['Test metadata path related to DemoReleaseGate.', 'Test metadata path related to DemoReleaseAudit.'],
        summary: '2 observed changes. Coverage remains Partial/Unknown.',
        explanation: 'Some snapshot items were withheld by your metadata access permissions. Observed counts do not prove zero uncaptured or inaccessible changes or deployment safety. Readiness remains blocked.'
    }));

    deployButton(element, '3. Compare selected').click(); await settle();

    const warning = element.shadowRoot.querySelector('[role="alert"]');
    expect(warning.textContent).toContain('Observed (Partial/Unknown Coverage)');
    expect(warning.textContent).toContain('SNAPSHOT_RESTRICTED_COVERAGE');
    expect(warning.textContent).toContain('Some snapshot items were withheld by your metadata access permissions.');
    expect(warning.textContent).toContain('do not prove zero uncaptured or inaccessible changes or deployment safety');
    expect(warning.textContent).not.toContain('NeverInstalledBase__c.PrivateField__c');
    expect(warning.textContent).not.toContain('69');
    expect(element.shadowRoot.textContent).toContain('Readiness blocked');
    expect(element.shadowRoot.textContent).toContain('Observed added: 1');
    expect(element.shadowRoot.textContent).toContain('Observed removed: 0');
    expect(element.shadowRoot.textContent).toContain('Observed changed: 1');
    expect(element.shadowRoot.querySelector('lightning-datatable').data.map(row => row.componentName))
        .toEqual(['DemoReleaseGate', 'DemoReleaseAudit']);
    expect(element.shadowRoot.textContent).toContain('Advisory rollback checklist');
    expect(element.shadowRoot.textContent).toContain('Regression test guidance');
    expect(element.shadowRoot.textContent).toContain('Include DemoReleaseGate in the backout deployment package.');
    expect(element.shadowRoot.textContent).toContain('Test metadata path related to DemoReleaseAudit.');
});

it('does not render observed drift or guidance for blocked snapshot pairs', async () => {
    const element = await deployWorkspace([
        { snapshotKey: 'legacy', label: 'Legacy snapshot' },
        { snapshotKey: 'verified', label: 'Verified snapshot' }
    ]);
    comparePreview.mockResolvedValue(JSON.stringify({
        comparisonReady: false,
        comparisonStatus: 'Blocked',
        readinessScore: null,
        readinessStatus: 'ReadinessBlocked',
        coverageStatus: 'Restricted',
        coverageComplete: false,
        blockerCodes: ['SNAPSHOT_LEGACY_UNVERIFIED'],
        addedCount: null,
        removedCount: null,
        changedCount: null,
        findings: [],
        rollbackChecklist: [],
        testChecklist: [],
        summary: 'Snapshot comparison is blocked.',
        explanation: 'Verify snapshot eligibility before retrying.'
    }));

    deployButton(element, '3. Compare selected').click(); await settle();

    expect(element.shadowRoot.textContent).toContain('Readiness blocked');
    expect(element.shadowRoot.textContent).toContain('Snapshot comparison is blocked.');
    expect(element.shadowRoot.querySelector('[role="alert"]')).toBeNull();
    expect(element.shadowRoot.querySelector('lightning-datatable')).toBeNull();
    expect(element.shadowRoot.textContent).not.toContain('Added:');
    expect(element.shadowRoot.textContent).not.toContain('Observed added:');
    expect(element.shadowRoot.textContent).not.toContain('Advisory rollback checklist');
    expect(element.shadowRoot.textContent).not.toContain('Regression test guidance');
});

it('requires an explicit fresh-capture click after failure and keeps the baseline', async () => {
    jest.useFakeTimers();
    const element = await deployWorkspace([{ snapshotKey: 'protected-baseline', label: 'Saved baseline' }]);
    capture.mockResolvedValue({ runId: 'failed-run', state: 'Queued', saved: false });
    deployButton(element, '2. Capture current + compare').click(); await settle();
    const snapshots = [{ snapshotKey: 'protected-baseline', label: 'Saved baseline' }];
    deployment.mockResolvedValue({ snapshotStorageReady: false, snapshotRestartReady: false, paused: true, snapshots,
        captureBlockerCode: 'SNAPSHOT_STORAGE_MEASUREMENT_REQUIRED', setupMessage: 'Record a new verified storage reading.' });
    captureStatus.mockResolvedValue({ runId: 'failed-run', state: 'Incomplete', saved: false, message: 'Capture incomplete. Manual restart required.' });
    jest.advanceTimersByTime(2000); await settle(); await settle();
    jest.advanceTimersByTime(10000); await settle();
    expect(restartCapture).not.toHaveBeenCalled();
    expect(capture).toHaveBeenCalledTimes(1);
    expect([...element.shadowRoot.querySelectorAll('lightning-combobox')].find(box => box.label === 'Baseline snapshot').value).toBe('protected-baseline');
    expect(element.shadowRoot.textContent).toContain('Record a new verified storage reading.');
    expect(deployButton(element, 'Start fresh current capture').disabled).toBe(true);
    deployment.mockResolvedValue({ snapshotStorageReady: false, snapshotRestartReady: true, paused: true, snapshots });
    deployButton(element, 'Check capture availability').click(); await settle();
    expect(deployButton(element, 'Start fresh current capture').disabled).toBe(false);
    restartCapture.mockResolvedValue({ runId: 'fresh-run', state: 'Queued', saved: false });
    deployButton(element, 'Start fresh current capture').click(); await settle();
    expect(restartCapture).toHaveBeenCalledTimes(1);
    expect(comparePreview).not.toHaveBeenCalled();
});

it('shows storage preparation, blocks duplicate refresh and keeps current metadata selection usable', async () => {
    jest.useFakeTimers();
    evidenceStatus.mockResolvedValue({ preparing: true, paused: false, currentGenerationId: 'current', status: 'Preparing', preparationStage: 'WaitingForStorage', preparationMessage: 'Current metadata remains available.', nextCheckAt: '2026-11-18T09:00:00Z', requiredKb: 1708, availableKb: 1404 });
    health.mockResolvedValue({ lastSuccessfulRefreshStatus: 'Published' });
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace }); document.body.appendChild(element); await settle();
    element.shadowRoot.querySelector('[data-tab="admin"]').click(); await settle();
    expect(element.shadowRoot.textContent).toContain('Waiting for storage measurement');
    expect(element.shadowRoot.textContent).toContain('1708 KB required');
    expect([...element.shadowRoot.querySelectorAll('lightning-button')].find(button => button.label === 'Refresh Metadata').disabled).toBe(true);
    expect(refresh).not.toHaveBeenCalled();
    element.shadowRoot.querySelector('[data-tab="search"]').click(); await settle();
    expect(element.shadowRoot.querySelector('c-metadata-target-picker')).not.toBeNull();
});
it('cancels preparation explicitly and polls status without starting another refresh', async () => {
    jest.useFakeTimers(); health.mockResolvedValue({});
    evidenceStatus.mockResolvedValue({ preparing: true, paused: false, status: 'Preparing', preparationStage: 'Cleanup' });
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace }); document.body.appendChild(element); await settle();
    element.shadowRoot.querySelector('[data-tab="admin"]').click(); await settle();
    evidenceStatus.mockResolvedValue({ preparing: false, paused: false, status: 'Published', preparationStage: 'Cancelled', preparationMessage: 'Preparation cancelled.' });
    [...element.shadowRoot.querySelectorAll('lightning-button')].find(button => button.label === 'Cancel preparation').click(); await settle(); await settle();
    expect(cancelPreparation).toHaveBeenCalledTimes(1); expect(refresh).not.toHaveBeenCalled();
    expect(element.shadowRoot.textContent).toContain('Preparation cancelled.');
    const calls = evidenceStatus.mock.calls.length; jest.advanceTimersByTime(15000); await settle();
    expect(evidenceStatus).toHaveBeenCalledTimes(calls);
});
it('polls queued preparation and stops polling when disconnected', async () => {
    jest.useFakeTimers(); health.mockResolvedValue({});
    evidenceStatus.mockResolvedValue({ preparing: true, paused: false, status: 'Preparing', preparationStage: 'Planning' });
    const element = createElement('c-ai-metadata-copilot-workspace', { is: Workspace }); document.body.appendChild(element); await settle();
    const first = evidenceStatus.mock.calls.length; jest.advanceTimersByTime(5000); await settle();
    expect(evidenceStatus).toHaveBeenCalledTimes(first + 1);
    element.remove(); const last = evidenceStatus.mock.calls.length; jest.advanceTimersByTime(15000); await settle();
    expect(evidenceStatus).toHaveBeenCalledTimes(last); expect(refresh).not.toHaveBeenCalled();
});
