import { test } from 'node:test';
import assert from 'node:assert/strict';
import { inspectArchive, retirementOrder, sha256, parseArchiveResponse } from './legacy-archive.mjs';
const org = '00D000000000001AAA';
function fixture() {
    const payload = JSON.stringify({ format: 'metadata-legacy-archive-v1', orgId: org, object: retirementOrder[0], records: [{ Id: 'a01000000000001AAA', Context_Snippet__c: 'Original text' }] });
    return { format: 'metadata-legacy-archive-v1', orgId: org, counts: Object.fromEntries(retirementOrder.map((name, index) => [name, index ? 0 : 1])), pages: [{ payload, digest: sha256(payload) }] };
}
test('archive inspection preserves exact exported bytes and counts', () => assert.equal(inspectArchive(fixture(), org).records, 1));
test('changed archive content is rejected', () => { const archive = fixture(); archive.pages[0].payload += ' '; assert.throws(() => inspectArchive(archive, org), /checksum/); });
test('target mismatch, missing pages and duplicates are rejected', () => {
    assert.throws(() => inspectArchive(fixture(), '00D000000000002AAA'), /target/);
    const missing = fixture(); missing.pages = []; assert.throws(() => inspectArchive(missing, org), /counts/);
    const duplicate = fixture(); duplicate.pages.push(duplicate.pages[0]); assert.throws(() => inspectArchive(duplicate, org), /Duplicate/);
});
test('transport parser ignores the marker in echoed anonymous Apex source', () => {
    const logs = "Execute Anonymous: System.debug('ARCHIVE_RESULT:'+JSON.serialize(page));\n10:00:00|USER_DEBUG|[2]|ERROR|ARCHIVE_RESULT:{\"count\":25}\n";
    assert.deepEqual(parseArchiveResponse({ result: { success: true, logs } }), { count: 25 });
    assert.equal(parseArchiveResponse({ result: { success: true, logs: '10:00:00|USER_DEBUG|[2]|ERROR|ARCHIVE_RESULT:25\n' } }), 25);
});
test('missing receipts and Apex failures cannot be mistaken for successful deletion', () => {
    assert.throws(() => parseArchiveResponse({ result: { success: true, logs: "Execute Anonymous: System.debug('ARCHIVE_RESULT:25');" } }), /missing/);
    assert.throws(() => parseArchiveResponse({ result: { success: false, exceptionMessage: 'RETIREMENT_REVIEW_CHANGED' } }), /RETIREMENT_REVIEW_CHANGED/);
});

test('Base64 transport preserves XML-sensitive text and exact checksums', () => {
    const payload = JSON.stringify({ text: '  <tag>&amp; &lt; \r\n Unicode: \u00e9  ' });
    const wire = { payloadBase64: Buffer.from(payload).toString('base64'), digest: sha256(payload) };
    const result = parseArchiveResponse({ result: { success: true, logs: '0|USER_DEBUG|[1]|ERROR|ARCHIVE_RESULT:' + JSON.stringify(wire) } });
    assert.equal(result.payload, payload); assert.equal(sha256(result.payload), result.digest);
});
