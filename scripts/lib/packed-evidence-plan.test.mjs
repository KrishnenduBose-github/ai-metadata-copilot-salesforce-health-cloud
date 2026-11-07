import test from 'node:test';
import assert from 'node:assert/strict';
import { buildPackedPlan, countParts } from './packed-evidence-plan.mjs';
const digest = character => character.repeat(64);
function report() {
    return {
        model: 'packed-staging-proposal-v1', identityVersion: 'evidence-v2', sourceCount: 1, expectedExceptions: 0,
        counts: { ApexClass: 1, Flow: 0, CustomField: 0 }, dml: 0,
        inventoryRoot: digest('1'), catalogRoot: digest('2'), policyDigest: digest('3'), controlPolicyDigest: digest('0'),
        owners: [{ key: digest('a'), receiptLength: 300, identityLength: 400, names: [{ key: digest('4'), bucket: 'a', length: 500 }] }],
        metrics: [{ position: 0, source: digest('5'), definitionDigest: digest('6'), kind: 'ApexClass', identity: digest('b'), group: digest('b'),
            identityLength: 300, receiptLength: 450, verificationLength: 250,
            names: [{ key: digest('7'), bucket: 'a', length: 500 }],
            observations: [{ key: digest('8'), workLength: 500, finalLength: 420 }],
            edges: [{ key: digest('9'), bucket: 'a', confidence: 'TextMatch', length: 350 }] }]
    };
}
test('packing counts array brackets and commas at the exact boundary', () => {
    assert.equal(countParts([3, 4], { maxCharacters: 10 }), 1);
    assert.equal(countParts([3, 4], { maxCharacters: 9 }), 2);
    assert.equal(countParts([]), 0);
    assert.equal(countParts(Array(17).fill(2), { maxEntries: 8 }), 3);
});
test('oversized or invalid entries cannot be silently truncated', () => {
    assert.throws(() => countParts([59999]), /cannot fit/);
    assert.throws(() => countParts([NaN]), /cannot fit/);
});
test('complete plan counts transient work and final content together', () => {
    const result = buildPackedPlan([report()], { extraRows: 0 });
    assert.equal(result.rows.sourceReceipts, 1); assert.equal(result.rows.ownerReceipts, 1);
    assert.equal(result.rows.observationWork, 1); assert.equal(result.rows.finalItems, 2);
    assert.equal(result.rows.nameIndexes, 1); assert.equal(result.rows.incomingIndexes, 1);
    assert.equal(result.countedRows, 15); assert.equal(result.readyForActivation, false);
    assert.equal(buildPackedPlan([report()], { rowCap: 14, extraRows: 0 }).fitsCandidateBudget, false);
});
test('missing or duplicate source chunks never produce a complete plan', () => {
    const missing = report(); missing.sourceCount = 2;
    assert.throws(() => buildPackedPlan([missing]), /Incomplete/);
    assert.throws(() => buildPackedPlan([report(), report()]), /duplicate/);
});
test('continuation size can reject a plan even when its row budget fits', () => {
    const result = buildPackedPlan([report()], { rowCap: 400, extraRows: 200 });
    assert.ok(result.admittedRows < 400);
    assert.ok(result.stateCharacters > 30000);
    assert.equal(result.fitsStateBudget, false);
    assert.equal(result.fitsCandidateBudget, false);
});
test('ambiguous candidates consume index storage without becoming relationships', () => {
    const measured = report();
    measured.metrics[0].edges[0].confidence = 'Ambiguous';
    const result = buildPackedPlan([measured], { extraRows: 0 });
    assert.equal(result.incomingIndexEntries, 1);
    assert.equal(result.relationships, 0);
    assert.equal(result.ambiguousCandidateEdges, 1);
    assert.equal(result.rows.incomingIndexes, 1);
    assert.equal(result.countedRows, 15);
    const unsupported = report(); unsupported.metrics[0].edges[0].confidence = 'Unknown';
    assert.throws(() => buildPackedPlan([unsupported]), /Invalid relationship/);
});
test('source, catalog, policy or DML drift invalidates aggregation', () => {
    for (const name of ['inventoryRoot', 'catalogRoot', 'policyDigest', 'controlPolicyDigest']) {
        const first = report(), changed = report(); changed[name] = digest('f');
        assert.throws(() => buildPackedPlan([first, changed]), /changed/);
    }
    const writes = report(); writes.dml = 1;
    assert.throws(() => buildPackedPlan([writes]), /read-only/);
});
test('exception and group membership are independently checked', () => {
    const excluded = report(); excluded.expectedExceptions = 2;
    assert.throws(() => buildPackedPlan([excluded]), /Exception/);
    const orphan = report(); orphan.metrics[0].group = digest('c');
    assert.throws(() => buildPackedPlan([orphan]), /Orphan/);
    const wronglyGrouped = report(); wronglyGrouped.metrics[0].group = digest('a');
    assert.throws(() => buildPackedPlan([wronglyGrouped]), /Orphan/);
});
