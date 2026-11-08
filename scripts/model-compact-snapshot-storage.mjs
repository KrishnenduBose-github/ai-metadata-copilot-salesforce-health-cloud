// Local design review only. No Salesforce access, metadata generation or app writes.
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const proposal = path.join(root, 'docs/proposals/compact-snapshot-v1');
const schema = JSON.parse(await fs.readFile(path.join(proposal, 'schema.json'), 'utf8'));
const b = schema.bounds;
const ROW_KB = 2; // Planning assumption, not measured Salesforce consumption.
const fieldCount = Object.values(schema.newObjects).reduce((n, o) => n + Object.keys(o.fields).length, 0)
  + Object.values(schema.existingObjectAdditions).reduce((n, o) => n + Object.keys(o).length, 0);
const inventory = JSON.parse(await fs.readFile(path.join(root, 'docs/evidence/packed-live-refresh-2026-11-07/updated-plan.json'), 'utf8'));
const projectedSources = inventory.sourceCount + fieldCount + b.additionalApexClassAllowanceIncludingTests;

function pages(count, length, limit = b.maxPartCharacters) {
  assert(Number.isInteger(count) && count >= 0);
  assert(Number.isInteger(length) && length >= 0 && length + 2 <= limit);
  const perPart = Math.min(b.maxEntriesPerPart, Math.floor((limit - 1) / (length + 1)));
  assert(perPart > 0);
  return Math.ceil(count / perPart);
}
function capture(count) {
  assert(count <= b.maxSources, 'Inventory exceeds proposed supported scope.');
  const items = pages(count, b.maxItemEntryCharacters);
  const inventory = pages(count, b.maxReceiptEntryCharacters);
  const revalidation = pages(count, b.maxReceiptEntryCharacters);
  const manifestAndCoverage = b.manifestParts + b.coverageParts;
  return { sources: count, items, inventory, revalidation, manifestAndCoverage,
    run: 1, publishedHeader: 1, rows: items + inventory + revalidation + manifestAndCoverage + 2 };
}
function assessment(count) {
  const findings = Math.min(count * 2, b.maxFindings);
  return { maxFindings: findings, findingParts: pages(findings, b.maxFindingEntryCharacters),
    rows: 1 + pages(findings, b.maxFindingEntryCharacters) };
}
function scenario(name, sourceCount, snapshots, failedCaptures, assessments, activeEvidenceKB = 0, reportedUsedMB = 3) {
  const c = capture(sourceCount), a = assessment(sourceCount);
  // Existing reported usage already includes legacy records and existing Evidence.
  // Failed captures charged as full-sized captures; no cleanup credit is assumed.
  const addedRows = 1 + c.rows * (snapshots + failedCaptures) + a.rows * assessments;
  const estimatedAddedKB = addedRows * ROW_KB;
  const estimatedTotalWithReserveMB = reportedUsedMB + (estimatedAddedKB + activeEvidenceKB + 1024) / 1024;
  return { name, sourceCount, snapshotsIncludingStaging: snapshots, failedCaptures, assessments,
    snapshotControlRows: 1, capture: c, assessment: a, addedRows, estimatedAddedKB,
    activeEvidenceKB, reportedUsedMB, reserveKB: 1024, estimatedTotalWithReserveMB,
    fitsArithmeticOnly: estimatedTotalWithReserveMB <= 5, admissionVerified: false };
}

// Check the proposed arithmetic against actual serialized arrays, including escapes.
let checks = 0;
function check(fn) { fn(); checks++; }
check(() => assert.equal(pages(0, 8192), 0));
check(() => assert.equal(pages(7, 8192), 1));
check(() => assert.equal(pages(8, 8192), 2));
check(() => assert.equal(pages(65, 1), 2));
check(() => assert.equal(pages(1, 59998), 1));
check(() => assert.throws(() => pages(1, 59999)));
check(() => assert.throws(() => pages(-1, 10)));
check(() => assert.throws(() => capture(513)));
check(() => assert(projectedSources <= b.maxSources));
check(() => assert.equal(capture(512).rows, 96));
check(() => assert.equal(assessment(512).rows, 75));
check(() => assert(scenario('overlap', 512, 3, 1, 1, 544).estimatedTotalWithReserveMB > 5));
check(() => assert(scenario('no-overlap', 512, 3, 1, 1).estimatedTotalWithReserveMB < 5));
check(() => assert(!scenario('growth', 512, 3, 1, 2).fitsArithmeticOnly));
for (const value of ['x'.repeat(512), '\u0000'.repeat(512), '\\"\n'.repeat(170), '\u{1f600}'.repeat(256)]) {
  check(() => {
    const entry = { key: 'a'.repeat(64), name: 'Object.Field__c', excerpt: value, digest: 'b'.repeat(64) };
    const serialized = JSON.stringify(entry);
    const n = Math.min(64, Math.floor((60000 - 1) / (serialized.length + 1)));
    const payload = JSON.stringify(Array.from({ length: n }, () => entry));
    assert(payload.length <= 60000);
    assert.deepEqual(JSON.parse(payload)[0], entry);
    assert(pages(n, serialized.length) === 1);
  });
}

const report = {
  status: 'LOCAL_BOUND_MODEL_NOT_MEASURED_STORAGE',
  schemaVersion: schema.version,
  baselineSourceCommit: 'dc2ec20',
  baselineInventoryDate: '2026-11-07',
  currentNativeLimitObservationDate: '2026-11-08',
  nativeReported: { orgId: '00Daj00001E9TBuEAN', dataStorageMaximumMB: 5, dataStorageRemainingMB: 2,
    fileStorageMaximumMB: 20, fileStorageRemainingMB: 20 },
  modelChecksPassed: checks,
  rowCostAssumptionKB: ROW_KB,
  currentSourcesFromPriorCompletePlan: inventory.sourceCount,
  proposedCustomFields: fieldCount,
  apexClassAllowanceIncludingTests: b.additionalApexClassAllowanceIncludingTests,
  projectedPostDeploymentSources: projectedSources,
  legacyPair: { sources: inventory.sourceCount, rows: (inventory.sourceCount + 1) * 2,
    estimatedKB: (inventory.sourceCount + 1) * 2 * ROW_KB },
  scenarios: [
    scenario('projected-pair-and-one-saved-comparison', projectedSources, 2, 0, 1),
    scenario('projected-protected-pair-next-capture-and-failure', projectedSources, 3, 1, 1),
    scenario('supported-bound-protected-pair-next-capture-and-failure', 512, 3, 1, 1),
    scenario('supported-bound-with-evidence-reservation', 512, 3, 1, 1, 544),
    scenario('supported-bound-second-saved-assessment', 512, 3, 1, 2),
    scenario('supported-bound-reported-usage-increases', 512, 3, 1, 1, 0, 4)
  ],
  limitations: [
    'Payload length bounds are proposed constraints, not measured definition or storage consumption.',
    'Reported usage is a point-in-time aggregate with possible lag/rounding; it is not free-space certification.',
    'Use actual serialized entries and current native consumption before admission; never assume a smaller excerpt reduces a row charge.',
    'Field count includes every proposed field, even administrative fields invisible to viewers; Apex allowance must be replaced with actual deployed inventory.',
    'No protected history, failed run or staging deletion credit. Additional references and assessments increase retained rows without a fixed ceiling.',
    'New custom-object/field quotas, lookup behavior, real source consistency and runtime heap/CPU are unverified.',
    'No activation, deployment or capture is authorized by this report.'
  ],
  implementationAuthorization: 'GRANTED_LOCAL_ONLY',
  readyForDeployment: false,
  readyForCapture: false
};
await fs.writeFile(path.join(proposal, 'capacity.json'), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify({ checksPassed: checks, proposedCustomFields: fieldCount, projectedSources,
  scenarios: report.scenarios.map(s => ({ name: s.name, addedRows: s.addedRows,
    estimatedAddedKB: s.estimatedAddedKB, estimatedTotalWithReserveMB: s.estimatedTotalWithReserveMB,
    fitsArithmeticOnly: s.fitsArithmeticOnly })), readyForCapture: false }, null, 2));
