// Selected actions cross the LWC boundary as primitives while legacy Apex DTO
// signatures remain unchanged for existing callers.
export function readSelectionResult(payload) {
    let result;
    try { result = JSON.parse(payload); }
    catch (error) { throw new Error('The server response could not be read. Reload the page or contact your metadata administrator.'); }
    if (!result || typeof result !== 'object' || Array.isArray(result)) {
        throw new Error('The server response is unavailable. Reload the page or contact your metadata administrator.');
    }
    return result;
}
