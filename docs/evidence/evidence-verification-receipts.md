# Compact Evidence verification receipts

Date: 8 November 2026. Target: `metadata-copilot-new` (`00Daj00001E9TBuEAN`).
Status: The authorized 10 November refresh became Incomplete at COMPACT with
EVIDENCE_STORAGE_BLOCKED. The 11 November audit restored the safe pause.
The published
generation remains `a0Caj00002wCA1aEAG`.

## 11 November storage diagnosis

The read-only repro `.sf/evidence-storage-repro.apex` fails with
`REPRO_REFRESH_STORAGE_BLOCKED`. A narrower probe confirmed that even one
additional row is rejected with 4 MB reported used of 5 MB and the required
1 MB reserve. The accounting floor is 3,714 KB. Shrinking future capture
alone cannot satisfy this current admission rule.

The four Incomplete generations retain 831 Parts: 283, zero, 288 and 260
respectively. The published generation has 156 Parts and both existing
Evidence references. No reference targets an Incomplete generation. All
900 original legacy rows remain. Optional result objects contain another
130 rows, whose deletion would not establish sufficient refresh capacity.

The candidate reclamation scope is exactly the 831 Parts of the four
Incomplete generations. This requires revising ADR-0004's preservation rule
before implementation. Any implementation must keep durable Runs and
Generations, preserve published/current/previous/referenced data, fence
writers and recheck eligibility under lock. The monotonic storage ledger
also needs an explicitly authorized reconciliation mechanism supported by
storage measurements. Existing upward-only accounting cannot take deletion
credit. Cleanup alone must not be represented as successful admission.

No records were deleted or rewritten during diagnosis. Code-only admission
bypass and reserve reduction are rejected. Implementation, bounded cleanup,
accounting reconciliation and a new refresh remain unapproved. The other
path is an approved org with sufficient data storage.

## Implementation

Each verification receipt encodes a complete 32-byte part key and a complete
32-byte payload digest. The Run continuation stores these pairs in one Base64
stream. The 30,000-character continuation limit and the 4,096-character
allowance for other continuation data are unchanged. No additional Salesforce
rows or schema fields are needed.

The writer rejects malformed, truncated and duplicate receipts. It rechecks
the verified part digest after taking the ownership lock. Publication still
requires the exact part keys and digests, all 16 verified index buckets and
the existing source, identity, coverage and policy proofs. The published
manifest and packed Work format remain the same.

New Runs use capture rule `evidence-v2-packed-work-v2` and require a
`packed-staging-proposal-v2` plan with receipt format
`sha256-pairs-base64-v1` and a valid size allowance. The old writer rejects
the v2 plan. Existing published generations under both prior supported rules
remain readable. Existing Run continuations are not migrated.

## Pre-deployment candidate preflight

The fresh inventory ran all 47 batches with zero DML and found 372 sources:
85 Apex classes, one Flow and 286 custom fields. The inventory, definitions,
catalog and installed policy digests matched the prior live collection. The
two approved Goal and Metric exceptions remained the only exclusions.

The v2 forecast admits 330 staging rows at an estimated 660 KB, including
headroom. The same 206 potential verification receipts now forecast
**21,676 characters**, down from 31,701. The projection has 8,324 characters
of headroom under the existing limit. The input is the currently deployed
source inventory. Before installing an activation plan, repeat the scan
against the actual deployed candidate definitions.

The deployed native storage check admitted the 660 KB estimate at 3 MB
reported usage of 5 MB, with the 1,024 KB reserve and zero outstanding
reservations. It performed zero DML and confirmed the old policy was still
installed. Meter granularity and live consumption remain open. API usage
was 9,791 of 15,000 at the check. Verify the remaining quota again before
the next full scan or refresh.

## Validation evidence

| Check | Result |
| --- | --- |
| Apex red regression | `0Afaj00000qphZdCAI` reproduced `EVIDENCE_RECEIPT_BUDGET` when the worker claimed a Run with 225 receipts. |
| Planner regressions | **PASS**, 9 tests. Red checks reproduced the old budget rejection and the stale output model. |
| Salesforce check-only | **PASS**, job `0Afaj00000qpip3CAA`. All 179 Apex tests, 3 components, zero failures, 86.04% reported coverage. |
| Worker and publication | **PASS** in the check-only suite. Resume and append at 225 receipts, incomplete or corrupt proof rejection, old plan rejection, and reads from the previous published rule. |
| Live preflight | **PASS** for the candidate estimate on the current live inventory. Source revalidation against the deployed candidate, actual capture, concurrency and storage measurement are **OPEN**. |

Intermediate check-only job `0Afaj00000qpiHBCAY` exposed a missing item
count in the backward-compatibility test fixture. The fixture now models a
sealed prior generation, with the reader's count check intact.

Validated package SHA-256 fingerprints:

- Manifest `601a9f3b83d22019ee2d4dad18986bb4a4f921c837aff03d37c36fa002cc2a68`
- Capture `2ae503fe996b8c961e53486133a85f5f5ab865a79025659bd413e61be48574bf`
- Reader `fe851a963722ac49300b06965ae486f6cd7427328a4cbb030ede30d328aa28c7`
- Lifecycle test `ab995c8579c169e221fdc245e79e871ab54671dc85e2151c00ba549e0b1080ca`

## Candidate files

- `MetadataEvidenceCapture.cls` and `MetadataEvidenceReader.cls` for the
  compact writer and compatibility check.
- `MetadataEvidenceLifecycleTest.cls` for worker, publication, planner
  rejection and backward-compatibility regressions.
- `scripts/lib/packed-evidence-plan.mjs` and its test for the versioned
  forecast and its capacity limits.
- [Three-class Salesforce manifest](../../manifest/evidence-verification-receipts.xml).

## Developer Edition deployment

The user approved deploying the three classes while Evidence stayed paused.
All four validated fingerprints matched before deployment. The initial
read-only check verified an idle pause, zero reservations and 727 retained
Evidence Parts. Deployment `0Afaj00000qpkR3CAI` installed all three Apex
classes and passed all 179 Apex tests.

The deployed Search reader returned eight references and Impact returned
nine nodes and eight edges for `Metadata_Item__c.Api_Name__c` against the
same published generation. The smoke check recorded zero DML, all 900 legacy
rows, four Evidence Runs and Generations and 571 older Evidence Parts. It
confirmed zero Snapshot assignments, Control, Run and Part rows. The
installed refresh policy and Evidence pause were preserved.

## Post-deployment preflight

The read-only scan completed all 47 batches and 372 sources, with the two
approved owner exceptions. It used a local guard requiring 400 API requests
of reported headroom before each batch. The definition and inventory digests
changed after deployment, while the installed policy digest stayed the same.
The v2 plan is stored in the local planner run `2026-11-08T12-20-04-665Z`.

| Gate | Result |
| --- | --- |
| Complete inventory and storage plan | **PASS**. 332 staging rows estimated at 664 KB. |
| Verification receipt budget | **PASS**. 21,760 characters forecast for up to 207 receipts against the 30,000-character limit. |
| Native storage admission | **PASS on the native meter**. 3 MB reported used of 5 MB with the unchanged 1,024 KB reserve and zero outstanding reservations. |
| API headroom for a full refresh | **BLOCKED**. 14,400 of 15,000 requests used, leaving 600. During the earlier 282-source run and its surrounding checks, the native meter increased from 6,520 before start to 10,526 at publication. That difference is an observed interval, not a per-run billing measurement. |
| Live restart and publication | **OPEN**. Evidence remains paused and idle. The v2 plan has not been installed and no Run has started. |

Recheck the available API quota and the freshness of the v2 plan before
requesting separate approval to install it, resume Evidence refresh and run
one manual capture. The storage figure is an estimate against the native
meter, and the size figure is a forecast. Snapshot activation remains separate.

## Local planner callout optimization

The read-only planner now handles up to 16 source definitions in one
transaction, reusing the live field catalog across two logical groups of
eight. Each transaction still retrieves and checks its inventory, catalog,
policy and retrieval principal. No catalog names or source bodies are
exported for reuse across transactions. The storage model still packs
logical groups of eight.

The anonymous Apex collector leaves callout room for the next definition,
its possible native field-binding check and the final Org check. It can
return a verified prefix. The runner resumes at the first unread position
and rejects a zero-progress response, skipped positions or changed roots.

Local verification passed all 13 planner tests and anonymous Apex grammar
checks. A replay of the saved 372-source scan reproduced the complete plan,
including 332 rows, 664 KB and 21,760 continuation characters. The replay
modeled 29 transactions instead of 47 and 2,507 callouts instead of 3,335,
using the observed eight-source callouts and repeated catalog work as inputs.
Those figures are an estimate. Salesforce compilation, real callout counts,
CPU, heap and response sizes for the wider transaction remain OPEN. No
Salesforce calls were made for this optimization.

## 10 November live diagnosis and restart preflight

The previous 110-request reading was a real quota shortage. The new live
check found 14,999 requests available. The org was still enabled and paused
with no active run, zero reserved storage and the previous plan installed.
Quota recovery did not alter the stored pause or install the v2 plan.

The optimized planner ran live in 29 read-only transactions covering all
372 sources. It used 2,507 Apex callouts versus 3,335 in the original
47-transaction scan. The inventory, definitions, catalog and control policy
fingerprints matched the prior complete scan. When transactions reached
their callout budget, the runner continued at the first unread position.
The plan is recorded in local run `2026-11-10T16-06-46-494Z`.

| Gate | Result |
| --- | --- |
| Search and Impact on the published generation | **PASS**. Eight Search references, nine graph nodes and eight edges. No DML. |
| Current inventory and storage | **PASS**. 332 rows estimated at 664 KB, with the unchanged 1,024 KB reserve and 3 MB reported used of 5 MB. |
| Verification state | **PASS**. 21,760 characters forecast against the 30,000-character limit. |
| API headroom and administrator access | **PASS**. 11,798 requests available at the final check against the operational 6,000-request minimum, and the required control fields are editable by the designated administrator. |
| Live restart and publication | **OPEN**. No policy was written and no new run was started. |

The proposed next action is to recheck admission, install this exact plan,
clear the pause and queue one manual refresh in a single transaction. The
published generation stays in place until the new run verifies and publishes.
Snapshot activation remains separate.

## Authorized refresh result, checked 11 November

Run `a0Faj00000QwWrlEAF` started at 16:20:37 UTC on 10 November and ended
Incomplete at 16:34:47 UTC during COMPACT. No new generation was published.
The prior generation `a0Caj00002wCA1aEAG` remains current.

The native meter now reports 4 MB used of 5 MB. With the required 1 MB
reserve, further staging writes cannot be admitted. The accounting floor
reported 3,714 KB and the failed run released its reservation to zero.
The audit explicitly paused the idle Control through the existing facade.
Failed staging and historical data remain retained. Another refresh requires
a new capacity solution and separate manual restart authorization.
