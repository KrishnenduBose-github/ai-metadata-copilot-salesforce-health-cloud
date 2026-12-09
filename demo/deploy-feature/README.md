# Deploy feature demo fixtures

These metadata packages are local demo artifacts. Use the official Snapshot
Lifecycle to capture deployed states; do not insert Snapshot records directly.
Each capture requires a fresh Setup → Storage Usage reading recorded through
`MetadataStorageBudget.recordMeasuredFloor` as described in
`docs/proposals/compact-snapshot-v1/ADMISSION.md`.

## Existing v1 pair

`baseline.zip` has `DemoReleaseGate.minimumApprovalCount()` return `10`.
`current.zip` changes it to `25` and adds `DemoReleaseAudit`. This pair
shows one changed component and one added component.

## Richer v2 pair

The API 66.0 packages are under `v2/v2-baseline/` and `v2/v2-candidate/`.
Both include the self-contained `DemoReleaseDemoTest` class, and deployments
run that class with `RunSpecifiedTests`.

The baseline sets:

- `DemoReleaseGate.minimumApprovalCount()` to `10`
- `DemoReleaseScoringService.riskMultiplier()` to `2`
- `DemoReleaseLegacyAdapter.legacyCode()` to `V1_LEGACY`
- `DemoReleaseNotificationHelper.channelName()` to `ReleaseOps`

The candidate changes the gate, scoring service, and test class; adds
`DemoReleaseAudit` and `DemoReleaseChecklistValidator`; and removes
`DemoReleaseLegacyAdapter` through `destructiveChangesPost.xml`. The
notification helper stays unchanged. The baseline's post-deploy destructive
change removes the existing v1 `DemoReleaseAudit`, so it appears as added in
the candidate snapshot.

Expected observed preview: 2 added, 3 changed, and 1 removed. The changed set
includes the test class. Readiness remains blocked and coverage remains
Unknown because the approved snapshot exceptions and metadata access
restrictions do not prove complete coverage or deployment safety.

Flow is intentionally omitted. The lifecycle captures Flow and the current
principal can inspect it, but Flow version is part of snapshot identity; an
updated Flow would compare as an addition and a removal rather than a changed
component.

## Capture sequence

1. Deploy `v2/v2-baseline/` to `metadata-copilot-new`, using the package's
   post-deploy deletion of `DemoReleaseAudit` and run
   `DemoReleaseDemoTest`.
2. Record the provided fresh storage reading and capture
   `Demo Release Baseline v2` through `DeploymentWorkspaceService`.
3. Wait for verified publication, then stop for a new Setup → Storage Usage
   reading before starting the candidate capture.
4. After that fresh reading is recorded, deploy `v2/v2-candidate/`, run
   `DemoReleaseDemoTest`, and capture `Demo Release Candidate v2`.
5. Use the 0-DML Deploy Compare preview to review the accessible observed
   changes alongside its partial-coverage warning.
