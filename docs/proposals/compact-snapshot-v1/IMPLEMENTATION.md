# Compact snapshot local implementation

See [Snapshot storage admission](ADMISSION.md) for the current package, validation and live rollout status. This page records the earlier validation baseline.

Status: Salesforce check-only validation PASS; NOT DEPLOYED; activation OPEN.
Date: 8 November 2026. Starting commit: `dc2ec20`.

The user answered Yes to approval of the compact snapshot design for application
implementation. This includes the additive schema, privileged payload projection,
shared storage ledger, asynchronous contracts and separate bounded snapshot
exception proposal. It does not authorize deployment, permission assignments,
Control creation/configuration, refresh, capture, cleanup execution or a release-gate
override. No subagents were used. The original review remains a historical design
record; implementation status is recorded here rather than rewriting its findings.

## Implemented locally

- Generated the exact three new objects and 79 additive fields from schema.json.
  No existing object or legacy record format was deleted or rewritten. New Control
  metadata defaults disabled and paused. Two new unassigned permission sets grant
  safe header/control access without raw Part payload or worker-state access.
  Check-only validation identified a Salesforce coupling rule: Sharing, Bulk API
  and Streaming API capabilities must be enabled together. The generator now sets
  all three true while retaining Private sharing. This does not grant ordinary
  viewers object/field access to Parts or payloads; no permission assignment was
  made. See the [CustomObject metadata reference](https://developer.salesforce.com/docs/platform/api-metadata/references/metadata-types-ref/v68.0).
- Added a distinct Snapshot Lifecycle with bounded source enumeration, eight-source
  definition work units, full-definition checksums, authoritative owner resolution,
  separately versioned exception pins, re-enumeration and full raw revalidation.
  Parts retain independent inventory, item, revalidation, manifest and coverage
  receipts. No per-item version records are inserted by the new path.
  Retrieval preflight checks the Named Credential principal's effective Setup
  visibility and queryable describes for all three kinds before initial and final
  enumeration. These checks are not inferred from an empty result. Their real-org
  API behavior remains part of the live capability gate.
- Added canonical typed/untyped JSON normalization, independent snapshot identity
  hashes, 512-character excerpts, 64-entry/60,000-character packing, entry limits,
  payload byte/character checks and exact identity/source/definition verification.
  Manifest pins API, identity, checksum, canonicalization and coverage policy rules.
- Publication creates a new immutable header only after read-back verification,
  binds Parts and updates current/previous pointers in one guarded transaction.
  Stage, job ID, random worker token, fence, principal, Org and pinned policy checks
  prevent old work from publishing. Failures preserve the previous pointers and
  atomically mark Incomplete, pause admission and release unspent reservation.
- Added shared native/high-water accounting using the existing Evidence Control
  mutex. Snapshot Control owns its separate reservation. Optional writers and
  Evidence capture include Snapshot reservations/reserve; committed row estimates
  remain charged despite meter lag. Evidence Run/Generation headers are charged
  separately from remaining reserved Parts. No deletion credit is taken.
- Added protected parent/Run/Part/assessment guards while retaining the existing
  unconditional snapshot and assessment immutability policy. History triggers now
  attach update errors to Trigger.new and delete errors to Trigger.old, producing
  controlled validation errors while continuing to reject all updates/deletions.
  Normal Snapshot pause
  drains valid work; emergency stop fences it. Explicit administrator restart
  creates a fresh Run. No automatic capture retry exists.
- Failed Snapshot staging cleanup is isolated from Evidence history. Its opt-in
  policy is `automaticFailedStagingCleanup=true`; absent/false means no automatic
  cleanup. If later authorized at activation, at most five queue jobs remove only
  unpublished, unreferenced Parts of an Incomplete Run, 25 rows per job including
  retries. Only Cleanup State can change on that terminal Run. No protected data
  or durable Run is deleted, and storage accounting does not assume reclamation.
- Migrated comparison to verified compatible current-org snapshots. Legacy inputs,
  missing selections, restricted projections, Unknown coverage, changed sources,
  expired targets and missing freshness policy cannot receive a readiness score.
  Operational use checks inventory/version markers again through the pinned
  retrieval principal. Packed assessment findings and both immutable snapshot
  references save atomically; persistence failure is explicit and separate from
  a calculated comparison.
- Preserved existing Apex entrypoints as compatibility callers of the shared
  lifecycle. Added versioned request/status/history/pause/fresh-restart operations.
  History uses bounded org/control-scoped keyset pagination. Raw payloads, IDs,
  checksums and worker continuations are never returned through viewer DTOs.
- Migrated the existing LWC capture actions to queued/status polling. The existing
  layout, navigation and styling remain; the monitor has an accessible live status,
  bounded polling retries, teardown/stale-response handling, explicit fresh retry,
  last-verified/paused indicators, visible coverage and no fabricated readiness score.
  Changing baseline selection cancels pending automatic comparison intent.

## Concrete resource and compatibility behavior

The implementation adds ten Apex classes including three test classes, below the
14-class allowance in the review forecast. The bound remains 512 sources and
96 new rows / 192 KB estimated per capture. Actual packing is measured by the
writer; it cannot exceed the admitted bound. Capture does not clone its final
Parts, and assessment references are two lookups rather than separate rows.

New Snapshot Control creation is admitted and charged separately. Current data,
protected history and failed runs already present in native usage are not counted
twice. Native measurement is combined with a monotonically conservative high-water
ledger. It is not lowered automatically, even after allowed staging cleanup.
Unexpected external org writes can still cause an atomic storage-limit failure.
Before activation, the administrator must obtain reliable KB-level storage evidence
and record a conservative floor through `MetadataStorageBudget.recordMeasuredFloor`;
the helper accepts only upward accounting adjustments while both captures are idle.
It is not an Aura endpoint and has not been executed. Integer native MB reports
alone do not certify the required free reserve. This remains an activation gate.

Parent batch jobs can remain Processing while a scope waits in Salesforce's queue.
The queue timeout therefore bounds time since progress regardless of parent label;
the heartbeat timeout separately bounds the duration of an executing scope before
it may commit. Values must be validated/approved before activation. No concrete
live timeout, freshness or exception-pin policy has been installed.

Packed reads stream one decoded Part at a time into transient compatibility values;
they do not materialize all decoded source entries first. A conservative runtime
heap preflight can block a large comparison with no score rather than run an
unbounded reader. This estimate is not a performance PASS: maximum-size captures,
heap, CPU, SOQL, response payload and UI limits still need Salesforce measurements.

The ordinary history list withholds item counts because listing a header does not
prove visibility of every packed item. A full comparison requires permitted source
types/Fields for every included item. No broad FLS is granted to make private
implementation fields visible. Historical source bodies and line diffs are not
available. Cross-org capture/comparison is unsupported in this release.

The exact two Goal/Metric pins must be freshly obtained through the retrieval
principal and configured under `exceptionVersion=snapshot-owner-exceptions-v1`.
No Evidence exception policy is copied automatically. Until then, strict owner
resolution fails closed. Even after a scoped capture, Unknown coverage prevents
operational readiness and deletion/deployment-safe claims.

## Validation status

| Check | Result |
| --- | --- |
| Existing and added LWC regression tests | PASS locally; see local-validation.json |
| Existing Evidence planner tests | PASS locally: 8 |
| Compact capacity arithmetic / escape checks | PASS locally: 18; estimates only |
| Apex grammar parsing | PASS locally; not Salesforce compilation or type checking |
| XML well-formedness / generated schema parity | PASS locally; not Metadata API feasibility validation |
| Salesforce compilation / check-only schema validation | PASS: exact 119-component package |
| Full local Apex regression | PASS: 170 tests, zero failures; 3967/4726 locations covered (83.94%) |
| Real CRUD/FLS personas, full live lifecycle and concurrency | OPEN; test fixtures and mocked callouts do not close these gates |
| Measured storage, post-deployment inventory and maximum governor/response costs | OPEN |
| Browser/screen reader/keyboard checks against candidate deployment | OPEN |
| Isolated backup/restore and release sign-offs | OPEN |

The existing Apex tests that treated caller-provided lists or legacy Completed
headers as verified snapshots now assert rejection. This is the approved safety
contract change; it does not establish that positive live capture works. New Apex
tests cover hashing, packing, malformed/forged writes, legacy rejection, disabled
configuration and cross-writer reserve isolation. Additional successful publication,
raw-definition drift, stale-worker fencing, immutable headers/Parts, full-body
comparison, atomic packed findings and insufficient-storage cases now execute in
rolled-back Salesforce tests. This is not evidence of a live capture or of the
real Named Credential principal's capabilities.

The single-agent manual review checked standards and the approved specification.
No subagents were launched by the code-review skill. Gate completion is not inferred
from code inspection or grammar parsing. Full deployed lifecycle, failure injection,
contention, true permission personas and large inventories remain acceptance work.

Primary API references used for the visibility preflight are Salesforce's
[UserPermissionAccess reference](https://developer.salesforce.com/docs/platform/object-reference/references/standard-objects/object-userpermissionaccess.html)
and [sObject describe documentation](https://developer.salesforce.com/docs/platform/api-rest/guide/resources-sobject-describe.html).
Documentation confirms the API concepts; it does not establish that the configured
retrieval principal has these capabilities in this org.

## Next gate

Check-only validation was authorized and completed in `metadata-copilot-new`.
The full candidate passed as job `0Afaj00000qp6AHCAY`; the exact restricted package
passed as job `0Afaj00000qp7fpCAA`. Both have checkOnly=true, 170 passing tests and
zero component/test errors. See [validation evidence](salesforce-validation.json)
and the [deployment manifest](../../../manifest/compact-snapshot-disabled-pilot.xml).

The next gate is approval of a **disabled Developer Edition code/schema pilot**
using that exact manifest. It contains 27 Apex classes, seven triggers, three new
objects with 53 fields, 26 additive fields on existing objects, two unassigned
permission-set definitions and the existing workspace LWC bundle. It excludes
connections, environment custom metadata, applications and unrelated UI bundles.
It has no destructive changes.

Before any metadata deployment, separately authorize safely pausing the existing
Evidence refresh: this package changes its self-indexed metadata inventory.
Compatible published read-only results remain available. No new Snapshot Control,
permission assignment, refresh, scheduling or cleanup is authorized by validation.
After deployment, a fresh read-only Evidence capacity/inventory plan and explicit
policy/refresh authorization are required; the previous plan cannot be reused.

After validation, separately review a disabled code/schema deployment. Activation
and capture still require fresh capacity/security evidence and explicit approval;
backup/restore and production sign-offs have not been waived. The Deploy workspace
is a comparison tool; this code does not deploy users' Salesforce metadata.

Reproducible local commands:

```text
node scripts/generate-compact-snapshot-schema.mjs
node scripts/model-compact-snapshot-storage.mjs
node --test scripts/lib/packed-evidence-plan.test.mjs
npm run test:lwc -- --silent
node scripts/check-compact-snapshot-local.mjs
```

The grammar check uses `@apexdevtools/apex-parser@5.3.0` installed in the ignored
`.sf/snapshot-audit-tools` directory with `npm install --prefix .sf/snapshot-audit-tools
--no-audit --no-fund --ignore-scripts @apexdevtools/apex-parser@5.3.0`.
It records source fingerprints so the result can be tied to the checked files.

The generator writes approved local metadata only. It performs no Salesforce calls.
Review the changed-file inventory and local-validation.json in this directory before
the next gate. The unrelated `graphify-out/` directory is excluded from this work.

## Corrections proved by check-only validation

- Coupled Sharing/Bulk/Streaming metadata flags corrected without weakening Private sharing or granting payload permissions.
- Reserved identifier and Describe-result type errors corrected.
- Persisted policy stored as JSON text; typed Run-state deserialization no longer contains unsupported Object-valued fields.
- Fresh budget reads consolidated; diagnostics reuse a snapshot count only within the same user/DML epoch and skip impossible orphan tables when no global Snapshot Control exists.
- Existing native job-ID normalization extracted and shared, preserving 15/18-character callback equivalence and rejecting stale callbacks.
- Visibility preflight tests moved into isolated callout transactions. Persistence fixtures receive explicit six-field write grants only inside rolled-back tests; no real user gains privileges.
- Existing history guards corrected to reject updates through the correct trigger context while preserving all immutability rules.

Read-back after validation found zero new Snapshot objects in the live schema,
no active Evidence Run, and the same published generation `a0Caj00002wCA1aEAG`.
Legacy counts remain 189 Items, 521 Usage rows, 189 Component Versions and one
Snapshot (900 total). No deployment, live capture, permission assignment or cleanup
was performed. Backup/restore and all remaining release gates remain OPEN.
