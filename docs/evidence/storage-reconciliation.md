# Paused measured storage reconciliation

## Authorized scope

The user approved implementation and tests after cleanup of 831 reviewed failed
Parts, then separately approved deploying the package while refresh stays paused.
Live observation writes, live ledger reduction and manual refresh remain separate
approval gates. No permission assignments or UI changes are included. No
subagents are used.

## Storage-budget interface and policy

`MetadataStorageBudget.observeReconciliation(deletedPartIds, cleanupDigest)`
records an immutable initial observation and returns its ID, proof digest,
candidate floor and earliest eligible application time.
`MetadataStorageBudget.reconcile(observationId, expectedDigest)` performs the
second measurement and applies a lower floor only if all checks still hold.
Neither method releases pause or starts a capture. No Aura endpoint is added.

Both calls require designated administrator intent, Setup visibility and
user-mode visibility of the current Org's Control. The shared Control lock is
acquired before Snapshot Control locks. Evidence and Snapshot capture must be
paused and idle, with zero reservations. Null Evidence reservations fail closed.

Cleanup IDs are bounded to 1,000, unique and verified against Salesforce's
soft-deleted rows using ALL ROWS. Their owning Generation and matching Run must
be Incomplete in the same Org and Control. The proof must cover all retained
deleted Parts of the Org's Incomplete generations; their live Parts and
references must be absent. Missing or hard-deleted proof is rejected. The
caller-supplied cleanup digest binds the approved external review; Salesforce
independently verifies row identity, deletion state, ownership and completeness.

The second native reading must match the first, 15 to 60 minutes later. A
canonical state digest must also match. It covers ledger charge timestamps,
publication pointers, policy/fence, retained Parts and references, Snapshot
controls/Parts and counts/latest modification times of retained/generated
history. Intervening admitted writes invalidate the observation even if their
reservations later return to zero. Retained Part and reference inventories are
bounded to 1,000 rows each and overflow blocks reconciliation.

The candidate floor is native used KB plus 1,024 KB measurement headroom plus
the existing estimated 4 KB cost of the two audit rows. The normal minimum
1,024 KB/10%/configured reserve is still additional. Both audit writes must be
admitted against the old ledger; failure rolls back the whole operation.
Applying consumes no refresh authorization and clears any Snapshot measurement
token. A unique applied key prevents observation replay. Existing charging and
Snapshot measurement paths remain monotonic.

The time window and headroom are application policy, not a Salesforce guarantee
of measurement freshness. These checks cannot serialize unrelated Org writes
that do not use the shared storage seam. Real meter lag and Org concurrency
remain OPEN validation requirements.

## Additive schema and access

Private object `Metadata_Storage_Reconciliation__c`, auto-number Name. Its
insert-only trigger accepts writes solely from the budget module and rejects
updates/deletes. No permission-set grants or public reader are added.

| Field | Exact storage type | Constraint |
| --- | --- | --- |
| Reconciliation_Key__c | Text(64) | Required, unique external ID/index |
| Org_Id__c | Text(18) | Required, current Org |
| Stage__c | Text(16) | Observed or Applied, module-owned |
| Observation_Key__c | Text(64) | Applied row links to original unique key |
| Proof_Digest__c | Text(64) | Required, SHA-256 of exact proof |
| Proof__c | LongTextArea(32768) | IDs, state hash, measurements; no source bodies |
| Floor_KB__c | Number(18,0) | Required |
| Measured_At__c | DateTime | Required |

Logical observation linkage avoids cascade deletion. Audit rows are durable;
abandoned observations also remain charged and retained. Each new observation
therefore consumes capacity; none is created automatically or retried silently.

## Capacity estimates versus measurements

| Quantity | KB | Basis |
| --- | --- | --- |
| Prior native used | 4,096 | Rounded 4 MB reading before cleanup |
| Latest native used | 2,048 | Rounded 2 MB reading after cleanup |
| Ledger before live procedure | 3,714 | Prior accounting floor; first observation charged it to 3,716 |
| Reconciled floor at a stable 2 MB reading | 3,076 | 2,048 + 1,024 measurement headroom + 4 estimated audit KB |
| Admission reserve | 1,024 | Existing policy, unchanged |
| Fresh complete plan staging | 684 | 342 rows; complete read-only forecast |
| Illustrative total | 4,784 | Reconciled floor + reserve + staging estimate |
| Org limit | 5,120 | Native 5 MB limit |

The illustrative 336 KB margin is not proof of peak runtime consumption. The
live measurement pair, fresh complete planner and native admission passed as
recorded below; no new capture has run. The two-row 4 KB audit estimate uses the
existing model; precise Salesforce billing for this new object is unmeasured.
Failed/interrupted observation costs must remain included in later measurements
and admission.
The new schema itself introduces eight CustomField definitions and a new owner
object into the evidence catalog, and modifies the captured Apex test/Budget
definitions. Their incremental receipts, owner catalog, observations and
verification footprint are included in the new 381-source, 342-row forecast
below. The old 664 KB figure predates those additions and is superseded by the
684 KB read-only estimate. That forecast is not an activation authorization.

## Changed-file inventory and compatibility

- `MetadataStorageBudget.cls`: observation/reconciliation interface, state and
  cleanup proof checks, audit guard; existing public methods preserved.
- `MetadataEvidenceLifecycleTest.cls`: public-seam regression cases using the
  existing lifecycle fixture; no new live permission assignments.
- `MetadataStorageReconciliationGuard.trigger` and its metadata descriptor.
- `Metadata_Storage_Reconciliation__c` object descriptor and eight additive
  field descriptors listed above.
- `manifest/storage-reconciliation.xml`: only the two Apex classes, new trigger
  and audit object/fields.
- ADR 0004 and this report/validation receipt.

No LWC, navigation, Search, Impact, Optimization or legacy-data path is changed.
Deployment rollback restores the previous Budget class; audit rows must remain
protected, so the new audit trigger/object should not be destructively removed.
Activation is manual only and can be withheld without changing existing readers.

## Validation record

The first test compile failed on the absent reconciliation interface. The first
compiled test exposed shared test-transaction SOQL exhaustion; observation and
application now receive separate test budgets. A method-qualified CLI test name
ran zero tests and failed coverage; it is not counted as passing evidence.
Final Salesforce check-only validation `0Afaj00000rAxrVCAS` succeeded:
**189 Apex tests passed, zero test failures, 12 metadata components validated,
zero component errors.** Source hashes were checked against the submitted
package. The sanitized validation, all seven new successful case names, coverage,
source hashes and live baseline are in
[storage-reconciliation-validation.json](storage-reconciliation-validation.json).
`git diff --check` passed. No LWC files changed or browser tests were run.

An intermediate complete suite passed 187 tests. The final source additionally
verifies stale-floor admission before/after and audit-charge rollback on
inventory overflow. Private test-only clock/native-meter overrides consistently
cover observation, existing measurement and charging helpers, so the new
fixtures do not depend on real free storage. Production defaults are unchanged.
These overrides do not establish live freshness, concurrency or audit billing.

Test cases cover: early/expired observations; changed native readings; wrong
digests; replay; intervening admitted writes; idle/pause/reservation checks for
Evidence and Snapshot; partial, duplicate and missing/wrong-object cleanup IDs;
viewer denial; direct audit insert/update/delete denial and direct ledger update
denial; accounting headroom rejection; successful reduction with unchanged
pause, reserve semantics and no Snapshot capture token. The 1,001-row overflow
case checks rollback rather than silently truncating a protected inventory.

| Gate | Status |
| --- | --- |
| Implementation and regression validation | PASS - 189/189 Apex tests; exact final-source check-only job above |
| Candidate deployment | PASS - approved deployment `0Afaj00000rB09RCAS`, 12 components, zero component errors |
| Live two-reading observation and adjustment | PASS - matching 2 MB readings, immutable Observed/Applied receipts, ledger 3,076 KB |
| Real concurrency, meter lag and maximum-size proof | OPEN |
| Initial refresh planner and numeric capacity/API checks | PASS - 342 rows; preflight admission and headroom passed before the authorized run |
| Plan installation, pause release and manual refresh | PASS - separately approved Run `a0Faj00000QyFwTEAV` published successfully |
| Backup/restore and production release | OPEN |

## Live baseline and exact next action

A read-only check after implementation confirmed zero DML, native 2 MB used /
5 MB limit, unchanged 3,714 KB accounting floor, paused Control with no active
Run, current generation `a0Caj00002wCA1aEAG`, all 156 published Parts and preserved
legacy/header counts. The new audit object is absent from the live schema.
The actual 332-row admission remains blocked; no observation or adjustment was
written and no refresh was started.

Deployment of exactly the manifest's 12 components was subsequently approved
and completed while refresh remained paused: the Budget class, lifecycle test
class, new trigger and private audit object/eight fields. A separate authorization
must now approve the live observation/adjustment procedure bound to the cleanup review.
The first observation must be inspected before attempting its second reading
15 to 60 minutes later. Any state/reading change stops application. A new
complete planner incorporating the added metadata, measured capacity checks
and explicit manual refresh authorization remain later gates.

## Deployment and read-only verification

Quick deployment `0Afaj00000rB09RCAS` succeeded with zero component errors,
reusing final check-only validation `0Afaj00000rAxrVCAS` and its 189 passing Apex
tests. All validated source hashes matched before and after deployment. No
application source was edited during this deployment step. This report, the
deployment evidence and local read-only harness artifacts were updated.

Tooling independently confirmed all eight installed fields and the active
`MetadataStorageReconciliationGuard` trigger. The initial anonymous-describe
harness omitted an optional field from its caller-visible schema and therefore
could not verify installation; the harness now separates installed metadata
from field visibility. No permissions were assigned or expanded. A subsequent
read-only attempt hit a DNS lookup failure; retry succeeded without any writes.

Final deployed smoke checks passed with **zero DML**: audit rows zero; native
storage 2 MB / 5 MB; ledger 3,714 KB; paused/idle Control; published generation
unchanged with all 156 Parts; five durable Runs and five Generations (four
Incomplete); two references; unchanged legacy counts. Search returned eight
verified references, Impact nine nodes/eight edges, with complete=false. The
old 332-row admission check remains blocked. No observation or reconciliation
was invoked. The sanitized receipt is in
[storage-reconciliation-deployment.json](storage-reconciliation-deployment.json).

Proposed next authorized procedure: revalidate the approved 831-ID cleanup
manifest and current pause/ownership/capacity, create one first observation
bound to its review digest, inspect its returned ID/digest/floor/eligible time,
then attempt one second reading 15 to 60 minutes later. Only matching native
readings and unchanged protected state may lower the ledger and create the
linked immutable audit receipt. At a stable 2 MB reading the policy estimates
a 3,076 KB floor, including 1 MB measurement headroom and estimated audit rows;
the existing reserve remains additional. Stop on any mismatch or insufficient
admission. This approval would not authorize another cleanup, pause release,
Snapshot activation or Evidence refresh. A fresh complete plan accounting for
the new metadata, capacity/API checks and manual refresh approval remain later
gates. Live persona, concurrency, meter-lag and actual audit billing remain OPEN.

## Authorized live two-reading procedure - 11 November

The user approved one live two-reading reconciliation with refresh kept paused.
The approved 831-ID cleanup manifest SHA-256 and all deployed package source
hashes were revalidated. The first operation also checked preserved legacy,
published and durable-history counts, idle pause, zero prior audit rows and the
unchanged 3,714 KB floor. It verified all 831 exact IDs are soft-deleted.

The first observation succeeded at 06:39:07 UTC. Native storage was 2 MB / 5 MB;
one immutable audit row was created, charging the ledger upward to 3,716 KB.
Its proposed floor is 3,076 KB, not yet applied. Observation ID
`a0Jaj000001pak1EAA` has digest
`d3dfd4584b33c91bc4f7bca40ce3b3f689250d0bf2f69956ed42655a39083ce5`.
It becomes eligible at 06:54:07.076 UTC (12:24:07.076 IST) and expires 45 minutes
after that. The local second-call guard adds three seconds at both boundaries.
The actual first transaction used 57 queries and 354 ms CPU. Its sanitized
receipt is [storage-reconciliation-live-first.json](storage-reconciliation-live-first.json).

No live ledger reduction, pause release, policy installation, Snapshot capture
or Evidence refresh has occurred at this checkpoint. A new read-only native
planner was started during the measurement interval after verifying 14,538 API
requests available. Each completed planner transaction must assert zero DML;
its output is a forecast and cannot install a capture policy automatically.
The initial census contains 381 sources: 86 Apex classes, one Flow and 294
CustomFields, reflecting metadata added since the old staging estimate.

The fresh planner completed in run `2026-11-11T06-41-31-508Z`: all 381 sources,
29 transactions, 2,563 callouts, zero DML in every transaction. It forecasts 342
admitted rows / 684 KB and 22,188 verification-state characters, within the
400-row and 30,000-character limits. Both approved exact field exceptions remain
excluded/Unknown. The plan remains uninstalled with readyForActivation=false;
its summary and roots are in
[storage-reconciliation-readonly-plan.json](storage-reconciliation-readonly-plan.json).
At a later verified 3,076 KB ledger, the illustrative total becomes
`3,076 + 684 + 1,024 = 4,784 KB`, leaving 336 KB against the 5,120 KB limit.
Native admission must still be checked after application, and this estimate
does not prove peak runtime consumption or authorize a refresh.

## Completed live result

The second call succeeded at 06:55:01 UTC, after the required 15-minute
interval. Both native readings were 2 MB / 5 MB. The module revalidated the
entire 831-ID cleanup proof and its immutable parent history, rejected no
checks, and verified the protected-state digest had not changed. It then
reconciled the first-observation floor of 3,716 KB to **3,076 KB**, retaining the
1,024 KB admission reserve and the additional 1,024 KB measurement headroom.

Exactly two audit rows exist: Observed `a0Jaj000001pak1EAA` and Applied
`a0Jaj000001pbMjEAI`. The applied proof digest is
`030894f877ed3e402d55fa4ff7344bb1b992bf94452892a8081ffd3d4d285e25`.
The actual applied transaction used 62 queries and 318 ms CPU. No code was
modified or deployed during this live procedure. Only the authorized budget
and audit writes occurred; planner/post-check transactions asserted zero DML.

Final read-only verification passed:

- All 156 published Parts and current generation `a0Caj00002wCA1aEAG` retained.
- Five Runs, five Generations including four Incomplete headers and two
  references retained; legacy counts remain 189/521/189/1.
- Search returns eight verified references; Impact returns nine nodes/eight
  edges and truthfully retains complete=false.
- Fresh 342-row numeric native capacity admission returns true; 11,045 API
  requests were available at the check. Neither result guarantees runtime peak
  storage or changes the plan's readyForActivation=false status.
- Evidence remains paused and idle with zero reservation and unchanged policy
  digest. No fresh plan was installed, no refresh started, and the Snapshot
  measurement token remains absent.

Receipts: [first observation](storage-reconciliation-live-first.json),
[applied transaction](storage-reconciliation-live-applied.json),
[read-only smoke](storage-reconciliation-live-postcheck.json),
[audit/capacity verification](storage-reconciliation-live-final.json), and
[fresh planner summary](storage-reconciliation-readonly-plan.json).

The storage-accounting blocker is resolved for this measured state. The next
reviewable action is to recheck the fresh plan's roots and API/capacity,
install exactly the 381-source/342-row plan in the Control, clear pause and
start one manually authorized Evidence refresh. This has not been authorized
by the two-reading approval. Current published evidence must remain selected
until complete verification and atomic publication; any new failure must stay
Incomplete, preserve the prior publication and require another manual restart.
Snapshot activation, backup/restore and production release remain separate.

## Subsequent separately authorized refresh

The user subsequently approved installing the exact fresh plan, clearing pause
and starting one manual refresh after final preflight. That run completed all
verification and published generation `a0Caj00002yra6oEAA` at 07:35:44 UTC on
11 November. Pause is false; active ownership and reservations are released.
The old generation remains protected as previous. Current health, Search,
Impact, target selection and scoped pagination passed live read-only checks.

See [the completed refresh report](reconciled-refresh.md) for exact metrics and
receipts. The earlier JSON files' uninstalled/paused flags are historical
reconciliation checkpoints, not the current state. After this one capture, the
accounting floor is 3,712 KB and another 342-row refresh fails admission; the
recorded 5,666 API requests available are also below the 6,000-request start
threshold. No second capture, repeat reconciliation or protected-data cleanup
has been authorized or attempted.
