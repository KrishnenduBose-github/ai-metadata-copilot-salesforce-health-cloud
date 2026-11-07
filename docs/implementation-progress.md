# Metadata Usage Evidence implementation progress

Updated: 7 November 2026. Target: metadata-copilot-new,
Org ID 00Daj00001E9TBuEAN. No subagents are used.

## Current checkpoint

The user approved applying the smaller policy, unpausing and starting one fresh
refresh. Run a0Faj00000Qq9h3EAB published Generation a0Caj00002wCA1aEAG at
12:13:59 IST on 7 November. All capture/verification stages completed; no retry
was performed. The reservation was released and the new verified generation
became current. It retains 306 identities, 3986 observations and 662
relationships (10 Structural, 652 TextMatch), plus 553 ambiguous candidate index
edges. The 156 final parts match the plan. Capture inserted 248 total rows
against 272 admitted; storage KB figures remain estimates, not exact billing.

The original 900 history records pass unchanged-record digests. Three older
Incomplete Runs/Generations and 571 older Parts remain. The unchanged 1024 KB
reserve is enforced; native storage still reports 3 MB used / 5 MB maximum.
Native field selection, paged Search/cursor isolation and a read-only Impact
graph pass against the published generation. A live browser exposed a workspace
tab activation defect. The workspace-only correction deployed as
0Afaj00000qicLOCAY with 148 passing Apex deployment tests; all 30 LWC tests pass.
The minimized native tab repro now passes. Impact's restricted picklist was
corrected additively to accept Unknown (0Afaj00000qibCQCAY, 148 tests). The user
then explicitly approved the scoped graph fix: 0Afaj00000qiOBzCAM deployed with
149 passing Apex tests. It preserves visible connections when a neighbor is
inaccessible, without granting field access; corrupt identities still fail.
The final native browser flow passes: eight Search references, selected Impact,
100 nodes/118 edges with display-limit/Unknown warnings, node details, eight
mobile cards, no workspace overflow and zero browser errors/alerts. Eight planner
tests pass after separating ambiguous candidate edges from relationship counts.

Refresh was paused while the schema/Apex corrections were validated. The old
source-window plan was then replaced after a new complete zero-DML native plan:
282 definitions, 4045 prospective observations, identical 272-row / 544 KB budget.
Native admission passes with the unchanged reserve and restored API headroom
(3438 / 15000 used at admission). Policy pilot-2026-11-07-packed-work-v2 is
installed; pause is false, there is no active Run and the same verified generation
remains current. No second refresh was started. Its published observation count
remains 3986; the prospective plan does not rewrite historical evidence. Paused
reads and browser indicators were also verified during maintenance. These are
pilot checks, not production release approval.

Snapshot-pair admission is FAIL: 566 estimated rows / 1132 KB plus the unchanged
reserve do not fit the current org. No snapshot, cleanup, backup export or
permission assignment was performed. Full demo readiness and production gates
remain OPEN; see [live evidence](evidence/packed-live-refresh-2026-11-07/README.md).

## Prior packed-staging deployment and planner checkpoint

Packed staging was approved and deployed paused as job 0Afaj00000qiHK9CAM:
148 Apex tests passed, zero test/component errors. The unchanged LWC suite passes
29 tests; the read-only planner aggregation passes seven tests. Receipt pages
hold up to eight logical sources, observation streams retain distinct evidence,
and publication requires pinned planner roots plus sealed source verification.
Canonical identity/public schema remain evidence-v2; the new internal capture
rule is evidence-v2-packed-work-v1. No schema or UI changes are included.

The complete zero-DML native planner measured all 282 sources (75 Apex classes,
one Flow, 206 fields), 306 identities, 3986 observations and 1215 incoming index
entries including ambiguous candidate edges.
It admits 272 rows / 544 KB estimated including overlap and 20 rows of headroom;
the continuation bound is 28217 / 30000 characters. Native capacity admission
passes with 3 MB reported used / 5 MB maximum and the unchanged 1024 KB reserve.
These are estimates/admission results, not measured successful-capture storage.

The existing Control policy is unchanged and paused, with no active Run/current
Generation; three failed Runs/Generations and 571 Parts remain retained. No new
refresh, cleanup or reserve reduction has occurred. Original
900 history records pass counts and ID/LastModifiedDate digest checks. Installing
the measured packed policy and starting one new refresh still require fresh
manual restart authorization after the previous failure. Full demo readiness and
snapshot-pair capacity remain OPEN. See
[packed staging evidence](evidence/packed-staging-2026-11-07/README.md).

## Prior owner-resolution and capacity checkpoint

The user approved the two-field owner exception and one fresh refresh for demo
preparation. Evidence-v2 and the exact current-org pinned exception policy were
deployed (136 passing Apex tests). That one capture, a0Faj00000QpBAXEA3, became
Incomplete in NORMALIZE with EVIDENCE_FIELD_OWNER_UNRESOLVED; nothing was
published and refresh is paused again. The run and its staging history remain.

Read-only diagnosis found a separate Tooling representation mismatch:
Agent_Action_Config__c.Action_Name__c versus authoritative owner
Agent_Action_Config__mdt. The deployed fix accepts this custom-metadata spelling
only after FieldDefinition confirms the same native field ID, preserves raw
fingerprints, and independently revalidates the binding. Final deployment
0Afaj00000qeRtICAU passed 138 Apex tests; all 29 LWC tests pass. All 280 sources
(73 Apex classes, one Flow, 206 fields) passed real read-only normalization
preflight, including exactly two approved Unknown-coverage exceptions. Live
Security returned a finding, and Optimization returned 69 findings without UI
errors. All original 900 history records retain their counts and ID/modified-time
digests; new authorized audit/scan outputs are separate.

The next refresh is BLOCKED by safe capacity, not another owner-resolution
finding. Native storage reports 3 MB used / 5 MB maximum. The 898-row admission
estimate is 1796 KB plus the unchanged 1024 KB reserve. Admission returns false.
No second refresh, cleanup, reserve reduction or further activation occurred.
The user selected review of a smaller staging design for this org. The
[review proposal](proposals/packed-staging-review-2026-11-07.md) includes a zero-DML
packing simulation: 285 failed-run receipt rows became 38 in-memory pages, with
a maximum 5938-character payload. This is not implemented and does not yet prove
the complete refresh or snapshot-pair footprint fits. After capacity is resolved,
a new manual restart authorization is still
required. Full demo readiness is OPEN; see [demo runbook](demo-runbook.md) and
[evidence](evidence/demo-preparation-2026-11-07/README.md).

## Prior UI deployment checkpoint

The user subsequently authorized deployment to their existing Developer Edition.
UI source commit 72154a2 was deployed as job 0Afaj00000qdZ7JCAU: Succeeded,
12/12 components, 128 Apex tests passed, zero test or component errors. The
package contained only seven Apex classes and five LWC bundles. No permission
assignments, refresh, activation or cleanup were performed. The existing
Metadata_Copilot tab was opened through the authenticated CLI session. Live
browser rendering/accessibility validation remains OPEN; opening a tab does not
prove it rendered. See [deployment evidence](evidence/ui-redesign/deployment.json).

## UI implementation checkpoint before deployment

The guided UI redesign is implemented locally, without deployment, activation or
subagents. Both interfaces now have object/field selection, clearer status and
empty states, explicit cursor pagination and responsive results. The full workspace
adds guided Home tasks, Search-to-Impact handoff, progressive disclosure and lazy
snapshot-state loading. Existing documentation generation is retained unchanged
and is outside the UI, following the user's final clarification.

Catalog browsing uses a compatible published current generation, the existing
viewer/Setup/Control authorization, current CRUD/FLS and native field-ID checks.
No schema, permission-set definitions, capture paths, storage rows or persisted
recent-history feature were added. New top-level catalog DTOs and primitive
selected-action RPC boundaries preserve existing public signatures while checking
identity and generation before analyses. Two DTO classes become metadata inventory
only after a future deployment; activation capacity must still be measured.

See [UI implementation details](ui-redesign.md), [visual review artifacts](evidence/ui-redesign/README.md)
and their final validation/source inventory. Salesforce check-only tests and local
Jest/preview checks do not establish live Lightning/LWS or screen-reader behavior.
Those checks, deployment approval and the existing release gates remain OPEN.
The live Control was observed paused with no current generation, no active run
and zero reservation. The original 900 history records across 11 objects still
match their ID/LastModifiedDate digests. No refresh or cleanup was executed.

## Prior runtime checkpoint

One fresh refresh was explicitly authorized and executed after c54e854. Run
a0Faj00000Qkr0jEAB enumerated 276 sources, then stopped in NORMALIZE with
EVIDENCE_FIELD_OWNER_UNRESOLVED. It is Incomplete, ownership/reservation were
released, Current remains null, and the org was explicitly paused. The completed
batch's zero platform errors do not mean the evidence run succeeded. All 283
staging Parts remain retained; no resume, second retry or cleanup occurred.

Investigation confirmed two independent owner-resolution problems, without
establishing which exact source first failed. Custom-object TableEnumOrId uses
18-character IDs but EntityDefinition.DurableId uses 15. That direct lookup is
now normalized, preserving authoritative resolution and missing-owner rejection.
Regression red 0Afaj00000qNiQbCAK reproduced the defect; full candidate validation
0Afaj00000qNivFCAS passed 123 Apex tests. Deployment 0Afaj00000qNBGACA4 succeeded.
Post-deployment run 707aj00001PsBcd reported 126 passing entries, zero failures.
LWC source is unchanged from its 17-test passing checkpoint.

A read-only deployed Source probe through the real Named Credential retrieved
both CustomField pages and tested all 28 distinct owners: 26 resolve and exactly
Goal/Metric remain unresolved, with zero DML. Their definitions are readable as
Goal.OrigGoalId__c and Metric.OrigMetricId__c, but EntityDefinition returns neither
owner in Tooling v61/v68 or standard REST v61. No inferred owner or exclusion was
added. Storage now reports 5 MB maximum / 3 MB remaining; exact charges and full
peak capacity remain OPEN. See the [fresh refresh report](evidence/phase1-fresh-refresh.md).

The prior restart approval has been consumed. The user selected investigation
under the unchanged strict scope. The
[draft two-field scope exception](proposals/evidence-owner-coverage-exception.md)
is parked, not approved or implemented, and does not authorize another refresh.
Current-principal object describes for Goal/Metric return NOT_FOUND at v61 and
v53; EntityDefinition at v53 returns Account as a positive control but neither
missing owner. The principal is System Administrator with WorkDotComUserFeature
false; three Work.com Only licenses exist unused, and no Work-named permission
set license was returned. Those facts do not prove a safe permission fix.
Salesforce documents legacy WDC retirement and Goal unavailability from API 54.
See [visibility investigation](evidence/goal-metric-visibility-investigation.md)
for primary sources, limitations and a support case draft. No case was submitted,
license/permission changed, feature enabled or additional refresh started.

## Pilot deployment checkpoint (before authorized fresh refresh)

The user subsequently authorized the current Developer Edition Phase 1 pilot,
asking to fix deployment/runtime needs and defer the isolated backup environment
to Phase 2. This supersedes the earlier deployment hold for this pilot only;
it does not close recovery or production release gates. No subagents are used.
Selective deployment 0Afaj00000qN1NGCA0 succeeded after validation
0Afaj00000qNI7xCAG (119 Apex tests). Post-deployment test run
707aj00001PsSmq reported 122 passing entries in the CLI summary (deployment
validation counts and CLI summary counts use different reporting conventions).
Diagnostics correction deployment 0Afaj00000qNRSzCAO succeeded after validation
0Afaj00000qNQFBCA4 (120 Apex tests); both LWC suites pass 17 tests.

The named authenticated administrator received AI_Metadata_Copilot_Admin only.
Control a0Baj00001PVdNxEAL was created disabled/paused with explicit pilot limits:
maxItems 512, maxStagingRows 896, reserve 1024 KB, queue timeout 1800 seconds,
heartbeat timeout 900 seconds, policy pilot-2026-11-04-v1. No broad Setup or
Author Apex grant, other-user assignment, backup export or history cleanup ran.
Read-only live pagination enumerated 69 Apex classes, one Flow and 206 custom
fields over 1/1/2 pages. Native storage reported 5 MB maximum / 4 MB remaining;
these coarse counters do not validate physical per-row billing or peak capacity.
All 900 existing records across 11 protected history objects retained identical
ID/LastModifiedDate count/digest baselines after the first deployment. This is
change detection, not a backup or restore rehearsal.

The candidate with diagnostics and variable-qualified field text-reference fixes
was validated by 0Afaj00000qNJGxCAO (121 Apex tests), deployed by
0Afaj00000qNEihCAG, and passed live CLI test run 707aj00001PsTTH (124 reported
tests, including setup entries). Both Jest suites passed 17 tests.

First refresh a0Faj00000Qkq33EAB exposed a native job-ID representation defect:
the stored text job ID has 15 characters while the callback string has 18.
String comparisons incorrectly rejected the worker and its failure handler.
The worker job completed with zero work items. A read-only assertion confirmed
the mismatch before an authorized safe pause marked Run/Generation Incomplete,
released ownership/reservation, and kept Current null. No Parts were written.
Live smoke assertions confirm unavailable results and Unknown diagnostic counts
rather than a legacy fallback. The new worker regression reproduced this failure
in 0Afaj00000qMtr9CAC. The correction uses validated AsyncApexJob ID equality in
worker checks, failure handling and claimed-job lease checks. A fresh run requires
manual authorization after the corrected deployment; no retry has been performed.
Final correction validation 0Afaj00000qNXyECAW passed 122 Apex tests; deployment
0Afaj00000qNWCYCA4 succeeded with zero component errors. Post-deployment CLI
test run 707aj00001PsCa6 reported 125 passing entries, zero failures. The latest
LWC run passed all 17 tests. Corrected first-success capture remains OPEN, with
the explicit manual-restart authorization question pending. See the
[Phase 1 pilot report](evidence/phase1-pilot-deployment.md) and its JSON inventory.

Browser automation is unavailable
because its runtime assets cannot load; visual/keyboard/screen-reader checks
remain OPEN. Real security-persona, failure/concurrency, capacity and recovery
matrix evidence and G9 sign-offs remain OPEN. See the subsequent pilot evidence
record for final runtime results; older checkpoints below are historical.

## Readiness correction checkpoint (before pilot authorization)

Readiness corrections after the ad615ae audit: the user authorized local fixes
for authorization, pagination isolation, paused indicators and reserve policy.
Optimization and documentation now require the viewer intent, effective Setup
visibility and, when configured, a visible current-Org Control. Optimization
also verifies the credential Org before fresh extraction. Documentation reads
and optional persistence enforce CRUD/FLS and user mode; finding persistence
checks all required fields and uses user-mode DML with sanitized failures.

Both LWCs bind responses to the active search request, discard stale pages,
restrictions and errors, and refresh the visible pause/verification summary.
Capture and generated writers share one reserve calculation, including the
configured reserve, remaining staging reservation and transaction admissions.
Initial capture admission additionally reserves the durable Run and Generation
headers. No object/field or production permission-set metadata changed.

Regression evidence and the exact changed-file inventory for this correction
are recorded in [readiness-fix validation](evidence/evidence-readiness-fixes.json).
Local acceptance checks PASS for the identified authorization, pagination,
paused-indicator and reserve defects. Final native check-only validation
0Afaj00000qNDEjCAO passed all 119 Apex tests with zero test/component errors and
zero coverage warnings. Both Jest suites passed all 16 LWC tests. Schema,
production permission metadata, package dependencies and layout/styles are
unchanged. Manual standards/spec review against ad615ae found no remaining
blocking issue in this correction scope; no independent review is claimed.
Authorization line coverage is 80.88 percent; it does not establish the broader
G6 persona/group/muting/restriction matrix or close the deployment gates.
Tests include an existing-Setup viewer, a Minimum Access user without Setup,
a viewer without the Org share, a viewer denied a legacy read field and a
viewer denied a finding write field. Fixture grants are rollback-only test
data; no live permission assignments or Setup grants were made. These checks
do not close the broader G6 review or the deferred environment/recovery gates.

At that earlier checkpoint the deployment hold remained in force. No deployment, activation, Control
creation, backup export, refresh, scheduling or cleanup is authorized by these
local fixes alone. All gate acceptance gaps below remain OPEN until their separate
evidence and sign-offs exist.

## Deployment recheck (previous checkpoint)

Deployment recheck: the user requested validation followed by deployment, then
explicitly chose to keep deployment blocked until the required gates close.
That decision governed that checkpoint; the later Phase 1 authorization is recorded above.
The recheck found a full-page recount query-limit defect missed by the original
small fixtures. A new 200-record worker regression reproduced SOQL limit 201 in
check-only 0Afaj00000qMHYwCAO, inside MetadataEvidenceCapture.prepare. Recount
now loads all page receipts with one generation-scoped query and verifies exact
membership before processing. This is a local fix; the new final regression
result is recorded in [deployment recheck](evidence/evidence-deployment-recheck.json).
Final recheck PASS: 0Afaj00000qLwZLCA0 ran all 111 Apex tests with zero test or
component errors and no coverage warnings, including the new full-page worker
regression. Both LWC suites passed all 8 tests again. Manual standards/spec
review checked the scoped bulk query, missing/changed receipt rejection and
existing transaction/fence behavior. No independent reviewer or subagent was
used. Application deployment/activation and all unresolved gate sign-offs remain
OPEN; the user explicitly declined a pilot exception.
The prior 110-test checkpoint below is retained as historical evidence, not a
claim that the earlier implementation was perfect.

The user authorized local G2-G8 implementation and requires permission before
subagents. No subagent was used. The five-object/71-field candidate is now in
local deployable source, with disabled/paused defaults; it is NOT deployed.
Application deployment, new role assignment, Control creation, scheduling and
activation have not occurred. The earlier backup-reader deployment remains the
only authorized live metadata change.

Implemented locally: complete bounded summary traversal and single-definition
reads; actual Field owner resolution; canonical namespaced/versioned identities;
distinct structural/text/ambiguous observations; compact source-scoped storage;
independent compaction and index verification; durable fenced multi-stage runs;
definition revalidation and inventory recount; immutable atomic publication;
sanitized failure history, manual restart, safe pause and unscheduled watchdog;
generation-pinned readers/graph; shared Search, Impact and unused-candidate seam;
CRUD/FLS/Setup/application-role checks; immutable history guards; storage
reservation; LWC continuation and truthful empty/restricted/queued states.

The authenticated Named Credential principal is now verified through userinfo,
pinned across continuations/jobs and recorded durably. A failed or changed
identity cannot certify evidence. An initial identity probe was denied; the
subsequent read-only probe returned HTTP 200 and the expected current user on
both userinfo and Chatter. No credential configuration was changed.

All relevant negative coverage remains Unknown: stored text is not structural
proof, unsupported/dynamic references remain unknown, and no unused,
impact-complete or deletion-safe assertion is enabled. The generation coverage
contract and operating bounds are documented in the
[G8 operations runbook](evidence-operations-runbook.md).

| Gate | Implementation/evidence status | Gate status / outstanding evidence |
| --- | --- | --- |
| G0 | Prior read-only inventory and backup-reader access recorded | OPEN: encrypted backup ownership/location/retention and isolated restore rehearsal unavailable |
| G1 | Five objects, 71 additive fields, compact candidate promoted locally | OPEN: exact physical/schema/security/storage approval and measured costs |
| G2 | Bounded durable retrieval, drift/principal/cursor checks implemented and unit-tested | OPEN: real multi-page full-run and governor measurements in approved validation environment |
| G3 | Identity, provenance, ambiguity and confidence fixtures implemented | OPEN: architecture/QA semantics sign-off and representative managed/dynamic fixtures |
| G4 | Fencing, read-back verification, atomic publication and failure preservation implemented | OPEN: actual overlapping jobs, process termination, delayed queues and pause race rehearsal |
| G5 | Existing caller entrypoints delegate; both LWCs preserve layout/styles and use pinned continuations | OPEN: product golden-output, browser visual, keyboard and accessibility review |
| G6 | Application roles, effective Setup, visible Org scope, current Field ID/FLS, redaction and write guards implemented | OPEN: actual least-privilege personas, sharing/restriction and security-owner review |
| G7 | Native check-only Apex/LWC compilation, full Apex suite and Jest checks run | OPEN: realistic sandbox scale/performance/concurrency and recovery evidence |
| G8 | Activation, monitoring, pause, manual restart and rollback runbook prepared | OPEN: no pilot deployment/activation or monitor scheduling; release/admin approval and rehearsal required |
| G9 | No production activity | OPEN: product/admin/security-data/QA-release sign-off required |

Previous automated checkpoint PASS: check-only 0Afaj00000qMUuLCAW completed all 110 Apex
tests with zero test/component errors and zero coverage warnings; both Jest
suites passed all 8 LWC tests. All 76 additive object/field XML documents parsed
(five objects / 71 fields). Normal repository git diff whitespace checks passed.
Evidence authorization line coverage is 72.73 percent; it is not proof of the
untested real permission/FLS matrix. Real security approval remains OPEN.

Validation details and the exact changed-file inventory are in
[implementation validation](evidence/evidence-implementation-validation.json).
The final native check-only and LWC results there supersede earlier intermediate
99/101/106/109/110-test checkpoints. Unit fixtures independently exercise stages;
they are not evidence of a real end-to-end chained batch capture or genuine
multi-user concurrent workload. Native validation against the named Developer
Edition does not make that org a sandbox.

Manual review against 85905f6 checked both standards and the supplied architecture.
It found and corrected principal pinning, Field name-reuse protection, cache/pause
indicators, native HMAC API compatibility, async event targets, continuation
generation consistency and test-file deployment exclusion. No independent review
is claimed. The remaining acceptance gaps are OPEN in the table, not passed by
the manual review. No further deployment/activation action follows automatically.

Storage savings are a design target, not an observed org reduction. No existing
records were deleted or rewritten. Candidate payloads avoid raw definitions and
per-observation rows, but retain protected generations and incomplete attempts.
Native counters can lag, receipt/index budgets can fail earlier than headline
limits, and the earlier compact estimate must be remeasured with final schema,
self-inventory and staging. Read [operating limits and rollback](evidence-operations-runbook.md)
before approving an environment pilot.

Next action: review the additive schema, validation evidence, security boundary
and runbook for G1/G2-G7 sign-off planning. No approved empty restore target is
currently available; retain that blocker rather than requesting or pretending
to perform a restore in this org. Release approval cannot substitute for missing
backup, capacity, security or recovery evidence.

## Retrieval foundation (previous checkpoint)

Commit 85905f6 added org-verified bounded retrieval without persistence/callers.
Check-only 0Afaj00000qLmgQCAS passed 75 tests. API 61.0 probes enumerated 53 Apex
classes, one Flow and 135 CustomFields; these were not real multi-page or
relationship-completeness proofs. See the retained
[retrieval contract](evidence-retrieval-contract.md) and
[foundation validation evidence](evidence/evidence-retrieval-validation.json).

## Approved backup-reader deployment (previous checkpoint)

The user originally confirmed gate order on 4 November and subsequently requested
local implementation work. They separately approved deployment and assignment
of AI_Metadata_Backup_Reader to the named current administrator only. No
subagent has been used.

Deployment 0Afaj00000qKdyZCAS succeeded with zero component errors and NoTestRun.
Assignment 0Paaj000019QFTzCAO is verified for the approved user in the verified
Org. The deployed set exactly matches 90 read-only field grants and 11 read-only
object grants; it adds no write, Setup, Apex or sharing-bypass rights.
Effective REST describe and read-only queries selecting every expected custom
field passed on all 11 objects (90 fields). Metadata_Item__c now exposes all
12 expected custom fields. This proves the tested identity can select these
fields, not that an all-record backup is complete. Deployed platform-permission
checks found no Setup, Author Apex or View/Modify All Data grants, and no
SetupEntityAccess entries on this permission set.
See [deployment evidence](evidence/backup-reader-deployment.json),
[recovery runbook](g0-recovery-runbook.md) and
[permission scope](proposals/g0-backup-reader/REVIEW.md).

The earlier [preflight](evidence/g0-recovery-preflight.json) is retained as
historical evidence of the missing field visibility before assignment. Actual
backup completeness and restore remain unproven. The user reconfirmed that no
isolated restore environment is available; an approved encrypted backup
destination, owner and retention period have not yet been supplied.

Changed files: this ledger, recovery runbook, permission review/field-manifest
status and the new sanitized deployment report. The permission XML is unchanged.
No application code or application data records changed; the approved permission
metadata and its administrator assignment are the only org changes. G0/G1
remained OPEN at that backup-reader checkpoint, which did not implement G2-G8.

Validation for the approved deployment: metadata deployment PASS (zero component
errors); assignment identity PASS; exact deployed grant scope PASS; effective
field visibility and query checks PASS on 11/11 objects; full record recovery
OPEN. No Apex/LWC code changed, so the deployment used NoTestRun rather than
rerunning the unrelated 56-test safety-patch suite. Manual standards/spec review
checked the diff against the explicit approval scope and found no remaining
blocking findings. No independent/subagent review or release sign-off is claimed.

Manual review against the standards and approved plan found no remaining
blocking findings in this checkpoint. Review clarified that the proposed
permission set is additive, does not prove all-record access, and cannot make
the operator's existing account read-only; restore must distinguish writable
fields from formula/audit values. The code-review skill's subagent procedure
was not used. Runtime role and restore validation remain OPEN.

The storage safety prerequisite is committed as 662b3c3 and validated check-only:
56 Apex tests passed on 29 October. It is NOT deployed. The last inspected target has the earlier code,
including the known unsafe retention path; do not run live refresh or cleanup.

The user selected compact source-scoped storage for G1 review. The exact proposal
now contains five additive objects and 71 fields outside force-app. This selection
does not approve the exact XML, field-access policy, cost or gate completion.
The user also selected existing Setup visibility as a viewer prerequisite;
the proposal grants no Setup visibility or Author Apex.

| Gate / work | State | Concrete evidence / next dependency |
| --- | --- | --- |
| Safety prerequisite | Implemented and check-only tested | 662b3c3; 56 tests; deployment approval outstanding |
| G0 source / target inventory | Partial | Commit, caller inventory, Org ID and live counts recorded |
| G0 canonical baseline | Imported | Supplied GLOSSARY and five design resources retained; ADR records approved publication policy |
| G0 connectivity | Read-only probe passed | Named Credential GET returns HTTP 200 and matching source Org ID |
| G0 protected retention | Source patch tested; deployment OPEN | Existing live cleanup remains unsafe until controlled deployment |
| G0 backup / restore / permissions | OPEN / restore blocked | Backup-reader deployed and assigned with approval; actual backup completeness, isolated restore, principal least privilege and independent review outstanding |
| G1 compact schema | Compatibility and local invariant checks passed; approval OPEN | Five objects / 71 fields, two custom permissions and two permission sets accepted check-only; exact sign-off and physical/security proof outstanding |
| G1 storage / capability | Partial | Synthetic capacity experiment plus actual metadata-read probes; physical charges, query/security/performance proof outstanding |
| G2 retrieval | Local foundation tested; gate PARTIAL | Bounded source operations and 19 tests; durable receipts, owner resolution, cross-page membership and real multi-page proof outstanding |
| G3 identity / semantics | Not implemented | Exact G1 identity/security review and verified retrieval prerequisites |
| G4 publication / G5 callers | Not implemented | Verified retrieval, schema and invariant tests |
| G6 security / G7 QA | Not passed | Actual personas, FLS/sharing, failure/concurrency/scale/UI validation |
| G8 activation | Not authorized | All preceding release prerequisites and explicit pilot approval |
| G9 production | Not authorized | Product, administrator, security/data and QA/release sign-off |

No numerical completion percentage is claimed: passing some tests is not passing
a gate, and a row-count forecast is not a measured runtime/storage guarantee.

Checkpoint checks: 18 synthetic scenarios pass their lossless round-trip,
incoming-index and ambiguity assertions, including oversized-entry rejection;
all 10 generated XML files parse; Salesforce check-only job
0Afaj00000percFCAQ succeeds with zero component errors and zero tests run;
Whitespace checks pass for authored files. Imported baseline documents retain
their original Markdown hard-break whitespace and final blank line, which the
full staged whitespace check reports; their text is preserved verbatim.
The prior 56 Apex tests belong to the earlier safety
patch, not to a new runtime engine. Review corrected a source-packed comparison
to include its name-index rows; the recommended catalog estimate is unchanged.

## Newly completed investigation

- Actual source inventory: 53 Apex classes, one Flow, 135 Custom Fields and
  23 distinct Custom Field owner references.
- All 53 Apex bodies are readable via the authorized CLI identity. Twenty-three
  exceed 3,000 characters; largest body 35,930 characters; total 240,106.
  Four classes have namespaces. Namespace and relationship semantics still need
  targeted identity tests.
- The one Flow's single-record FullName/Metadata retrieval succeeds; its definition
  is 6,034 serialized characters. A full definition is feasible in this sample;
  no broad Flow relationship coverage or structural-proof PASS is claimed.
- ApexClass, Flow and CustomField all allow LastModifiedDate reads. This supports
  a source-consistency design but does not prove source stability during capture.
- The Named Credential URL host matches the requested org. A read-only Apex GET
  through SalesforceTooling returns HTTP 200 and the same authoritative Org ID.
  Dedicated retrieval-principal least privilege still needs verification.
- No existing Metadata/Copilot/Snapshot/Evidence custom permission was found.
  The missing legacy field visibility remains an authorization/setup blocker.
- Eighteen synthetic capacity scenarios preserve captured identities, observations,
  incoming relationship sets and ambiguous discovery candidates. Oversized entries
  are rejected. The recommended ObjectCatalog refinement estimates 4.568 MB for a
  self-indexing scenario with legacy/current/previous/staging, 300 Snapshot rows,
  206 scratch rows and a 1 MB reserve. That refinement still needs exact G1
  approval. Extra protected references and larger inventories exceed capacity;
  capture must then block. Actual Salesforce charges are unmeasured.

## Review packet and reproducibility

- [Exact proposed schema and trade-offs](proposals/evidence-schema-v1/REVIEW.md)
- [Machine-readable field manifest](proposals/evidence-schema-v1/schema.json)
- [Synthetic capacity results](evidence/evidence-capacity-model.json)
- [Read-only feasibility results](evidence/evidence-readonly-feasibility.json)
- [Schema check-only validation](evidence/evidence-schema-validation.json)
- [Previous 56-test validation](evidence/storage-safety-validation.json)
- [Coherent publication ADR](adr/0001-publish-coherent-metadata-usage-evidence-generations.md)
- [Viewer eligibility ADR](adr/0002-evidence-viewers-require-existing-setup-visibility.md)

Local commands: node scripts/model-evidence-storage.mjs and
node scripts/propose-evidence-schema.mjs. These do not access or mutate Salesforce.
The separately executed scripts/evidence-readonly-preflight.apex performs one
GET through the configured Named Credential and no DML; its safe output is
recorded without response bodies, credential values or tokens.

## Decision needed before the next application patch

Changed-file inventory for this checkpoint: GLOSSARY.md; five baseline documents
under docs/architecture and two ADRs under docs/adr;
the review-only schema, package, custom permissions and permission sets under
docs/proposals/evidence-schema-v1; three evidence JSON reports; this ledger and
docs/storage-safety.md; and three investigation/proposal scripts. No force-app
file changes are included in this checkpoint. The earlier safety patch has its
own exact changed-file inventory in docs/storage-safety.md.

Review the exact G1 proposal, especially compact-payload visibility, protected
reference handling and the 5 MB capacity forecast. Complete remaining G0 permission
and backup/restore evidence and explicitly approve its gate before advancing.
Only the specifically approved backup-reader permission set and assignment have
been applied; no application object/code deployment or activation occurred.

An isolated empty org is required to unblock the actual restore rehearsal. The
user has confirmed none is currently available. Restore over existing legacy
history is not authorized. Local retrieval work does not close those prerequisites;
remaining G2-G8 implementation, validation and rollout are not reported complete.
