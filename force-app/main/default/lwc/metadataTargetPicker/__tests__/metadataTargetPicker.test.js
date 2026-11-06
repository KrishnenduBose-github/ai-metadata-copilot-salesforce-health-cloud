import { createElement } from 'lwc';
import Picker from 'c/metadataTargetPicker';
import targets from '@salesforce/apex/MetadataNavigatorController.getMetadataTargets';
jest.mock('@salesforce/apex/MetadataNavigatorController.getMetadataTargets', () => ({ default: jest.fn() }), { virtual: true });
const settle = async () => { for (let i = 0; i < 8; i++) await Promise.resolve(); };
const account = { key: 'object-1', kind: 'Object', label: 'Account', qualifiedName: 'Account' };
const field = { key: 'field-1', kind: 'CustomField', label: 'Priority', qualifiedName: 'Account.Priority__c', ownerName: 'Account' };
const page = options => ({ status: 'Available', generationId: 'generation-1', paused: false, message: 'Catalog membership is not usage evidence.', options });
const combo = (element, label) => [...element.shadowRoot.querySelectorAll('lightning-combobox')].find(item => item.label === label);
afterEach(() => { document.body.innerHTML = ''; jest.clearAllMocks(); jest.useRealTimers(); });
async function mount() {
    const element = createElement('c-metadata-target-picker', { is: Picker });
    document.body.appendChild(element); await settle(); return element;
}
it('selects an exact qualified field and keeps its verified generation', async () => {
    targets.mockResolvedValueOnce(page([account])).mockResolvedValueOnce(page([field]));
    const element = await mount(); const selected = jest.fn(); element.addEventListener('targetchange', selected);
    combo(element, 'Choose object').dispatchEvent(new CustomEvent('change', { detail: { value: 'Account' } }));
    await settle();
    expect(targets).toHaveBeenLastCalledWith({ kind: 'CustomField', objectApiName: 'Account', queryText: '', expectedGenerationId: 'generation-1', cursor: null, pageSize: 20 });
    combo(element, 'Choose field').dispatchEvent(new CustomEvent('change', { detail: { value: field.qualifiedName } }));
    expect(selected.mock.calls.at(-1)[0].detail).toEqual({ ...field, generationId: 'generation-1' });
});
it('reports unavailable evidence and offers diagnostics without selecting a fake item', async () => {
    targets.mockResolvedValue({ status: 'Unavailable', paused: true, options: [], message: 'Verified catalog unavailable.' });
    const element = await mount();
    expect(combo(element, 'Choose object').options).toEqual([]);
    expect(element.shadowRoot.textContent).toContain('Verified catalog unavailable');
    const diagnostics = jest.fn(); element.addEventListener('diagnostics', diagnostics);
    [...element.shadowRoot.querySelectorAll('lightning-button')].find(button => button.label === 'View evidence diagnostics').click(); expect(diagnostics).toHaveBeenCalledTimes(1);
});
it('appends a page without duplicates and sends the signed scope', async () => {
    targets.mockResolvedValueOnce({ ...page([account]), nextCursor: 'signed-cursor' })
        .mockResolvedValueOnce(page([account, { ...account, key: 'object-2', qualifiedName: 'Contact', label: 'Contact' }]));
    const element = await mount(); element.shadowRoot.querySelector('lightning-button').click(); await settle();
    expect(combo(element, 'Choose object').options).toHaveLength(2);
    expect(targets.mock.calls[1][0].cursor).toBe('signed-cursor');
    expect(targets.mock.calls[1][0].expectedGenerationId).toBe('generation-1');
});
it('ignores obsolete responses after a debounced query and on disconnect', async () => {
    jest.useFakeTimers(); let oldReply;
    targets.mockImplementationOnce(() => new Promise(resolve => { oldReply = resolve; })).mockResolvedValueOnce(page([account]));
    const element = await mount(); const input = element.shadowRoot.querySelector('lightning-input');
    input.value = 'Account'; input.dispatchEvent(new CustomEvent('change'));
    jest.advanceTimersByTime(300); await settle();
    oldReply({ status: 'Restricted', options: [], message: 'obsolete restriction' }); await settle();
    expect(combo(element, 'Choose object').options[0].value).toBe('Account');
    expect(element.shadowRoot.textContent).not.toContain('obsolete');
    const changes = jest.fn(); element.addEventListener('targetchange', changes);
    input.value = 'Contact'; input.dispatchEvent(new CustomEvent('change')); document.body.removeChild(element);
    jest.advanceTimersByTime(300); await settle(); expect(targets).toHaveBeenCalledTimes(2);
});
it.each(['Restricted', 'GenerationChanged'])('clears stale selections on %s', async status => {
    targets.mockResolvedValueOnce(page([account])).mockResolvedValueOnce({ status, options: [], message: 'Choose metadata again.' });
    const element = await mount(); const changes = jest.fn(); element.addEventListener('targetchange', changes);
    combo(element, 'Choose object').dispatchEvent(new CustomEvent('change', { detail: { value: 'Account' } })); await settle();
    expect(combo(element, 'Choose object').value).toBe('');
    expect(combo(element, 'Choose field').disabled).toBe(true);
    expect(changes.mock.calls.at(-1)[0].detail).toBeNull();
});
