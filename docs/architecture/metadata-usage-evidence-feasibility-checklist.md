Metadata Usage Evidence — G0/G1 Technical Feasibility and Schema-Validation Checklist

Product: Salesforce Metadata Inspector / AI Metadata Copilot
Prepared: 29 October 2026
Decision status: The 17 Metadata Usage architecture decisions, approved implementation-plan baseline, and all eight pre-implementation policy decisions have been accepted.
Execution status: Planning and read-only investigation only. No Salesforce application code, schema, existing data, or uploaded ZIP modified.
Gate status: G0 OPEN / NOT PASSED; G1 OPEN / NOT PASSED. This checklist is a specification of the evidence needed, not a certification that a sandbox has passed.

1. Decision and authorization ledger

Item

Status

Consequence

Metadata Usage Evidence architecture

Approved

One deep module; Search, Impact, and Optimization keep their distinct purposes; accurate identity, confidence, coverage and coherent generations.

Implementation plan, phases 0–8 and G0–G9

Approved as planning baseline

Provides sequence and hard gate requirements; does not permit code edits.

Eight pre-implementation decisions

Consolidated approval received

Additive versioned storage; frozen historical identity; qualified partial-coverage answers; failed run Incomplete/manual restart; shared admin authority; three initial kinds; protected history; compatible read-only safe pause.

G0 and G1

Not validated

Design evidence and real-org facts are still missing.

Source-edit authorization

Not granted

No implementation, deployment, data migration, cleanup, or permission change.

Production authorization

Not granted

Requires later G2–G9 evidence and separate explicit release approval.

Gate language: PASS means evidence is attached, independently reviewed, and signed by accountable owners. FAIL is an observed violation. OPEN means not yet tested; OPEN is never treated as PASS. WAIVER cannot override a protected-baseline, publication, access-control, or truthfulness invariant.

How to use the checklist

The technical owner supplies a link/ID, date, target Org ID, results, and reviewer for every checklist item.

The reviewer records PASS / FAIL / OPEN and links the underlying evidence, not just a summary statement.

A hard stop stays in effect until corrected and independently re-tested.

If a factual investigation changes approved behavior, storage cost, retention or interface meaning, return that specific trade-off for user approval before coding.

G0 precedes G1 sign-off; document-only schema analysis may proceed in parallel, but no schema deployment or data write is authorized by either checklist.

2. What the supplied source establishes — and what it cannot establish

Source reviewed: ai-metadata-copilot-salesforce-health-cloud-main.zip (uploaded source archive; not an authenticated Org and not a writable git checkout).

Source-level fact (observed)

Why it matters

Sandbox evidence still needed

Metadata_Item__c.Metadata_Key__c and Metadata_Usage__c.Usage_Key__c are 255-character, case-insensitive, unique external IDs in their field metadata.

Current index/usage rows are keyed without a generation dimension; overwriting them cannot preserve independent immutable generations.

Confirm deployed field settings, duplicates/retention, index selectivity and exact Org schema.

Metadata_Item__c includes kind, namespace, API/object/field names, search/definition text; Metadata_Usage__c includes source, target, usage type and snippet.

Useful legacy inventory but no explicit generation manifest, per-kind capability record or sealed publication marker.

Count actual rows and byte footprint; document sensitivity of stored definitions and snippets.

MetadataRetentionService.cls deletes Metadata_Snapshot__c, Deployment_Assessment__c, and other generated rows in deleteGeneratedHistory() without a protected-reference test. It can also delete old Metadata_Usage__c rows.

G0 hard blocker: violates approved Snapshot Lifecycle and retention invariants unless proven unavailable/disabled or corrected under separate authorization.

Trace all deployed invocation paths and validate retention safety and protection tests. Do not trigger cleanup during discovery.

AiMetadataCopilotController.cls exposes refreshMetadataIndex, searchMetadata*, analyzeImpact*, getDependencyGraph, and runOptimizationScan. MetadataNavigatorController.cls exposes its own refresh/search entrypoints.

Existing public Apex interfaces and two LWC experiences are compatibility surfaces; do not silently change them.

Inventory other invocable callers, permission-set assignments, JSON/exception/status fixtures and actual UI paths.

AI_Metadata_Copilot_User.permissionset-meta.xml grants broad Apex class access including refresh/orchestration and read access to legacy usage/index objects; no dedicated evidence administrator permission is visible in the archive.

The agreed viewer-vs-admin split cannot be inferred from this file alone.

Identify actual designated administrator mechanism, assigned permission sets, FLS, sharing and class rights in sandbox.

MetadataToolingApiClient.cls exposes Tooling done/nextRecordsUrl but the extraction path does not follow every page; Flow extraction currently uses summary fields.

A proposed coverage matrix must separate enumeration from structural relationship proof.

Verify Tooling endpoints/permissions and representative definition payloads for each kind.

Project metadata declares source API version 66.0; the existing Tooling client uses v61.0.

Apex CRUD/FLS defaults and Tooling behavior must be checked against compiled/deployed class versions and target Org support, not inferred from a single config value.

Record each relevant Apex class version, target Org version and explicit data access modes.

Explicit limits of this review: The archive does not prove deployed configuration, assigned permissions, live volumes, free storage, existing customer integrations, actual backup recoverability, or ability to run tests. No authenticated Salesforce sandbox was connected for this task.

3. Gate G0 — Safe baseline and environmental feasibility

Goal: Establish a reproducible baseline and prove the new evidence path can be planned without risking protected Snapshot Lifecycle history, current users, or the existing interfaces.

ID

Required read-only investigation / future validation

Evidence package and acceptance criterion

Status

G0-01

Identify source of truth and target sandbox(s).

Git URL/commit SHA or exported package version, package namespace, Org ID (18-character canonical form), sandbox kind, runtime edition, API versions; archive-to-deployed diff reviewed. Never substitute friendly Org labels for identity.

OPEN

G0-02

Inventory integrations and callers.

Named list of all @AuraEnabled, @InvocableMethod, LWC imports, scheduled jobs, Queueables, external callers and test entrypoints; baseline input/output/status/error fixtures recorded.

OPEN

G0-03

Capture user-experience baseline.

Approved Search lists, Impact diagrams, Optimization findings, empty/inaccessible results, refresh states, keyboard/accessibility and performance screenshots or recordings; no existing visual behavior silently dropped.

OPEN

G0-04

Catalog deployed schema/configuration.

Read-only Salesforce metadata export: objects, fields/types/lengths/unique flags/relationships, sharing, permissions, custom permissions, Named/External Credentials, automation and active jobs; compare with ZIP.

OPEN

G0-05

Verify backup and recoverability.

Responsible owner, snapshot/export IDs, retention window, restore destination, documented restore rehearsal for legacy Metadata Item/Usage and protected Snapshot/Assessment relationships; sample restored data reconciles. A backup file alone is insufficient.

OPEN

G0-06

Audit retention and delete entrypoints.

Call graph and deployed job inventory for MetadataRetentionService.cleanupBeforeRefresh, deleteGeneratedHistory, usage deletion and other cleanup paths; identify triggers, scheduled invocations and permissions.

OPEN

G0-07 — HARD STOP

Prove Snapshot Lifecycle protected history cannot be deleted.

Sandbox test evidence: latest verified snapshot per Org survives; all snapshots referenced by assessments survive; protected assessments/references survive; under storage pressure capture blocks without deleting protected rows. If separate Snapshot Lifecycle protection has not been implemented/tested, G0 cannot pass.

OPEN

G0-08

Establish noncompeting refresh/activation path.

Inventory active legacy and proposed refresh routes; documented per-Org ownership/fencing strategy and safe-pause authority. No two concurrent authoritative capture paths during future rollout.

OPEN

G0-09

Establish security-role baseline.

Who can read metadata, Search/Impact/Optimization evidence, source excerpts, capture history and diagnostics; who may start/retry/recover/pause; security reviewer identifies actual permission mechanism.

OPEN

G0-10

Measure capacity without writes.

Salesforce Setup > Storage Usage report, existing record counts/size by object, current data/file storage headroom, API limits, permitted Tooling use, record-volume histogram; capture timestamp because storage measurements can lag.

OPEN

G0-11

Establish execution/test capability.

Authorized sandbox owner, CLI/auth method, Apex/LWC test command(s), test fixture handling, CI baseline outcome, rollback tooling and audit log storage; no credentials copied into artifacts.

OPEN

G0-12

Identify legal/security-sensitive data.

Source code, Flow definitions, metadata labels, field names, stored snippets, diagnostics and any patient/Health Cloud context classified; masking/redaction and data-handling review.

OPEN

G0 deliverables to attach

A. Source and interface baseline: commit/archive fingerprint, class/LWC caller inventory, golden input/output fixtures and visual regression baseline.

B. Org readiness facts: Org IDs, versions, permissions, named credentials, storage/row volumes, current automation and scan concurrency.

C. Backup and restore proof: owner, export inventory, verified sample restore, lineage to protected saved findings/assessments.

D. Retention safety report: source call graph, deployed behavior and passing protected-baseline/storage-pressure tests; explicit resolution of the observed MetadataRetentionService.cls hazard.

E. G0 risk register: each blocker with owner, severity, proposed remediation, evidence link and re-test result.

F. G0 sign-off: product owner, Snapshot Lifecycle owner, Salesforce administrator, and QA/release owner agree that the baseline is trustworthy.

G0 NO-GO if: a protected baseline/assessment can be deleted; restore cannot be demonstrated; existing Apex caller contract is unknown; the real Org/permission/credential context is missing; or two capture paths could compete. If those facts remain unknown, G0 remains OPEN—not tentatively passed.

4. Gate G1 — Exact additive schema and domain feasibility

Goal: Approve an evidence-specific physical data model that preserves immutable, as-captured meaning; one published generation; scoped evidence truthfulness; access control; storage safety; and clean coexistence with read-only legacy rows.

G1-A. Candidate logical-to-physical shape — not an approved schema

The names below are review labels, not instructions to deploy objects. The architect must produce the exact Salesforce metadata XML field list, types, lengths, precision, requiredness, lookups, cascade/delete rules, unique/external-ID settings, indexing/queries and ownership model before requesting G1 approval. A lower-object-count design is acceptable only if it preserves the same meanings, auditability, locality and invariants.

Logical record

Candidate object / storage shape to evaluate

Minimal facts to encode and verify

Required behavior

Evidence Run

Metadata_Evidence_Run__c

Org ID, run/refresh key, requester, declared scope, current stage, counters, attempt, sanitized failure category, correlation ID, heartbeat, lock owner/fence, timestamps.

Mutable until terminal Incomplete or successful finish; one active run per Org; fresh admin-started restart after failure.

Evidence Generation

Metadata_Evidence_Generation__c

Org ID, immutable generation ID, originating run, extraction/rule/schema versions, declared scope, manifest/hash, verification state, verified/published timestamps.

Staging cannot be read as current. Only sealed verified generations become published; never update contents afterward.

Evidence Coverage

Metadata_Evidence_Coverage__c

Generation, metadata kind, examined referrer/source category, scope, capability (structural/text/none), page/item/valid/invalid/persisted counts, access/unsupported/unknown reason.

Per-kind and per-relationship coverage; zero observations distinguishable from missing source data.

Captured Metadata Identity

Versioned identity rows linked to generation

Org ID, kind, namespace, qualified name, canonical key, as-captured label and essential type-specific descriptors; optional separately labeled current name resolution.

Never silently rewrite historical source/target meaning on rename, move, deletion or name reuse; no arbitrary Custom Field standing in for an Object.

Usage Relationship

Metadata_Usage_Relationship__c

Generation, true source/target captured identities, direction, relationship kind, confidence class, deterministic key, ambiguity state.

One directional claim with many distinct observations; text match does not become confirmed from repetition.

Usage Evidence

Metadata_Usage_Evidence__c

Generation, source, relationship (when resolvable), structural/text/inferred kind, safe source location and snippet, confidence reason, observation fingerprint.

Preserve independent observations and explainability; suppress unapproved raw sensitive source content.

Ambiguous candidates

Normalized candidate rows or bounded structured representation

Observation, each plausible target identity, ambiguity reason, provenance.

Retain unresolved alternatives; never choose the first target silently. Compare storage and query cost before adding another object.

Current pointer and control

One per Org/scope/version control row or equivalent safe transaction

Org ID, accepted coverage/rule version, current generation reference, publication fence/monotonic version, pause state/paused-at, verified-at.

Compare-and-swap/row-lock semantics, atomic pointer change, idempotent publication and retention protection under concurrency.

Saved reference protection

Existing finding/assessment reference metadata plus verified reference index where necessary

Referencing item, generation key, Org ID, reference kind, recorded/removed timestamps.

Cleanup eligibility computed from live, trustworthy references; saved findings and assessments retain historical reproducibility.

Non-negotiable key design: Org ID + metadata kind + namespace + full qualified identity + generation must distinguish captured identities. If 255 characters cannot carry the raw composite key, validate a stable digest stored as a unique key and preserve the full canonical material for collision detection and diagnostics. Define case sensitivity and namespace normalization from actual Salesforce metadata, not guesswork. Never use a friendly environment label, mutable display name, or only a Tooling record ID as the universal identity.

G1-B. Exact Salesforce schema review worksheet

ID

Required schema proof

PASS requirement

Status

G1-01

Complete object/field manifest and metadata XML diff.

Every proposed object, field, lookup/master-detail, field type, max length, precision, uniqueness, external ID, default, required flag, owner/sharing and deletion behavior reviewed; exact count within target Org limits.

OPEN

G1-02

Real Org, namespace and identity model.

Fixtures cover ApexClass/Flow/CustomField; Object identity is first-class where needed; same local names across namespace/kind/Org stay distinct; rename/delete/recreate reuse does not mutate history.

OPEN

G1-03

Immutable as-captured descriptors.

Define exact descriptors per kind and show historical and current names independently; sealed rows reject update/delete except independently approved retention of eligible whole generations.

OPEN

G1-04

Generation/run separation and publication.

Durable run transitions, verified manifest, unique generation IDs, one authoritative compatible current pointer; atomic promotion and fencing protect against stale workers, concurrent cleanup and pause.

OPEN

G1-05

Coverage and capability model.

For each supported kind, record enumeration, definition extraction, relationship-capability ceiling, page/persisted counts, permission errors and unsupported source states; query required-referrer rules explicit.

OPEN

G1-06

Observation provenance, ambiguity and confidence.

Structural vs text vs inference is durable; ambiguous target alternatives preserved; relationship directional, deterministic/deduplicated and never confirmed by weak-match frequency.

OPEN

G1-07

Storage and index/selectivity feasibility.

Measured volume scenarios, Salesforce record storage estimate, large text/long-text behavior, index/unique key selectivity, query-plan or sandbox execution data, sufficient protected-history headroom.

OPEN

G1-08

Evidence retention and reference integrity.

Current + previous verified + every referenced generation protected; cleanup candidate query and concurrent-reference cases tested; storage pressure blocks refresh without deleting Snapshot baselines or assessments.

OPEN

G1-09

Viewer/admin access and data minimization.

Verified admin control right; per-Org viewer reads, run/history visibility, source excerpt redaction, CRUD/FLS/sharing rules, field classifications and denied-user results; not LWC-only.

OPEN

G1-10

Old/new coexistence and reversible migration.

Legacy Metadata_Item__c and Metadata_Usage__c remain read-only/unverified; no destructive rewrite or auto-promotion; backward-compatible Apex contracts and independent verified read pointer.

OPEN

G1-11

Restore/rollback/forward-fix plan.

Versioned deploy plan, pre-deploy manifest, idempotent dry-run, feature disabled by default, one-way data preservation, restore proof and fallback to paused/unavailable, never unverified evidence.

OPEN

G1-12

Cost, performance and operating budget approved.

Per-Org storage capacity and growth forecast, scan ceiling, retrieval/query CPU/callout budget, monitor retention and allowed refresh frequency accepted by product + admin + security.

OPEN

G1-C. Per-kind source and relationship capability worksheet

Do not mark a relationship supported merely because its metadata kind is enumerated. The verified matrix must be produced from actual permitted Salesforce source payloads, with precise extraction rules and version. Values below are starting investigation notes, not verified production capabilities.

Initial kind

Source shown by current ZIP

Required proof before Complete for a declared claim

Default treatment until proved

ApexClass

Tooling class rows and a truncated Body excerpt used for search.

All pages/records; full definition retrieval when required; classification of dynamic references, lexical matches, namespace and access restrictions; test references beyond previous excerpt length.

Complete class enumeration possible to verify; structural relationship capability unverified. Text matches provisional.

Flow

Tooling Id, MasterLabel, Status summary in current extraction.

All pages/versions relevant to declared scope; inspect actual definition structure and flow-element references where permitted; show unsupported/inaccessible variants.

Summary does not prove what a Flow references; related evidence unknown until justified.

CustomField

Tooling field list plus existing API/object/field identity columns.

All pages/fields; real parent Object identity; namespace and managed-field behavior; identify whether particular source definitions can establish directed usage.

Presence of field does not prove its consumers; relationships unknown unless source coverage supports them.

Other kinds

Outside approved initial set.

Future separately verified expansion and documented extraction capability.

Explicitly unsupported/unknown, not zero, and not quietly included in definitive no-usage claims.

For each matrix row, record: (Org ID, kind, source/query scope, Tooling/definition access, extraction-rule version, enumerated pages, extracted valid records, persisted records, supported relationship kinds, confidence ceiling, unknown categories, reviewer, evidence link).

G1-D. Capacity and storage-cost worksheet (measure; do not guess)

The architect must provide three measured or justified scenarios per Org: representative/small, expected/medium, and upper-bound/large. Record number of supported metadata items, referrers, observed mentions, relationships, ambiguous target candidates, generations retained, active runs and saved-reference links.

Quantity

Worksheet calculation

Validation

Rows per generation

identity_rows + coverage_rows + relationship_rows + observation_rows + ambiguity_rows + manifest/control rows

Count using representative fixture sizes and actual sandbox query results.

Protected generation floor

current + immediately preceding verified + all other referenced generations, with overlap deduplicated

Reference-aware current/previous/assessment lookup reconciliation. Do not hardcode only two versions.

Steady-state retained storage

sum(estimated storage for all protected + policy-retained generations) + current/run/control/history rows

Compare with Org Storage Usage and per-object measured record charges; account for indexes and text payloads.

Peak refresh headroom

existing retained storage + complete staging generation + durable run/diagnostic overhead + approved safety margin

New refresh cannot consume/delete protected history; reject at preflight when safe budget cannot be met.

Growth sensitivity

Recalculate for 2×, 5× and 10× observation density and for many saved references

An unusually high number of weak text mentions must not create an unbounded or unaffordable store.

Operational budget

Apex CPU, heap, SOQL/DML, callouts/response size, Queueable/Batch limits, cursor lifetime, lock contention; Search/Impact p95 by scope

Use current target-org/platform limits and sandbox load tests; establish actual pass thresholds before G1 signature.

Storage acceptance: Approve a quantified maximum monthly/quarterly cost and minimum free-space buffer after protected-history reservation; assign the owner who can raise capacity or reduce refresh frequency. If measured headroom is insufficient, choose a cheaper valid schema or safely block refresh. Never delete protected generations or trusted snapshots to meet the budget. Salesforce Setup storage figures may update asynchronously, so record measurement time and maintain an additional operational safety margin. Salesforce: Data and Storage Resources.

G1-E. Security and execution-mode worksheet

For every read/control intent and proposed row/field, record the enforced policy and test identity:

Persona

Current compatible verified evidence

History/status

Raw snippets/diagnostics

Refresh/retry/recover/pause

Unauthorized user

Denied

Denied

Denied

Denied

Authorized evidence viewer

Only permitted Org/scope/fields; no unverified fallback

Permitted subset, without sensitive diagnostic exposure

Sanitized/minimized as policy permits

Denied

Designated metadata administrator

Authorized read; still respects data access policy

Operational history

Sanitized diagnostics only

Allowed, audited, subject to active-run/paused/storage rules

Background capture identity

Only explicitly authorized collection/persistence

Write durable progress safely

Restricted redacted logs

No implicit ability to bypass fencing/pause/publication rules

Verify actual compiled Apex data-operation access modes for each path. Salesforce's current security guidance recommends explicit WITH USER_MODE / user-mode data operations or deliberate alternatives such as stripInaccessible() where appropriate; do not assume that a with sharing class or UI-hidden button enforces CRUD/FLS. The uploaded source declares API 66, while Salesforce's documented user-mode defaults have version-specific behavior, so record the deployed Apex class versions and explicitly test the mode used. Salesforce: Secure Apex Classes · Salesforce: CRUD/FLS secure coding.

G1-F. Minimal fixture and failure-case matrix for feasibility review

These are design proof cases at G1 (model/schema simulation or non-destructive sandbox metadata checks), not permission to implement production code. Full implemented tests belong to G2–G9.

Fixture / edge case

Expected outcome

Account.Priority__c and another Org's same-named field; managed namespace variant

Distinct historical Metadata Identities and no cross-Org/namespace joining.

Field renamed; later field created with old name; Flow label changes

Published historical identities/display details remain fixed; separately labeled current name may differ.

Two plausible targets for same weak source mention

One ambiguous observation with retained candidates; no arbitrary confirmed relationship.

Same Apex text appears 50 times, no structural reference proof

Still provisional regardless of repeated observation count.

Flow enumeration returns all pages, definition unreadable

Enumeration may be complete but Flow relationship capability remains unknown.

Query has two known positive matches plus unexamined relevant kind

Display the two with explicit scoped caveat; no definitive total/unused/deletion-safe claim.

Zero matches in a declared, demonstrably complete relevant scope

A scoped zero may be reported; still no blanket deletion-safe conclusion.

Two simultaneous refresh requests or a worker finishes after its lease was fenced

One authoritative run; stale worker cannot publish.

Refresh fails after persisting some staged rows

Run Incomplete; previous verified generation stays current; only authorized fresh restart.

Pause before or during publication

Publication blocked; latest compatible verified generation readable to authorized viewers with paused/last-verified label; incompatible or absent generation blocked.

Existing finding references a generation older than the previous verified one

Referenced generation protected from retention regardless of age.

New saved reference races with cleanup or publication

Atomic protection / recheck prevents deleting newly referenced generation.

Storage preflight fails

Do not start expensive capture or delete protected history; keep current verified read path where compatible.

Legacy usage text says “used” but no verified generation exists

Explicit unavailable/unverified state, never silently treat legacy as a current confirmed claim.

Viewer directly invokes admin Apex action, or lacks access to underlying metadata

Denied in Apex; restricted results cannot be disguised as verified zero.

Sandbox's current rule version differs from saved generation's rules

Compatibility check blocks affected reads rather than falling back to older or staged evidence.

G1 deliverables to attach

A. Schema specification: one exact proposed Salesforce XML manifest, object/field count, relationship/delete matrix, ownership/sharing design, unique key examples and migration dependency order.

B. Canonical identity and coverage fixtures: representative ApexClass, Flow, CustomField identities; rename/namespace/collision tests; a signed capability and required-referrer matrix.

C. Storage/limits workbook: actual Org Storage Usage and sampled record data, volume scenarios, protected-history and peak-staging headroom, operational budget, selected indexes and query selectivity evidence.

D. Concurrency/publication proof: run/pointer/fencing state diagram, paused/failed behavior, current-pointer write ordering, immutability and reference-protection tests.

E. Permission matrix: named custom permissions/permission sets and actual class/object/field/share entitlements for viewer/admin/background identities; sanitized diagnostic classifications.

F. No-loss migration design: legacy read-only history, additive deployment order, disabled-by-default activation, versioned compatible Apex responses, rollback/forward-fix and orphan cleanup rules.

G. G1 review record: architect, product owner, Salesforce admin, security/data owner, QA/release owner decisions and explicit cost acceptance.

G1 NO-GO if: the exact schema is unspecified; identity can collide or be retroactively rewritten; protected generations can be deleted by cleanup; a partial generation can publish; storage headroom is unquantified; permissions permit unauthorized control/read; legacy data must be destructively replaced; or unsupported/inaccessible sources are presented as proven absence.

5. Consolidated approval board

Gate

Present finding

Evidence needed to change status

Accountable approvers

Decision

G0 — Baseline, safety and recoverability

OPEN; ZIP review identifies a real retention hazard and unverified deployed permissions/volume.

G0-01…12 proofs, validated backup restore, passing protected-history protection tests, accepted compatibility baseline.

Product + Snapshot Lifecycle owner + Salesforce administrator + QA/release owner.

NO-GO / evidence pending

G1 — Schema/domain/feasibility

OPEN; additive versioned logical shape accepted but exact Salesforce schema and cost not measured.

G1-01…12 proofs, exact schema diff, capacity workbook, verified role/coverage/identity model, approved migration/rollback.

Architect + product + Salesforce administrator + security/data owner + QA/release owner.

NO-GO / evidence pending

G2–G9 — Build through production

Not assessed by this checklist

Follow the approved detailed implementation plan after separately granted implementation authority; each gate still independently required.

Named owners in implementation plan.

NOT AUTHORIZED

Sign-off worksheet (to be completed by humans)

Reviewer

G0 sign/date/evidence ID

G1 sign/date/evidence ID

Exceptions or material trade-offs requiring a new decision

Product owner

Pending

Pending

—

Salesforce metadata administrator

Pending

Pending

—

Snapshot Lifecycle / retention owner

Pending

Review of protected history

—

Architecture owner

Review

Pending

—

Security/data owner

Review

Pending

—

QA/release owner

Pending

Pending

—

6. Read-only next actions and strict stop conditions

Next allowable actions: Obtain a source-controlled checkout and authorized Salesforce sandbox context; perform read-only inventory and metadata inspections; export approved baseline/backup only with explicit Org authority; gather existing test results; draft exact schema XML as a proposal outside the application; calculate capacity and produce a G0/G1 decision packet. If a test needs a deployment, fixture write, cleanup, or privileged Org operation, ask for separate permission first.

Do not: edit application Apex/LWC, create Salesforce objects, run a refresh or cleanup in a connected Org, alter permissions, copy credentials, publish a generation, activate a feature, or treat any OPEN gate as passed. In particular, do not run cleanupBeforeRefresh() merely to inspect it.

Once G0/G1 evidence is collected and reviewed, the user can separately authorize Phase 0/1 implementation with its precise patch list and sandbox-only scope. Passing this checklist by itself does not authorize code modifications.

7. Sources and companion artifacts

Project evidence (read-only)

Uploaded source ZIP: ai-metadata-copilot-salesforce-health-cloud-main.zip.

Current archive paths under force-app/main/default/: classes/MetadataRetentionService.cls, classes/MetadataToolingApiClient.cls, classes/MetadataExtractionService.cls, classes/AiMetadataCopilotController.cls, classes/MetadataNavigatorController.cls, objects/Metadata_Item__c, objects/Metadata_Usage__c, objects/Metadata_Snapshot__c, objects/Deployment_Assessment__c, and permissionsets/AI_Metadata_Copilot_User.permissionset-meta.xml.

Approved Metadata Usage Evidence Architecture Specification and Detailed Implementation Plan (phases 0–8, G0–G9).

Approved Metadata Usage Pre-Implementation Decision Log, decisions 1–8, and Final Consolidated Review.

GLOSSARY.md and docs/adr/0001-publish-coherent-metadata-usage-evidence-generations.md.

Separate approved Snapshot Lifecycle Architecture Specification; its protected-baseline policy is a precondition to G0.

Salesforce first-party references (verify target Org/version during execution)

Secure Apex Classes — Salesforce Developers

Protect Your Application from CRUD/FLS Vulnerabilities — Salesforce Developers

Indexes — Salesforce Large Data Volumes Best Practices

Data and Storage Resources — Salesforce Help

Upsert by External ID — Salesforce Developers

Final assessment (29 October 2026): Policy-level design approved; technical feasibility G0/G1 not yet demonstrated; the existing retention path is a known hard prerequisite. The only responsible next move is read-only evidence gathering and explicit gate review, followed by a separate implementation authorization. No application code, live metadata, or user records were changed for this checklist.

