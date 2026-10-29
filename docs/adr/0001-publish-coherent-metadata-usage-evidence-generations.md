---
status: accepted
---

# Publish coherent Metadata Usage Evidence Generations

Search, Impact and Optimization share one deep Metadata Usage evidence module
that owns Metadata Identity, Usage Evidence, Usage Relationships, ambiguity,
confidence, scoped coverage and immutable generation publication. A separately
inspectable Evidence Run stages and verifies a replacement before one guarded
publication transaction changes the Current Evidence Generation. Missing pages,
ambiguous identity, failed persistence or lost ownership prevent publication;
failure preserves the previous published generation and requires an authorized
fresh restart.

This records the policy already approved in the supplied architecture (decisions
1-17) and pre-implementation log (decisions 1-8). It is authored here on
29 October 2026 from those resources; it is not a recovered copy of a prior ADR.

Additive versioned storage preserves existing Metadata_Item__c and
Metadata_Usage__c as read-only unverified history. Rejected alternatives are
in-place legacy mutation, mixed-generation reads, promoting repeated text
matches into confirmation, and unverified fallback after failure or pause.
Current, previous verified and referenced generations stay protected. Snapshot
Lifecycle remains a distinct deep module with its own state machine and verified
baseline eligibility; Usage Evidence cannot certify deployment readiness.

Exact physical schema, storage policy, typed contracts and permissions still
require G1 validation and approval. This ADR does not approve those choices,
certify any gate, authorize deployment or replace the source specifications.

Sources: [architecture](../architecture/metadata-usage-evidence-architecture.md),
[decision log](../architecture/metadata-usage-evidence-decision-log.md),
[Snapshot Lifecycle](../architecture/snapshot-lifecycle-architecture-specification.md).
