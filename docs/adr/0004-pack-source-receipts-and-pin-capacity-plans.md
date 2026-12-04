---
status: accepted
---

# Pack source receipts and pin complete capacity plans

## Managed refresh storage amendment

The user approved implementing managed refresh for the existing 5 MB org, with
one-time export and retirement of eligible legacy history. Preserve current
verified reads during preparation and capture. Retain no unconditional rollback
payload; referenced generations remain protected. Terminal Run/Generation headers
remain durable. A separate retirement timestamp fences readers and reference
creation before deleting a superseded payload in bounded locked batches.

Managed preparation may reclaim unreferenced Published or Incomplete payloads.
Legacy deletion requires a complete local archive, exact page digests, refreshed
inventory and dependency checks. Current evidence, compact snapshots and unrelated
data are excluded. Documentation uses the verified catalog before legacy removal.

Routine deletion receives no immediate ledger credit. Generalized reconciliation
uses two stable native readings, protected-state and inventory digests, the existing
15-60 minute window, an additional 1,024 KB measurement allowance, audit costs and
the unchanged admission reserve. Preparation freezes application persistence,
builds a fresh pinned plan, bounds continuation ownership and expires after
60 minutes. Publication remains atomic; capture failure never restarts capture.

The managed policy is disabled by default. See [operating details](../managed-refresh-storage.md)
for interfaces, archive review and validation. Earlier history-preservation rules
continue for data outside these exact retirement paths.

## 11 November measured-reconciliation implementation amendment

After the separately authorized 831-Part cleanup, the user approved implementing
and testing measured ledger reconciliation while paused. This approval does not
authorize deployment, a live floor reduction, activation or a fresh refresh.
The public seam remains MetadataStorageBudget. It requires a designated admin,
the common Control lock, paused/idle Evidence and Snapshot capture, and zero
reservations. The cleanup proof must identify all retained soft-deleted Parts
of this Org's Incomplete generations; live Parts and protected references must
be absent from those generations. Hard-deleted/missing proof fails closed.

Reconciliation takes two identical native readings, separated by 15 to 60
minutes, with an unchanged digest of the ledger, protected evidence, Snapshot
state and retained/generated record inventory. Intervening admitted writes,
reference creation or protected-state changes invalidate the observation.
The candidate floor adds 1,024 KB measurement headroom and 4 KB for the two
audit rows to the native reading. This is additional to the unchanged admission
reserve. A private append-only audit object stores the first observation and
the linked applied receipt. No automatic pause release, Snapshot measurement
token, retention change or read-path/UI change is introduced. Routine charge
and Snapshot measurement paths continue to raise the ledger monotonically.

The measurement window and extra headroom are conservative application policy,
not a claim that Salesforce guarantees native meter freshness within that
window. Real meter lag, concurrent Org writes and measured billing remain live
validation gates. Implementation validation alone cannot authorize a lower floor.

## 11 November failed-staging policy amendment

The user approved implementing and testing bounded failed-staging cleanup.
This permits a new administrator-only interface to preview and remove reviewed
Parts belonging to an Incomplete Generation and its matching Incomplete Run.
The org must be paused and idle. Current, previous or referenced generations
are ineligible. The common storage lock serializes eligibility checks against
capture admission and reference creation. Each deletion transaction is limited
to 25 exact rows bound by a review digest. Durable Runs and Generations remain.
This exception does not permit rewriting history or reducing the reserve.
Cleanup takes no storage credit. Measured ledger reconciliation remains a
separate design and authorization gate. Deployment and any live deletion
require separate approval of the reviewed eligible records.

The user approved implementation of the smaller staging design on 7 November
2026, starting with a read-only planner. The existing 896-part staging budget
cannot fit the Developer Edition's reported 3 MB used / 5 MB limit with its
unchanged 1024 KB reserve. Lowering that budget without a complete forecast is
not an acceptable solution.

MetadataEvidenceStaging owns the packed Work representation. Each receipt page
contains at most eight complete logical receipts and obeys the existing 60,000
character bound. Observation streams pack across the sources in that page while
preserving distinct observation keys, source identity, group, candidates, rule,
location and confidence. Native owner receipts occupy separate bounded pages.
The Capture module delegates receipt enumeration, catalog reconstruction, group
membership and verification to this seam. There is one capture path.

Canonical identity and published schema remain evidence-v2. Capture rule
evidence-v2-packed-work-v1 and staging layout packed-work-v1 distinguish the new
internal format. Reader accepts the unchanged published representation from
these two explicitly recognized verified rule versions. This does not admit
legacy Metadata_Item__c or Metadata_Usage__c history as verified evidence.

Before admission, a read-only native planner retrieves every source page,
resolves authoritative native field owners, reads every definition and runs the
real evidence model against the complete catalog. It exports lengths, opaque
keys, digests and counts, never source bodies. Aggregation rejects missing or
duplicate sources and incompatible inventory, catalog or policy windows. It
counts receipts, observation Work, final items, both indexes, source verification,
coverage, Run/Generation and explicit headroom together, without taking credit
for eventual Work deletion. It separately bounds the continuation receipt size.
These remain estimates using the existing 2 KB row model, not measured billing.

Admission requires a complete pinned planner result, exact per-kind counts and
inventory/definition/catalog roots, compatible policy and native capacity with
the unchanged reserve. Capture independently checks those roots after
normalization and before publication, verifies source receipts and complete
logical observation membership, and retains the planner binding in declared
scope, published coverage and durable Run counters. Recount updates all logical
receipts even when a native 200-record page spans 25 physical pages.

Writes retain the existing administrator checks, current-org Control scope,
ownership fencing, job identity and continuation checks. Prepared page digests
are checked after reacquiring ownership. Failed runs become Incomplete and stay
retained; publication remains atomic. Only Work owned by the newly verified
generation is removed in its existing publication transaction. No historical
generation, legacy record or protected Snapshot Lifecycle record is migrated,
rewritten or removed.

Deployment leaves Control paused with the previous policy unchanged. Installing
the measured packed policy, unpausing and starting another refresh require a
new manual restart authorization because the previous authorized refresh failed.
Rollback starts with pause and preserves all history; older writers must never
resume a run with the new capture rule. Snapshot comparison storage, actual
capture consumption, live concurrency, security personas, backup/restore and
production sign-offs remain separate gates.
