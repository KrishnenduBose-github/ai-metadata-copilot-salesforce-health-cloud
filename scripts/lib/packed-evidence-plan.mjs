import { createHash } from 'node:crypto';
const MAX_CHARACTERS = 60000;
const SOURCES_PER_TRANSACTION = 16;
const isDigest = value => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);
function requireCondition(condition, message) { if (!condition) throw new Error(message); }
const compare = (a, b) => a < b ? -1 : a > b ? 1 : 0;
function canonical(value) {
    if (Array.isArray(value)) return value.map(canonical);
    if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort(compare).map(key => [key, canonical(value[key])]));
    return value;
}

export function countParts(lengths, { maxCharacters = MAX_CHARACTERS, maxEntries = Infinity } = {}) {
    requireCondition(Number.isInteger(maxCharacters) && maxCharacters >= 2 && maxEntries >= 1, 'Invalid packing bounds.');
    let rows = 0, characters = 2, entries = 0;
    for (const length of lengths) {
        requireCondition(Number.isInteger(length) && length >= 1 && length + 2 <= maxCharacters, 'Entry cannot fit without truncation.');
        if (entries && (entries >= maxEntries || characters + 1 + length > maxCharacters)) {
            rows++; characters = 2; entries = 0;
        }
        characters += length + (entries ? 1 : 0); entries++;
    }
    return rows + (entries ? 1 : 0);
}
function put(map, key, value) {
    requireCondition(isDigest(key) && !map.has(key), 'Duplicate or invalid evidence key.');
    map.set(key, value);
}
function packedGroups(groups) {
    return [...groups.values()].reduce((sum, entries) => sum + countParts([...entries].sort(([a], [b]) => compare(a, b)).map(([, length]) => length)), 0);
}
function group(groups, key, entryKey, length) {
    if (!groups.has(key)) groups.set(key, new Map());
    requireCondition(!groups.get(key).has(entryKey), 'Duplicate logical entry in a packed stream.');
    groups.get(key).set(entryKey, length);
}

// The Salesforce reader can return a verified prefix when it reaches its callout budget.
export async function collectPackedPlan(readBatch) {
    const first = await readBatch(0, SOURCES_PER_TRANSACTION);
    const total = first.sourceCount;
    requireCondition(Number.isInteger(total) && total >= 0 && total <= 512, 'Invalid inventory count.');
    const windowKeys = ['inventoryRoot', 'catalogRoot', 'policyDigest', 'controlPolicyDigest'];
    function verifyBatch(batch, offset, limit) {
        requireCondition(batch.dml === 0 && batch.model === 'packed-staging-proposal-v1', 'Planner is not the approved read-only model.');
        requireCondition(batch.sourceCount === total, 'Source count changed during planning.');
        for (const key of windowKeys) requireCondition(isDigest(batch[key]) && batch[key] === first[key], `Source window changed: ${key}.`);
        requireCondition(Array.isArray(batch.metrics) && batch.metrics.length <= Math.min(limit, total - offset)
            && (batch.metrics.length > 0 || total === offset)
            && batch.metrics.every((source, index) => source.position === offset + index), 'Planner returned an incomplete or invalid source range.');
    }
    verifyBatch(first, 0, SOURCES_PER_TRANSACTION);
    const reports = [first];
    const windows = [[first.metrics.length, Math.min(total, SOURCES_PER_TRANSACTION)]];
    for (let start = SOURCES_PER_TRANSACTION; start < total; start += SOURCES_PER_TRANSACTION) {
        windows.push([start, Math.min(total, start + SOURCES_PER_TRANSACTION)]);
    }
    let next = 0, stopped = false;
    const outcomes = await Promise.allSettled(Array.from({ length: 2 }, async () => {
        try {
            while (!stopped && next < windows.length) {
                let [offset, end] = windows[next++];
                while (!stopped && offset < end) {
                    const batch = await readBatch(offset, end - offset);
                    verifyBatch(batch, offset, end - offset);
                    reports.push(batch);
                    offset += batch.metrics.length;
                }
            }
        } catch (error) { stopped = true; throw error; }
    }));
    const failure = outcomes.find(result => result.status === 'rejected');
    if (failure) throw failure.reason;
    return buildPackedPlan(reports);
}

export function buildPackedPlan(reports, { rowCap = 400, extraRows = 20 } = {}) {
    requireCondition(reports.length > 0, 'No planner reports.');
    requireCondition(Number.isInteger(rowCap) && rowCap >= 2 && Number.isInteger(extraRows) && extraRows >= 0, 'Invalid admission bounds.');
    const baseline = reports[0];
    requireCondition(Number.isInteger(baseline.sourceCount) && baseline.sourceCount >= 0 && baseline.sourceCount <= 512, 'Invalid inventory count.');
    requireCondition([0, 2].includes(baseline.expectedExceptions), 'Invalid exception partition.');
    const sources = new Map(), owners = new Map();
    const ownerShape = entries => JSON.stringify(canonical([...entries].sort((a, b) => compare(a.key, b.key))));
    const baselineOwners = ownerShape(baseline.owners);
    for (const report of reports) {
        requireCondition(report.dml === 0 && report.model === 'packed-staging-proposal-v1', 'Planner is not the approved read-only model.');
        for (const name of ['inventoryRoot', 'catalogRoot', 'policyDigest', 'controlPolicyDigest']) {
            requireCondition(isDigest(report[name]) && report[name] === baseline[name], `Source window changed: ${name}.`);
        }
        requireCondition(report.sourceCount === baseline.sourceCount && report.expectedExceptions === baseline.expectedExceptions && report.identityVersion === baseline.identityVersion
            && JSON.stringify(canonical(report.counts)) === JSON.stringify(canonical(baseline.counts)) && ownerShape(report.owners) === baselineOwners, 'Planner chunks have incompatible catalogs.');
        for (const source of report.metrics) {
            requireCondition(Number.isInteger(source.position) && source.position >= 0 && source.position < baseline.sourceCount && !sources.has(source.position)
                && isDigest(source.source) && isDigest(source.definitionDigest), 'Missing, duplicate or invalid source receipt.');
            sources.set(source.position, source);
        }
    }
    requireCondition(sources.size === baseline.sourceCount, 'Incomplete planner: source receipts are missing.');
    const sourceKeys = new Set();
    const receiptLengths = new Map(), work = new Map(), finalGroups = new Map(), names = new Map(), incoming = new Map();
    const identities = new Map();
    const addNames = entries => {
        for (const name of entries) {
            requireCondition(/^[a-f0-9]$/.test(name.bucket), 'Invalid name-index bucket.');
            group(names, name.bucket, name.key, name.length);
        }
    };
    for (const owner of baseline.owners) {
        put(owners, owner.key, owner); put(identities, owner.key, owner);
        group(finalGroups, owner.key, 'identity:' + owner.key, owner.identityLength);
        addNames(owner.names);
    }
    let excluded = 0, observationCount = 0, relationshipCount = 0, incomingIndexEntries = 0, ambiguousCandidateEdges = 0;
    const ordinals = new Map(), observedCounts = {};
    const verificationLengths = [];
    for (const [, source] of [...sources].sort(([a], [b]) => a - b)) {
        requireCondition(!sourceKeys.has(source.source) && ['ApexClass', 'Flow', 'CustomField'].includes(source.kind), 'Source identity duplicated or unsupported.');
        sourceKeys.add(source.source);
        const ordinal = ordinals.get(source.kind) || 0;
        ordinals.set(source.kind, ordinal + 1); observedCounts[source.kind] = ordinal + 1;
        if (!receiptLengths.has(source.kind)) receiptLengths.set(source.kind, []);
        // Bound phase/layout overhead in addition to the measured native envelope.
        receiptLengths.get(source.kind).push(source.receiptLength + 64);
        verificationLengths.push(source.verificationLength);
        if (source.excluded) {
            excluded++; requireCondition(!source.identity && !(source.observations?.length), 'Excluded source has invented evidence.'); continue;
        }
        requireCondition(isDigest(source.identity) && isDigest(source.group), 'Source has no canonical group.');
        requireCondition(source.kind === 'CustomField' ? owners.has(source.group) : source.group === source.identity, 'Orphan source group.');
        put(identities, source.identity, source);
        group(finalGroups, source.group, 'identity:' + source.identity, source.identityLength);
        addNames(source.names);
        const stream = `${source.kind}:${Math.floor(ordinal / 8)}`;
        for (const observation of source.observations) {
            requireCondition(isDigest(observation.key), 'Invalid observation key.');
            group(work, stream, observation.key, observation.workLength);
            group(finalGroups, source.group, 'observation:' + observation.key, observation.finalLength); observationCount++;
        }
        for (const edge of source.edges) {
            requireCondition(isDigest(edge.key) && /^[a-f0-9]$/.test(edge.bucket)
                && ['Structural', 'TextMatch', 'Inferred', 'Ambiguous'].includes(edge.confidence), 'Invalid relationship receipt.');
            group(incoming, edge.bucket, edge.key, edge.length); incomingIndexEntries++;
            if (edge.confidence === 'Ambiguous') ambiguousCandidateEdges++;
            else relationshipCount++;
        }
    }
    for (const kind of ['ApexClass', 'Flow', 'CustomField']) requireCondition((observedCounts[kind] || 0) === baseline.counts[kind], 'Per-kind coverage mismatch.');
    requireCondition(excluded === baseline.expectedExceptions, 'Exception receipts are incomplete.');
    requireCondition(identities.size <= 612, 'Reader identity budget exceeded.');
    for (const bucket of new Set([...names.keys(), ...incoming.keys()])) requireCondition((names.get(bucket)?.size || 0) + (incoming.get(bucket)?.size || 0) <= 4000, 'Index bucket budget exceeded.');
    for (const value of identities.values()) if (value.group && value.group !== value.identity) requireCondition(owners.has(value.group), 'Orphan source group.');
    const sourceReceiptRows = [...receiptLengths.values()].reduce((sum, lengths) => sum + countParts(lengths, { maxEntries: 8 }), 0);
    const ownerReceiptRows = countParts([...owners.values()].map(owner => owner.receiptLength + 320), { maxEntries: 8 });
    const rows = {
        sourceReceipts: sourceReceiptRows, ownerReceipts: ownerReceiptRows,
        observationWork: packedGroups(work), finalItems: packedGroups(finalGroups),
        nameIndexes: packedGroups(names), incomingIndexes: packedGroups(incoming),
        coverage: 1 + excluded, sourceVerification: countParts(verificationLengths),
        verificationAndPolicyAllowance: 4, runAndGeneration: 2
    };
    const countedRows = Object.values(rows).reduce((a, b) => a + b, 0);
    const verifiedRows = rows.finalItems + rows.nameIndexes + rows.incomingIndexes + rows.coverage + rows.sourceVerification + rows.verificationAndPolicyAllowance + extraRows;
    // Each receipt retains two full 32-byte SHA-256 values in one Base64 stream.
    const stateCharacters = 4096 + 4 * Math.ceil(verifiedRows * 64 / 3);
    return {
        status: 'COMPLETE_READ_ONLY_PLAN', model: 'packed-staging-proposal-v2', identityVersion: baseline.identityVersion,
        sourceCount: baseline.sourceCount, counts: baseline.counts, identities: identities.size,
        excluded, observations: observationCount, relationships: relationshipCount, incomingIndexEntries, ambiguousCandidateEdges,
        inventoryRoot: baseline.inventoryRoot, catalogRoot: baseline.catalogRoot, policyDigest: baseline.policyDigest,
        controlPolicyDigest: baseline.controlPolicyDigest,
        definitionRoot: createHash('sha256').update(JSON.stringify([...sources.values()].map(source => `${source.source}:${source.definitionDigest}`).sort(compare))).digest('hex'),
        rows, countedRows, extraRows, admittedRows: countedRows + extraRows,
        estimatedKB: (countedRows + extraRows) * 2, rowCap,
        verificationReceiptFormat: 'sha256-pairs-base64-v1', verifiedPartAllowance: verifiedRows,
        stateCharacters, fitsStateBudget: stateCharacters <= 30000,
        fitsCandidateBudget: countedRows + extraRows <= rowCap && stateCharacters <= 30000,
        readyForActivation: false,
        limitations: ['Read-only forecast; a complete live capture has not verified runtime consumption.', 'Replan after deploying any new metadata.', 'Native capacity/reserve admission is a separate gate.', 'Snapshot comparison storage is not included.']
    };
}
