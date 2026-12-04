import test from 'node:test';
import assert from 'node:assert/strict';
import { buildPackedPlan, collectPackedPlan, countParts } from './packed-evidence-plan.mjs';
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
function inventory(size) {
    const result = report();
    result.sourceCount = size;
    result.counts.ApexClass = size;
    const [source] = result.metrics;
    const key = n => n.toString(16).padStart(64, '0');
    result.metrics = Array.from({ length: size }, (_, position) => ({
        ...source, position, source: key(100 + position), identity: key(200 + position), group: key(200 + position),
        names: [{ ...source.names[0], key: key(300 + position) }],
        observations: [{ ...source.observations[0], key: key(400 + position) }],
        edges: [{ ...source.edges[0], key: key(500 + position) }]
    }));
    return result;
}

test('one catalog read can cover two logical groups without changing the storage plan', async () => {
    const input = inventory(16);
    const calls = [];
    const result = await collectPackedPlan(async (offset, limit) => {
        calls.push([offset, limit]);
        return { ...input, metrics: input.metrics.slice(offset, offset + limit) };
    });
    const separate = buildPackedPlan([
        { ...input, metrics: input.metrics.slice(0, 8) },
        { ...input, metrics: input.metrics.slice(8) }
    ]);
    assert.deepEqual(calls, [[0, 16]]);
    assert.deepEqual(result, separate);
});

test('a callout-limited batch resumes at the first unread source and preserves plan coverage', async () => {
    const input = inventory(20);
    const calls = [];
    const result = await collectPackedPlan(async (offset, limit) => {
        calls.push([offset, limit]);
        const available = offset === 0 ? 11 : offset === 16 ? 2 : limit;
        return { ...input, metrics: input.metrics.slice(offset, offset + available) };
    });
    assert.deepEqual(calls.sort(([a], [b]) => a - b), [[0, 16], [11, 5], [16, 4], [18, 2]]);
    assert.deepEqual(result, buildPackedPlan([input]));
});

test('collection rejects a changed catalog before admitting the plan', async () => {
    const input = inventory(18);
    await assert.rejects(() => collectPackedPlan(async (offset, limit) => ({
        ...input, catalogRoot: offset === 0 ? input.catalogRoot : digest('f'),
        metrics: input.metrics.slice(offset, offset + limit)
    })), /Source window changed: catalogRoot/);
});

test('collection stops when a batch has no progress or skips the next source', async () => {
    const input = inventory(18);
    for (const invalidMetrics of [[], input.metrics.slice(17)]) {
        await assert.rejects(() => collectPackedPlan(async (offset, limit) => ({
            ...input, metrics: offset === 0 ? input.metrics.slice(0, limit) : invalidMetrics
        })), /incomplete or invalid source range/);
    }
});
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
    const result = buildPackedPlan([report()], { rowCap: 400, extraRows: 295 });
    assert.ok(result.admittedRows < 400);
    assert.ok(result.stateCharacters > 30000);
    assert.equal(result.fitsStateBudget, false);
    assert.equal(result.fitsCandidateBudget, false);
});
test('compact verification receipts admit a plan with over two hundred potential receipts', () => {
    const result = buildPackedPlan([report()], { extraRows: 205 });
    assert.equal(result.model, 'packed-staging-proposal-v2');
    assert.equal(result.fitsStateBudget, true);
    assert.equal(result.fitsCandidateBudget, true);
    assert.equal(result.readyForActivation, false);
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
