# Compact snapshot storage design review

Implementation update: the user subsequently approved local application work.
See [IMPLEMENTATION.md](IMPLEMENTATION.md) for the current candidate, validation
status and remaining approval gates. The review below records the earlier checkpoint.

Date: 8 November 2026. Source baseline: `dc2ec20` on `main`.
Status: **review complete; proposed schema and contracts NOT approved for implementation**.
Target: `metadata-copilot-new`, Org `00Daj00001E9TBuEAN`, Developer Edition, not a sandbox.

This packet implements the requested design review only. It does not fix, deploy,
activate, capture, assign permissions, export backups or clean Salesforce data.
No subagents were used. The unrelated existing `graphify-out/` directory is untouched.

## 1. Outcome and authority

Recommend independent, packed Salesforce snapshots with complete-definition hashes,
bounded excerpts and durable verification receipts. Packing alone does not make
the existing comparison reliable. Complete retrieval, verified publication,
authorization, shared capacity admission and honest readiness gating must ship
together before activation.

Recorded user choices: current-org comparisons first; bounded excerpts rather than
full historical source; review a separate exception for the two unavailable owners.
These choices authorize this proposal, not application implementation. The existing
Usage Evidence exception in ADR 0003 does not authorize Snapshot exceptions.

Baseline: [Snapshot Lifecycle specification](../../architecture/snapshot-lifecycle-architecture-specification.md),
[GLOSSARY](../../../GLOSSARY.md), and existing [ADRs](../../adr/).
The lifecycle document records approved policy decisions but its consolidated
specification still says proposed/not implementation-authorized. This packet
preserves those policies and exposes proposed physical and contract details for
approval; it does not silently upgrade the document's approval status.

### Confirmed findings against the current checkout

| ID / severity | Status | Source | User impact | Required correction and acceptance |
| --- | --- | --- | --- | --- |
| S1 / High | FAIL | `MetadataSnapshotService.cls:36`; current native limits | Existing 282-item pair needs 566 additional rows / 1,132 KB estimated; 3 MB used + pair + 1 MB reserve exceeds 5 MB. | Replace per-item persistence and reforecast after deployment; block when aggregate admission fails. |
| S2 / High | FAIL | `MetadataExtractionService.cls:45,51,69`; `MetadataToolingApiClient.cls:24` | Snapshot capture reads one page, so larger inventories can silently lose items. | Exhaust every kind using bounded retrieval; verify identity sets, counts and final-page certificates with >200 records. |
| S3 / High | FAIL | `MetadataExtractionService.cls:98`; `MetadataSnapshotService.cls:126` | Apex changes after the first 3,000 characters can compare equal; Flow/Field summaries also omit full definitions. | SHA-256 over complete canonical definitions before excerpting; test late Apex changes, Flow logic and Field formula/default changes. |
| S4 / High | FAIL | `DeploymentRiskAssessmentService.cls:19,38,61,84` | Missing snapshots still receive a score; a legacy Completed header is treated as sufficient evidence. | Require verified compatible snapshots and readiness eligibility; otherwise null score and explicit blocked reason. |
| S5 / High | FAIL | `DeploymentRiskAssessmentService.cls:113,133,151` | One row per finding consumes capacity; ignored partial DML results and missing immutable snapshot references can misrepresent saved comparisons. | Packed findings, direct protected references, all-or-none persistence and separate calculated/saved outcomes. |
| S6 / High | OPEN | `MetadataRetentionService.cls:74`; `MetadataEvidenceCapture.cls:765,798` | Current admission accounts for Evidence but has no Snapshot reservation; a second writer could consume promised space. | One locked aggregate budget used by both capture modules and optional writers; contention/lag tests required. |
| S7 / High | OPEN | `MetadataSnapshotHistoryGuard.trigger:1` | Header updates are prohibited; weakening the guard to run stages would endanger existing history. | Keep header guard; stage only in new Run/Part records and insert verified header in final publication transaction. |

The current snapshot writer uses a savepoint and all-or-none inserts. Its header
and child inserts commit together. The old ZIP's ignored-partial-upsert finding
for this writer is no longer accurate; this review does not repeat it. Verified
read-back, source consistency and durable lifecycle state are still absent.

## 2. Storage representation and exact schema

[schema.json](schema.json) is the authoritative proposed field manifest. It lists
all new fields with exact Salesforce types, lengths, restricted values and lookup
targets. It is intentionally not deployable Metadata API XML.

| Physical object | Purpose / ownership | Key and access |
| --- | --- | --- |
| New `Metadata_Snapshot_Control__c` | One org control: active Run, current/previous snapshots, fence, policy, pause, reservation | Unique External ID Org ID; Private sharing; admin commands only |
| New `Metadata_Snapshot_Run__c` | Durable capture request, principal, progress, manifest roots, failure/cleanup status | Unique External ID Run key; Private sharing; lifecycle-controlled writes |
| New `Metadata_Snapshot_Part__c` | Packed items, inventory receipts, revalidation, manifest, coverage, or assessment findings | Unique External ID Part key; Private sharing; immutable published payloads |
| Existing `Metadata_Snapshot__c` additions | Verified header with Org ID, Run link, format, roots, counts and verification time | Existing unique Snapshot key; existing unconditional history guard retained |
| Existing `Deployment_Assessment__c` additions | Explicit source/target Snapshot lookups, saved conclusion, finding root and rule version | Existing unique assessment key; protected lookup references; immutable new-format records |
| Existing `Metadata_Evidence_Control__c` additions | Shared storage high-water measurement and sample time only | Existing unique Org ID serves as the common budget mutex; Evidence ownership remains separate |

No new `Metadata_Component_Version__c` or `Deployment_Finding__c` rows are written
by the compact path. No legacy row is rewritten, promoted, backfilled or deleted.
Existing snapshot and assessment sharing models are not broadened or silently
changed. Header and assessment access remains constrained by caller sharing and
CRUD/FLS plus explicit Org and app authorization.

All relationships are restrictive lookups, not cascading master-detail. Snapshot
parts require Run and prohibit Assessment; Snapshot is assigned once at publication.
Finding parts require Assessment and prohibit Run/Snapshot. Saved assessment's two
Snapshot lookups protect its inputs. Published Part parents cannot be cleared or
reassigned. Query by indexed parent IDs and ordered sequence; no payload scans,
payload indexes or presumed custom secondary indexes. Circular lookups and
restrict-delete behavior remain deployment-feasibility checks.
Requester and retrieval-principal IDs are immutable audited Text(18) values,
validated as Salesforce User IDs; no User deletion behavior is assumed.

### Logical entries and versioning

- Each included item stores its canonical tuple (Org ID, kind, namespace, qualified
  name, Flow version where applicable), identity digest, source ID, captured status,
  full-definition comparison hash, raw source fingerprint, and sanitized excerpt.
  Reuse canonical identity rules, not labels. Flow versions stay distinct.
- Each excluded field stores a separate receipt pinned to source ID, full name,
  enumeration digest and full-definition digest. It receives no invented owner or
  canonical included-item identity.
- Comparison hash is SHA-256 over versioned canonical JSON: Apex's complete Body
  plus comparison facts; Flow/CustomField's complete Metadata plus qualified name,
  version and status facts. Exclude only the Tooling response envelope and volatile
  transport IDs/timestamps. Sort JSON object keys, retain array order, nulls, case
  and source whitespace. No hidden semantic-property deletion or lossy normalization.
- Raw fingerprint separately hashes source ID, LastModifiedDate and full retrieved
  definition. Timestamp-only changes may leave the comparison hash unchanged but
  still invalidate an in-flight capture. Missing Body/Metadata is failure, not empty.
- Item entries are at most 8,192 serialized characters; receipt entries 1,024;
  finding entries 4,096; each Part at most 60,000 characters and 64 entries. Excerpts
  are at most 512 characters, safely bounded before serialization and sanitized for
  display. Escaping counts toward the serialized limits. Oversized facts fail closed;
  do not truncate identities, hashes or required comparison facts.
- Snapshots contain at most 512 enumerated sources, including excluded definitions.
  Manifest and Coverage each have at most one Part. Overflow blocks capture; it
  does not silently shrink the scope. Store byte count as well as character count.
- Part digest hashes exact stored payload; per-entry digests and ordered Part roots
  bind exact contents, counts, sequence and parent. Manifest pins schema, identity,
  canonicalization, checksums, excerpt policy, source API and coverage version.

Each snapshot is self-contained. No delta chain, cross-snapshot deduplication,
external storage, Salesforce Files migration or speculative storage adapter is
introduced. Historical source bodies are not retained; these snapshots cannot
provide line-by-line historical diffs or restore Salesforce metadata.

## 3. Capture, publication and capacity

The small caller interface is `requestCapture(intent)`, `inspectRun(runId)`,
`listHistory(cursor)` and `readEligibleSnapshot(selection, usageContext)`; admin
pause/emergency-stop/fresh-restart commands are separately authorized. Controllers
cannot set stages, claim ownership, install manifests or promote snapshots.
Internal job/persistence helpers stay inside the same deep Snapshot Lifecycle
module. Tooling retrieval and Deployment Assessment remain distinct modules.

1. Verify the current Org ID and pinned retrieval principal using Named Credential
   reads; reject labels or foreign Org IDs as authorization. Require admin intent,
   visible org control, valid policy and permission preflight. Repeated requests
   join the single active capture for this Org ID.
2. Under the shared capacity mutex and Snapshot Control lock, reserve the complete
   run bound and create a unique Queued Run. No Snapshot header exists yet. A new
   Control starts disabled and paused; creating it requires separate activation.
3. Bounded jobs retrieve every page for ApexClass, Flow and CustomField. Persist
   exact inventory receipts, read full definitions, resolve authoritative identities,
   hash and persist compact entries. Use `MetadataEvidenceSource` only for its
   bounded retrieval/identity capabilities, never as a shortcut to trust a published
   Evidence Generation. Callouts precede DML/locks within an execution.
4. Re-enumerate every kind and re-read full definitions under the same principal;
   compare exact source IDs, timestamps, identities, full raw fingerprints and
   exclusion pins. Read back every persisted Part and verify exact logical sets,
   duplicates, counts, entry hashes, Part hashes and roots. Counts alone are insufficient.
5. Every write validates active Run, fence, private worker token, expected job ID,
   pinned policy and Org. Final publication locks in fixed order, checks sealed
   verification receipts and unchanged ownership, inserts the Completed header,
   binds all snapshot Parts, updates baseline pointers and completes Run atomically.
   Failure rolls back the whole publication; previous verified baseline survives.

States remain exactly Queued, Capturing, Persisting, Verifying, Completed and
Incomplete; stage details are separate. Batch executions process bounded units,
not the whole org in one transaction. Continuation is at most 30,000 characters;
large sets and proofs stay in Parts. Verify payloads in bounded reads; publication
reads only bounded receipts/roots and Part IDs, not all raw definitions into heap.
Derive budgets from runtime governor limits and prove them at the supported bound.

Tooling does not promise atomic org-wide read isolation. Record capture and
revalidation windows; passing these checks means the pinned bounded revalidation
protocol succeeded, not that concurrent metadata edits are impossible. Its adequacy
for the approved source-consistency policy is OPEN until feasibility is demonstrated.

### Shared reserve and ownership policy

- Keep `max(1 MB, 10% of capacity, configured Evidence reserve, configured Snapshot
  reserve)`; neither module can lower it. Missing/invalid native limits or controls
  block capture. No cleanup or protected-history deletion credit is permitted.
- Lock the existing Evidence Control first, then Snapshot Control, for all admission
  and accounting mutations. Both capture modules and optional app writers must use
  this order. Do not make either module own the other's run state or pause semantics.
- Let `H = max(persisted shared high-water KB, latest native reported used KB)`.
  Admission requires `H + outstanding Evidence reservation + outstanding Snapshot
  reservation + new requested KB + reserve <= native limit KB`. Do not subtract
  protected rows from native usage; they are already included.
- At insertion, atomically increase H by the inserted row estimate and reduce that
  writer's remaining reservation by the same amount. Thus native lag cannot release
  already-spent capacity. Publication updates existing rows without new row credit.
  Update measurement time but never lower H automatically or take deletion credit.
  External org writers remain outside this mutex; recheck native limits and handle
  storage-limit DML failures atomically. This is conservative admission, not an org-wide
  guarantee against unrelated writers.
- Existing Evidence reservations and writer guards must be migrated to this shared
  accounting in the same inactive deployment. An existing active capture prevents
  activation. Optional writes must not consume either capture reservation.
- Failed Snapshot Runs retain diagnostics and release only unspent reservation after
  fencing. The approved lifecycle's bounded cleanup may delete only that Run's
  unpublished staging Parts after confirming no Snapshot/Assessment parent and no
  protected references. Cleanup retries are bounded and observable. No cleanup is
  authorized by this review, and the forecast assumes a full failed capture remains.
- Existing Evidence failure-retention policy is unchanged. Completed snapshot headers,
  their published Parts and saved assessments stay immutable. No verified-history
  deletion endpoint is included in this first release; current/previous/referenced
  protection remains conservative. Extra references consume space until admission blocks.

### Capacity forecast

Reproduce with `node scripts/model-compact-snapshot-storage.mjs`.
[capacity.json](capacity.json) contains exact arithmetic and model-check results.
The source inventory baseline is the 7 November complete read-only plan: 282 sources.
The schema adds 79 custom fields; a planning allowance of 14 Apex classes including
tests produces **375 projected sources**, not a measured future inventory.

The working row estimate is 2 KB, consistent with Salesforce's general record-size
guidance, **not a measured charge for these proposed objects**. Native limits read
on 8 November report 5 MB total/2 MB remaining data storage and 20 MB/20 MB file
storage. Aggregate native figures can lag or be rounded. Shrinking text alone does
not establish smaller row charges. See [Salesforce record-size guidance](https://help.salesforce.com/s/articleView?id=000383664&language=en_US&type=1)
and [CustomField metadata reference](https://developer.salesforce.com/docs/platform/api-metadata/references/meta-types/metadata-customfield.html).

| Scenario added to the existing reported 3 MB | Added rows / estimated KB | Total including 1 MB reserve | Arithmetic |
| --- | --- | --- | --- |
| Existing layout: 282-item pair only | 566 / 1,132 | 5.105 MB | FAIL |
| Proposed 375-item pair + one maximum-size saved comparison + Control | 200 / 400 | 4.391 MB | Fits estimate only |
| Projected protected pair + next capture + one retained failed capture + one assessment + Control | 344 / 688 | 4.672 MB | Fits estimate only |
| Supported 512-item bound, same retained/peak scenario | 460 / 920 | 4.898 MB | Fits estimate only |
| Same bound + 544 KB outstanding Evidence reservation | 460 / 920, plus reservation | 5.430 MB | FAIL; block unsafe overlap |
| Same bound + second retained maximum-size assessment | 535 / 1,070 | 5.045 MB | FAIL |
| Same bound after reported existing usage rises to 4 MB | 460 / 920 | 5.898 MB | FAIL |

At 512 items, one capture reserves at most 96 rows / 192 KB: 74 Item Parts,
9 Inventory Parts, 9 Revalidation Parts, Manifest, Coverage, Run and header. No
extra final copy is created. All verification receipts remain within that budget.
One comparison of disjoint 512-item snapshots can produce 1,024 findings: at most
74 packed Finding Parts plus one assessment (150 KB). Snapshot references are the
assessment's two lookups, not two more rows. Protected references are unbounded
over time; these scenarios are floors/examples, not a retention cap or fit promise.

The fresh native 3 MB observation already includes all existing legacy and Evidence
records; they are not added again. New high-water accounting includes committed
inserts even if native usage has not caught up. If native usage advances beyond the
estimate, the conservative max can block sooner than the table. Actual serialized
payload lengths, deployed inventory, quota availability, bytes, API cost and storage
charges must be measured before activation. **Compact capacity remains OPEN.**

## 4. Authorization, readers and compatible UI contracts

Use the existing viewer custom permission plus effective Setup visibility and
authorized current-org access; capture/recovery additionally requires designated
metadata-administrator permission. Do not grant Setup visibility or metadata
authoring access automatically. Read authorization is checked on every status,
history, item, comparison and saved-assessment request, not just at capture time.

Headers/assessments use sharing and CRUD/FLS checks. Raw Part payloads and worker
continuations are server-owned internals: no ordinary viewer read/edit FLS on payloads,
no ordinary viewer report/search/Bulk payload access, no raw JSON response. Platform
capabilities are coupled as recorded in IMPLEMENTATION.md; FLS/object permissions
and Private sharing protect the payload. A narrowly scoped internal
reader can load them only after authorizing the parent and Org, then projects DTOs
using current source-type access and per-field/object visibility. This is an explicit
privileged rendering design; it does not treat `without sharing` as permission to
expose stored fields. Security approval must validate this internal-storage exception
and all projections before implementation acceptance. Do not grant payload FLS to
make a viewer test pass. Retrieval worker writes run under controlled internal
authority; requester permissions are not substituted with the retrieval principal's.

| Persona | Intent and source requirements | Storage access / mutation |
| --- | --- | --- |
| Viewer | Existing View_Metadata_Evidence permission, effective Setup visibility, org control and parent sharing; per-kind/source Field visibility checked for each projection | Read only the permitted header/assessment fields needed for the UI. No Part Payload, continuation, internal roots/pins or internal counts FLS, create/update/delete grants. |
| Metadata administrator | Viewer requirements plus Metadata_Copilot_Administrator; actual retrieval principal privileges verified separately | Invoke capture/control intents; no direct mutation of Run ownership, published Parts, headers or assessment references. No automatic permission assignment. |
| Retrieval worker / internal reader | Pinned org/principal, owned Run/fence/job or fully authorized parent-read context | Narrow server-owned persistence/projection only; no client-exposed arbitrary queries, payload or stage setters. |
| Denied / foreign-org / no-Setup user | Any required intent, sharing or source permission missing | Deny without restricted identities/counts; restricted descriptive projection only where explicitly allowed above. No readiness fallback. |

Adding storage FLS is not a substitute for source authorization. Audit the existing
permission sets for accidental raw-payload grants before activation. A caller who
cannot read the required safe header/assessment fields is denied, not silently
escalated. Platform administrators remain trusted administrators; the design does
not claim to conceal data from Salesforce administrators with overriding privileges.

Historical comparisons may omit inaccessible item details, but then expose only
`Restricted coverage`, no hidden identities, source IDs, excluded counts or raw
fingerprints. Do not classify a filtered-out item as added/removed or announce
"no changes" across the full scope. Readiness requires complete relevant authorized
coverage; restricted projections block its score. This avoids broad FLS grants on
the app's own private implementation fields just to enable a demo.

Logs/status contain allowlisted codes and correlation IDs, not bodies, payloads,
Named Credential details, tokens, cursor URLs or unauthorized counts. Cursor state
is validated and scoped to parent/Org/principal/format/filter and stable sequence;
never accept arbitrary Tooling URLs or decoded client state as authority.

### Versioned contracts

Preserve `refreshMetadataIndex`, `captureDeploymentSnapshot`,
`captureAndCompareDeployment`, `compareEnvironments`, `getDeploymentWorkspaceState`
and compatible Apex method signatures. Refresh remains the distinct Usage Evidence
operation; it does not produce or certify deployment snapshots.

Add `requestDeploymentCaptureV1(request)` and `getDeploymentCaptureStatusV1(runId)`;
both cross Snapshot Lifecycle's interface. Additive DTO fields:

| Response | Added fields / exact meaning |
| --- | --- |
| Capture | `contractVersion`, `runId`, `state`, `joinedExistingRun`, `verified`, `saved`, `snapshot`, `blockerCodes`. Queued has saved=false, verified=false, snapshot=null. Completed has saved=true only after the header commit. |
| Workspace/history | `legacyUnverified`, `verified`, `coverageStatus`, `readinessStatus`, `paused`, `lastVerifiedAt`, `activeRun`. Legacy history is separate from selectable verified inputs. |
| Comparison | `comparisonStatus` (Available/Restricted/Blocked), `coverageStatus`, `readinessStatus` (NotAssessed/ReadinessBlocked/Assessed/ReadinessExpired), `blockerCodes`, `assessmentSaved`, `evaluatedAt`, version. Existing `comparisonReady` is true only for a complete authorized descriptive comparison; it is never shorthand for readiness. |

`readinessScore=null` and no reassuring severity/success banner when blocked,
restricted, expired, missing inputs or Unknown coverage. A scoped descriptive
comparison can be available while readiness is blocked. `assessmentSaved` becomes
true only after header, all Finding Parts and both Snapshot lookups commit together;
otherwise return the calculated result with an explicit persistence warning, null
new assessment key and assessmentSaved=false. No partially saved assessment.

Preserve layout, navigation, styling and accessibility. The current LWC treats
`saved=false` as an immediate error (`aiMetadataCopilotWorkspace.js:692`); migrate
it to the versioned request/status flow before activation. Capture Monitor shows
stage/progress, joined requests, failures and last verified snapshot. Poll only
while this capture is active and the workspace is connected; stop on terminal status,
navigation/disconnect or superseding request. Use bounded retries and an accessible
live region; errors retain the previous usable verified selection. No capture on
tab activation. Capture-and-compare pins the user's baseline selection and waits
for Completed before invoking comparison; an intervening selection change cancels
that pending UI intent. Joined captures do not silently change another user's baseline.

Old capture wrappers join the same new Run and return honest pending receipts;
they do not retain a synchronous competing capture path. Legacy in-process readers
can receive transient Version-shaped values reconstructed from authorized compact
facts, but no legacy rows are inserted and no unverifiable legacy checksum is used
for a new comparison. Gate cutover on caller inventory and contract tests.

### Coverage exception and readiness

Proposed policy `snapshot-scope-v1-goal-metric-review` covers exactly
`Goal.OrigGoalId__c` and `Metric.OrigMetricId__c`. Both EntityDefinition owner lookups
still return no records in the 8 November read-only check. Before activation,
pin their exact current source IDs and enumeration/definition digests using the
Snapshot retrieval principal; this packet does not invent those pins.

Every page and both excluded definitions must still be read and revalidated.
Additional, missing, renamed, recreated or changed exceptions fail closed. No
fallback owner mapping. A successful snapshot is verified **within its declared
included scope**, with Unknown coverage and explicit excluded receipts, never
global complete coverage. Historical comparisons require matching compatible
scope/pins; exclude these fields from added/removed verdicts and disclose Unknown.
Readiness remains blocked with null score while either snapshot has Unknown
coverage. Approving a descriptive demo does not make operational readiness complete.

This is a proposed scoped change to strict snapshot completeness. It requires
specific approval along with the schema/contracts; it is not inherited from Evidence.
Historical snapshots do not expire, but readiness requires a pinned target maximum
age and a fresh source-drift check. Default policy stays disabled with no usable
freshness/timeout settings until validated values are approved for the org.

## 5. Migration, rollback and acceptance gates

The implementation sequence after approval is additive schema/guards and shared
admission, bounded capture and verification, compact readers/assessment persistence,
then compatible controller/LWC cutover. No app feature unrelated to these seams
is redesigned. Check-only deployments and live tests are later authorized steps.
Before cutover inventory every old writer and direct snapshot/version reader;
activation must remove competing writes and unverifiable readiness fallbacks.

New schema defaults disabled/paused. No data backfill or upgrade of existing
Completed rows; format-null legacy records remain unverified history. First
baseline requires a fresh authorized capture after capacity and security gates.
Current-org only: reject foreign IDs and cross-org intents explicitly.

Normal Snapshot rollout pause prevents admission and drains valid active work,
as the separate lifecycle specification requires. Emergency stop fences and marks
active capture Incomplete. Existing Usage Evidence pause semantics are unchanged.
Compatible authorized verified reads remain available with paused/last-verified
indicators. A fresh restart after failure requires explicit administrator/user
authorization; never restart an Incomplete Run or auto-capture after recovery.

Rollback means pause/stop through the appropriate intent, preserve published data,
reservations and references, and use a compatible read-only version. Do not roll
back to trusting legacy Completed headers, delete new objects/data, or re-enable
the old capture path. Backup export and isolated restore remain deferred and OPEN;
no destination/owner/retention or isolated target is assumed.

### Required acceptance matrix

| Requirement / test scenario | Evidence now | Status / acceptance before activation |
| --- | --- | --- |
| Exact additive field manifest and source growth | schema.json; generated capacity model | PASS for review inventory only; Metadata API validation and org quotas OPEN |
| Local packing bound arithmetic | 18 passing assertions; capacity.json | PASS for local arithmetic only; Apex serializer/heap/CPU and actual billing OPEN |
| Complete pagination | Current single-page call is inspected | FAIL current path; test 0/1/200/201/512, every kind, duplicates across pages, repeated/foreign cursors, changing totals and denied vs empty |
| Complete hashes and identity | Existing excerpt checksum inspected | FAIL current path; late Apex/Flow/Field changes, timestamp-only mutation, null/array order, namespace/name collisions, Flow versions and unresolved owners |
| Source drift and coverage exception | Native missing owners confirmed | OPEN; test mid-capture create/delete/change, principal change, exact exception partitions and pin mismatch, both revalidation passes |
| Persistence and corruption | Proposed roots/parts | OPEN; missing/extra/same-count replaced entries, duplicate identities, bad digests, sequence gaps, oversized JSON, escaped/Unicode excerpts, malformed Part |
| Atomic publication / protected baseline | Header guard inspected; final transaction designed | OPEN; fail every stage/final DML; no Completed/header/partial pointer; previous/current/referenced snapshots unchanged |
| Fencing, joining and failure recovery | Proposed lifecycle | OPEN; competing capture requests, paused/queued/stalled worker, stale token/job/fence, no auto-restart; normal pause vs emergency stop |
| Shared reserve / lag | Six local budget scenarios, three blocked | OPEN runtime; race Evidence/Snapshot/optional writes, native lag, missing sample, storage DML rejection, failure release, staged cleanup failure; reserve never reduced |
| Assessment safety | Current score and unchecked partial DML inspected | FAIL current path; zero/one/legacy/mismatched/ineligible snapshots yield null score; failed Finding Part write leaves no saved assessment or dangling references |
| Permission and isolation | Viewer/admin policy and projection specified | OPEN; real viewer/admin/no-Setup/denied/muted/removed-access personas, hidden Fields, org mismatch, raw API/payload access, sharing, CRUD/FLS, error redaction |
| UI and compatibility | Current synchronous saved expectation inspected | OPEN; old/new callers, pending/joined/completed/failed states, restricted/Unknown/null-score render, capture intent ordering, polling teardown, keyboard/screen reader checks |
| Retention | Existing legacy/header guards; no cleanup performed | PASS no protected data changed in review; OPEN future staging cleanup and reference-race tests. No verified-history deletion in v1 |
| Backup/restore, capacity measurement, concurrency, browser, release sign-offs | No new environment evidence | OPEN; no isolated restore target; no production readiness or activation claim |

No Apex, LWC or live lifecycle tests were rerun for this document/model-only change.
Previous reported application test totals are not evidence for this proposed layout.
Only the local model assertions and read-only observations in this packet were
executed for this review.

### Exact next approval

Review and approve the proposed physical schema, privileged payload projection,
shared high-water admission, versioned asynchronous contracts, and the separate
two-field snapshot scope exception before authorizing application implementation.
That approval does not by itself authorize deployment, capture, cleanup or override
OPEN release gates. A later activation request must show fresh native measurements,
post-deployment inventory, test evidence and the unresolved resource gates.

### Changed-file inventory

- `docs/proposals/compact-snapshot-v1/REVIEW.md` - this review and acceptance gates.
- `docs/proposals/compact-snapshot-v1/schema.json` - exact proposed field manifest.
- `docs/proposals/compact-snapshot-v1/capacity.json` - reproducible local forecast.
- `docs/proposals/compact-snapshot-v1/observations.json` - sanitized native/source observations.
- `scripts/model-compact-snapshot-storage.mjs` - local-only bound model and assertions.

No `force-app/`, existing test/fixture, app configuration or prior architecture/ADR
file is changed. The proposal is not stored under an accepted ADR and makes no
claim that its implementation details have already been approved.
