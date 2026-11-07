# Smaller staging in the existing 5 MB org

Status: IMPLEMENTATION APPROVED on 7 November 2026. The user approved packed
staging, beginning with a read-only capacity planner. Code deployment and testing
proceed with refresh paused. No fresh refresh, cleanup, reserve reduction or
snapshot migration is authorized by this approval. Results are recorded in
[implementation evidence](../evidence/packed-staging-2026-11-07/README.md).

The proposal and original measurements below describe the review checkpoint;
they are not measurements of the subsequently deployed writer.

## Findings and recommendation

The receipt representation, rather than its text volume, is the clearest first
opportunity. Keep the current caller-facing Metadata Usage Evidence seam and
immutable published generations. Replace one-row-per-source staging with bounded
receipt pages, then pack observation work across sources while retaining each
source's identity, confidence, group, fingerprint and provenance. Introduce one
deep staging module, not parallel capture paths or caller-specific storage.

Do not merely lower maxStagingRows from 896. The existing allocation has not been
proven unnecessary. A dry-run planner must prove the entire replacement fits
before the new policy can admit a capture.

| Evidence | Result | Interpretation |
| --- | --- | --- |
| Native org capacity | 3 MB reported used, 5 MB maximum | Coarse org counter, not exact per-object billing |
| Current admission | 898 estimated rows, 1796 KB, plus 1024 KB reserve | FAIL: 3 + 1796/1024 + 1 exceeds 5 MB |
| Existing retained evidence Parts | 567 Work and four Coverage rows | Historical rows remain untouched |
| Latest failed run receipt sample | 285 Work rows, 98,927 payload characters, maximum 789 per row | Measured shapes from an incomplete NORMALIZE run |
| Read-only packing simulation | 38 rows at up to eight receipts per row; maximum payload 5,938 characters | PASS for sampled receipt shapes only; existing ceiling is 60,000 characters |
| Simulated row reduction | 247 rows | About 494 KB at the existing estimated 2 KB/row model; not measured billing |
| Real normalization preflight | 73 classes, one Flow, 206 fields, zero errors | Two exact approved owner exclusions; no storage writes |

The packing simulation read and unpacked existing failed staging, grouped receipt
shapes by kind and packed groups of eight in memory. It changed zero rows. It is
not a full-generation capacity forecast: many sampled receipts had not yet been
normalized, and no real run has reached analysis/indexing in this org.

## Proposed internal layout

1. Store at most eight complete source receipts per Work page. Preserve every
   enumerated ID, original summary, phase, definition fingerprint, identity or
   exact exception, and policy/source-window binding. Never truncate a receipt.
2. Keep native owner identity receipts in separate bounded pages. At today's
   inventory, the ideal page count is ceil(73/8) + ceil(1/8) + ceil(206/8) +
   ceil(26/8) = 41 source/owner receipt pages, versus 306 individual rows after
   complete normalization. This is a count forecast; fully normalized payload
   sizes and additional source definitions introduced by implementation need
   remeasurement after deployment.
3. Pack observation work by bounded group/bucket streams. Each entry retains its
   source key, owner/source group, target candidates, rule, location and truthful
   classification. Packing must not deduplicate distinct observations. Directed
   relationship reduction remains a separate deterministic index operation.
4. Keep the published Item/ObjectCatalog/NameIndex/IncomingIndex contract behind
   the shared Reader. Enforce byte/character and global row bounds independently.
   Spill into another admitted part, or stop before publication; never drop data.
5. Seal compact source-verification receipts in Coverage parts. Independently
   verify exact identity sets, source summaries/fingerprints, exception partition,
   all-page recount, per-kind counts and index membership before publication.
6. Delete only the new run's owned transient Work pages in its existing successful
   publication transaction. No early staging deletion is proposed. Older failed
   generations, legacy history, snapshots and assessments remain untouched.

## Worker, concurrency and authorization changes

The physical row becomes a receipt page, not a metadata identity. A worker reads
and processes up to eight logical sources before any DML, then makes one fenced
commit of that page and its prepared output. Use the current administrator,
Org/principal, job-ID, fence, lease and compare-before-write checks. Merge owner
receipts under the ownership lock and recheck uniqueness before insertion.

Read/process/discard each raw definition; never retain eight source bodies or
export them to a planner artifact. Reuse a bounded catalog within the transaction.
The current read-only groups of eight succeeded in this org, but this does not
prove full worker heap, CPU, query, callout-time or DML headroom. Those need native
tests using real definitions and worst-case fixtures. A failed bound marks the
run Incomplete, retains prior publication and requires authorized fresh restart.

Recount must map a full Tooling page to receipt pages using a bounded in-memory
ID map, not a SOQL query per source. Verification checks each logical entry,
including missing/duplicated/altered entries inside an otherwise valid page.
Generation-scoped keys prevent cross-run page reuse or cursor replay.

Only internal staging changes. Public Apex signatures, LWC behavior, viewer/Setup
requirements, designated administrator controls, coverage semantics and the two
approved Unknown exceptions remain unchanged. Pin a new compatible capture/rule
version for the new representation; do not reinterpret evidence-v2 history.

## Capacity target and admission gate

At the current coarse native counter, only 512 estimated 2 KB rows fit between
3 MB reported usage and the unchanged 1 MB reserve. This is a model, not proof of
exact free bytes. Native counters can lag and round; preserve the conservative
reserve and block when headroom is uncertain.

Target at most 400 new rows including Run/Generation, about 800 KB estimated.
An illustrative allocation is below. These are design caps to validate, not
measured successful-run counts or permission to set the policy now.

| Category | Candidate row cap |
| --- | ---: |
| Source/owner receipt pages at current inventory | 41 |
| Packed observation work | 64 |
| Final Item/ObjectCatalog parts | 120 |
| Name and incoming index parts | 144 |
| Existing scope/exception Coverage parts | 3 |
| Packed verification/policy receipts | 20 |
| Run and Generation | 2 |
| Margin within 400 | 6 |

All inserts count against a cumulative allocation, as they do today. Calculate
the exact transient/final overlap; do not count publication-time Work deletion
as space available earlier. Reserve the admitted allocation for other writers.
Optional audit/scan persistence must not consume an active capture reservation.
An additional policy for preserving the next refresh's budget while idle needs
explicit product review; do not silently change optional persistence behavior.

Before implementation activation, run a read-only planner over the full source
and full canonical catalog, using the actual observation/index/packing rules.
Produce only counts, sizes, digests and bound results; retain no source bodies.
Bind its source inventory, definitions, policy and rules to the proposed run.
Source drift invalidates the plan. If actual planning cannot fit the global cap
and reserve, this org remains blocked; do not start a trial capture to find out.

## Full demo caveat: snapshots are a separate storage cost

Snapshot capture currently writes one Metadata_Component_Version__c per extracted
item plus a Metadata_Snapshot__c row. The current 280-item inventory needs about
281 rows per snapshot; two fresh comparison snapshots need about 562 rows,
estimated 1124 KB, before findings/assessments. A successful usage generation
adds its own protected final parts. Packing usage staging alone therefore does
not establish that every demo workflow fits this 5 MB org with its 1 MB reserve.

Do not reuse the legacy refresh snapshot as a verified comparison baseline, remove
protected history, skip items or claim no differences from partial snapshots.
If pair admission fails, a compact Snapshot Lifecycle representation must receive
its own reviewed schema/capacity/migration/rollback plan under the separate
Snapshot Lifecycle architecture. Do not hide snapshot data inside usage evidence
or expand this staging change into an unreviewed snapshot migration.

## Acceptance and rollout

| Check | Current status |
| --- | --- |
| Sample receipt packing, zero DML | PASS for measured failed-run shapes |
| Current owner/definition normalization | PASS for all 280 current sources |
| Full observation/index/cumulative-row dry plan | OPEN |
| Native worst-case worker governor tests | OPEN |
| Missing/duplicate/tampered entry and exception tests | OPEN for the proposed page format |
| Fencing, stale jobs, policy drift and all-page recount tests | OPEN for the proposed page format |
| Atomic publication and lossless readback | OPEN for the proposed page format |
| Current/previous/referenced generation and Snapshot protections | Must remain enforced; proposed-format tests OPEN |
| Per-org capacity and full demo snapshot-pair budget | OPEN |
| Implementation, deployment and next fresh refresh authorization | Not included in this review request |

After design approval: implement one internal receipt-store seam and planner,
test at existing public boundaries, validate the exact deployment package, then
reassess this org's capacity. No cleanup or migration of failed history is part
of the change. Deploy paused; activate only after all required checks pass and a
new manual refresh is explicitly authorized. Rollback pauses capture and restores
the earlier compatible code/policy without rewriting any generation or baseline.

Evidence: [demo preparation report](../evidence/demo-preparation-2026-11-07/README.md).
Salesforce's [REST quick start](https://developer.salesforce.com/docs/platform/api-rest/guide/quickstart-dev-org.html)
documents the standard Developer Edition 5 MB data-storage maximum; native limits
in this org independently report that maximum.
