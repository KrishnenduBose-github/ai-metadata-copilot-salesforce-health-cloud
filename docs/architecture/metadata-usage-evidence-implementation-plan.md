Metadata Usage Evidence — Detailed Implementation Plan and Approval Gates

Product: Salesforce Metadata Inspector / AI Metadata Copilot
Scope: Improve Metadata Usage evidence shared by Search, Impact, and Optimization
Design status: Architecture approved by product owner; implementation not authorized
Date: 29 October 2026
Source inspected: Uploaded ai-metadata-copilot-salesforce-health-cloud-main.zip (not a connected git checkout)
Design inputs: Approved 17-decision Metadata Usage evidence specification, its domain glossary and ADR, and the separately approved 35-decision Snapshot Lifecycle architecture.

Plain-language outcome: Every usage claim should show which real metadata item it concerns, what evidence supports it, and whether all relevant data was actually checked. A partly refreshed inventory must not pretend that a field is unused or that an Impact graph is complete.

1. Authorization boundary

This is a proposal for future execution, not an instruction to change the project. Do not edit or deploy Apex, Lightning Web Components (LWC), Salesforce object metadata, permission sets, automation, or existing data until a later explicit implementation authorization. The draft here is a separate planning artifact.

The approved architecture governs what must be true. Choices such as exact custom-object shape, batching size, permissions mapping, and typed Apex method signatures remain implementation-design gates; choosing a concrete approach that affects user behavior or reversibility requires a separate review.

2. Read-only findings that drive the plan

Inspected code / metadata

Evidence from supplied source

Impact on execution

MetadataToolingApiClient.cls

Parses done and nextRecordsUrl but offers only an initial runQuery; no continuation method is present.

First-page-only data cannot substantiate full coverage.

MetadataExtractionService.cls

Calls runQuery once for ApexClass, Flow, and CustomField; Apex Body is shortened to 3,000 characters for search; Flow extraction reads Id, MasterLabel, Status without flow definition contents.

Enumerate all pages and separately classify what each metadata kind can actually prove.

MetadataIndexerService.cls

Upserts Metadata_Item__c with allOrNone=false; tracks partial writes.

A partial write must prevent generation publication.

MetadataUsageAnalyzerService.cls

Loads globally limited sets of 5,000 records; finds matches by substring; uses an arbitrary CustomField as an Object target proxy; upserts Metadata_Usage__c with partial DML.

Replace ambiguous identity and truncated matches with scoped evidence rules; preserve old behavior only for compatibility during transition.

DependencyGraphService.cls

Reads global LIMIT 10000 and then traverses; only flags truncation when output edge count reaches the same limit; its confidence helper returns TextMatch for non-null links.

Avoid false graph completeness and prevent weak evidence from becoming confirmed.

UnusedMetadataScanner.cls

Reads globally capped usage and custom-field lists; already calls findings UnusedFieldCandidate and warns human review is necessary.

Preserve good review wording; require complete relevant Evidence Coverage before issuing an absence claim.

MetadataSearchService.cls

A missing object-access check can yield empty rows, indistinguishable from a valid no-match.

Represent inaccessible, incomplete, and zero-match results separately.

AiAgentActionService.cls

Search, Impact, and Optimization use different evidence paths; Optimization mixes indexed usage with fresh extraction; partial insert results for findings are not individually checked.

Give all three consistent usage evidence while leaving their purposes distinct.

MetadataExtractionOrchestrator.cls

Synchronously combines extraction, cleanup, indexing, usage analysis, snapshot saving, and coarse success/partial states.

Untangle evidence refresh from Snapshot Lifecycle and use staged, bounded background work.

MetadataRetentionService.cls

Its cleanup can delete up to 10,000 records each from Metadata_Snapshot__c, Deployment_Assessment__c, and related history, and can delete old usage rows, without checking approved protected-baseline references.

Hard prerequisite: enforce previously approved Snapshot Lifecycle protection and safe storage blocking before a new evidence path can be activated.

MetadataRefreshQueueable.cls

Calls the same orchestrator and only logs exceptions.

Queued work needs durable status and truthful failure reporting; no false success.

AiMetadataCopilotController.cls, MetadataNavigatorController.cls

Public @AuraEnabled refresh/search/impact entrypoints exist in both caller paths.

Inventory and preserve compatibility; never silently change a synchronous response into a false Completed response.

AiMetadataCopilotModels.cls

Existing Search/Impact/Graph/Optimization/Refresh responses lack full generation/coverage/provenance state.

Add backward-compatible status/coverage fields or versioned result types; keep existing essentials for callers.

aiMetadataCopilotWorkspace.js, metadataNavigator.js

LWCs call existing Apex entrypoints; the workspace has one isLoading flag and a simple refresh status summary.

Verify old navigation/animation/state behavior and introduce truthful async status without replacing whole UI.

AI_Metadata_Copilot_User.permissionset-meta.xml

Grants relevant Apex class access and read access to usage data; no explicit new generation-run admin permission exists.

Separate view rights from refresh-control rights, with per-record security checks.

sfdx-project.json / client

Project source API version 66.0; Tooling client uses v61.0.

Check actual org-supported versions and CRUD/FLS semantics before designating security-safe read modes.

AiMetadataCopilotControllerTest.cls / workflow

A substantial Apex controller test exists; only the opencode workflow is visible, not a conventional validation pipeline.

Preserve existing regression tests and add dedicated evidence, schema, security, and LWC validation gates.

Important evidence nuance: The code currently indexes three broad kinds, but the material extracted for each is not equally rich. A successfully enumerated Flow summary is not structural proof of which fields that Flow uses. The evidence matrix must state the maximum justified claim for each kind; unsupported extraction is explicitly incomplete/unknown, not silently empty.

3. Target architecture and contract

flowchart TD
    X["Designated admin requests / joins refresh"] --> R["One active evidence run per Org"]
    R --> C["Paged Tooling retrieval and scoped normalization"]
    C --> V{"Identity, observations, writes, coverage verified?"}
    V -->|No| F["Incomplete run; previous generation remains current"]
    V -->|Yes| P["Publish one complete Evidence Generation"]
    P --> S["Search: direct where-used"]
    P --> I["Impact: directed graph"]
    P --> O["Optimization: review candidates"]

One deep Metadata Usage evidence module owns: Metadata Identity, provenance, confidence, ambiguity, relationship deduplication, scoped completeness, generation publication, and Salesforce persistence. It exposes a small caller-first interface of named intents (request/join refresh; inspect run/history; where-used; explore impact; find review candidates). Search, Impact, and Optimization remain distinct experiences at the external seam.

Use existing Tooling retrieval as the independently varying seam. Do not add an abstract Salesforce storage adapter unless implementation/testing evidence demonstrates a real second adapter. The interface is the test surface: callers and high-value tests see the same truthfulness rules.

Immutable domain invariants

Identity: Org ID + kind + namespace + qualified name identify a Metadata Item; Object and CustomField are distinct; do not use field proxies.

Provenance: Every observation records structural/text/inferred kind, originating item, scope, generation, and sanitized explanation.

Ambiguity: Several plausible targets remain unresolved; never choose the first and pretend certainty.

Confidence: Text repetition does not confirm a Usage Relationship; structural claims must be genuinely demonstrated.

Coverage: Scope includes metadata kind, relevant sources/referrers, pages, access/unsupported/failure states, and rule version. Unknown coverage never means unused.

Generation: Readers see only one complete published generation per requested scope. Partial/failed runs cannot change the current pointer; stale links disappear only on verified publication.

Read rights: Evidence queries and history must not reveal records or excerpts beyond the reader's authorized visibility.

Deployment readiness: Evidence generation never substitutes for a verified, compatible Snapshot Lifecycle baseline.

Retention: Existing verified/protected baselines and referenced assessments are not deleted to make room for refresh.

Compatibility: Old Apex entrypoints and LWC behavior remain usable; a queued job is reported as queued/running, never as completed.

4. Proposed data model — schema approval required before coding

The current Metadata_Item__c.Metadata_Key__c and Metadata_Usage__c.Usage_Key__c are unique external IDs and carry no generation key. Updating them in place during a partial refresh cannot meet coherent publication and history requirements. A versioned schema is necessary; exact objects/field names remain unapproved.

Logical record

Mutable?

Essential fields / rules

Candidate physical implementation

Evidence Run

Yes until terminal

Org ID, scope, requester, status/stage, counters, failure category, heartbeat/ownership, trace ID, timestamps

New Metadata_Evidence_Run__c

Evidence Generation

Staged then immutable/published

Org ID, generation key, extraction rule/version, covered kinds, publication time, manifest/check results

New Metadata_Evidence_Generation__c

Evidence Coverage

Sealed with generation

Kind, source scope, expected/processed page and item counts, supported features, status, limitations

New Metadata_Evidence_Coverage__c

Metadata Identity

Stable normalized meaning

Org ID, kind, namespace, qualified name, true Object identity, alias/discovery labels

New versioned identity rows or backward-compatible fields on Metadata_Item__c

Usage Relationship

Sealed with generation

Directed source identity, target identity, relationship kind, confirmed/provisional status, deterministic uniqueness

New Metadata_Usage_Relationship__c or versioned evolution of Metadata_Usage__c

Usage Evidence observation

Sealed with generation

Relationship association, observation type, location, confidence reason, ambiguous candidate targets, sanitized snippet

New Metadata_Usage_Evidence__c or normalized child rows

Current-generation pointer

Small, controlled mutation

Org ID + declared scope/version + currently published generation, fencing/version check

Dedicated control record or equivalent; ensure atomic compare-and-swap semantics in Apex

Preferred direction for review: additive versioned records, keeping existing index/usage rows readable as legacy, unverified history rather than rewriting them destructively. This is not a final schema decision: test storage, query selectivity, object/field count, relationship limits, security access, and data migration cost before approving. Any proposed alternative must demonstrate the same atomic-publication and history properties.

The new index may require first-class Object metadata entries. Verify real Object identities (including standard/managed variants), namespace rules, and how unsupported metadata kinds are represented before adding records.

5. Phase-by-phase work packages

Phase 0 — Establish safe baseline and unblock hard prerequisites

Work

Obtain a writable source-controlled checkout and target sandbox details; record package dependencies, permission sets, current object fields, sharing rules, Named Credential, and available org storage.

Take a recoverable export/backup of existing metadata index, usage rows, snapshot history, assessment references, and schema before any future migration.

Inventory every public Apex @AuraEnabled and invocable caller path, including MetadataNavigatorController, AiMetadataCopilotController, LWC and tests. Capture JSON response shapes, Search/Impact/Optimization screenshots, known errors, representative query latency.

Establish protected Snapshot Lifecycle behavior: no retention deletion of latest verified baseline per Org or snapshots referenced by saved assessments; storage failure must safely block new work. The separate Snapshot Lifecycle implementation may run as its own approved workstream, but the usage rollout is blocked until this gate passes.

Freeze risky cleanup and competing capture paths during future migration planning; do not touch source or deployed automation during this planning task.

Obtain an inventory of Apex and Tooling version compatibility, per-Org role assignments, supported metadata kinds, and realistic data volumes.

Gate G0 — Baseline and retention safety. Approved backup/restore runbook; baseline regression outputs archived; reference-protection tests pass in a sandbox; no destructive cleanup can remove protected snapshots or referenced assessments. No-go if any are unknown or failing.

Phase 1 — Finalize typed domain model and schema migration design

Likely files: new evidence-generation/coverage/observation/relationship object metadata; potential additive fields to Metadata_Item__c; new permissions; schema validation tests.

Work

Write a per-kind identity/namespace matrix covering Object, CustomField, ApexClass, Flow, and every kind actually supported for evidence. Differentiate a kind that can be indexed from a kind whose full references can be inspected.

Define generation/run identity and run states: Queued → Collecting → Normalizing → Persisting → Verifying → Published, with Incomplete/Failed/Paused terminal or diagnostic states. Only published generations may answer as current.

Specify durable coverage per relevant scope; distinct missing page, unsupported kind, inaccessible source, partial persistence, malformed record, and zero-record-complete states.

Model one directed relationship with many observations; preserve ambiguous target candidates. Declare stable hashes/uniqueness keys, collision behavior, maximum field lengths, indexes, and how edits to an item's name influence identity.

Evaluate candidate additive schema vs versioned extension of existing objects; present exact Salesforce metadata field/relationship/index plan, storage forecast, impact on existing reports, and down-migration risk. Require product/security approval if the choice affects retention, costs, or user-visible claims.

Write data migration mapping for old Metadata_Usage__c rows: keep read-only/unverified by default; never auto-promote old text matches to structurally confirmed.

Gate G1 — Schema/domain sign-off. Schema diff and migration dry run reviewed; every identity has an unambiguous key; generated fixtures prove old/new coexist without mixed current reads; explicit rollback/forward-fix approach. No-go on unapproved destructive or lossy conversion.

Phase 2 — Build complete, bounded Tooling retrieval

Likely files: MetadataToolingApiClient.cls, MetadataExtractionService.cls; new retrieval/coverage tests; private coordinator internals if necessary.

Work

Add query-locator continuation with done verification for every page. Validate nextRecordsUrl belongs to the expected Salesforce Tooling path and authenticated Org; never follow arbitrary URLs.

Track per-kind pages, returned records, malformed/skipped records, expected totals, access failures, and response-version compatibility. Recognize that totalSize alone is not proof that every valid extracted row was persisted.

Avoid collecting an entire large Org in one transaction; use bounded persisted work units and continuation state. Separate transactions for Tooling callouts and DML where Salesforce rules require; no broad unbounded in-memory list.

Establish evidence capability per type: current Flow summary has no reference-definition proof; current Apex text is truncated at 3,000 characters; custom fields require real owner Object identity. Either expand supported extraction safely or label evidence limitations explicitly.

Handle empty complete pages, intermittent failure, expired query locators, one malformed record, rate limits, and retryable vs terminal categories without publishing partial evidence.

Gate G2 — Retrieval completeness. Multi-page mock and real sandbox runs prove all expected pages per declared supported type; zero missing/duplicate identities after normalization; every skipped/unsupported item is counted and surfaced; governor budgets observed. No-go on missing pages or unjustified “complete.”

Phase 3 — Deepen the Metadata Usage evidence module

Likely files: new deep MetadataUsageEvidence entry module (final naming subject to glossary), internal normalization/matching/gen orchestration implementation; replacement of logic currently in MetadataUsageAnalyzerService.cls and MetadataIndexerService.cls.

Work

Implement canonical identity and type-aware parsing; no substring-only “confirmed” edges or arbitrary Object proxy.

Retain observation provenance, direction, candidate target list for ambiguities, source location, extraction rule version, and sanitized explanations.

Maintain deduplicated directed relationships with separate observations. Test idempotent replay so a restarted stage cannot double-count or duplicate evidence.

Persist staged records with checked partial DML results, deterministic identities, and verified per-scope counts. Keep existing published generation immutable throughout staging.

Expose only approved named intents—request/join refresh, status/history, where-used, explore, unused candidates—while keeping lifecycle transitions private. Decide exact Apex signature and typed result schema through an interface review before implementation.

Keep Salesforce persistence within the deep module; do not make shallow pass-through classes whose deletion merely removes a method call.

Gate G3 — Evidence semantics. All classification/identity/ambiguity/uniqueness tests pass; no sample weak text match is labeled confirmed; no first-match ambiguity resolution; one error or rejected write prevents publication.

Phase 4 — Stage, verify, and atomically publish a generation

Likely files: evidence-run queueable/coordinator, status/coverage persistence metadata, publication tests, safe lock and monitoring support; do not reuse Metadata_Snapshot__c as an evidence run.

Work

Enforce one active generation refresh per Salesforce Org regardless of requested scope; repeated compatible requests join the active run, returning its identifier. An incompatible scope request receives an explicit pending/conflict result rather than spawning a competing capture path.

Use durable checkpoints, ownership/fencing, heartbeat and recovery handling; terminal incomplete runs retain diagnostics and preserve last complete generation.

Verify collected source pages, valid extracted identities, uniqueness, observations, relationship membership, persistence counts, coverage scope, and extraction-rule manifest before publish.

Commit publication as the last guarded operation, with a single current-generation selection change, and re-read/fencing checks for concurrent attempts. Test the visibility invariant in separate read transactions.

Prevent asynchronous execution from being represented as synchronous completion; queued/collecting/verifying states must be visible.

Define bounded failure handling, safe pause, manual intervention for non-retryable failures, and cleanup eligibility. Do not delete protected Snapshot Lifecycle data or active/current evidence.

Gate G4 — Lifecycle and concurrency. Failure injection at each stage leaves the previous published generation unchanged; concurrent refreshes join or are safely excluded; stale writers cannot overwrite the current pointer; no partial reader sees staged rows; recovery and audit history verified.

Phase 5 — Migrate Search, Impact, and Optimization through the seam

Likely files: MetadataSearchService.cls, DependencyGraphService.cls, MetadataImpactAnalysisService.cls, UnusedMetadataScanner.cls, AiAgentActionService.cls, AiMetadataCopilotModels.cls, AiMetadataCopilotController.cls, MetadataNavigatorController.cls, AiPromptGroundingService.cls, MetadataExplainabilityService.cls, plus other callers found by static search.

Search

Replace global row scanning with scoped where-used reads from one published generation.

Keep direct/name-based query modes, normalized target rendering, filter counts, and accessible result list.

Add generation/coverage/pagination/provenance indicators to response without breaking existing required fields. Distinguish no matches under complete coverage from unavailable or access-restricted.

Impact

Traverse directed indexed relationships scoped by root, direction, depth and metadata kind. Bound each frontier query and paginate on demand.

Separate graph-display limit from source-coverage limit; preserve cycles without duplicate growth.

Show confirmed, provisional and ambiguous links honestly; keep current graph visual behavior and recommendations.

Optimization

Use the published evidence generation when deciding Unused Metadata Candidates. Require complete relevant potential-referrer coverage; retain admin-review warning.

Keep Duplicate Flow, Trigger Risk and Hardcoded ID scans distinct; any fresh extraction outside the evidence generation must state its own provenance/coverage and never masquerade as the published usage truth.

Audit per-row persistence failures for Optimization_Finding__c, without losing successful visible results or claiming unverified persistence.

Compatibility strategy

Existing @AuraEnabled and invocable methods remain, mapping their intents to the new module. Deprecated old implementation is replaced—not layered as a second source of truth.

Extend response types additively or version them if Apex/LWC serialization compatibility requires; no caller should receive a fabricated “Success/Complete” from an async request.

Gate G5 — Caller parity and truthful outcomes. Golden-response regression fixtures and UI comparison pass for existing supported behavior; each new null/unknown/error state is represented clearly; Search, Impact and Optimization agree on metadata identity and evidence generation. No hidden legacy fallback.

Phase 6 — Security, access control, diagnostic safety

Likely files: AI_Metadata_Copilot_User.permissionset-meta.xml; proposed admin permission set; Apex controllers and evidence readers/writers; logging/exception code.

Work

Finalize separate viewer and metadata administrator permissions for evidence status/history vs request/retry/recovery. Enforce authorization in Apex, not merely hidden LWC controls.

Verify sharing, object permission, and field-level security for the package's actual Apex versions. In source API 66.0 and earlier, with sharing is not sufficient to enforce CRUD/FLS; use explicit supported access modes/checks for user-facing reads and deliberate privileges for administrative writes.

Ensure evidence rows and explanations do not leak metadata that a reader lacks rights to inspect, including cross-user cache/results, old history, and ambiguous candidates.

Redact raw Tooling error bodies, source snippets, prompt content, keys where necessary, and stack traces. Existing Tooling client includes the raw response body on HTTP failure, and AiAgentActionService.cls logs prompt text; review both.

Validate Named Credential handling, per-Org isolation, correlation IDs and audit retention. Never reproduce tokens or sensitive metadata values in diagnostics.

Gate G6 — Security sign-off. Matrix of privileged/unprivileged users passes: read-only viewer cannot start work; unauthorized readers get “restricted” rather than fake zero; no cross-Org evidence; threat review and sensitive-log tests pass.

Phase 7 — Automated testing, realistic sandbox, and performance

Likely files: add focused Apex test classes beside AiMetadataCopilotControllerTest.cls; preserve the existing controller test; LWC Jest tests if the build environment supports them; a dedicated validation CI workflow; test fixture helpers.

Test categories (mandatory):

Category

Minimum scenario set

Hard acceptance

Identity

Same label across different kinds, namespaces, and Orgs; Object vs field; multiple plausible targets

No identity collision, first-match resolution, or surrogate Object.

Evidence quality

Structured proof vs text vs inference, repeated weak mentions, conflicting observations, source excerpts

No false confirmed edge or lost provenance.

Extraction

One page, two pages, final short page, missing next URL, expired locator, missing FLS, malformed records, Apex/Flow limitations

No false complete scope; loss and unsupported states visible.

Persistence

One failed row in a partial bulk DML, duplicate key, storage shortage, read-only permissions

No publication after incomplete write; previous generation intact.

Concurrency

Double refresh, stale job, lock contention, heartbeat loss, run termination, repeated manual retry

One active authoritative run; no split-brain publication.

Search

Qualified/unqualified names, filters, counts, pagination, empty complete scope, inaccessible source

Existing entrypoint semantics preserved, uncertainty truthful.

Impact

Multi-hop, direction, cycles, confidence filter, display limit, source truncation

No hidden source truncation or wrong edge direction.

Optimization

Complete unused-candidate coverage, unknown coverage, dynamic reference blind spots

Never claim deletion safety; review warning retained.

Security

User/administrator roles, FLS, cross-Org isolation, prompt and Tooling error redaction

Zero known unauthorized disclosures or controls.

UI/regression

Search, Impact graph, Optimization results, loading/queued/failed/completed states, existing deployment flows

No visual/functional regression; async truthfulness.

Retention

Protected baseline, referenced assessment, low storage, history cleanup

Zero protected-data deletion; blocked capture remains incomplete.

Run static Apex analysis and repository validation, then deploy-validation with all relevant Apex tests and representative LWC tests in a dedicated sandbox. Exercise real paging, metadata volume, storage pressure and permission sets, not only mocks.

Performance acceptance: Measure existing baseline and new build with same Org, data volume, filters and browser. Record p50/p95 caller latency, pages/job, job runtime, SOQL rows, DML rows, heap, callouts, Apex CPU, storage, and concurrent-run behavior. Set numerical budgets with owner approval after measurement—do not invent guaranteed limits or rely on a single fast sandbox.

Gate G7 — QA sign-off. 100% of mandatory test scenarios passed; all pre-existing relevant regression tests green; zero critical/high security and data-loss defects; Salesforce governor headroom demonstrated under agreed data-volume profiles; no unexplained user-visible latency or memory regression. Failing any gate blocks rollout.

Phase 8 — Controlled migration and production rollout

Work

Deploy additive schema and code disabled by default to a sandbox. Verify backups and migration scripts are reversible or forward-fixable.

Dry run old legacy views as read-only and build a new generation with exactly one active capture path. Do not run two competing refresh paths concurrently.

Validate the new generation independently against expected source inventories, coverage matrix, representative Search/Impact/Optimization outputs and security roles.

Enable one designated test sandbox Org after G0–G7. Observe scheduled refresh and error/recovery cases.

Expand only to explicitly approved environments in controlled increments; pause if confidence, missing pages, performance, storage or unauthorized-access alarms appear.

Enable production only after approval from product owner, Salesforce administrator, security/data owner, and QA/release owner.

Retain old data as read-only unverified history until lawful and explicitly approved retention conditions permit cleanup. No unverified legacy fallback for readiness or usage conclusions.

Safe pause / rollback: Stop new refresh activation per Org, prevent publishing any in-flight unverified generation, retain the last verified complete generation if still compatible/authorized, preserve run diagnostics, and require a new controlled recovery approval if data semantics might have changed. Code can be rolled back or feature disabled without deleting the new schema/data. If no trusted generation is available, display unavailable/incomplete—never silently switch to old unverified results.

Gate G8 — Staged rollout sign-off. Named pilot Orgs successful; monitoring/alerts tested; backup/restore and pause rehearsed; old entrypoints function; no competing path; no protected-data loss; all decision owners sign off.

Gate G9 — Production go/no-go. Product + Salesforce metadata administrator + security/data owner + QA/release owner explicitly approve, with current test evidence, migration diff, performance report, and rollback owner. Otherwise remain disabled.

6. Approval gate summary

Gate

Owner accountable

Evidence required

No-go trigger

G0: Baseline and retention

Product + Snapshot Lifecycle owner

Backup proof, compatibility inventory, protected-baseline tests

Protected data can be deleted.

G1: Schema / domain

Architect + Salesforce admin + product

Schema diff, migration map, identity/coverage fixtures

Ambiguous identity or destructive migration.

G2: Extraction

Apex engineer + QA

Multi-page tests, supported-kind matrix, governor budgets

Any missing page claimed complete.

G3: Semantics

Architecture reviewer + QA

Provenance, ambiguity, confidence tests

Weak match labeled confirmed.

G4: Publication

Apex engineer + QA

Failure injection, concurrency, old generation preserved

Partial generation visible as current.

G5: Caller behavior

Product + UI reviewer + QA

Golden outputs and visual regression

Search/Impact/Optimization contradiction or false certainty.

G6: Security

Salesforce security owner

CRUD/FLS matrix, roles, redacted logs

Unauthorized read or write.

G7: QA/performance

QA + release owner

Full regression, realistic sandbox, capacity report

Unresolved critical defect or unbounded workload.

G8: Environment activation

Release owner + Salesforce admin

Pilot report, monitoring and pause rehearsal

Competing paths or no recovery plan.

G9: Production authorization

Product + admin + security + QA

Signed release checklist and rollout window

Any preceding gate missing.

7. Concrete file-level migration inventory (proposed)

No file in the ZIP was edited. The table is a planning inventory, not an approved literal patch.

Change category

Existing target(s) or proposed new location

Work

Retrieval

MetadataToolingApiClient.cls, MetadataExtractionService.cls

Cursor continuation, page accounting, explicit capability/coverage.

One deep evidence module

Proposed Apex MetadataUsageEvidence.cls plus minimal internal implementation

Canonical identity, relationships, observations, confidence, generation publication, named intents.

Bounded execution

MetadataRefreshQueueable.cls, MetadataExtractionOrchestrator.cls; proposed evidence run queueable

Split out old synchronous path; join refresh; durable stages; truthful state.

Legacy indexing

MetadataIndexerService.cls, MetadataUsageAnalyzerService.cls

Replace current ad hoc usage writing with staged evidence; preserve compatible entrypoint behavior where used.

Data / permissions

force-app/main/default/objects/... and permissionsets/...

Add versioned evidence shape after G1 approval, maintain user/admin access.

Search

MetadataSearchService.cls, MetadataNavigatorController.cls

Shared evidence reader, scoped pagination, zero-vs-unknown states.

Impact

DependencyGraphService.cls, MetadataImpactAnalysisService.cls

Directed scoped traversal, coverage/truncation, confidence.

Optimization

UnusedMetadataScanner.cls, AiAgentActionService.cls

Complete-only unused candidate rule; preserve other distinct scans.

Public contracts

AiMetadataCopilotModels.cls, AiMetadataCopilotController.cls, action/invocable classes

Additive typed fields/status, old caller compatibility.

LWC

aiMetadataCopilotWorkspace.html/.js, metadataNavigator.html/.js

Preserve layout/animation, update progress/error/coverage messages.

Observability and safety

MetadataHealthService.cls, MetadataLogger.cls, MetadataRetentionService.cls, Tooling client

Actual generation health, redaction, protected retention and safe pause.

Tests / CI

AiMetadataCopilotControllerTest.cls, new targeted Apex tests and LWC tests, .github/workflows/

Characterization, semantic contract, failure/permission/volume, release gating.

Domain records

GLOSSARY.md, docs/adr/

Import accepted terms/ADR into a writable repo once approved; update only if meaning changes.

8. Dependencies and critical path

flowchart TD
    A["G0: Protected baselines + backup"] --> B["G1: Schema and identity approved"]
    B --> C["G2: Bounded complete retrieval"]
    C --> D["G3: Evidence semantics"]
    D --> E["G4: Coherent publication"]
    E --> F["G5: Search, Impact, Optimization migration"]
    F --> G["G6/G7: Security + regression + scale"]
    G --> H["G8: Pilot rollout"]
    H --> I["G9: Production authorization"]

Security review starts during G1, not after implementation; QA fixtures are written alongside each phase. Some work can proceed in parallel, but the next gate never inherits an unproven completeness claim from an earlier one.

9. Explicitly unresolved implementation choices

Before approving any code patch, engineering must return concise options, consequences, and a preferred answer for:

Exact storage schema: new evidence objects vs compatible versioned fields on existing index rows, expected data/storage cost, and rollback.

Evidence-kind capability: which Apex/Flow/Field/Object relationships have actual structural proof available and which remain text/unknown; capability matrix for the selected Org.

Batch execution: Queueable/Batch design, cursor expiry, governor headroom, lock ownership, and safe restart.

Security: named admin permission assignment vs reader rights; scope of user-mode reads, authorized diagnostics, caching.

Historical retention: time/storage policy for obsolete evidence generations without deleting protected snapshots or saved assessments.

Interface details: exact Apex DTO names, optional fields, typed error semantics, stable paging tokens, run status polling frequency.

Objective performance budgets: representative Org size, p95 latency, max job completion interval, storage headroom and alert thresholds measured in sandbox.

Org rollout sequence: test sandbox, pilot environment(s), monitoring window, pause authority, production approvers.

No exact effort or calendar dates are estimated because data volumes, sandbox access, current permissions and release process have not been provided or measured. After G0/G1 discovery, prepare story-level estimates with explicit assumptions and owners.

10. Release acceptance checklist

Protected verified snapshots and referenced deployment assessments cannot be deleted by refresh/retention.

No old unverified usage evidence or partially written generation is presented as current.

All required Tooling pages/types/scopes verified, with every unsupported or inaccessible source explicitly represented.

Canonical Org-aware identities: Object never a field proxy; namespaces and ambiguities tested.

Confidence: no repeated text match becomes structurally confirmed.

Relationships deduplicated; source observations and history explainable.

Exactly one published generation selected for each response and declared scope; no mixed-generation graph.

Incomplete/failed/paused runs preserve previously published current evidence.

Search, Impact, Optimization retain existing functions and UI while reporting correct evidence certainty.

Public Apex entrypoints return truthful asynchronous status and preserve compatible required fields.

Role permissions and field-level visibility verified by security tests; no sensitive logs or excerpts.

Apex, LWC, concurrency, failure-injection, scale, and existing regression tests pass.

Monitoring, alert, capacity, backup, safe pause, and recovery are demonstrably usable.

G0–G9 sign-offs recorded; production activation remains disabled until explicit authorization.

11. External platform references used for planning

The following are Salesforce-owned references. Exact implementation limits and API behaviors must be rechecked against the destination Org and deployed Apex version during G0–G2.

REST query pagination: https://developer.salesforce.com/docs/platform/api-rest/guide/resources-query.html

Query continuation: https://developer.salesforce.com/docs/platform/api-rest/guide/resources-query-more-results.html

Apex governor limits: https://developer.salesforce.com/docs/platform/salesforce-app-limits-cheatsheet/guide/salesforce-app-limits-platform-apexgov.html

Secure Apex/LWC access and API-version distinctions: https://developer.salesforce.com/docs/platform/lwc/guide/apex-security

Salesforce queueable duplicate signatures/chaining discussion: https://developer.salesforce.com/blogs/2023/11/a-deep-dive-into-winter-24-apex-enhancements

Approval status: Architecture approved; this implementation plan is presented for review. There has been no Salesforce source edit, data migration, sandbox deployment, or production activation.