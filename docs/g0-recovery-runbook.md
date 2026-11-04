# G0 recovery and gate-closure runbook

Checkpoint: 4 November 2026. G0 OPEN; G1 OPEN. This runbook is prepared for
review. No backup, restore, permission assignment or deployment has occurred.

## Current facts and blockers

| Requirement | Evidence / blocker | Responsible role |
| --- | --- | --- |
| Source identity | main at 85223c8 before this checkpoint | Engineering |
| Target identity | metadata-copilot-new; 00Daj00001E9TBuEAN; Developer Edition, IsSandbox=false, rechecked read-only | Salesforce administrator |
| Backup field visibility | Metadata_Item__c exposes nine standard fields and zero custom fields; complete export blocked | Salesforce administrator / data owner |
| Permission remedy | Review-only backup-reader set covers the exact 90 deployed project fields on 11 objects; check-only accepted | Administrator / security reviewer |
| Isolated restore destination | User confirms none is available; restore rehearsal blocked | Administrator / recovery owner |
| Protected-history behavior | Existing source safety patch tested previously; deployment and full Snapshot Lifecycle evidence remain OPEN | Snapshot Lifecycle owner / QA |
| UX, effective roles and sign-offs | Recorded historical investigation does not certify these requirements | Product / security / QA |

Role names identify responsibilities, not completed owner assignments or approvals.
The older connected org is not an approved restore target. Never restore over
the current org's legacy records to satisfy this gate.

## Controlled sequence

1. Review the exact [backup-reader access change](proposals/g0-backup-reader/REVIEW.md).
   Obtain explicit authorization for its deployment and assignment to the named
   current administrator. Grant no additional rights to work around denied reads.
   Recheck the authoritative Org ID before any permitted change.
2. Following that authorization, deploy only the backup-reader package and assign
   it to the approved identity. Re-describe all 11 objects and reconcile every
   deployed field with the approved manifest. Stop on extra/missing fields or
   access restrictions. Verify effective record access independently; object
   read permission alone does not prove that all records are visible.
3. Agree the backup owner, encrypted destination outside the Git checkout,
   authorized readers and retention window before exporting data. Preserve the
   deployed schema and relevant configuration alongside the source commit.
   Do not export credential tokens or secret values. Do not log source bodies,
   prompts or record payloads into this chat or tracked reports.
4. Export every accessible field and page from the 11 project data objects in the
   manifest, preserving IDs, natural/external keys, lookup IDs, snapshot keys,
   stored definitions, checksums, saved findings and assessment content. Record
   export query/field manifests, source Org ID, capture window, per-object counts
   and SHA-256 file digests. Reconcile counts and IDs with an independently
   authorized inventory. Report recycle-bin/deleted-row coverage explicitly;
   never describe an active-row export as recovery of all deleted history.
5. Establish a stable backup window. Re-read modification markers and membership
   after export; if data changed, record the inconsistency and repeat under an
   approved quiescent window. A matching total alone is insufficient. Unknown
   legacy assessment links remain preserved and unresolved, never guessed.
6. Provision and explicitly approve an isolated test org. Prove its authoritative
   ID differs from both the source and every unapproved connected org. Confirm
   the destination has no project records or protected history, sufficient
   capacity, and compatible schema/automation. No existing destination is
   implicitly approved by this runbook.
7. With authorization for writes to that isolated org, rehearse restoration.
   Preserve all fields and create an explicit old-ID/new-ID mapping. Restore
   parents before dependent rows, remap lookup references, and preserve text
   snapshot keys. Use the destination describe to distinguish restorable fields
   from formulas and other read-only values; retain those values for comparison
   rather than attempting to write them. Never silently strip rejected fields.
   Reconcile per-record field values, IDs/keys, counts, checksums,
   links and saved assessment conclusions. Document unsupported audit fields and
   any non-restorable values. A material discrepancy keeps G0 OPEN.
8. Attach actual restore logs and reconciliation results. A backup file, dry-run,
   source-code test or synthetic round trip cannot substitute for this step.
   Retain the source untouched and revoke the temporary backup-reader assignment
   after the approved window. No cleanup or retention deletion is authorized.
9. Close the other G0 requirements: deployed cleanup and capture-path inventory,
   authorized safety remediation, Snapshot baseline/reference protection tests,
   storage-pressure rejection, role review, caller/UX baseline and required owner
   sign-offs. Then request G0 approval. Complete exact G1 schema/security/storage
   validation and obtain G1 approval before starting G2.

## Stop conditions and evidence

Stop on wrong Org ID, denied fields, incomplete record visibility, unstable
export membership, failed persistence, insufficient capacity, unknown reference
mapping or protected-history risk. Record the failed check and keep G0 OPEN.

Keep only sanitized manifests, counts, validation IDs and reconciliation status
in the repository. Keep actual backups in the agreed restricted location.
G0 closure must link the real backup and restore evidence, permission review,
protected-retention results, baseline regression results and product,
administrator, Snapshot Lifecycle and QA/release approvals.

After G0 and G1 pass, execute G2-G8 in the user's approved plan order. At each
gate provide changed-file inventory, tests, risks and status; stop for approval
before advancing. Include the final G0/G1 evidence in the G8 completion report.
