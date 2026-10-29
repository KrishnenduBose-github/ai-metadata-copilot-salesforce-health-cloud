// G1 design experiment only. No Salesforce access or application writes.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';

const LIMIT_CHARACTERS = 60000;
const ESTIMATED_KB_PER_ROW = 2;
const BASELINE_LEGACY_ROWS = 900;
const CAPACITY_MB = 5;
const RESERVE_MB = 1;
const hash = (value) => createHash('sha256').update(JSON.stringify(value)).digest('hex');
const canonicalKey = (identity) => hash([identity.org, identity.kind, identity.namespace, identity.qualifiedName]);
const round = (value) => Number(value.toFixed(3));

function pack(entries) {
  const pages = [];
  let current = [];
  let characters = 2;
  for (const entry of entries) {
    const length = JSON.stringify(entry).length;
    assert(length + 2 <= LIMIT_CHARACTERS, 'An oversized observation must fail, never truncate.');
    if (characters + length + (current.length ? 1 : 0) > LIMIT_CHARACTERS) {
      pages.push(JSON.stringify(current));
      current = [];
      characters = 2;
    }
    characters += length + (current.length ? 1 : 0);
    current.push(entry);
  }
  if (current.length) pages.push(JSON.stringify(current));
  return pages;
}

function model(itemCount, relationshipCount, observationsPerRelationship, extraReferencedGenerations = 0, extraSnapshotRows = 0, extraScratchRows = 0) {
  const ownerCount = itemCount === 212 ? 23 : itemCount === 308 ? 28 : Math.ceil(itemCount * 0.1);
  const sourceCount = Math.max(1, Math.floor((itemCount - ownerCount) * 0.29));
  const possibleSources = Math.floor((itemCount - ownerCount) * 0.8);
  const identities = Array.from({ length: itemCount }, (_, index) => ({
    org: '00D000000000000AAA',
    kind: index < sourceCount ? 'ApexClass' : index >= itemCount - ownerCount ? 'Object' : 'CustomField',
    namespace: '',
    qualifiedName: index < sourceCount ? `Example${index}` : index >= itemCount - ownerCount
      ? `Object${index - itemCount + ownerCount}` : `Object${index % ownerCount}.Example${index}__c`,
    capturedLabel: index < 2 ? 'Shared label' : `Example ${index}`,
  }));
  const keys = identities.map(canonicalKey);
  const sourceGroups = identities.map((identity, index) => identity.kind === 'CustomField'
    ? keys[itemCount - ownerCount + index % ownerCount] : keys[index]);
  const groupBySource = new Map(keys.map((key, index) => [key, sourceGroups[index]]));
  const sourceEntries = identities.map(() => []);
  const incoming = new Map();
  const expectedRelationships = new Set();
  const expectedObservations = new Set();
  const expectedInbound = new Map();

  for (let index = 0; index < relationshipCount; index++) {
    const source = index % possibleSources;
    const target = sourceCount + Math.floor(index / possibleSources) % (itemCount - sourceCount - ownerCount);
    const key = hash([keys[source], keys[target], 'UsesField']);
    assert(!expectedRelationships.has(key), 'Synthetic fixture must contain distinct relationships.');
    expectedRelationships.add(key);
    sourceEntries[source].push({ type: 'relationship', source: keys[source], key, target: keys[target], kind: 'UsesField', confidence: 'TextMatch' });
    const bucket = keys[target][0];
    if (!incoming.has(bucket)) incoming.set(bucket, []);
    incoming.get(bucket).push({ target: keys[target], source: keys[source], sourceGroup: sourceGroups[source], relationship: key });
    if (!expectedInbound.has(keys[target])) expectedInbound.set(keys[target], new Set());
    expectedInbound.get(keys[target]).add(key);
    for (let observation = 0; observation < observationsPerRelationship; observation++) {
      const fingerprint = hash([key, observation]);
      expectedObservations.add(fingerprint);
      sourceEntries[source].push({
        type: 'observation', source: keys[source], fingerprint, relationship: key, provenance: 'Text',
        line: observation + 1, snippet: `Reference to ${identities[target].qualifiedName}`,
        ambiguity: [],
      });
    }
  }

  const actualRelationships = new Set();
  const actualObservations = new Set();
  let itemRows = 0;
  let serializedCharacters = 0;
  for (const entries of sourceEntries) {
    const pages = pack(entries);
    itemRows += Math.max(1, pages.length);
    for (const page of pages) {
      assert(page.length <= LIMIT_CHARACTERS);
      serializedCharacters += page.length;
      for (const entry of JSON.parse(page)) {
        if (entry.type === 'relationship') actualRelationships.add(entry.key);
        if (entry.type === 'observation') actualObservations.add(entry.fingerprint);
      }
    }
  }
  assert.deepEqual(actualRelationships, expectedRelationships);
  assert.deepEqual(actualObservations, expectedObservations);

  // A second compact layout groups captured Fields with their first-class Object
  // descriptor; every logical identity and its independent evidence remain present.
  const catalogGroups = new Map();
  const names = new Map();
  const expectedAliases = new Map();
  identities.forEach((identity, index) => {
    const group = sourceGroups[index];
    if (!catalogGroups.has(group)) catalogGroups.set(group, []);
    catalogGroups.get(group).push({ type: 'identity', key: keys[index], descriptor: identity });
    catalogGroups.get(group).push(...sourceEntries[index]);
    const aliases = new Set([identity.qualifiedName, identity.qualifiedName.split('.').at(-1), identity.capturedLabel].map((alias) => alias.toLowerCase()));
    for (const alias of aliases) {
      const bucket = hash(alias)[0];
      if (!names.has(bucket)) names.set(bucket, []);
      names.get(bucket).push({ alias, target: keys[index], group, kind: identity.kind });
      if (!expectedAliases.has(alias)) expectedAliases.set(alias, new Set());
      expectedAliases.get(alias).add(keys[index]);
    }
  });
  const groupedIdentities = new Set();
  const groupedRelationships = new Set();
  const groupedObservations = new Set();
  let objectCatalogRows = 0;
  for (const entries of catalogGroups.values()) {
    const pages = pack(entries);
    objectCatalogRows += pages.length;
    for (const page of pages) {
      for (const entry of JSON.parse(page)) {
        if (entry.type === 'identity') {
          assert.equal(canonicalKey(entry.descriptor), entry.key);
          groupedIdentities.add(entry.key);
        }
        if (entry.type === 'relationship') groupedRelationships.add(entry.key);
        if (entry.type === 'observation') groupedObservations.add(entry.fingerprint);
      }
    }
  }
  assert.deepEqual(groupedIdentities, new Set(keys));
  assert.deepEqual(groupedRelationships, expectedRelationships);
  assert.deepEqual(groupedObservations, expectedObservations);
  let nameIndexRows = 0;
  const actualAliases = new Map();
  for (const entries of names.values()) {
    const pages = pack(entries);
    nameIndexRows += pages.length;
    for (const page of pages) {
      for (const entry of JSON.parse(page)) {
        if (!actualAliases.has(entry.alias)) actualAliases.set(entry.alias, new Set());
        actualAliases.get(entry.alias).add(entry.target);
      }
    }
  }
  assert.deepEqual(actualAliases, expectedAliases);
  assert.equal(actualAliases.get('shared label').size, 2, 'Ambiguous discovery must retain both candidates.');

  const actualInbound = new Map();
  let incomingRows = 0;
  for (const entries of incoming.values()) {
    const pages = pack(entries);
    incomingRows += pages.length;
    for (const page of pages) {
      serializedCharacters += page.length;
      for (const entry of JSON.parse(page)) {
        assert.equal(entry.sourceGroup, groupBySource.get(entry.source));
        assert(catalogGroups.has(entry.sourceGroup));
        if (!actualInbound.has(entry.target)) actualInbound.set(entry.target, new Set());
        actualInbound.get(entry.target).add(entry.relationship);
      }
    }
  }
  assert.deepEqual(actualInbound, expectedInbound);

  // A protected floor, not a maximum retention promise: current + previous + staging.
  const generationsAtPeak = 3 + extraReferencedGenerations;
  const coverageAndManifestRows = 4;
  const generationHeaderRows = 1;
  const controlAndRunRows = 1 + generationsAtPeak;
  const observationCount = relationshipCount * observationsPerRelationship;
  const alternatives = {
    fullyNormalized: itemCount + relationshipCount + observationCount + coverageAndManifestRows + generationHeaderRows,
    observationsInsideRelationship: itemCount + relationshipCount + coverageAndManifestRows + generationHeaderRows,
    sourcePacked: itemRows + incomingRows + nameIndexRows + coverageAndManifestRows + generationHeaderRows,
    objectCatalogPacked: objectCatalogRows + incomingRows + nameIndexRows + coverageAndManifestRows + generationHeaderRows,
  };
  const estimates = {};
  for (const [layout, rowsPerGeneration] of Object.entries(alternatives)) {
    const peakRows = BASELINE_LEGACY_ROWS + generationsAtPeak * rowsPerGeneration + controlAndRunRows + extraSnapshotRows + extraScratchRows;
    const estimatedPeakMb = peakRows * ESTIMATED_KB_PER_ROW / 1024;
    estimates[layout] = {
      rowsPerGeneration, peakRows, estimatedPeakMb: round(estimatedPeakMb),
      withReserveMb: round(estimatedPeakMb + RESERVE_MB),
      fitsUnderEstimate: estimatedPeakMb + RESERVE_MB <= CAPACITY_MB,
    };
  }
  return {
    itemCount, relationshipCount, observationCount, observationsPerRelationship,
    extraReferencedGenerations, extraSnapshotRows, extraScratchRows, generationsAtPeak, itemRows, incomingRows,
    overflowRows: itemRows - itemCount, objectCatalogRows, nameIndexRows,
    serializedCharactersPerGeneration: serializedCharacters,
    losslessSyntheticRoundTrip: true, inboundIndexMatchesSyntheticRelationships: true, estimates,
  };
}

const scenarios = [];
for (const [items, relationships] of [[212, 521], [1000, 5000], [5000, 25000]]) {
  for (const density of [1, 2, 5, 10]) scenarios.push(model(items, relationships, density));
}
scenarios.push(model(212, 521, 5, 5));
scenarios.push(model(212, 521, 5, 10));
scenarios.push(model(212, 521, 50));
// The copilot indexes its own proposed 71 fields and five owner objects too.
// Twenty additional Apex classes/tests and 1,000 relationships are budget scenarios,
// not measured implementation counts. A protected Snapshot baseline adds more rows.
scenarios.push(model(212 + 71 + 5 + 20, 1000, 5));
scenarios.push(model(212 + 71 + 5 + 20, 1000, 5, 0, 300));
scenarios.push(model(212 + 71 + 5 + 20, 1000, 5, 0, 300, 135 + 71));
assert.throws(() => pack([{ snippet: 'x'.repeat(LIMIT_CHARACTERS) }]), /oversized/);

console.log(JSON.stringify({
  purpose: 'G1 proposal experiment; not deployed, not a Salesforce storage measurement or gate PASS',
  assumptions: {
    baselineCardinalitiesMeasured: { metadataItems: 189, fieldOwnerReferences: 23, legacyRelationships: 521, legacyRows: BASELINE_LEGACY_ROWS },
    proposedSmallScenarioItems: '189 existing Items plus up to 23 first-class field-owner Object identities; canonical owner resolution remains unverified',
    catalogGroupingIsAnUnapprovedPhysicalRefinement: true,
    syntheticFixture: true, runtimeCapacityMb: CAPACITY_MB,
    estimatedKbPerRow: ESTIMATED_KB_PER_ROW, reserveMb: RESERVE_MB,
    payloadCharacterCeiling: LIMIT_CHARACTERS, incomingBuckets: 16,
    omittedCosts: ['Object identities beyond the 23 owner references', 'Non-project org data', 'Sharing/index overhead', 'Retained failed staging', 'Policy-retained old generations', 'Snapshot Lifecycle new schema/history', 'Saved-reference rows'],
    physicalRowChargeMustBeMeasuredAfterSchemaApproval: true,
    queryCpuHeapSecurityAndActualSourceExtractionNotValidated: true,
  },
  scenarios,
}, null, 2));
