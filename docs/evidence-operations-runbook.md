# Evidence operations and G8 activation review

Status: Phase 1 pilot code deployed. The subsequent explicitly authorized fresh
refresh stopped in NORMALIZE on EVIDENCE_FIELD_OWNER_UNRESOLVED. Control is paused;
both failed Runs/Generations and 283 staged Parts are retained, Current is null,
and active ownership/reservation are released. Owner-ID correction deployment
0Afaj00000qNBGACA4 passed deployed tests (126 CLI entries). A read-only deployed
probe resolves 26 owners and confirms two missing authoritative owners, Goal and
Metric. No scope exception or further refresh is approved. See
evidence/phase1-fresh-refresh.md and the draft owner-coverage proposal.
Target:
metadata-copilot-new / 00Daj00001E9TBuEAN (Developer Edition, not a sandbox).
The separate Snapshot Lifecycle specification and its protected retention
invariants remain binding. No gate sign-off is inferred from implementation.

## Approval boundaries

The user authorized local G2-G8 implementation, then authorized current-org
pilot deployment/runtime work while deferring isolated recovery to Phase 2.
The earlier hold is superseded only for this named Developer Edition pilot.
Deployment and final runtime facts are recorded in implementation-progress.md
and the Phase 1 evidence record. Beyond this pilot, evidence role
assignment, Control creation/configuration, first refresh, monitor scheduling and
per-Org activation require a reviewed release decision. Production requires G9
product, administrator, security/data and QA/release sign-off. The earlier
backup-reader deployment approval covers only that reader and its named user.

G0 recovery evidence is still OPEN: no isolated restore target is available and
the encrypted backup destination, accountable owner and retention period are
unspecified. Do not replace a restore rehearsal with unit tests or run a restore
in the current org. G1 physical schema, storage charges and security approval
also remain OPEN. Preserve those statuses until their evidence exists.

## Local implementation

MetadataUsageEvidence is the caller-facing intent interface. Capture owns the
durable run, fenced stages, private staging and atomic publication. Reader and
Graph use one compatible published generation. Existing Apex entrypoints
delegate to this seam whenever an Org Control exists. With a Control present,
disabled, paused, incompatible or unpublished evidence cannot fall back to old
usage rows. Without a Control, historical reads remain explicitly unverified;
the frozen legacy refresh path cannot compete with new capture.

The staged sequence is ENUMERATE, NORMALIZE, ANALYZE, COMPACT,
VERIFYCOMPACTION, INDEX, REVALIDATE, RECOUNT, VERIFY, VERIFYINDEX, PUBLISH.
Each Tooling operation verifies org and authenticated principal; the principal
and API version are pinned durably across jobs. Source changes, missing pages,
duplicate identities, broken receipts, lost ownership or insufficient capacity
fail the run rather than publish a subset. The source is not an atomic Salesforce
metadata snapshot: revalidation/recount detect tested drift but cannot eliminate
the final interval between a definition read and publication. Do not describe
the result as a transactionally frozen view of the entire live org.

## Reviewable limits and storage policy

- Capture policy must explicitly provide maxItems (1-512) and maxStagingRows
  (at least maxItems and at most 2000). No production values are preselected.
- Queue and heartbeat timeouts, scope version and policy version must be set
  explicitly; candidate defaults remain disabled and paused.
- Native storage admission reserves at least 1024 KB, 10 percent of quota or
  the configured reserve, whichever is larger, plus staging capacity. Other
  generated writers share the Control lock and honor remaining reservations.
- Capture and generated writers use the same reserve calculation, including
  transaction admissions. Initial capture admission includes the Run and
  Generation headers in addition to its Part budget. A missing/invalid configured
  reserve fails closed. Platform counter lag remains an activation risk to measure.
- Each proposed row is estimated at 2 KB for admission. Org counters can lag;
  this is a conservative admission estimate, not verified physical billing.
  Measure actual row charges and concurrent writes before activation.
- Source-scoped Item parts and object-scoped Field catalogs pack distinct
  observations into lossless JSON chunks of at most 60000 characters. Bounded
  incoming/name indexes support reads. Raw source definitions and snippets are
  not persisted. Definition hashes and captured identities support verification.
- Operating limits include 200 records per Tooling page, 100 extra Object owner
  helpers, 2000 observations per source, 4000 entries per index bucket, and
  graph displays of 100 nodes / 200 edges / depth 5. Heap, query and durable
  receipt budgets may reject a workload before these upper bounds.
- Published staging Work rows are removed only inside the owned publication
  transaction. Incomplete work and durable run history are retained. No history
  cleanup or generation-retention job is implemented. Repeated failures and
  protected generations can therefore exhaust this small org; block fresh work
  and obtain an approved capacity/retention decision rather than delete history.

The earlier 3.94 MB compact forecast is synthetic and predates final indexes,
verification receipts and this implementation's own metadata. It is not a
measured saving or activation capacity proof. Recount after deployment to an
approved validation environment because the new classes/fields become inventory.

## Coverage contract

| Kind/rule | Evidence | Completeness boundary |
| --- | --- | --- |
| ApexClass summary/Body | Full single-definition read, paged summaries, text observations | Text is provisional; dynamic constructs and unsupported syntax remain Unknown |
| Flow summary/version/Metadata | Namespaced, versioned identity; supported record-object and explicit field paths are structural | Unsupported Flow elements, expressions and dynamic references remain Unknown |
| CustomField/Metadata | Actual EntityDefinition owner; referenceTo is structural; formula occurrences are text | Formulas are not a complete parser; unsupported/dynamic paths remain Unknown |
| Object | Authoritative owner helper for captured CustomFields | Not independent enumeration of every standard/custom Object |
| Incoming relationships | Directed pairs derived from distinct observations; ambiguity retained | Verified storage does not establish complete relevant referrer coverage |

No rule supplies enough verified negative coverage for unused, no-usage,
impact-complete or deletion-safe claims. Optimization returns CoverageUnknown
for unused candidates. Other existing optimization scans retain separate
provenance and do not become verified usage evidence through this integration.

## Security review before pilot

Require existing effective Setup visibility and the viewer custom permission.
Designated administrators additionally require the application administrator
permission; no new Setup/Author Apex access is granted automatically. Share
exactly the current Org Control with approved users and verify access using
their actual profiles, permission sets, restriction rules and field permissions.

The optimization and documentation intents enforce that same viewer/Setup/Org
scope before accessing metadata. Fresh optimization checks the Named Credential
Org before extraction. Documentation reads use explicit CRUD/FLS checks and
user-mode queries. Optional documentation/finding persistence checks every
written field and uses user-mode DML; denied persistence cannot grant rights.
Existing Setup visibility alone does not grant legacy-object or output-field
access, and the evidence permission sets do not add those rights automatically.

The privileged Reader/Graph scope is deliberately authorized through that visible
Control, then projected into safe DTOs. This is an application authorization
boundary, not a claim that every Part row is queried in user mode. Raw packed
payloads, continuation, worker tokens and private run fields have no viewer field
grants. Field projections check current object CRUD, FLS and native field ID to
deny name reuse; Apex/Flow require Setup plus accessible metadata object types.
Real profile/persona validation, including managed packages and deleted/recreated
metadata, remains mandatory. Validate status/history and saved-assessment access
as well as search results. Never approve solely on SysAdmin-based runAs tests.

## Controlled pilot checklist (execution recorded separately)

1. Close G0/G1 and obtain approval for a named validation environment. Preserve
   the protected baseline and every legacy/saved-assessment record. Review the
   exact changed-file inventory and additive five-object/71-field schema.
2. Deploy the reviewed package disabled/paused. Assign reviewed roles and share
   the Org Control explicitly. Verify authenticated Named Credential org/user,
   API version and native limits without changing credential configuration.
3. Measure storage before/after a representative full capture, including all
   pages, indexes, protected previous/current generations, references, durable
   failures and peak staging. Set explicit policy/timeouts from measurements.
4. Rehearse real multi-job completion, concurrent refresh requests, delayed
   queues, revocation, pause during callout, abrupt job termination, definition
   drift, capacity denial and manual restart. Verify previous current pointers
   and protected records by IDs and digests after every fault.
5. Compare Search, Impact, Graph and Optimization against approved golden
   fixtures and existing entrypoint contracts. Perform visual, keyboard and
   screen-reader checks on both LWCs; unit tests do not prove accessibility or
   visual equivalence. Exercise all continuation pages and filter facets.
6. Obtain G2-G7 sign-offs, then administrator/release approval for the pilot's
   first unpaused refresh and G8 monitoring/pause rehearsal. Schedule the monitor
   only under an approved designated administrator if explicitly authorized.
7. Production deployment remains prohibited until G9 and a rollout window are
   approved. A check-only validation ID is not a deploy/quick-deploy approval.

## Monitoring, pause and recovery

Use MetadataUsageEvidence.status() for current run/stage/paused/last-verified and
history() for the latest 50 sanitized run summaries. Correlate job ID, run key,
failure code, heartbeat and native storage/async limits using administrator-only
inspection. Do not log source bodies, packed payloads, worker tokens or prompts.
The UI refresh response reports queued work without claiming publication.

MetadataEvidenceMonitor is supplied but NOT scheduled. It marks an unhealthy
active run Incomplete and releases fenced ownership; it never retries. Lost or
limit-terminated workers require the monitor or explicit authorized recovery
because fatal platform exceptions cannot always be caught in the worker.

An authorized pause invokes MetadataUsageEvidence.pause(). It stops publication,
marks active work Incomplete, advances the fence and preserves published pointers.
Authorized readers can still use compatible verified results with paused and
last-verified text. Scope/access revocation takes precedence over paused reads.
Do not resume by editing a failed run or replaying its continuation. Diagnose the
failure, approve corrected configuration, recover an expired owner explicitly if
needed, and request a fresh run manually. A timeout is not permission to retry.

## Safe rollback

Pause first. Leave current, previous and referenced generations and every legacy
snapshot/assessment in place. A failed candidate already leaves the previous
published current pointer untouched. The implementation provides no arbitrary
pointer-edit endpoint: do not bypass its guards to roll a published pointer back.
Keep compatible verified reads or make evidence unavailable while preparing a
reviewed corrective release. Do not delete the Control to revive legacy capture.
If code rollback is necessary, deploy a separately reviewed compatible package
that continues to honor protected objects and frozen capture paths. Do not
uninstall the new schema, remove guards or restore old destructive cleanup code.
