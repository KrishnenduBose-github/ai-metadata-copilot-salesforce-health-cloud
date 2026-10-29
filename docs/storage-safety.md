# Storage safety prerequisite patch

## Scope and authorization

This patch implements the storage-safety prerequisites authorized in chat. It is
not the G1 Evidence Generation schema or the G2-G9 evidence rollout. No schema,
permission assignments, UI layout, or navigation changes are included. Existing
public Apex entrypoints remain callable.

The approved decision log requires legacy Metadata_Item__c and Metadata_Usage__c
records to remain read-only, unverified history. Accordingly, all legacy capture
entrypoints now refuse writes. Refresh returns Incomplete with an explanation;
it does not create a verified generation or a durable Evidence Run. Those remain
blocked on G1 approval. Search and Impact expose historical observations with
unverified coverage warnings. Impact graphs cannot claim completeness, and the
unused-candidate scanner is unavailable without verified coverage. Other
Optimization scans continue to return their findings and extraction caveats.

## Measured baseline

Read-only inspection on 29 October 2026 targeted alias metadata-copilot-new,
Org ID 00Daj00001E9TBuEAN (Developer Edition, not a sandbox). The CLI default
points to another org; validation must always name the target explicitly.

| Measurement | Reported value |
| --- | ---: |
| Data storage maximum | 5 MB |
| Data storage remaining | 4 MB |
| Metadata_Item__c | 189 |
| Metadata_Usage__c | 521 |
| Metadata_Snapshot__c | 1 |
| Metadata_Component_Version__c | 189 |
| Findings, assessments, audit runs, documentation | 0 |

These are point-in-time observations, not storage guarantees. Platform storage
measurements can lag and are expressed in MB. Eight inspected deployed class
bodies matched commit aa531963333e6a239f1e9a6371b3fbc8d9f85afe.

## Storage behavior

- Cleanup entrypoints and the manual cleanup script cannot delete any records.
  Existing malformed legacy records are preserved as well.
- Capacity comes from Apex OrgLimits DataStorageMB, not a threshold on a subset
  of project rows. Missing or invalid capacity fails closed.
- The conservative initial admission estimate is 2 KB per new record, retaining
  the greater of 1 MB or 10% of total capacity. This is a configurable-in-source
  safety default, not an approved G1 operating budget or measured row charge.
- A transaction tracks its admitted allocations so repeated saves do not each
  consume the same local headroom. This is not a cross-transaction reservation;
  concurrent activity can still exhaust storage. DML failure remains authoritative.
- Optimization and documentation use deterministic content fingerprints for new
  saves. Identical results reuse visible records instead of creating timestamped
  duplicates. Existing timestamp-keyed history is neither rewritten nor deleted.
- Optimization save failures are checked individually and exposed through an
  additive persistenceWarnings response field and the existing explanation.
- Impact reuses an unchanged result but creates a new assessment when its content
  changes. It never recycles unrelated assessments or edits historical results.
- Snapshot capture budgets the header and every component version. Missing or
  duplicate identities are rejected. Headers and versions insert atomically;
  failed version DML rolls back the header. Capture keys include random entropy
  so a later capture cannot overwrite a prior snapshot with the same label.
- No full definitions, extra observations, or generation rows are introduced by
  this prerequisite patch. Smaller text fields alone are not claimed as savings.

## Compatibility and intentional safety changes

The two existing controllers and LWCs remain. Their layouts, styles and imports
are unchanged. Old result fields remain present; the new persistenceWarnings
field is additive. Legacy refresh/index/usage public methods report that capture
is paused rather than fetching or mutating records. Tests that formerly required
legacy mutation now assert this approved safety behavior.

No control action is enabled by this patch. A viewer/admin permission design and
the actual source-excerpt access policy must be reviewed at G1/G6 before future
capture activation. The observed field-visibility problem is not bypassed by
granting broad permissions.

## Gate status and remaining risks

| Requirement | Status |
| --- | --- |
| Remove automatic and manual destructive cleanup | Implemented; validation results recorded below |
| Freeze legacy writes and avoid false refresh success | Implemented; validation results recorded below |
| Avoid redundant identical new result saves | Implemented; validation results recorded below |
| Atomic snapshot persistence under component DML failure | Implemented; validation results recorded below |
| Backup and tested restoration | OPEN |
| Complete Snapshot Lifecycle architecture and protections | OPEN |
| Viewer/admin and CRUD/FLS/sharing matrix | OPEN |
| Exact additive Evidence Generation schema and cost | OPEN; not implemented |
| Durable runs, fencing, verified publication and safe verified reads | OPEN; not implemented |
| G0/G1 approval | OPEN |
| G8 activation / G9 production authorization | NOT AUTHORIZED |

The Snapshot Lifecycle specification and canonical glossary were subsequently
supplied and imported, and the approved publication policy is now recorded in
an ADR. See [current implementation progress](implementation-progress.md).
A 5 MB org cannot be assumed to accommodate
the approved evidence architecture. G1 must forecast legacy plus current,
previous, all referenced generations, a complete staging generation, diagnostics
and a safety buffer. Candidate layouts must preserve distinct observations and
query behavior; packing or sharing records is not implicitly approved.

No existing storage is reclaimed by this patch. Its benefit is prevention of
unnecessary future growth and protection against destructive storage recovery.

## Validation

Validation uses Salesforce check-only deployment against metadata-copilot-new.
Tests use isolated, rolled-back Salesforce test data. No app refresh or manual
cleanup is executed against live records. Production deployment and activation
are not part of this patch.

The first regression test reproduced deletion by cleanup in check-only job
0Afaj00000pdtLrCAI. After cleanup removal its behavior passed, but that isolated
validation did not meet class coverage; the complete suite is required.

Final check-only deployment **0Afaj00000peZphCAE** succeeded at
2026-10-29 15:28:40 UTC with RunLocalTests: **56 passed, 0 failed**, no component
errors and no coverage warnings. The existing controller suite contributes 38
tests; the new storage-safety suite contributes 18. Every changed production
class with executable lines has 90-100% coverage. Unchanged classes still have
coverage gaps; this is not certification of the whole application or G7.

The [sanitized validation record](evidence/storage-safety-validation.json)
contains the target, check-only flag, job ID, test counts and per-class coverage.
It contains no authentication tokens or raw source payloads.

All 190 Salesforce XML files parsed successfully. git diff --check passed.
No LWC files changed. Browser/accessibility/performance regression, full FLS and
sharing isolation, cross-transaction storage reservation, and independent gate
sign-offs remain OPEN. No live app refresh or cleanup was run.

## Manual code review

Reviewed against base commit aa531963333e6a239f1e9a6371b3fbc8d9f85afe and
the supplied architecture/decision log, without subagents.

- Standards: retained public method names, constructors and existing result
  fields, including IndexingResult.failedMetadataKeys. The only new serialized
  result field is OptimizationScanResponse.persistenceWarnings. No persistence
  adapter or new Salesforce object was introduced. New bulk save results are
  checked instead of ignored. Removed destructive cleanup and dead legacy-write
  algorithms; compatibility entrypoints give explicit paused/error results.
- Spec: the prerequisite patch preserves existing records, warns about legacy
  evidence, prevents unsupported unused/complete claims, and makes snapshot
  writes atomic. G1 physical schema, full Snapshot Lifecycle, role/FLS mapping,
  durable runs and verified publication are deliberately not implemented or
  represented as passing. This review is not independent product/security/QA
  sign-off.

## Changed-file inventory

- README.md and docs/storage-safety.md: behavior, defaults, gate and rollout notes.
- docs/evidence/storage-safety-validation.json: sanitized Salesforce validation.
- MetadataRetentionService.cls and scripts/cleanup-storage.apex: no deletion;
  measured capacity and transaction-local admission.
- MetadataExtractionOrchestrator.cls, MetadataIndexerService.cls and
  MetadataUsageAnalyzerService.cls: preserve interfaces and freeze legacy capture.
- AiAgentActionService.cls, AiMetadataCopilotModels.cls,
  MetadataDocumentationService.cls and MetadataImpactAnalysisService.cls:
  deduplication, persistence reporting and historical assessment preservation.
- DependencyGraphService.cls, MetadataHealthService.cls and
  UnusedMetadataScanner.cls: explicit historical/unknown coverage behavior.
- MetadataSnapshotService.cls: capacity, identity validation and atomic insertion.
- AiMetadataCopilotControllerTest.cls and new MetadataStorageSafetyTest.cls with
  its class metadata: compatibility and storage/protection regression tests.

## Platform references

- [Salesforce storage estimates](https://help.salesforce.com/s/articleView?id=000383664&language=en_US&type=1)
- [OrgLimits Apex reference](https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_class_System_OrgLimits.htm)
- [REST limits and measurement delay](https://developer.salesforce.com/docs/platform/api-rest/guide/resources-limits.html)

## Deployment and rollback

Review the source patch and passing validation first. Any deployment must name
metadata-copilot-new explicitly and receive the required gate approval. Do not
deploy to the CLI default org. No feature activation or permission assignment is
included. Do not roll back to destructive cleanup or mutable legacy capture;
forward-fix safety defects while keeping capture paused. Retain all existing
records and independently verified backups.
