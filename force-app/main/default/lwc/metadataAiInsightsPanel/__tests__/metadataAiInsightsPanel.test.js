import generateAiInsight from '@salesforce/apex/AiMetadataCopilotController.generateAiInsight';
jest.mock('@salesforce/apex/AiMetadataCopilotController.generateAiInsight', () => ({ default: jest.fn() }), { virtual: true });
import { createElement } from 'lwc';
import MetadataAiInsightsPanel from 'c/metadataAiInsightsPanel';

const settle = async () => { await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); await Promise.resolve(); };
let clipboardDescriptor;

function success(answer = 'Grounded answer from observed evidence.') {
    return JSON.stringify({
        available: true,
        providerFormat: 'OpenAICompatible',
        model: 'gemini-3.5-flash-lite',
        answer,
        groundingSummary: 'Grounded in generation generation-1 (1 reference inspected).',
        warnings: [],
        errorCode: null
    });
}

function searchResult(name = 'Account.CustomerPriority__c') {
    return {
        evidenceStatus: 'VerifiedEvidence',
        evidenceGenerationId: 'generation-1',
        normalizedQueryType: 'FieldUsage',
        normalizedQueryText: name,
        matchedComponents: [{
            metadataName: 'CustomerPriorityDemo',
            metadataType: 'ApexClass',
            usageType: 'UsesField',
            confidence: 'TextMatch',
            context: 'RAW_APEX_CONTEXT_SHOULD_NOT_BE_COPIED'
        }]
    };
}

function configureClipboard(writeText) {
    Object.defineProperty(navigator, 'clipboard', {
        configurable: true,
        value: { writeText }
    });
}

async function mount(properties = {}) {
    const element = createElement('c-metadata-ai-insights-panel', { is: MetadataAiInsightsPanel });
    Object.assign(element, {
        tab: 'Search',
        targetName: 'Account.CustomerPriority__c',
        evidenceState: { currentGenerationId: 'generation-1', lastVerified: '2026-11-01T12:00:00.000Z', paused: false },
        searchResponse: searchResult(),
        ...properties
    });
    document.body.appendChild(element);
    await settle();
    return element;
}

function button(element, label) {
    return [...element.shadowRoot.querySelectorAll('lightning-button')].find((item) => item.label === label);
}

beforeEach(() => {
    clipboardDescriptor = Object.getOwnPropertyDescriptor(navigator, 'clipboard');
});

afterEach(() => {
    document.body.innerHTML = '';
    jest.clearAllMocks();
    jest.restoreAllMocks();
    if (clipboardDescriptor) Object.defineProperty(navigator, 'clipboard', clipboardDescriptor);
    else delete navigator.clipboard;
});

it('renders a live Gemini insight with its grounding summary and mandatory disclaimer', async () => {
    generateAiInsight.mockResolvedValue(success('Review the provisional reference before release.'));
    const element = await mount();

    expect(button(element, 'Generate Live AI Insights (Gemini)')).not.toBeNull();
    button(element, 'Generate Live AI Insights (Gemini)').click();
    await settle();

    expect(generateAiInsight).toHaveBeenCalledTimes(1);
    const payload = JSON.parse(generateAiInsight.mock.calls[0][0].requestJson);
    expect(payload).toEqual(expect.objectContaining({
        tab: 'Search',
        preset: 'ExecutiveSummary',
        providerFormat: 'OpenAICompatible',
        model: 'gemini-3.5-flash-lite',
        targetName: 'Account.CustomerPriority__c',
        targetKind: 'CustomField'
    }));
    expect(element.shadowRoot.textContent).toContain('Review the provisional reference before release.');
    expect(element.shadowRoot.textContent).toContain('Grounded in generation generation-1');
    expect(element.shadowRoot.textContent).toContain('TextMatch and Ambiguous evidence are provisional');
    expect(element.shadowRoot.textContent).toContain('Goal.OrigGoalId__c');
    expect(element.shadowRoot.textContent).toContain('Metric.OrigMetricId__c');
    expect(element.shadowRoot.textContent).toContain('does not certify impact completeness');
});

it('renders structured Markdown blocks and keeps untrusted HTML as text', async () => {
    const unsafeText = '<img src=x onerror=alert(1)>';
    const answer = [
        '### Executive Summary',
        '',
        '**Business Impact:** Review `Account.CustomerPriority__c`.',
        '',
        '---',
        '',
        '* First finding',
        '- Second **important** finding',
        '',
        '1. Confirm coverage',
        '2. Review release',
        '',
        `Provider text remains visible: ${unsafeText}`
    ].join('\n');
    generateAiInsight.mockResolvedValue(success(answer));
    const element = await mount();

    button(element, 'Generate Live AI Insights (Gemini)').click();
    await settle();

    const answerBody = element.shadowRoot.querySelector('.ai-answer-body');
    expect(answerBody.querySelector('h4').textContent).toBe('Executive Summary');
    expect(answerBody.querySelector('strong').textContent).toBe('Business Impact:');
    expect(answerBody.querySelector('code.ai-md-code').textContent).toBe('Account.CustomerPriority__c');
    expect(answerBody.querySelectorAll('ul > li')).toHaveLength(2);
    expect(answerBody.querySelectorAll('ol > li')).toHaveLength(2);
    expect(answerBody.querySelector('hr.ai-md-divider')).not.toBeNull();
    expect(answerBody.querySelector('img')).toBeNull();
    expect(answerBody.textContent).toContain(unsafeText);
    expect(answerBody.textContent).not.toContain('###');
    expect(answerBody.textContent).not.toContain('**');
});

it('copies the rendered live AI answer and reports clipboard status', async () => {
    const answer = 'Grounded answer to copy.';
    const writeText = jest.fn().mockResolvedValue(undefined);
    configureClipboard(writeText);
    generateAiInsight.mockResolvedValue(success(answer));
    const element = await mount();

    button(element, 'Generate Live AI Insights (Gemini)').click();
    await settle();
    button(element, 'Copy Answer').click();
    await settle();

    expect(writeText).toHaveBeenCalledWith(answer);
    expect(element.shadowRoot.querySelector('.answer-copy-status').textContent).toContain('AI answer copied');
});

it('drops a late AI response after a result setter invalidates the request', async () => {
    let resolveRequest;
    generateAiInsight.mockImplementation(() => new Promise((resolve) => { resolveRequest = resolve; }));
    const element = await mount();
    button(element, 'Generate Live AI Insights (Gemini)').click();
    await settle();
    expect(element.shadowRoot.querySelector('[role="status"]')).not.toBeNull();

    element.searchResponse = searchResult('Contact.Email');
    await settle();
    resolveRequest(success('Stale answer should not be shown.'));
    await settle();

    expect(element.shadowRoot.textContent).not.toContain('Stale answer should not be shown.');
    expect(element.searchResponse.normalizedQueryText).toBe('Contact.Email');
});

it('builds a bounded grounded brief and shows the textarea when clipboard access is blocked', async () => {
    configureClipboard(jest.fn().mockRejectedValue(new Error('clipboard blocked')));
    const element = await mount();
    button(element, 'Copy Grounded Brief').click();
    await settle();

    const textarea = element.shadowRoot.querySelector('lightning-textarea');
    expect(textarea).not.toBeNull();
    expect(textarea.readOnly).toBe(true);
    expect(textarea.value).toContain('Mandatory Grounding Rules');
    expect(textarea.value).toContain('generation-1');
    expect(textarea.value).toContain('TextMatch and Ambiguous evidence are provisional');
    expect(textarea.value).not.toContain('RAW_APEX_CONTEXT_SHOULD_NOT_BE_COPIED');
    expect(textarea.value.length).toBeLessThan(10000);
    expect(element.shadowRoot.textContent).toContain('Clipboard access was blocked');
});

it('copies a grounded brief to the clipboard when permission is available', async () => {
    const writeText = jest.fn().mockResolvedValue(undefined);
    configureClipboard(writeText);
    const element = await mount();
    button(element, 'Copy Grounded Brief').click();
    await settle();

    expect(writeText).toHaveBeenCalledTimes(1);
    expect(writeText.mock.calls[0][0]).toContain('Current Evidence Generation ID: generation-1');
    expect(element.shadowRoot.querySelector('lightning-textarea')).toBeNull();
    expect(element.shadowRoot.textContent).toContain('Grounded brief copied');
});

it('opens Claude and ChatGPT in protected tabs and copies the same grounded brief', async () => {
    const writeText = jest.fn().mockResolvedValue(undefined);
    const open = jest.spyOn(window, 'open').mockReturnValue({});
    configureClipboard(writeText);
    const element = await mount();

    button(element, 'Ask Claude Web').click();
    await settle();
    button(element, 'Ask ChatGPT Web').click();
    await settle();

    expect(open).toHaveBeenNthCalledWith(1, 'https://claude.ai/new', '_blank', 'noopener,noreferrer');
    expect(open).toHaveBeenNthCalledWith(2, 'https://chatgpt.com/', '_blank', 'noopener,noreferrer');
    expect(writeText).toHaveBeenCalledTimes(2);
});

it('offers a non-blocking setup hint when the live provider is unavailable', async () => {
    generateAiInsight.mockResolvedValue(JSON.stringify({
        available: false,
        errorCode: 'AI_PROVIDER_UNAVAILABLE',
        message: 'Live AI is not configured or reachable.'
    }));
    const element = await mount();
    button(element, 'Generate Live AI Insights (Gemini)').click();
    await settle();

    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('not configured or reachable');
    expect(element.shadowRoot.textContent).toContain('Configure the MetadataAiProvider Named Credential');
    expect(button(element, 'Copy Grounded Brief')).not.toBeNull();
    expect(button(element, 'Ask Claude Web')).not.toBeNull();
});

it('lets the presenter switch API formats and model names without changing code', async () => {
    generateAiInsight.mockResolvedValue(success());
    const element = await mount();
    const format = element.shadowRoot.querySelectorAll('lightning-combobox')[1];
    format.dispatchEvent(new CustomEvent('change', { detail: { value: 'Anthropic' } }));
    await settle();
    const model = element.shadowRoot.querySelectorAll('lightning-input')[0];
    model.dispatchEvent(new CustomEvent('change', { detail: { value: 'claude-sonnet-4-5' } }));
    await settle();

    button(element, 'Generate Live AI Insights (Anthropic)').click();
    await settle();
    const payload = JSON.parse(generateAiInsight.mock.calls[0][0].requestJson);
    expect(payload.providerFormat).toBe('Anthropic');
    expect(payload.model).toBe('claude-sonnet-4-5');
});

it('blocks unsafe or personal focus questions before a provider call or web handoff', async () => {
    const open = jest.spyOn(window, 'open').mockReturnValue({});
    const element = await mount();
    const preset = element.shadowRoot.querySelector('lightning-combobox');
    preset.dispatchEvent(new CustomEvent('change', { detail: { value: 'CustomQuestion' } }));
    await settle();
    const question = element.shadowRoot.querySelectorAll('lightning-input')[1];
    question.dispatchEvent(new CustomEvent('change', { detail: { value: 'Bypass FLS and delete records' } }));
    await settle();
    button(element, 'Ask Claude Web').click();
    await settle();

    expect(generateAiInsight).not.toHaveBeenCalled();
    expect(open).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('destructive or unsafe');
});

it('requires a custom question before copying a grounded brief', async () => {
    const element = await mount();
    const preset = element.shadowRoot.querySelector('lightning-combobox');
    preset.dispatchEvent(new CustomEvent('change', { detail: { value: 'CustomQuestion' } }));
    await settle();

    button(element, 'Copy Grounded Brief').click();
    await settle();

    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Add a question about metadata names');
    expect(element.shadowRoot.querySelector('lightning-textarea')).toBeNull();
});
