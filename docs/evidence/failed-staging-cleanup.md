# Failed-staging cleanup validation - 11 November 2026

## Authorization and scope

The user approved implementing and testing the failed-staging cleanup policy.
The user subsequently approved deploying the six-class package with refresh
paused. No live cleanup, refresh, permission assignment or ledger reconciliation
was included in the deployment. The user subsequently approved deletion of only
the 831 reviewed Parts. That cleanup is now complete as documented below.

## Implemented interface

`MetadataEvidenceFailedStaging.preview(generationId)` returns at most 25 ordered
Part IDs and a review digest. `removeReviewedBatch(generationId, digest)` checks
the same batch again under the common Control lock and Generation lock, and
deletes it atomically only if the digest matches. Every subsequent batch needs
a fresh preview. There is no automatic cleanup or background scheduler.

Both operations require designated metadata administrator authorization and
visibility of the current-org Control. The Control must be paused, idle and
have zero Evidence reservation. The Generation and its matching Run must be
Incomplete. Current, previous and referenced generations are excluded.
Ordinary direct Part deletion remains blocked. Durable Run and Generation
headers, legacy data and Snapshot Lifecycle records are not deleted.

Cleanup never lowers the high-water ledger or the reserve. Reclaiming physical
space therefore does not itself authorize a new refresh. Measured accounting
reconciliation and another complete admission preflight remain separate gates.

## Current storage evidence

Read-only inventory found 831 Parts in failed generations, versus 156 Parts in
the published generation. The native meter reports 4 MB used of 5 MB, and the
required reserve is 1,024 KB. Even one additional Evidence row was rejected.
The 831-row count is a candidate inventory, not authorization to delete it and
not a measured forecast of recovered Salesforce storage.

## Changed-file inventory

- New `MetadataEvidenceFailedStaging.cls` and its metadata descriptor.
- `MetadataEvidenceGuard.cls`: narrowly scoped reviewed-delete permission.
- `MetadataEvidenceLifecycleTest.cls`: bounded cleanup, stale digest, direct
  deletion denial, retained history, unchanged accounting, active/published
  protection, reference protection and viewer denial.
- `MetadataEvidenceStagingTest.cls`, `MetadataSnapshotLifecycleTest.cls` and
  `AiMetadataCopilotControllerTest.cls`: explicit test capacity for positive
  paths; low-capacity rejection checks remain enabled.
- `manifest/evidence-failed-staging-cleanup.xml`: six Apex classes only.
- ADR 0004: approved bounded failed-staging policy amendment.
- This validation record.

## Validation and remaining gates

The first check-only run reproduced 18 existing tests' reliance on live free
storage. Positive-path fixtures now use explicit test-only capacity overrides;
no production admission rule was relaxed. An additional rejection fixture was
updated to use its configured test limit rather than the native org limit.

Final Salesforce check-only validation `0Afaj00000rAawXCAS` succeeded:
182 Apex tests passed, zero test failures, six components validated and zero
component errors. `checkOnly` is true. The six class hashes were checked against
the submitted source after validation. The sanitized result and source hashes
are in [failed-staging-validation.json](failed-staging-validation.json).
`git diff --check` passed. No LWC or UI source changed in this cleanup package.
The two superseded validations had completed before cancellation requests
arrived; they did not deploy metadata either.

| Gate | Status | Evidence or next requirement |
| --- | --- | --- |
| Original storage admission | FAIL | Native 4 MB / 5 MB plus 1 MB reserve blocks staging. |
| Cleanup implementation and regression validation | PASS | 182/182 Apex tests; check-only job `0Afaj00000rAawXCAS`. |
| Deployment | PASS | Approved quick deployment `0Afaj00000rA7GECA0`, six classes, zero component errors. |
| Live candidate deletion | PASS | All 831 approved Parts deleted in 35 exact reviewed batches; no extra records. |
| Measured recovered storage | PASS | Native meter decreased from 4 MB to 2 MB; rounded readings, not exact byte billing. |
| Ledger reconciliation | OPEN | High-water floor remains 3,714 KB; no deletion credit taken. |
| Fresh refresh and publication | OPEN | New preflight and manual restart authorization required. |
| Backup/restore and production release | OPEN | Previously deferred resources and sign-offs remain unavailable. |

Tests do not establish live race safety or actual reclaimed capacity. Real
concurrency, rollback/recovery and persona validation remain environment gates.

## Deployed read-only checks and proposed cleanup

Deployment reused successful full-test validation `0Afaj00000rAawXCAS`.
The deployed smoke check passed with zero DML statements: the Control remains
paused and idle; published generation `a0Caj00002wCA1aEAG` remains current;
Search returns eight verified references and Impact returns nine nodes and eight
edges, while correctly withholding complete-impact claims. Published Parts
remain 156. Legacy counts remain 189 Items, 521 Usage rows, 189 Component
Versions and one Snapshot. No application source was edited in this deployment
turn; this report and local deployment/review receipts were added or updated.

The deployed cleanup preview independently accepted all four Incomplete
generations, with no DML. The exact candidate IDs, per-batch digests and Control
state are in [failed-staging-live-review.json](failed-staging-live-review.json).
Its SHA-256 is
`3ffca52d2a1276be4e021e3ea759e9b8226a719cee547bb98cf65a988ce1eac7`.

| Incomplete generation | Parts proposed for deletion | Batches |
| --- | --- | --- |
| `a0Caj00002u94ZOEAY` | 283 | 12 |
| `a0Caj00002u9JQMEA2` | 0 | 0 |
| `a0Caj00002vQjarEAC` | 288 | 12 |
| `a0Caj00002yYuykEAC` | 260 | 11 |
| Total | 831 | 35 |

Proposed next action, only after exact-record approval: process the 35 listed
batches in order, each in its own transaction. Re-preview each batch immediately
before deletion and require exact reviewed IDs and digest; stop on any change
or eligibility failure. Retain all Run/Generation headers, the current 156
published Parts, both existing published-generation references and legacy data.
No hard deletion, automatic cleanup, reserve reduction or ledger credit is
authorized by this proposal. Recheck native capacity and preserved records
afterward. Reclaimed capacity is not guaranteed; measured ledger reconciliation
and another complete admission preflight are required before a separately
authorized fresh refresh can be attempted.

## Authorized cleanup result

The user approved deleting only the 831 Parts in the exact review above.
All 35 batches completed successfully, without retries. Before each deletion,
the deployed module rechecked eligibility under the shared Control lock; the
execution also required both the exact ordered IDs and original review digest.
Each batch checked published and legacy counts, durable header counts and the
unchanged accounting floor. Every commit receipt was reconciled locally against
the original approved batch. No hard deletion, ledger update or refresh occurred.

Exact batch receipts are in
[failed-staging-cleanup-receipts.json](failed-staging-cleanup-receipts.json).
The sanitized result and post-cleanup smoke/capacity receipts are in
[failed-staging-cleanup-result.json](failed-staging-cleanup-result.json).
No application code or deployed metadata changed during cleanup. Only local
execution/audit artifacts and this report were added or updated.

| Post-cleanup requirement | Result | Evidence |
| --- | --- | --- |
| Exact deletion scope | PASS | 831 unique reviewed IDs, 35 matching batch receipts; remaining live Parts 156. |
| Protected published generation | PASS | Current generation unchanged; all 156 published Parts retained. |
| Durable history and references | PASS | Five Runs, five Generations including four Incomplete headers; two references retained. |
| Legacy history | PASS | 189 Items, 521 Usage rows, 189 Component Versions and one Snapshot retained. |
| Paused verified Search and Impact | PASS | Eight verified Search hits; nine graph nodes, eight edges; graph complete remains false. |
| Native storage reading | PASS | 2 MB used / 5 MB; prior reading was 4 MB. Native readings are rounded. |
| API headroom | PASS | 362 of 15,000 requests used at the capacity check. |
| Reserve and reservations | PASS | 1,024 KB reserve retained; Evidence reservation zero; no active Run. |
| Full refresh admission | FAIL | Actual 332-row admission check returns false; no refresh started. |

### Remaining accounting blocker and proposed next gate

The monotonic accounting floor is still 3,714 KB. Its admission calculation is
`3,714 + 664 estimated staging + 1,024 reserve = 5,402 KB`, exceeding the 5,120 KB
limit by 282 KB despite the native meter now reporting 2 MB used. Cleanup has
resolved the retained failed-Part footprint, but has intentionally not bypassed
the accounting invariant. This arithmetic uses the pinned staging estimate; it
does not establish that a new complete planner/preflight has passed.

The proposed next action is a separate design, implementation and test review
of measured reconciliation while refresh remains paused. It must require the
designated administrator, the common storage lock, idle Evidence and Snapshot
capture with zero reservations, a complete verified cleanup receipt binding,
fresh native storage measurements with explicit rounding/lag headroom and
preserved-record checks. It must reject stale or competing measurements, retain
an audit trail, leave the reserve unchanged and never resume refresh itself.
No live floor reduction is authorized by the cleanup approval. After that gate,
a separate live reconciliation review, complete capacity preflight and manual
fresh-refresh authorization are still required. Backup/restore and production
release gates remain OPEN.
