Metadata Usage Evidence — Architecture Design Specification

Project: Salesforce Metadata Inspector / AI Metadata Copilot
Design candidate: Deepen Metadata Usage evidence across Search, Impact, and Optimization
Status: Proposed design baseline for final user approval. Not authorized for implementation.
Prepared: 29 October 2026
Source reviewed: ai-metadata-copilot-salesforce-health-cloud-main.zip (provided archive; no git history)
Related artifacts: GLOSSARY.md; docs/adr/0001-publish-coherent-metadata-usage-evidence-generations.md; separately agreed Snapshot Lifecycle specification.

1. Outcome and non-negotiable constraints

Make Metadata Usage evidence accurate, explainable, reproducible, and consistently interpreted by the three existing user experiences, without changing their purposes or silently weakening the prior Snapshot Lifecycle design.

Search remains an intuitive reference list and discovery experience.

Impact remains directed dependency exploration and graph visualization.

Optimization remains a review-oriented source of possible improvements, never an automated permission to delete metadata.

Preserve existing public Apex entrypoints, user-facing behavior, and navigation throughout a versioned migration.

Never present truncated, inaccessible, inferred, or only-text-matched observations as complete, structurally confirmed evidence.

Never claim a partially built Evidence Generation is current, and never mix generations within one response.

No competing live-vs-new evidence implementations in a released environment; activation is controlled and reversible to a safe pause, not to unverified results.

Do not expand the existing Snapshot Lifecycle module into evidence indexing or let incomplete usage evidence certify deployment readiness.

2. Domain model

Use the canonical definitions in GLOSSARY.md rather than reinterpreting these terms in callers.

Concept

Meaning and invariant

Metadata Item

One real Salesforce definition (for example, an Object, Custom Field, Flow, or Apex class).

Metadata Identity

Unambiguous organization, metadata kind, namespace, and qualified name; do not stand in for an Object with an arbitrary Custom Field.

Usage Evidence

A source observation with distinguishable provenance: structural, text, or inference.

Ambiguous Usage Evidence

A mention with multiple plausible target identities; retained as ambiguous, not assigned to the first plausible match.

Usage Relationship

Directed source-to-target claim that groups distinct observations without discarding provenance.

Confirmed Relationship

One backed by genuine structural evidence; frequent text mentions alone never confer confirmation.

Evidence Confidence

Strength from the quality and meaning of evidence, not a simple observation count.

Evidence Coverage

Completeness for a declared metadata-kind and query scope, including explicitly unknown/incomplete states.

Evidence Generation

Coherent set of items, observations, relationships, and coverage produced by one refresh.

Current Evidence Generation

Latest complete, published generation for the declared organization and scope.

Unused Metadata Candidate

No usage seen within explicitly complete relevant coverage; review required and not deletion-safe.

Identity caution: Namespace and qualified-name normalization must be specified per supported metadata kind. Salesforce aliases and display labels can help search, but are not substitutes for identity.

3. Why the current design needs deepening

The reviewed archive exposes an inconsistent, partially bounded path through several Apex classes. These are observed friction points, not evidence that every result is currently wrong:

Existing file

Observed friction

Consequence to design for

MetadataUsageAnalyzerService.cls

Globally capped records; uses a field as a proxy for Object identity; substring-based matching

May overlook relevant references and misidentify Objects or targets.

DependencyGraphService.cls

Loads a globally capped record set before traversal; its truncation indicator reflects emitted edges

A graph can appear complete even when upstream evidence was omitted.

UnusedMetadataScanner.cls

Two globally capped scans can miss evidence

Candidate findings need scoped completeness, and its existing review caution should remain.

MetadataSearchService.cls

A permission-limited query can yield an empty-looking result

Unknown/inaccessible must remain distinguishable from a genuine no-match result.

AiAgentActionService.cls

Search, Impact, and Optimization cross different evidence paths and combine extracted/loaded rows

Provenance, identity, and coverage rules can drift between callers.

MetadataIndexerService.cls

Persistence can partially succeed

A successfully returned write is not necessarily evidence that the generation is complete.

Deletion test: Removing a thin pass-through could reduce overall complexity, but simply removing any of these nontrivial algorithms would spread parsing, identity, completeness, and confidence decisions into multiple callers. Those decisions earn a deep module with locality; trivial wrappers that only relay requests do not.

4. Module topology and placement of seams

flowchart TB
    S["Search: reference discovery"] --> E["Metadata Usage evidence module"]
    I["Impact: directed exploration"] --> E
    O["Optimization: review candidates"] --> E
    E --> G["Private generation / identity / coverage / confidence rules"]
    G --> P["Salesforce persistence inside module"]
    G --> T["Distinct Tooling retrieval seam"]

The external seam is one small caller-oriented interface for requesting or joining refresh work, reading current evidence with its coverage, and inspecting generation state. The deep implementation internally owns identity resolution, observation provenance, ambiguity, relationship reconciliation, scoped enumeration, staging, publication, and current-generation selection. This gives leverage to three callers and locality to maintainers.

The interface is the test surface: test user-visible evidence claims and progress through the same intent-oriented interactions callers use. Internal validation may have private testing seams where genuine variability warrants them. Do not add a Salesforce persistence adapter merely because it could be mocked: one adapter = hypothetical seam, two = real. Use the normal Salesforce test database; Tooling retrieval is the independently varying external seam and can be exercised with callout mocks.

Caller-first hybrid interface — shape approved, signatures not final

The user chose friendly, named intents over one private engine. The design should expose intent-level interactions roughly equivalent to:

Request or join an evidence refresh and inspect its status/history.

Ask where a Metadata Item is used (Search intent), with typed identities, provenance, coverage, and pagination.

Explore impact from a Metadata Item (Impact intent), with direction, visited-state semantics, scope, and honest truncation.

Find Unused Metadata Candidates (Optimization intent), with evidence coverage and review warnings.

Exact Apex method names, parameter types, pagination tokens, error results, security model, and asynchronous return shape still require implementation review. Internal generation transitions and persistence writes remain private. Avoid one giant “do anything” query payload whose branching rules become the real interface.

5. Evidence Generation lifecycle and invariants

flowchart TD
    Q["Refresh requested / joined"] --> C["Collect in bounded, scoped batches"]
    C --> R["Resolve identities and retain ambiguous observations"]
    R --> V{"Scope coverage and evidence verified?"}
    V -->|Yes| P["Atomically publish coherent generation"]
    V -->|No / error| F["Incomplete; preserve previously current generation"]
    P --> U["Search / Impact / Optimization read published generation"]

Maintain a separately inspectable refresh run, staging space, failure category, and completeness inventory. A run is not published merely because one page completed or one persistence call returned.

Verify all declared and supported metadata kinds and each relevant query scope; identify missing pages, inaccessible sources, unsupported kinds, rejected records, and failed writes.

A complete replacement is required before a prior relationship disappears from current results. Retain distinguishable historical evidence for review.

Existing current generation remains available during refresh, labeled with its generation and age. If it is absent, return a truthful unavailable/incomplete result, not an invented zero.

Publication must be safe under overlapping refresh requests, failures, partial writes, and changes in active permissions; details of locking and transaction strategy must respect Apex limits.

Generation identity, capture time, extraction-rule version, covered metadata kinds/scopes, and active Salesforce Org ID must be observable to authorized callers.

6. Relationship rules and confidence

Normalize source and target into real Metadata Identities first; keep the raw location of the observation for explainability.

Create one directed Usage Relationship per normalized source-target-kind claim, retaining distinct observations, not collapsing them into an opaque score.

Confirm only with a genuinely structural signal whose semantics demonstrate the relationship. String occurrence and inferred likelihood remain provisional irrespective of frequency.

If a text mention can point to multiple Metadata Items, retain ambiguity and candidate identities. Never quietly select a target by array order or first match.

Where a concrete Salesforce metadata type can provide only weak signals, explicitly state its attainable evidence level. Lack of structural proof is not proof of non-usage.

Support explainability: observation type, originating Metadata Item, relevant location, observation time/generation, and reason for confidence classification; sanitize sensitive source excerpts before display or logging.

7. Coverage, pagination, and negative claims

Completeness is scope-relative, not a global Boolean. The same generation may be complete for a declared query and incomplete for another.

Enumerate all pages of every type included in the declared scope, or label the scope incomplete. Bounded workloads and cursor-based continuation are required by governor constraints.

Paginate results after applying the relevant identity and scope filters. A global LIMIT followed by a local search cannot substantiate a no-match claim.

Distinguish (a) none found under complete coverage, (b) results truncated, (c) source unavailable due to permissions, (d) unsupported source, (e) collection failed, and (f) evidence absent but coverage unknown.

“Unused Metadata Candidate” requires complete coverage for the relevant potential referrers; even then, deletion is never automatically safe because runtime/dynamic references may not be observable.

Graphs must expose both graph-display truncation and evidence-source truncation; an edge limit cannot stand in for collection completeness.

8. Caller behavior to preserve

Caller

Reads from deep module

Must show clearly

Must never do

Search

Where-used results, aliases for discovery, source locations

Match provenance, uncertainty, generation, coverage, pagination

Show “unused” or “no results” as definitive under unknown coverage.

Impact

Directed multi-hop relationships, scoped graph traversal

Confirmation state, direction, cycle handling, graph truncation, source-coverage limits

Convert string mentions to confirmed edges or hide omitted upstream records.

Optimization

Candidate explanations grounded in published usage evidence

Review requirement, confidence, completeness, reasons

Automatically declare deletion safe or produce authoritative candidate counts from partial indexes.

Existing AiAgentActionService/controller contracts should continue accepting old caller shapes during the migration; their responses must not claim a background refresh is completed merely because a run was queued.

9. Security and isolation

Use Salesforce Org ID as the authoritative environment identifier, consistent with the previously approved Snapshot Lifecycle design; friendly names are display-only.

Apply Salesforce sharing, object access, and field visibility where appropriate at both request and evidence-result read time. Do not leak metadata details through cached relationships or history that a caller cannot see.

Viewing evidence/history and requesting or retrying evidence refresh may require distinct authorization; finalize concrete permission rules during implementation review, never assume all metadata viewers can launch expensive scans.

Sanitize source excerpts, error traces, identifiers where sensitive, and audit details in returned diagnostics.

Record who requested/approved a refresh and sufficient safe diagnostic context to investigate partial/inaccessible evidence.

10. Relationship to Snapshot Lifecycle decisions

The already discussed Snapshot Lifecycle is a distinct deep module with its own immutable verified snapshots, staged capture, retention, concurrency, admin controls, verification, and deployment-readiness invariants. Do not re-litigate or silently weaken those 35 prior decisions.

Metadata Usage Evidence Generations and Snapshots may share Salesforce Org ID and canonical metadata meaning. They do not share a claim of completeness by default. A readiness assessment requiring verified snapshot coverage must continue refusing unverified or incompatible baselines; usage-index partiality cannot be hidden behind a verified snapshot label.

11. Migration and phased rollout

Characterize current behavior: snapshot accepted output formats, public Apex entrypoints, existing Search/Impact/Optimization flows, representative metadata kinds, access outcomes, and known cases where coverage is unknowable.

Model and test identities/evidence: establish canonical identities, ambiguity examples, confidence classes, relationship direction, typed negative states, and coverage contracts against sandbox fixtures.

Build generation path privately: scoped collection, bounded pagination, staging, persistence checks, verification, idempotent publication, safe interruption; preserve the old published view until replacement is complete.

Migrate one caller at a time: retain compatibility entrypoints and visual behavior; avoid two simultaneously authoritative evidence paths.

Sandbox validate at scale: exercise large metadata inventories and governor limits, restricted users, failures, repeated refresh requests, semantic regression, and graph performance.

Controlled activation: enable per environment, monitor confidence/coverage, correctness, latency, errors, and storage. Provide a safe pause that prevents new misleading results, not an unverified fallback.

Approval gates: no release until all lifecycle invariants, failure paths, concurrency, permissions, Search/Impact/Optimization UI states, and existing regression tests pass in representative sandboxes.

12. Test contract

Test suite

Essential cases

Identity

Same local name across kinds/namespaces/orgs; Object vs Custom Field; aliases not treated as identity.

Evidence classification

Structural proof, weak text, inference, duplicate observations, contradictory observations, ambiguous candidates.

Coverage and pagination

Relevant match beyond former global cap; source permission denied; partial next page; unsupported metadata kind; truly empty complete scope.

Relationship graph

Direction, cycles, duplicate observations, depth limits, display truncation versus source truncation.

Publication

Partial persistence, missing page, exception, concurrent refresh, stale relationship reconciliation only after verified replacement.

Optimization

Candidate only under complete relevant coverage, review warning retained, no automatic deletion.

Security

Cross-org isolation, lower-privilege users, restricted source excerpt, diagnostics sanitization, request vs view permissions.

Compatibility and UI

Apex callers, Search list, Impact graph, Optimization findings, asynchronous states, failure messaging, sandbox regression suite.

Use interface-level assertions about truthfulness and observable behavior as the primary test surface. Add private tests only when they prove substantial algorithms without forcing callers to know hidden mechanics.

13. Accepted design decisions — 17

#

Decision

1

Differentiate structural, text, and inferred Usage Evidence.

2

Track scoped Evidence Coverage; never convert partial evidence into definitive absence.

3

Make real, Org/namespace-aware Metadata Identity first-class; no surrogate field for an Object.

4

Retain ambiguous references and their plausible targets without arbitrary matching.

5

Publish a coherent versioned Evidence Generation only after completion; keep previous current version on failure.

6

“Unused” means Unused Metadata Candidate requiring human review.

7

Reconcile stale current relationships only when the complete new generation publishes; retain history.

8

Model a directed relationship with multiple distinct observations.

9

Coverage is metadata-kind and query-scope specific.

10

One deep evidence module owns generation/identity/confidence/coverage; the three user experiences remain distinct.

11

Bounded scoped queries with explicit pagination/truncation rather than postfiltering globally capped rows.

12

Only structural proof can confirm a relationship; text frequency never suffices.

13

Evidence Generation remains distinct from immutable Snapshot Lifecycle and verified readiness.

14

Preserve public Apex entrypoints and UI while transitioning; no competing truth paths.

15

Comprehensive automated tests and controlled sandbox rollout required.

16

Use a small caller-friendly, named-intent hybrid interface over a private shared engine.

17

Record coherent publication and its alternatives in an ADR.

14. Open implementation questions — not hidden approvals

These are technical investigations to resolve before an implementation plan, not invitations to silently change the accepted policy:

Can the archive's current custom objects represent metadata-kind-scoped coverage, multi-observation provenance, and generation publication without lossy semantics? If not, propose a versioned data migration and its rollback before coding.

Which supported Tooling metadata kinds provide reliable structural links, versus only text/inferred observations? Build an explicit coverage matrix and test real sandbox payloads.

What batching/cursor and queuing design fits Salesforce callout, DML, heap, query, CPU, chain-depth, and concurrent-user limits under realistic inventories?

Which permissions should grant refresh control versus evidence view, and how will callers surface restricted rather than empty outcomes?

What are the actual performance and storage budgets per Org, and how do retained historical evidence generations interact with storage pressure?

What exact shape should typed Apex request/response models, cursor errors, asynchronous status, and generation history take while preserving existing caller contracts?

Each item must be measured or reviewed, then returned for user approval if it would change domain truth, user-visible behavior, security policy, or the chosen external seam.

15. Final review / approval gate

This document records the architectural intent and decision tree. It does not authorize implementation. Final approval should verify that the separation between Search/Impact/Optimization, evidence completeness, existing Apex compatibility, and Snapshot Lifecycle integrity is correct. Only then prepare a code-level plan with exact file changes, migrations, tests, rollout stages, and explicit go/no-go gates.