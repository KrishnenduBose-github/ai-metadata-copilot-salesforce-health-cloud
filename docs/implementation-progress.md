# Metadata Usage Evidence implementation progress

Updated: 4 November 2026. Target: metadata-copilot-new,
Org ID 00Daj00001E9TBuEAN. No subagents are used.

## Current checkpoint

The user confirmed the original gate order on 4 November: G0 and G1 must pass
before G2-G8 implementation. The new implement request preserves that plan.
No subagent has been used. The read-only recovery preflight revalidated the
target Org ID and confirmed Metadata_Item__c still exposes zero custom fields.

A review-only backup-reader proposal now covers all 90 deployed project fields
on 11 existing objects, with no write, Setup, Apex or sharing-bypass grants.
Check-only job 0Afaj00000qLeEDCA0 passed with NoTestRun and zero component errors.
Static XML/manifest checks passed. It is not deployed or assigned; actual backup
and isolated restore remain blocked. See [recovery runbook](g0-recovery-runbook.md),
[exact permission proposal](proposals/g0-backup-reader/REVIEW.md) and
[sanitized preflight evidence](evidence/g0-recovery-preflight.json).

This checkpoint changes only the runbook, proposal files, evidence report and
this ledger. No application code, org records or permission assignments change.
G0/G1 remain OPEN and no G2-G8 implementation is claimed.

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
| G0 backup / restore / permissions | OPEN / restore blocked | User confirms no isolated empty restore org; actual restore, field visibility, principal least privilege and independent review outstanding |
| G1 compact schema | Server compatibility passed; approval OPEN | Five objects / 71 fields, two custom permissions and two permission sets accepted check-only with NoTestRun; no objects retained or sets assigned |
| G1 storage / capability | Partial | Synthetic capacity experiment plus actual metadata-read probes; physical charges, query/security/performance proof outstanding |
| G2 retrieval / G3 identity | Not implemented | Exact G1 schema/security approval and G0 prerequisites |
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
reference handling and the 5 MB capacity forecast. Complete G0 permission and
backup/restore evidence and explicitly approve its gate before advancing. No new
application object/code deployment, permission assignment or activation was
performed in preparing this checkpoint.

An isolated empty org is required to unblock the actual restore rehearsal. The
user has confirmed none is currently available. Restore over existing legacy
history is not authorized. G2-G8 remain blocked by these gate prerequisites;
they are not reported as completed implementation.
