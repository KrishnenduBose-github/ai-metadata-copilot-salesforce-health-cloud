---
status: accepted
---

# Pack source receipts and pin complete capacity plans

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
