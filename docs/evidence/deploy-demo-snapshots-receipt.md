# Demo Snapshot Deployment Receipt

Date: 2026-12-07
Target org: `metadata-copilot-new` (`00Daj00001E9TBuEAN`)
Evidence generation protected throughout: `a0Caj000039xm0IEAQ`, `Paused__c=false`, no active Evidence run

## Deployments

- Validated Step A package deployment: job `0Afaj00000u9RQYCA2` succeeded. Tracked code commit: `bd12071451711bca3fc13cb7b8343e39c82ccaa5`.
- Partial-coverage comparison validation: check-only job `0Afaj00000uASlyCAG` succeeded with 234/234 Apex tests and zero component errors. Live quick deploy job `0Afaj00000uBjSzCAK` succeeded with 8/8 components and zero component errors.
- Baseline archive deployment: job `0Afaj00000u9h0fCAA` succeeded with zero component errors.
- Release candidate archive deployment: job `0Afaj00000u9s7NCAQ` succeeded with zero component or test errors. It created `DemoReleaseAudit`, changed `DemoReleaseGate`, and reported no deleted components. The archive's root `package.xml` required `--single-package`.
- Snapshot Control: `a0Gaj00000cggxpEAA` (enabled with the approved 1,024 KB reserve and Goal/Metric exception pins).

## Storage Reading

The user-provided Setup → Storage Usage reading showed a 5.0 MB limit, 1.5 MB used (30%), and per-object table entries totaling 1,526 KB when calculated from the displayed record counts at 2 KB per row. The 546-row Metadata Evidence Parts entry accounts for 1,092 KB of that sum. To stay above both the table total and the rounded headline, `MetadataStorageBudget.recordMeasuredFloor(1536)` recorded a conservative 1,536 KB floor at `2026-12-07T11:22:33Z`. The ledger preserved its higher existing high-water accounting. Capture #2 consumed this single-use reading.

## Captures

| Label | Run ID | Snapshot ID | Status | Parts | Components |
| --- | --- | --- | --- | ---: | ---: |
| Demo baseline | `a0Iaj00000PaiTxEAJ` | `a06aj00000iMjRlAAK` | Completed, verified | 25 | 393 |
| Demo release candidate | `a0Iaj00000PaljZEAR` | `a06aj00000iMj6oAAC` | Completed, verified | 25 | 394 |

## Comparison

`AiMetadataCopilotController.compareSnapshotsPreview` ran for the two published snapshots and used 0 DML. Exact response: `comparisonReady=false`, `comparisonStatus=Restricted`, `coverageStatus=Restricted`, `coverageComplete=false`, `readinessStatus=ReadinessBlocked`, `blockerCodes=[SNAPSHOT_RESTRICTED_COVERAGE]`, `assessmentSaved=false`, counts `addedCount=null`, `changedCount=null`, `removedCount=null`, and empty `findings`, `rollbackChecklist`, and `testChecklist`.

A read-only diagnostic of the release-candidate snapshot found 394 included items, of which the active principal could inspect 325; 69 custom-field items were withheld by `MetadataEvidenceAuthorization.canInspect`. Its coverage manifest also contains the two approved Goal/Metric exclusions. The live snapshots therefore include an access restriction in addition to the approved exclusions, so the requested approved-exclusions-only scenario was not met. The restricted safeguard withheld the diff. This receipt does not claim a 1 changed / 1 added / 0 removed result or an assessed readiness result.

The archive deployment itself reported one created class (`DemoReleaseAudit`), one changed class (`DemoReleaseGate`), and no deletions. Those deployment results do not substitute for the restricted snapshot comparison.

## Read-Only Smoke Checks

| Surface | Result | DML |
| --- | --- | ---: |
| Impact | Preview returned with Unknown coverage, an incomplete dependency graph, rollback steps, and regression guidance. | 0 |
| Security | Preview returned 44 findings; no audit was saved. Field-permission evidence is not a compliance certification. | 0 |
| Optimize | Preview returned 94 findings with no persistence warnings; unused candidates remained Unknown. | 0 |
| Deploy Compare | Restricted as described above; no assessment or findings were saved. | 0 |
| AI Insights | `available=true` with model `gemini-3.5-flash-lite`. | 0 |
| Evidence control | `Current_Generation__c=a0Caj000039xm0IEAQ`; `Paused__c=false`; no Evidence refresh was triggered. | 0 |

`sf org list limits` reported `DataStorageMB` max 5 MB, remaining 4 MB. The nine pre-existing Evidence Run records remained unchanged. No existing records were deleted. The requested `demo/` directory and `docs/project-walkthrough-for-manager.md` were left untracked.
