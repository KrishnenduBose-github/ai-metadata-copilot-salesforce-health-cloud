# Metadata Usage Evidence implementation progress

Updated: 4 November 2026. Target: metadata-copilot-new,
Org ID 00Daj00001E9TBuEAN. No subagents are used.

## Current checkpoint

The latest user request starts local G1/G2 implementation while retaining the
unresolved gate and deployment boundaries. New source is not deployed, and no
gate approval or activation is inferred. The shared Tooling client now validates
pages and continuation routes, adds a bounded one-page operation, and redacts
raw HTTP/callout failures. MetadataEvidenceSource supplies org-verified,
resumable summary pages and one-definition reads for the three initial kinds.
It performs no DML and is not connected to a viewer or refresh entrypoint.

The missing-continuation regression first failed against the original client.
Nineteen focused tests subsequently passed. The full check-only regression
0Afaj00000qLmgQCAS passed all 75 tests (the previous 56 plus 19 new tests), with
zero component errors or test failures and no coverage warnings. Read-only
API 61.0 probes verified summary-query and single-definition feasibility for
53 Apex classes, one Flow and 135 CustomFields. These are not real multi-page
or structural relationship-coverage proofs.

G1 local schema checks passed for five objects / 71 fields, key settings,
restricted lookups and disabled/paused defaults. Exact schema sign-off, actual
storage charges and security validation remain OPEN. G2 remains PARTIAL pending
durable work, Field-owner resolution, cross-page identity verification and real
multi-page testing. G3-G8 are not implemented. See
[retrieval contract](evidence-retrieval-contract.md) and
[validation evidence](evidence/evidence-retrieval-validation.json).

Changed-file inventory for local retrieval: MetadataToolingApiClient.cls;
MetadataEvidenceSource.cls and metadata; MetadataEvidenceRetrievalTest.cls and
metadata; MetadataEvidenceSourceTest.cls and metadata; retrieval contract,
sanitized validation JSON and this progress ledger. No schema XML, LWC, existing
controller, legacy record, permission assignment or active capture path changed.

Manual standards/spec review against 985a086 found no remaining blocking
findings within this retrieval foundation. It specifically checked the public
client contract, safe error handling, bounded memory, cursor ownership boundary
and the distinction between enumerating pages and verifying evidence. The
original G1 and G2 acceptance requirements remain partially unimplemented, as
listed above; this review does not mark either gate passed. No subagent or
independent reviewer was used. Changed production-class coverage in the final
check-only run is 98.85% for MetadataToolingApiClient and 97.52% for
MetadataEvidenceSource. A subsequent read-only query confirmed zero new evidence
source/test classes retained in the target org.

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
