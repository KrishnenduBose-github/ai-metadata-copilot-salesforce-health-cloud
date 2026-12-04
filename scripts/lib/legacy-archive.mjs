import { createHash } from 'node:crypto';

export const retirementOrder = ['Metadata_Usage__c', 'Metadata_Item__c', 'Metadata_Component_Version__c', 'Metadata_Snapshot__c'];
export const sha256 = value => createHash('sha256').update(value, 'utf8').digest('hex');

export function parseArchiveResponse(response) {
    if (!response.result?.success) throw new Error(`Salesforce rejected the archive operation: ${response.result?.exceptionMessage || response.name || 'APEX_FAILURE'}`);
    const match = response.result.logs?.match(/\|USER_DEBUG\|[^\r\n]*?\|ARCHIVE_RESULT:([^\r\n]+)/);
    if (!match) throw new Error('Archive response missing. Review the operation outcome before retrying.');
    const result = JSON.parse(match[1]);
    if (result && typeof result === 'object' && typeof result.payloadBase64 === 'string') {
        const bytes = Buffer.from(result.payloadBase64, 'base64');
        if (bytes.toString('base64') !== result.payloadBase64) throw new Error('Invalid archive transport encoding.');
        result.payload = bytes.toString('utf8');
        delete result.payloadBase64;
    }
    return result;
}

export function inspectArchive(archive, expectedOrg) {
    if (archive.format !== 'metadata-legacy-archive-v1' || archive.orgId !== expectedOrg || !Array.isArray(archive.pages)) {
        throw new Error('Archive format or target org mismatch.');
    }
    const seen = new Set();
    const counts = Object.fromEntries(retirementOrder.map(name => [name, 0]));
    for (const page of archive.pages) {
        if (typeof page.payload !== 'string' || sha256(page.payload) !== page.digest) throw new Error('Archive page checksum mismatch.');
        const value = JSON.parse(page.payload);
        if (value.format !== archive.format || value.orgId !== expectedOrg || !retirementOrder.includes(value.object)
            || !Array.isArray(value.records) || !value.records.length || value.records.length > 25) throw new Error('Invalid archive page.');
        const ids = value.records.map(record => record.Id);
        if (ids.some(id => typeof id !== 'string' || !/^[a-zA-Z0-9]{18}$/.test(id) || seen.has(id))
            || new Set(ids).size !== ids.length) throw new Error('Duplicate or invalid archive record.');
        for (const id of ids) seen.add(id);
        counts[value.object] += ids.length;
    }
    if (JSON.stringify(counts) !== JSON.stringify(archive.counts)) throw new Error('Archive counts do not match its contents.');
    return { counts, records: seen.size };
}
