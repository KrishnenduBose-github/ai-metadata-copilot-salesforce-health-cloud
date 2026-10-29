# Snapshot Lifecycle Architecture — Proposed Design Specification

**Project:** AI Metadata Copilot for Salesforce Health Cloud  
**Design review:** Candidate 1 — Deepen the Snapshot Lifecycle module  
**Date:** 29 October 2026  
**Status:** **Proposed for review; not approved for implementation**  
**Basis:** User-approved architecture decisions 1–35 and read-only examination of `ai-metadata-copilot-salesforce-health-cloud-main.zip`  
**Implementation status:** No application code, metadata, tests, or repository documentation has been changed.

> **Plain-language summary:** A snapshot is a saved picture of Salesforce metadata. Today, the application can say that picture is complete even when some of its underlying details were not stored. This design introduces one deep **Snapshot Lifecycle module** that owns the journey from requesting a capture through checking it and safely publishing it. It must never call a partial picture complete or use one to pronounce a deployment ready.

## 1. Decision and scope

This specification captures **35 agreed product and architectural decisions**. It is a design proposal, not a code-change request. Any subsequent implementation requires the user's explicit approval of the design and a separate instruction to begin.

**Goals**

1. Never publish an incomplete or unverifiable snapshot as `Completed`.
2. Preserve the latest verified baseline per Salesforce Org ID and all snapshots referenced by saved deployment assessments.
3. Make multi-page Tooling retrieval, persistence, verification, concurrency, recovery, security, and retention testable through a small intent-based interface.
4. Preserve existing Apex entrypoints and existing Search, Impact, Security, Deploy, and Admin behavior wherever compatible with honest asynchronous status reporting.
5. Make readiness decisions only from authorized, compatible, fresh, verified evidence.
6. Introduce a dedicated Capture Monitor without unnecessarily changing the current workspace's layout or unrelated behavior.

**Non-goals**

- This redesign does **not** deploy Salesforce metadata; the Deploy tab remains a pre-deployment comparison and readiness workspace.
- No speculative external storage system or storage **adapter** is introduced.
- No re-architecture of direct Search, dependency-graph Impact, security scanning, documentation, or optimization is included, except at explicitly necessary integration seams.
- No guarantee of an atomic, org-wide Salesforce metadata read is claimed. The feasibility of the agreed source-consistency checks must be proved before an implementation can claim a verified capture.

**Vocabulary.** A **module** hides complexity behind an **interface**. A **deep module** provides high **leverage** through a small interface and strong **locality** of its invariants. A **seam** is where a distinct module is used. An **adapter** is justified only by a concrete alternate implementation or testing need. The **deletion test** asks whether removing a shallow forwarding module would concentrate the right logic in a deeper owner. These terms describe design structure, not additional Salesforce product types.

## 2. Evidence from the supplied project

The following observations are based on the provided ZIP, not on a deployed Salesforce org. Source paths are relative to the ZIP's project root.

| Existing path | Observed friction | Design consequence |
| --- | --- | --- |
| `force-app/main/default/classes/MetadataSnapshotService.cls` | `saveSnapshot()` writes `Metadata_Snapshot__c.Status__c = 'Completed'` before writing `Metadata_Component_Version__c` rows (around lines 35–50). `Database.upsert(..., false)` results for version rows are ignored (around line 120). The `MetadataRefresh` key is reusable, so a later write can also replace an earlier snapshot. | Completion must be a final, verified publication transition; each capture needs an immutable, unique snapshot identity. |
| `force-app/main/default/classes/MetadataRetentionService.cls` | `deleteGeneratedHistory()` deletes all selected `Metadata_Component_Version__c`, `Metadata_Snapshot__c`, `Deployment_Finding__c`, and `Deployment_Assessment__c` rows in its selected batches without checking baseline references (around lines 81–98). | Retention eligibility must be owned by Snapshot Lifecycle and checked before deletion; assessment references and protected snapshots must not be swept away. |
| `force-app/main/default/classes/MetadataToolingApiClient.cls` | `runQuery()` reads one Tooling result page; it parses `done` and `nextRecordsUrl` but does not retrieve subsequent pages. Its non-2xx error includes the response body (around lines 61–69). | The Tooling retrieval module must exhaust pages, implement bounded retries, and sanitize failures before diagnostics are persisted or shown. |
| `force-app/main/default/classes/MetadataExtractionService.cls` | `extractApexClasses()`, `extractFlows()`, and `extractCustomFields()` use only `.records` from one result. Unresolved Custom Field object-name mappings may cause rows to be skipped; object-name lookup errors are logged and suppressed. Flow identity currently uses `MasterLabel`. | Coverage accounting must distinguish valid empty results, invalid records, unresolved identities, permissions failures, and actual retrieval failures. Canonical identity rules need versioning and tests. |
| `force-app/main/default/classes/EnvironmentSnapshotService.cls` | `captureCurrentEnvironment()` simply forwards extraction and saving. | Apply the deletion test: consider absorbing this forwarding logic into the new deep lifecycle owner while retaining its compatibility entrypoint as needed. |
| `force-app/main/default/classes/MetadataRefreshQueueable.cls` and `MetadataExtractionOrchestrator.cls` | A queueable invokes full refresh work; the orchestrator combines extraction, retention, indexing, usage analysis and snapshot saving. Its returned refresh status may be `Success` or `Partial` independently of a verified snapshot. | Bound work into stages and separate live index refresh outcomes from verified snapshot publication. |
| `force-app/main/default/classes/DeploymentRiskAssessmentService.cls` | Comparison loads snapshots using `Status__c = 'Completed'`, without checking completeness, scope, permissions, source consistency, or freshness. With fewer than two snapshots, a numerical readiness score is still calculated before `comparisonReady` is set false. | Assessment must consume verified eligible snapshots only; an ineligible assessment has no deployable readiness verdict. |
| `force-app/main/default/classes/DeploymentWorkspaceService.cls` | `captureAndCompare()` captures synchronously and immediately compares; `getState()` lists snapshots marked `Completed`. | Introduce an explicit pending capture receipt and defer comparison until verification, while preserving existing Apex entrypoints during migration. |
| `force-app/main/default/classes/AiMetadataCopilotController.cls` and `force-app/main/default/lwc/aiMetadataCopilotWorkspace/` | The current workspace calls `refreshMetadataIndex`, `captureDeploymentSnapshot`, `captureAndCompareDeployment`, `compareEnvironments`, and `getDeploymentWorkspaceState`; the UI expects synchronous `saved` and `comparison` results. | Add versioned asynchronous contracts and migrate callers before activating the new capture path. A queued capture must never be displayed as already saved. |
| `force-app/main/default/classes/AiMetadataCopilotControllerTest.cls` | Existing callout mocks use complete one-page results and existing tests assume synchronous deployment capture. | Extend the test surface to pagination, partial DML, drift, concurrency, stale run fencing, permissions, and asynchronous UI states. Maintain existing regression coverage. |

**Available project decisions:** The ZIP includes `README.md` and `docs/mvp-blueprint.md` but no `GLOSSARY.md` or `docs/adr/` in the inspected archive. Their absence is not permission to rewrite domain terminology or fabricate prior ADRs. The README establishes the terms *metadata refresh*, *environment snapshot*, *deployment assessment*, *Search*, and *Impact*.

## 3. Proposed module topology

```mermaid
flowchart TD
    UI["Existing workspace + Capture Monitor"] --> C["Apex entrypoints: legacy and versioned"]
    C --> L["Deep Snapshot Lifecycle module"]
    L --> T["Distinct Tooling retrieval module"]
    T --> S["Salesforce Tooling data"]
    L --> P["Internal Salesforce capture + snapshot persistence"]
    C --> A["Distinct Deployment Assessment module"]
    A --> L
```

**Ownership and seams**

- **Snapshot Lifecycle** owns capture admission, one-active-run locking, stage transitions, run ownership, staging, persistence, end-to-end verification, final publication, immutable snapshot read eligibility, retention protection, stale detection, and fail-closed status. Keeping these invariants together supplies locality and leverage.
- **Tooling retrieval** owns connection and pagination mechanics, bounded retry classification, canonical retrieval results, permission/coverage checks, and source revalidation. It does **not** mark snapshots Completed.
- **Deployment assessment** owns comparisons, findings, saved assessments, and operational readiness. It may request verified eligible snapshots through the lifecycle interface, but it cannot directly promote or repair snapshots.
- **Controller and UI** own presentation and authorized user intents, not lifecycle transitions.
- **Salesforce persistence** remains an internal detail of Snapshot Lifecycle. There is one actual storage implementation and therefore no hypothetical storage adapter.
- Existing live metadata indexing (`Metadata_Item__c`, `Metadata_Usage__c`) remains conceptually distinct from an immutable verified snapshot; partial indexing cannot be presented as snapshot verification.

### 3.1 Before and after, in plain language

**Before:** A request crosses several shallow forwarding paths, saves a `Completed` header early, writes version records best-effort, and lets comparison trust the header. Retention operates separately and can erase the history comparison depends on.

**After:** One deep module decides whether a capture may begin, tracks its stages, checks every retrieved and stored record, and publishes only after all gates pass. Comparison sees only verified evidence. Retention asks the same owner whether any historical snapshot is eligible for deletion.

## 4. Core concepts and proposed data model

These are **logical records and field groups for design approval**, not finalized Salesforce metadata XML or an instruction to create objects yet.

| Concept | Mutable? | Required information | Ownership / rules |
| --- | --- | --- | --- |
| **Environment** | Configuration mutable | Authoritative Salesforce Org ID, friendly label(s), connected retrieval identity, activation state, policy version | Org ID controls identity, locking, permissions, and baseline lookup; never infer identity from a UI label. |
| **Capture Run** | Yes, until terminal | Unique run ID; Org ID; purpose; requester; retrieval identity; run generation/fencing token; state; stage progress; per-type counters; start/end/heartbeat; sanitized failure code; fixed manifest version; source capture window; retry counts; cleanup state | New persisted record, separate from a verified snapshot. Stores operational history and diagnostics, not a claim of completeness. |
| **Capture manifest** | Immutable per run | Supported metadata types, extraction/identity rules, checksum algorithm and schema version, expected inventory and verification method, coverage fingerprint | Captured at admission. Rules cannot change mid-run. |
| **Staged version records** | Yes, before publication | Owning run ID, canonical metadata identity, metadata type, extracted fields/fingerprint, persistence receipt, staging scope | Cannot be served as verified evidence. Retired after failed-run cleanup. |
| **Verified Snapshot** | No after publication | Unique snapshot ID/key, Org ID, friendly label, purpose, capture time window, immutable manifest and coverage fingerprints, per-type counts, root digest, source-consistency result, published time | A completed verified record, with immutable child versions; new captures always create new snapshots. |
| **Snapshot version records** | No after publication | Snapshot link, canonical metadata identity, metadata type, exact stored fields required for comparison, per-record checksum | A unique identity per snapshot; duplicates and missing rows prevent publication. |
| **Saved deployment assessment** | Historical evidence immutable | Explicit source and target snapshot IDs, both Org IDs, rule-version eligibility, original findings, original readiness conclusion and evaluation time | Its historical conclusion is preserved. Current operational readiness is derived/rechecked at time of use and may expire. References protect snapshots from retention. |

**Current-schema migration implications:** The repository already has `Metadata_Snapshot__c`, `Metadata_Component_Version__c`, and `Deployment_Assessment__c`, but the existing assessment record stores environment labels rather than reliable snapshot references. Implementation design must add an explicit durable reference mechanism for newly saved assessments. Legacy reference ambiguity must result in conservative retention, not guessed linkage or deletion. Physical field types, length limits, indexes, and relationship choices require sandbox validation.

**Unique keys:** Never recycle the existing `MetadataRefresh:label:CurrentOrg` key for immutable verified snapshots. Use unique, non-reusable capture and snapshot identities. Canonical metadata identity must incorporate any required namespace/type/object context and be versioned so renamed or duplicate labels cannot silently collide.

## 5. State machine and lifecycle contract

```mermaid
stateDiagram-v2
    [*] --> Queued
    Queued --> Capturing
    Capturing --> Persisting
    Persisting --> Verifying
    Verifying --> Completed: All gates pass
    Queued --> Incomplete: Cancel or admission failure
    Capturing --> Incomplete: Failure or stop
    Persisting --> Incomplete: Failure or stop
    Verifying --> Incomplete: Verification fails
    Completed --> [*]
    Incomplete --> [*]
```

States are exactly **Queued**, **Capturing**, **Persisting**, **Verifying**, **Completed**, and **Incomplete** (Decision 20). Stage progress and sanitized reason codes are separate from lifecycle states. `Completed` and `Incomplete` are terminal for the run; a retry creates a fresh run rather than moving an Incomplete run back to Capturing.

**Non-negotiable invariants**

1. **No premature publication.** Only a successful final verification may produce `Completed`.
2. **End-to-end completeness.** Every page of each supported metadata type is retrieved; each valid extracted record is persisted; invalid/unresolvable records are accounted for explicitly and cannot silently shrink completeness.
3. **Exact evidence match.** Source record inventory, per-type count, exact canonical identities, uniqueness, persisted count, and persisted per-record checksums must match the run's verified evidence manifest.
4. **Consistent source window.** Required source-drift revalidation must succeed; detection of changes or inability to establish the agreed consistency makes the capture Incomplete.
5. **Stable rules.** Metadata coverage, extraction, identity, and checksum rules are pinned at capture start, persisted with the snapshot, and cannot change midway.
6. **One active run per Org ID.** Concurrent or repeated requests join the existing active run rather than creating another capture.
7. **Fenced old jobs.** Every critical write and publication must establish the current run generation and valid ownership. An old/stalled job cannot publish after its run is superseded.
8. **Immutability.** Published snapshot contents and version records never change. Later captures create new records.
9. **Protected history.** Retention may not delete the latest verified snapshot of any environment or any snapshot referenced by a saved assessment; incomplete and legacy history do not silently replace it.
10. **Capacity safety.** If protected history leaves insufficient capacity, deny new captures; never force-delete protected records or publish partial records.
11. **Permissions.** Metadata administrators control capture/recovery. Viewer permission to each environment is checked before viewing cross-environment evidence or assessments; no unauthorized identifiers or counts leak.
12. **Honest responses.** Queued/active does not mean saved or comparison-ready. Missing/ineligible snapshots yield a blocked or unassessed result, not a misleading readiness score.
13. **No competing capture paths.** Per-environment activation admits exactly one capture implementation. Rollout pauses and recovery do not re-enable unsafe legacy readiness.

## 6. Small intent-based interface (conceptual)

The public **interface** should describe **intent**, not expose stage-changing internals. Exact Apex signatures, object DTOs, and method names are deferred to implementation design review.

| Intent | Inputs, conceptually | Outcome and guarantees |
| --- | --- | --- |
| **Request or join capture** | Authorized environment reference, friendly label, purpose, request identity | Returns a run receipt (`runId`, Org ID, current state, whether this request joined an existing run). It never claims success just because work was queued. |
| **Inspect run/status** | Run ID and authorized caller | Current stage, counters, sanitized diagnostics, timeline, timestamps, terminal outcome. |
| **List permitted capture history** | Org ID, filters/pagination, authorized caller | Bounded records, separate active/incomplete/completed evidence, no unauthorized exposure. |
| **Obtain verified snapshot** | Org ID, optional snapshot ID, usage context (historical or readiness), authorized caller | Returns immutable verified evidence only if eligible, compatible, authorized, and, for readiness, sufficiently fresh. Otherwise returns a structured rejection. |
| **Authorized administrative controls** | Pause, emergency stop, fresh retry/recovery intents with audit identity | Operates through internal controlled transitions; ordinary viewers cannot invoke these operations. |

The public interface is the primary test surface. Internal mechanics may be split into implementation files for Apex limits and maintainability, but should not fragment invariant ownership across shallow forwarding modules. Apply the deletion test to `EnvironmentSnapshotService` and other forwarding paths; preserve public compatibility where still needed.

### 6.1 Versioned compatibility contract

- Preserve the existing public Apex entrypoints: `refreshMetadataIndex`, `captureDeploymentSnapshot`, `captureAndCompareDeployment`, `compareEnvironments`, and `getDeploymentWorkspaceState` while migrating known and unknown callers.
- Introduce explicit versioned asynchronous request/status operations for the new Capture Monitor and Deploy flow.
- Existing DTO fields such as `saved` and `comparison` retain their honest meaning. A queued run returns **pending** and no verified snapshot or comparison; do not set `saved=true` or `comparisonReady=true` early.
- Because the existing LWC treats `saved=false` as an error, its caller flow must be migrated **before** activating asynchronous capture for that environment. Explain pending work in a new versioned response instead of overloading an ambiguous success flag.
- Do not retire a legacy entrypoint until all known callers are migrated, compatibility behavior is validated, and unknown consumers have an explicit transition path.
- Legacy requests must **join** the same new run when activated, not execute an old competing capture. No fallback to a less strict comparison path is permitted.

## 7. Execution sequence and safety

```mermaid
sequenceDiagram
    participant U as Metadata administrator
    participant L as Snapshot Lifecycle
    participant T as Tooling retrieval
    participant D as Salesforce persistence
    participant A as Deployment assessment
    U->>L: Request capture for Org ID
    L->>L: Permission, identity, capacity, activation, lease checks
    L-->>U: Queued run ID (or joined run)
    L->>T: Retrieve bounded pages under pinned manifest
    T-->>L: Complete inventory and extraction evidence
    L->>D: Persist staged records and progress
    L->>T: Revalidate source consistency
    T-->>L: Drift evidence
    L->>D: Read back identities, counts, checksums
    alt All verification gates pass
      L->>D: Atomically publish immutable verified snapshot
      A->>L: Request eligible verified evidence
      L-->>A: Evidence or explicit rejection
    else Any required gate fails
      L->>D: Mark run Incomplete; preserve sanitized diagnostics
      L->>D: Clean unverified staging safely
    end
```

### 7.1 Admission and identity

1. Resolve authoritative Org ID from trusted Salesforce connectivity; never trust user-supplied display labels as an identity or permission claim.
2. Require designated metadata-administrator privilege to start or retry. Authorize the caller against the selected Org ID.
3. Use an approved, least-privilege retrieval identity configured for that environment. Audit both the requester and the retrieval identity.
4. Run permission preflight for `ApexClass`, `Flow`, and `CustomField`, including lookup dependencies needed for correct extraction. A successful fully paginated empty query means zero records; an inaccessible query is a failure, not zero.
5. Check activation/pause status and conservative storage capacity. Do not evict protected evidence to make room.
6. Acquire the **single active run** using a durable, race-safe org-scoped coordination mechanism; repeated requests join the active run.
7. Pin one manifest and allocate a unique run ID and fencing generation. Record `Queued`, then schedule bounded work.

### 7.2 Bounded retrieval and persistence

- Follow every `nextRecordsUrl` until `done=true`, validating continuations and avoiding unintended destinations. A page is not a successful capture.
- Track returned pages, raw records, valid extracted records, unresolved records, deduplicated identities, staged versions, and persisted versions per metadata type. Keep counters internally consistent.
- Perform only bounded callouts and DML within each execution; persist checkpoints for next jobs without holding unbounded data in memory. Respect Apex callout/DML ordering and transaction limits when selecting job stages.
- Use bounded retries with backoff for recoverable retrieval errors. Persistent errors, malformed pages, missing permissions, and exhausted retries cause an Incomplete run. A later user-requested retry starts from scratch.
- Persistence must inspect **every** DML result, including partial-success result arrays. Never infer success from an attempted insert/upsert.
- Do not silently discard rows whose identities cannot be resolved. The run must distinguish intentionally invalid input under pinned rules from extraction failures and must fail when expected valid coverage is uncertain.

### 7.3 Verification and atomic publication

- Confirm every metadata type has a complete end-of-pagination certificate and the required permission checks succeeded.
- Confirm source consistency through available inventory, version markers and/or re-reading fingerprints. Any detected drift or inability to establish required checks is an Incomplete result.
- Compute versioned, canonical per-record digests (a SHA-256-style digest is a candidate, not a finalized implementation choice); verify persisted content by reading it back, comparing exact identity sets, counts, uniqueness and checksums. A count match alone is insufficient.
- Verify source Org ID, pinned manifest, current ownership generation, capacity, and terminal eligibility immediately before publication.
- Make the final publication visible as a **single guarded Salesforce transaction** after all evidence is verified. If an optional latest-baseline pointer is stored, its update and publication must be consistent; a query-derived latest verified snapshot may reduce pointer complexity.
- On failure between final checks and commit, transactionally avoid `Completed`, retain the previous baseline, and leave the Capture Run Incomplete with a structured reason.
- Treat publication as the exact point after which all snapshot content becomes immutable.

**Feasibility warning:** Salesforce Tooling queries are not being assumed to provide atomic, org-wide snapshot isolation. The sandbox feasibility phase must show that required source-drift checks are available and reliable for all supported types. If not, the system must **fail closed** rather than quietly weaken Decision 27. Any relaxation requires a separate explicit design decision.

### 7.4 Stalled jobs, cleanup, and pause

- Track heartbeat and progress with stage-aware timeouts. Queued work awaiting normal execution must not be misdiagnosed as a stalled capture merely because it has no retrieval progress yet.
- On confirmed stall, invalidate ownership, mark Incomplete, preserve sanitized diagnostics, and release the active-run lock safely. Do not auto-retry the capture.
- A resumed old background job is fenced at each critical write and at publication; it must not interfere with a later run.
- After failure, remove staged unverified records and retry bounded cleanup if cleanup itself fails. Never remove verified protected snapshots as part of this cleanup.
- A **normal rollout pause** stops new captures but drains existing valid runs. An **emergency stop** fences and invalidates active runs; administrators must manually initiate a fresh attempt.
- Do not suspend partial runs for later continuation under changed identity, metadata or extraction rules.

## 8. Readiness, freshness, and comparison authorization

Deployment assessment has an independent seam to verified snapshot retrieval. It must not query arbitrary `Completed` rows as proof of eligibility.

**Assessment eligibility gate**

1. Both selected snapshots are confirmed verified, immutable, and not legacy-unverified.
2. Both have explicit Org IDs and a compatible pinned metadata coverage and extraction/identity/checksum rules manifest.
3. The target/current readiness baseline satisfies a configurable maximum age and source-drift check; historical analysis is clearly distinguished from operational readiness.
4. The viewer has permissions to **both** environments; deny access without leaking metadata identities, counts or findings from restricted environments.
5. Source and target identities are explicit; auto-selection must not accidentally compare two captures from the wrong org or the same unintended environment.
6. Any failed gate results in **Not Assessed / Readiness Blocked**, with an actionable sanitized reason. It must not produce a misleading score of `100` or success banner.

**Saved assessments:** Preserve original findings and conclusion alongside explicit immutable snapshot references. Whenever a saved assessment is used for operational approval, independently re-evaluate time-sensitive eligibility. If stale or superseded, show **Readiness Expired** and block operational use without rewriting historical evidence. A new verified assessment is required. Retention protects its referenced snapshots.

**Important distinction:** A verified snapshot is valid historical evidence forever until eligible retention deletion, but it is not necessarily a current production baseline.

## 9. Retention and migration

### 9.1 Eligibility rules

The Snapshot Lifecycle module decides retention eligibility from authoritative Org ID, verification state, newest verified baseline, live assessment references, and policy. Only **older, unreferenced, unprotected** snapshots may be deleted. Delete related version rows only as a bounded, validated unit; any uncertain reference or partial-delete result is a stop condition requiring diagnostics. Re-check protection immediately before deletion to prevent races with newly saved assessments.

**Protected** means at least:

- The latest verified snapshot in each Org ID.
- Any verified snapshot referenced by a saved deployment assessment.
- Any history whose references cannot safely be classified during migration, until an authorized migration resolves it.

Storage cleanup elsewhere in the project must not bypass these checks or delete deployment assessments whose references protect snapshots. Existing broad `deleteGeneratedHistory()` behavior must be replaced or constrained at cutover. Pressure is **not** permission to remove protected evidence. If capacity remains insufficient after eligible cleanup, block admission and notify administrators. Unexpected mid-run storage failure means Incomplete and staging cleanup.

### 9.2 Legacy history and rebaseline

- Preserve pre-migration `Completed` snapshots as **read-only unverified legacy history**. Their old status is not proof they passed the new checks.
- Do not silently upgrade or backfill a legacy snapshot to verified based only on current row counts.
- Guide designated metadata administrators to create new verified baselines in sandbox and then eligible production environments.
- Keep legacy assessments and their historical reports where possible. If exact snapshot references are missing or ambiguous, preserve conservatively and label limitations clearly.
- Never use legacy unverified evidence for new readiness comparisons.
- Use an explicitly versioned schema/data migration with rollback rehearsals; deploy schema extensions before activating the new capture path.

## 10. Security and diagnostics

| Concern | Design requirement |
| --- | --- |
| Initiation / retry / recovery | Only designated metadata administrators; authorization enforced in Apex, not just hidden UI controls. |
| Viewing history and status | Authorized viewers may see only their permitted environments and appropriately sanitized fields. |
| Cross-environment comparisons | Require authorization to both source and target. Apply checks for saved assessments as well as newly generated results. |
| Retrieval identity | Stable, approved, least-privilege identity per connected Org ID. Keep secrets in the Salesforce credential mechanism; do not persist secret values on Capture Run. |
| Diagnostics | Structured safe category, stage, time, run ID, allowed counts, retry/cleanup state; do not persist raw tokens, unrestricted Salesforce error bodies, sensitive source snippets, or secret headers. |
| Audit | Record requester, retrieval identity reference, administrative control actions, run generation, terminal reason, snapshot ID, verification manifest version and publication time. |
| Leakage on denial | Do not disclose restricted Org ID mappings, metadata names, record counts, or assessment details to unauthorized callers. |

Examples of **proposed** safe diagnostic categories: `PERMISSION_DENIED`, `PAGINATION_INCOMPLETE`, `RETRIEVAL_TIMEOUT`, `RETRY_EXHAUSTED`, `IDENTITY_UNRESOLVED`, `STORAGE_INSUFFICIENT`, `PERSISTENCE_MISMATCH`, `SOURCE_DRIFT`, `VERIFICATION_UNAVAILABLE`, `OWNERSHIP_LOST`, `EMERGENCY_STOP`, `STALE_RUN`, `CLEANUP_INCOMPLETE`. Codes are illustrative until contract and UI copy review; user-visible details must be sanitized.

## 11. Capture Monitor and user experience

Add a dedicated **Capture Monitor** within the existing Salesforce workspace without changing unrelated tabs or established visual language. It should show:

- Environment friendly label with authoritative Org ID visible only where authorized.
- One active run and its state: Queued, Capturing, Persisting, Verifying, Completed, Incomplete.
- Progress by stage and metadata type: pages fetched, records extracted, records persisted, records verified, warnings, elapsed time and last progress signal.
- Clear distinction between **accepted request**, **actively running**, **verified Completed**, and **Incomplete**.
- Admin-only actions: request/join capture, fresh retry, normal pause and emergency stop.
- Sanitized warnings and historical timeline. For viewers, status/history is read-only and permission-filtered.
- Latest verified baseline and its capture time; display if it is stale for operational readiness without undermining its historical validity.
- Empty, loading, permission-denied, queued, transient-error, incomplete, resumed-old-job-rejected, stale/expired, and no-baseline states.

The existing Deploy UI should offer a pending capture state and require a deliberate later comparison after verification. No misleading immediate success, readiness score, or silent fallback to older unverified data. Preserve existing animations, performance patterns and unrelated tabs.

## 12. Tests and release acceptance matrix

**The interface is the test surface.** Tests should exercise public intents and persisted outcomes end to end; lower-level tests may validate Tooling pagination and checksum canonicalization but must not replace lifecycle-level tests.

| Area | Required demonstrations before release |
| --- | --- |
| Retrieval | Multi-page `done=false`/`nextRecordsUrl` continuation, empty final page, repeated cursor, malformed page, page N failure, rate-limit/backoff, token or permission failure, success-empty vs inaccessible. |
| Extraction | Apex classes, Flows and Custom Fields; namespace-aware identity; object-name resolution; duplicate labels; unresolvable identity; newly added type manifests; unsupported records accounted for honestly. |
| Persistence | All successful writes; one failed write among many; DML exception; partial success arrays; storage full before and during run; duplicate key; mismatched read-back count, identity, and checksum. |
| Publication | No Completed before all gates; failure just before final transaction; publication rollback; immutable versions; unique snapshot IDs; latest verified baseline remains available. |
| Source consistency | Metadata changes early, between pages, and during final verification; no authoritative drift evidence; run pinned to older extraction rule version during upgrade. |
| Concurrency | Two simultaneous starts for one Org ID; repeat refresh joins; independent Org IDs can capture; abandoned job resumes after new run; fencing at writes and publication. |
| Recovery | Stall vs queued delay; safe lock release; sanitized diagnostics; no automatic fresh retry; partial staging cleanup and bounded cleanup failure. |
| Retention | Latest verified per org retained; assessment-referenced retained; unknown legacy references retained; eligible unreferenced history removed; concurrent assessment-reference race; storage pressure denies captures safely. |
| Authorization | Admin versus viewer; denied initiation/retry/recovery; unauthorized status/history; cross-environment comparison requiring both grants; no metadata/count leakage. |
| Deployment assessment | Incompatible manifest, unverified legacy, incomplete, expired target, changed source, no baseline, saved assessment expires, historical result preserved, no false score `100`. |
| UI / compatibility | Existing controller entrypoints; pending receipts; monitor progress and errors; Deploy waits for verified evidence; current LWC behavior migrated safely; no competing old/new capture path. |
| Existing behavior | All existing Apex tests, LWC Jest tests if present/added, Search, Impact graph, security, docs, optimization, refresh indexing, and performance regression checks. |

**Sandbox release gate:** All critical invariants and failure-path tests pass; representative realistic data volumes stay within per-job limits; verified source-consistency technique is demonstrated; users with realistic least-privilege permissions are tested; UI is reviewed in all states; existing regressions pass. Any failing critical test blocks release. Actual Salesforce CLI and sandbox validation are **not performed** in this design-only phase.

## 13. Phased implementation and activation plan — for later approval only

1. **Phase 0 — Feasibility and inventory.** Validate extraction completeness, Tooling permission requirements, pagination, source consistency, org identity provenance, existing references, schema size limits, Named Credential identity, and Apex governor constraints. Record any platform limitation as a design review item; do not silently weaken strict verification.
2. **Phase 1 — Additive schema and compatibility.** Add Capture Run and required snapshot manifest/reference fields in the implementation branch; keep feature disabled and existing callers functional. Define a migration map for all current Apex methods and LWC consumers.
3. **Phase 2 — Deep lifecycle behind versioned intents.** Add run admission/ownership, stage jobs, internal persistence, full read-back verification, guarded publication and protected-retention checks; prove failure paths with tests.
4. **Phase 3 — Tooling completeness and security.** Implement bounded pagination, retries, preflight, source-drift checks, canonical identity/checksums and sanitized diagnostics. Verify the dedicated retrieval identity with sandbox credentials.
5. **Phase 4 — Consumer migration and Capture Monitor.** Add clear async receipts, status/history, Deploy wait-for-verification, current freshness/expiration checks, admin controls, authorization. Keep old Apex entrypoints but remove false synchronous-success semantics before activating new execution.
6. **Phase 5 — Sandbox rehearsal and rebaseline.** Run comprehensive test matrix, simulated failovers/storage pressure, realistic volumes, legacy-history classification and administrator-guided verified baseline capture. Validate cutover and controlled pause/emergency-stop operations.
7. **Phase 6 — Environment-by-environment rollout.** Enable only selected Org IDs, observe run completion/latency/failures/storage and readiness blocks, widen carefully. Keep single active path per environment and retain the ability to pause. On rollback, disable new capture admission and preserve verified evidence; never restore an unsafe unverified-readiness path.

**Release sign-off checklist**

- [ ] Every supported metadata type passes full retrieval, valid-record accounting, read-back and source consistency tests.
- [ ] A `Completed` snapshot is always immutable and verified; any partial failure is Incomplete.
- [ ] At most one capture is active per Org ID; repeat requests join; stale workers cannot write or publish.
- [ ] A verified baseline and assessment references survive retention, storage pressure and migration.
- [ ] Assessment uses explicit verified compatible snapshots and checks freshness and both-org permissions.
- [ ] All legacy Apex entrypoints and the current LWC are migrated to honest pending/complete semantics.
- [ ] The Capture Monitor has role-based, sanitized progress/history and safe controls.
- [ ] Comprehensive automated tests, sandbox rehearsals, performance review and existing regressions pass.
- [ ] Environment-scoped activation, normal pause and emergency stop are demonstrated without competing paths.
- [ ] The user explicitly approves both the design and a subsequent implementation instruction.

## 14. Architecture decision register (all 35 approvals)

This table preserves the conversation's decisions. It is not a claim that an ADR file has been committed.

| # | Approved decision | Enforced by |
| ---: | --- | --- |
| 1 | Strict validation; partial capture is Incomplete and excluded from comparisons. | Final publication and assessment eligibility |
| 2 | Protect latest verified per environment and assessment-referenced snapshots; delete only old unreferenced. | Retention eligibility |
| 3 | Staged capture; preserve previous baseline; failed retry starts from scratch. | Capture state and fresh-run identity |
| 4 | All pages of each supported type and every valid extracted record must persist. | Retrieval and end-to-end evidence manifest |
| 5 | Multi-stage bounded background work; verify and safely restart. | Stage jobs and checkpoints |
| 6 | One active capture per Org; repeated requests reuse run. | Admission/lease |
| 7 | Dedicated Capture Monitor with stages, progress, warnings, history. | UI read intents |
| 8 | Detect/release stalled runs; keep diagnostics; manual fresh retry only. | Heartbeat, fencing, recovery |
| 9 | Salesforce Org ID is authoritative; friendly labels are display-only. | Environment identity |
| 10 | Viewing separated from admin capture/retry/recovery permissions. | Apex authorization |
| 11 | Legacy snapshots read-only unverified; admin-guided rebaseline. | Migration and eligibility |
| 12 | Verified snapshot is fully immutable once Completed. | Publish-once persistence |
| 13 | Require compatible coverage and extraction rules for comparison. | Manifest fingerprint gate |
| 14 | One deep lifecycle owner; Tooling retrieval and deployment assessment distinct. | Module topology |
| 15 | Verify record counts, exact identities, uniqueness, per-record checksums. | Read-back verifier |
| 16 | Comprehensive automation, sandbox tests and regressions before release. | Acceptance matrix |
| 17 | Phased per-environment activation, monitoring and safe pause; no unsafe fallback. | Rollout controls |
| 18 | Versioned, compatibility-first Apex migration; never present pending as complete. | Controller and LWC transition |
| 19 | Small intent-based lifecycle interface; transitions private. | Intent contract |
| 20 | Queued, Capturing, Persisting, Verifying, Completed, Incomplete plus counters/reasons. | Run state machine |
| 21 | Structured sanitized diagnostics with role-based viewing. | Diagnostic policy |
| 22 | Mutable Capture Run separate from immutable Snapshot; one lifecycle owner. | Logical data model |
| 23 | Keep Salesforce persistence internal; no speculative storage adapter. | Module locality |
| 24 | Insufficient capacity blocks new captures; never delete protected or publish partial. | Capacity admission and retention |
| 25 | Automatically clean failed staged records; preserve diagnostics; bounded cleanup retries. | Cleanup process |
| 26 | Unique run ownership generation; old workers fenced at critical writes. | Concurrency controls |
| 27 | Detect source changes during capture; fail closed if consistency cannot be established. | Source revalidation |
| 28 | Configurable freshness and drift checks for current readiness; history remains valid. | Readiness eligibility |
| 29 | Preserve historical assessments; expire stale operational readiness. | Saved assessment eligibility |
| 30 | Normal pause drains work; separate emergency stop fences and invalidates. | Rollout control |
| 31 | Bounded recoverable retries within run; exhausted run becomes Incomplete. | Tooling retrieval policy |
| 32 | Permission preflight and fail-closed retrieval; zero differs from inaccessible. | Admission and retrieval |
| 33 | Dedicated least-privilege retrieval identity per environment; audit requester separately. | Identity and authorization |
| 34 | Pin extraction/coverage/checksum rules for each run; record manifest version. | Run manifest |
| 35 | Cross-environment assessment viewing requires permissions to both environments. | Assessment authorization |

## 15. Remaining implementation-level validation, not additional design questions

The grilling phase is complete; the following are **technical validation tasks** for an eventual implementation, not new product decisions or permission to start work:

- Prove reliable per-type Salesforce source-consistency checks in the target orgs; otherwise reject `Completed` under the agreed strict policy and seek a deliberate design revision.
- Validate whether configured dedicated retrieval identities, Named Credentials, per-org endpoints and Org ID provenance can be secured and used across bounded asynchronous jobs.
- Choose Salesforce object field types, limits, indexes, row-lock/lease mechanism, safe counter storage, checksum canonicalization and retention batch sizes; run governor-limit and contention tests.
- Inventory actual unknown callers of public Apex entrypoints and all existing assessment references before cutover.
- Decide concrete freshness durations, heartbeat thresholds, retry/backoff budgets and eligible-history age through environment configuration and observed sandbox measurements, without changing the approved policies.
- Confirm that baseline/assessment history can be represented without accidental exposure through sharing, field permissions, custom object access or Apex execution context.

## 16. Approval status

**Approved so far:** The 35 architectural policy decisions listed above.  
**Still awaiting approval:** This consolidated written specification and the later implementation plan's concrete schema/contract details.  
**Implementation authority:** **Not granted.** Nothing in this document authorizes source edits, deployments, data migration, changes in Salesforce, or changes to existing UI behavior.

**Requested review outcome:** Approve this specification as the design baseline, or point to specific sections needing revision. Only after that should a separate implementation task be planned and authorized.
