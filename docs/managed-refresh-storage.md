# Managed refresh in the 5 MB org

Managed storage is opt-in through `Metadata_Evidence_Control__c.Refresh_Storage_Enabled__c`.
The default is false. Deploying the package does not delete data, enable the
policy, resume capture or start a refresh. Existing manual capture stays compatible.

## Retention and availability

When enabled, the current published generation remains selected during cleanup,
planning, measurement and capture. Publication atomically selects the replacement.
There is no unconditional rollback generation. Saved-result references retain their
generations, and current or referenced payloads cannot be cleaned. The previous
pointer is cleared when managed preparation starts; referenced generations remain
protected independently of that pointer.

Preparation deletes eligible Incomplete and superseded Published payloads in
batches of 25, rechecking under the shared org lock. A retirement timestamp fences
new references and makes old cursors return `EVIDENCE_HISTORY_RETIRED` before the
first deletion. Terminal Run and Generation records remain. Failed capture does
not start another capture. Cleanup is also attempted after terminal capture;
failures surface as maintenance warnings without undoing publication.

## Preparation lifecycle

`refreshMetadataIndex` and `MetadataUsageEvidence.requestRefresh` join an existing
request or enter Cleanup, Planning, WaitingForStorage and finally Capture.
`RunStatus` adds `preparing`, `preparationStage`, `preparationMessage`, `nextCheckAt`,
`availableKb` and `requiredKb`; existing fields are unchanged. Preparation is stored
on the Control, while bounded planner state is carried between Batch Apex jobs.
Batch continuations avoid Developer Edition Queueable chain depth restrictions.

The UI polls status, disables duplicate starts, supports explicit cancellation
before capture and keeps metadata reads available. It retries failed status reads
at most three times; polling never creates work. Current reads do not depend on
the preparation outcome. Optional application persistence and Snapshot admission
are blocked during preparation, with existing unsaved-result messages preserved.

The collector used by both the local CLI planner and managed preparation is
`MetadataRefreshPlannerSource`. `MetadataRefreshPlan` aggregates opaque lengths and
digests without retaining source bodies. Existing identity, coverage, exception,
packing, receipt, row-cap and source-root checks remain. The administrator's
`maxItems` ceiling cannot be broadened automatically. At least 6,000 native API
requests must remain at every planning batch; the original capture checks still
apply. Changes during capture reject publication.

Deletion takes no immediate storage credit. If admission fails, two identical
native readings at least 15 minutes apart must match an unchanged protected-state
and generated-inventory digest. The floor includes 1,024 KB measurement headroom
and 4 KB for audit rows, in addition to the unchanged admission reserve of at
least 1,024 KB. Proofs are append-only and single use. Inventory or measurement
changes fail preparation; a new manual request obtains a new observation.
Preparation expires after 60 minutes and never automatically retries capture.
The native meter can still lag; these policies do not guarantee physical-byte
capacity, and Salesforce storage DML failures remain authoritative.

## One-time legacy retirement

The export covers all legacy Items, Usage, Component Versions and legacy Snapshot
headers, excluding compact snapshots. Raw exports live in ignored
`.metadata-archives/`, outside Salesforce data storage. Each page includes complete
field values, original IDs, relationship values and a SHA-256 over its exact UTF-8
payload. The archive also records target org and per-object counts.

Use an explicitly selected org and its verified 18-character ID:

```powershell
node scripts/retire-legacy-metadata.mjs export --target-org ALIAS --expected-org ORG_ID
node scripts/retire-legacy-metadata.mjs inspect --target-org ALIAS --expected-org ORG_ID --archive ARCHIVE_PATH
```

Review the inventory and retain the archive securely. Pause Evidence and ensure
Evidence and Snapshot workers are idle before retiring records. The exact archive
digest is mandatory:

```powershell
node scripts/retire-legacy-metadata.mjs retire --target-org ALIAS --expected-org ORG_ID --archive ARCHIVE_PATH --archive-sha256 REVIEWED_DIGEST
```

All pages and the complete inventory are checked again before the first delete.
Each deletion batch checks its archived content under lock. Usage is removed
before Items; Component Versions before legacy Snapshot headers. Existing lookup
dependencies reject retirement rather than breaking saved results. Unrelated and
compact snapshot data are excluded. The narrow trigger exception permits only
the reviewed IDs; direct deletes and edits remain blocked.

The tool records submissions and confirmed results in a local JSONL receipt. A
transport failure does not retry deletion. Inspect its recorded IDs and actual
org state before recovery; re-export remaining records for subsequent batches.
The archive inspection command verifies contents, not restoration into the app.

Documentation uses authorized identities in the verified catalog whenever Evidence
is configured. It reports unresolved or ambiguous selections explicitly, preserves
Unknown relationship coverage and pins the generation for saved documentation.
Legacy documentation remains available only in unconfigured legacy mode. Retired
legacy snapshots disappear from available snapshot selection; no compact baseline
or saved referenced generation is implicitly substituted or removed.

## Validation and activation

Validate `manifest/managed-refresh-storage.xml` with RunLocalTests before deployment.
Run the Node archive/planner tests and the LWC suite. The synthetic static resource
`ManagedRefreshPlannerFixture` binds the Apex packing calculation to the JavaScript
planner across partial ranges, eight-source groups and character boundaries.

After deployment, retire the reviewed legacy inventory, enable managed storage,
resume Evidence and request one refresh. Monitor preparation separately from
capture and verify the current generation, Search and Impact before and after
publication. Confirm unreferenced payload cleanup and unchanged reserve. Validate
three consecutive cycles when the native API budget permits; stop if the
6,000-request gate or storage admission rejects a cycle. Do not lower either
reserve or silently claim live repeated-refresh validation from unit tests.

Persistent referenced history, retained small Run/Generation/audit rows, growing
source inventory or unrelated org data can still exhaust 5 MB. The expected
behavior is a clear failed preparation with current results preserved.

## Live rollout - 19 November 2026

Managed refresh is enabled in `metadata-copilot-new`. The verified local archive
contains all 900 retired legacy records; its SHA-256 is
`56cf8ffca75b2e8a44d864e77b6b2904977d445caf9abff7543444102a7a7427`.
Archive payloads use Base64 on the debug-log transport to preserve exact UTF-8
bytes, including XML-sensitive source text. Optional `SF_SDK_ENTRYPOINT` can point
to the installed Salesforce CLI entry point to reuse its authenticated SDK session.

Two stable readings reconciled the ledger to 2,052 KB with the reserve unchanged.
Run `a0Faj00000RIdjJEAT` published generation `a0Caj000033UhifEAC` at
13:32:56 UTC / 19:02:56 IST. It contains 420 indexed identities and 886
relationships. Search returned eight verified references; Impact returned nine
nodes and eight edges with complete=false. Both checks performed zero DML.

Automatic eligibility cleanup completed. All remaining older payloads are pinned
by saved results: 156 Parts with two references and 188 Parts with one reference.
The current generation has 202 Parts. No protected payload was removed.
Native storage reports 1 MB / 5 MB; the final ledger is 2,740 KB, reserve 1,024 KB,
with no active capture or preparation. A second full live cycle was not started:
2,131 API requests remained against the 6,000-request planning gate.

Final validation passed 219 Apex tests, 39 LWC tests and 19 local archive/planner
tests. Native runtime verification also exposed and fixed 15/18-character job-ID
comparison and cron timestamp precision. Evidence is recorded in
[evidence/managed-refresh-storage-validation.json](evidence/managed-refresh-storage-validation.json).
