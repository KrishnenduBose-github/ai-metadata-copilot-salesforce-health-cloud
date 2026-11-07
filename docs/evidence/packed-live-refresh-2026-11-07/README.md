# Authorized packed refresh and live demo validation

Date: 7 November 2026. Target: metadata-copilot-new, Developer Edition,
Org 00Daj00001E9TBuEAN. No subagents were used. The user explicitly answered Yes
to applying the measured smaller policy, unpausing and starting one fresh refresh.
Exactly one new refresh was started; there was no automatic refresh retry.

## Publication and protected data

Run a0Faj00000Qq9h3EAB published Generation a0Caj00002wCA1aEAG at
06:43:59 UTC / 12:13:59 IST. It started at 06:25:44 UTC. All enumeration,
normalization, analysis, compaction, index, independent revalidation, full recount,
part/index verification and publication stages completed without worker errors.
At publication, the current pointer selected this generation, the active Run
cleared, pause was false and the reservation released. The 1024 KB reserve remains.

During corrective deployments, refresh was paused while the same Published
generation remained readable. The changed definitions were subsequently
replanned completely without DML. Native admission still permits 272 rows /
544 KB with the unchanged reserve. Updated policy
pilot-2026-11-07-packed-work-v2 is installed and pause is now false, with no
active Run. The published generation and its timestamp remain unchanged.
Exactly four Runs/Generations remain; no second capture was started.

The generation retains 306 identities and 3986 observations, including 612
ambiguous observations. There are 662 relationships: 10 Structural and 652
TextMatch. The incoming index also retains 553 ambiguous candidate edges, for
1215 total index entries. Ambiguous observations, candidate edges and relationships
are different counts; text matches are not confirmed usage.

The installed policy is pilot-2026-11-07-packed-work-v1, maxItems 512,
maxStagingRows 270 plus Run/Generation = 272 admitted rows / 544 KB estimated.
Actual cumulative Part inserts were 246; with Run/Generation, capture inserted
248 rows against its 272-row allocation. Its 90 owned transient Work parts were
removed only in the successful publication transaction. The protected final
generation has 156 parts: 93 Item, 26 ObjectCatalog, 16 NameIndex, 16 IncomingIndex
and five Coverage. The three old Incomplete Runs/Generations and all 571 older
Parts remain. All original 900 history records retain counts and ID/modified-time
digests. No cleanup, history rewrite, reserve reduction, snapshot capture, backup
export or permission assignment occurred.

Native storage still reports 3 MB used / 5 MB maximum. Those coarse counters do
not measure exact per-row billing or the precise byte delta. The record counts
above are measured; KB figures use the existing 2 KB row estimate.

## Validation status

| Check | Status | Evidence and limit |
| --- | --- | --- |
| One authorized fresh capture and atomic publication | PASS | Published Run/Generation, independent roots and all final part/index checks |
| Complete real scope and 200-record page handling | PASS | 75 ApexClass, one Flow, 206 CustomField; full retrieval/revalidation/recount completed |
| Exact approved owner exceptions | PASS | Goal.OrigGoalId__c and Metric.OrigMetricId__c remain Unknown; no invented owner or usage |
| Protected history | PASS | Original 900-record digests unchanged; old three Incomplete runs and 571 parts retained |
| Live backend selection and Search | PASS | Verified field selection returned eight references from this generation |
| Live cursor pagination/isolation | PASS | Pages of five and three references, no duplicate keys; cross-scope cursor rejected with no rows |
| Live read-only Impact graph | PASS | Nine nodes, eight edges, complete=false, relevant coverage Unknown; zero DML |
| Live read performance sample | PASS | Selected scope: 45 queries, 1583 ms CPU, 209757 heap bytes; this is one real scope, not a load test |
| In-flight browser navigation | PASS | Home and all six tabs; zero browser errors, Refresh disabled during the active Run |
| Workspace tab activation | PASS | Workspace-only deployment 0Afaj00000qicLOCAY; 148 Apex deployment tests, 30 LWC tests; native header and Home-task picker repro both pass |
| Impact assessment persistence | PASS | Additive Unknown picklist value deployed as 0Afaj00000qibCQCAY, 148 tests; native action persists/reuses one Unknown assessment and its generation reference |
| Scoped graph expansion | PASS | Explicitly approved three-class deployment 0Afaj00000qiOBzCAM, 149 Apex tests; visible connections retained, inaccessible endpoints omitted, corrupt membership rejected |
| Complete live browser Search/Impact flow | PASS | Eight Search references, handoff, 100 graph nodes/118 edges, node details, zero browser errors/alerts |
| Mobile Search layout | PASS | 390px viewport, eight cards, no workspace horizontal overflow; not a full mobile/accessibility certification |
| Safe pause with compatible published evidence | PASS | Native zero-DML read returns eight references with paused=true; browser shows pause/last-verified state and disables Refresh |
| Planner count distinction | PASS | Reporting now separates 662 relationships, 553 ambiguous candidates and 1215 index entries; eight planner tests pass |
| Snapshot-pair admission | FAIL | Native admission rejects 566 estimated rows / 1132 KB with the unchanged reserve; no snapshots captured |
| Post-fix planner and admission | PASS | All 282 current definitions, 4045 prospective observations, same 272-row/544 KB allocation; zero DML and native admission true |
| Restored Refresh controls | PASS | Updated source-window policy installed, pause=false, no active Run; run/generation count unchanged at four |
| Full manager demo | OPEN | Search/Impact work against the last verified generation; full snapshot comparison cannot fit safely |
| Production release | OPEN | Backup/restore, real security personas, concurrency, complete accessibility/load checks and required sign-offs remain unresolved |

The read-only backend check also confirmed excluded/unused results remain
CoverageUnknown. A verified generation is not proof of no usage, impact
completeness or deletion safety. Security and Optimization previously passed in
the native browser; neither was rerun merely to generate extra storage records.

## UI defect and correction

The original full browser scenario failed before selection because clicking the
Search header tab left the picker unmounted. A smaller native repro found zero
visible pickers from the header tab and one from the Home task, ruling out a
missing bundle or failed catalog. The owner state was updated by Home navigation
but not by the tabset-level active listener. Salesforce documents
[onactive on each lightning-tab](https://developer.salesforce.com/docs/platform/lightning-component-reference/guide/lightning-tabset).

The correction binds the existing handler to each tab and reads currentTarget's
value. A regression test failed before the fix (expected search, received home)
and passes afterward; the existing lazy deployment read still coalesces. Public
Apex interfaces, visible labels, navigation order, styling and accessibility
markup are preserved. This workspace-only fix does not change a captured source
kind. The later schema and graph fixes below do change captured definitions.

The real selected-Impact action exposed an independent schema defect:
Impact_Assessment__c.Impact_Level__c rejected Unknown as a restricted-picklist
value. Unknown was added as nondefault; Low, Medium and High remain. No existing
assessment was rewritten. The real action then persisted/reused an Unknown
assessment, exposing a deeper graph issue: one inaccessible neighboring field
caused the old graph to clear every connection. No field access was broadened.

The scoped graph correction adds a visible-hit reader seam: inaccessible
endpoints return no visible hit, while missing canonical identities raise an
integrity error. Graph expansion skips only inaccessible endpoints. Counts and
node details contain visible metadata; coverage stays Unknown and complete=false.
The regression reproduced the original bug (expected two visible nodes, got zero)
and now passes, including a corrupt-reference rejection. Check-only job
0Afaj00000qil5JCAQ passed 149 tests. Automatic review initially blocked deployment
without a detailed reason; the user explicitly approved the limited two-class
plus regression-test deployment, and job 0Afaj00000qiOBzCAM succeeded with all
149 tests. No permission assignment or fresh capture accompanied it.

The final native selected action returns 100 nodes and 118 edges at default
depth, with a truthful display-limit warning; its sample used 60 queries and
5271 ms CPU. The existing assessment ID was reused. The full browser loop passes
field selection, eight references, Search-to-Impact handoff, node details,
pause enforcement and responsive Search cards without app/browser errors.
Transient test-locator failures were corrected by scoping Search to the workspace
and waiting for its catalog debounce; no product change was made for them.

The original admitted plan is preserved in the prior evidence directory. Its
relationships label counted all index entries; the post-publication audit exposed
that reporting mistake. Reaggregation of the same native metrics now produces
662 relationships and 553 ambiguous candidate edges with identical scope roots,
272 admitted rows and 544 KB estimate. The installed policy and immutable
generation are not rewritten to change that historical artifact.

## Remaining boundary

Search/Impact are demonstrated against the compatible last-verified generation.
The original pre-fix plan was not reused. A new 36-batch plan retrieved all
current definitions and retained both exact exceptions. It forecasts 4045
observations for a future capture; the immutable published generation retains
its original 3986. Catalog membership, relationship/index counts and allocation
are unchanged. [Updated plan](updated-plan.json) is distinct from the historical
reconciliation artifact. Native admission reports 3 MB used / 5 MB maximum,
1024 KB reserve, 3438 / 15000 API requests used and zero DML for that check.

The guarded policy update rechecked the complete inventory and old policy digest,
preserved the existing 270-part budget, updated the source-window proof and
restored unpaused controls under the existing policy/unpause authorization. It
did not call requestRefresh. Another capture requires a new explicit operator
action; the consumed one-refresh authorization is not replayed. Capacity and
source-window checks still apply whenever Refresh is requested.

Snapshot comparison needs a separately reviewed
storage design or sufficient org capacity; do not remove protected baselines,
reuse unverified legacy snapshots or reduce the reserve to force the demo.

Changed application files: MetadataEvidenceReader.cls, MetadataEvidenceGraph.cls,
MetadataEvidenceLifecycleTest.cls, workspace HTML/JS and its LWC regression test,
and Impact_Assessment__c/fields/Impact_Level__c.field-meta.xml. Local tooling:
packed-evidence-plan.mjs and its tests. Documentation: this evidence, the prior
checkpoint clarification, implementation progress and demo runbook. No permission
sets, navigation labels, styling, legacy data or Snapshot Lifecycle sources changed.
Manual standards/specification review found no unresolved local defect in these
corrections; no independent/subagent review is claimed. The OPEN/FAIL gates above
remain limitations of the release. Machine-readable evidence and source hashes
are in [validation.json](validation.json); the reconciled historical metrics are
in [capacity-reconciled.json](capacity-reconciled.json), not a new activation plan.
