# Demo Snapshot Deployment Receipt

Date: 2026-12-07
Follow-up verification: 2026-12-08
Target org: `metadata-copilot-new` (`00Daj00001E9TBuEAN`)
Evidence generation protected throughout: `a0Caj000039xm0IEAQ`, `Paused__c=false`, no active Evidence run

## Deployments

- Validated Step A package deployment: job `0Afaj00000u9RQYCA2` succeeded. Tracked code commit: `bd12071451711bca3fc13cb7b8343e39c82ccaa5`.
- Partial-coverage comparison validation: check-only job `0Afaj00000uASlyCAG` succeeded with 234/234 Apex tests and zero component errors. Live quick deploy job `0Afaj00000uBjSzCAK` succeeded with 8/8 components and zero component errors.
- Access-filtered Deploy Compare preview: check-only job `0Afaj00000uKd1nCAC` passed 235/235 Apex tests with zero component or test errors; live quick deploy job `0Afaj00000uLJ5rCAG` succeeded with 3/3 components and zero errors. `npm run test:lwc` passed all 4 suites (53/53 tests).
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

After the access-filtered preview deployment, `AiMetadataCopilotController.compareSnapshotsPreview` compared the two published snapshots with 0 DML. It returned the accessible observed diff while keeping readiness blocked: `comparisonReady=true`, `coverageStatus=Unknown`, `coverageComplete=false`, `readinessStatus=ReadinessBlocked`, `blockerCodes=[SNAPSHOT_RESTRICTED_COVERAGE,SNAPSHOT_ACCESS_RESTRICTED]`, and `assessmentSaved=false`.

The preview reported 1 observed change (`DemoReleaseGate`), 1 observed addition (`DemoReleaseAudit`), and 0 observed removals. It returned 2 observed findings, 6 advisory rollback checklist items, and 4 regression test recommendations. The access check filters items before diff, findings, rollback guidance, or test recommendations are built. The response keeps the access and partial-coverage warning neutral and does not disclose withheld identities or counts. It states that observed counts do not establish that there are no uncaptured or inaccessible changes and do not establish deployment safety.

The archive deployment itself reported one created class (`DemoReleaseAudit`), one changed class (`DemoReleaseGate`), and no deletions. These deployment results are separate from the observed, partial-coverage snapshot comparison.

## Read-Only Smoke Checks

| Surface | Result | DML |
| --- | --- | ---: |
| Impact | Preview returned with Unknown coverage, an incomplete dependency graph, rollback steps, and regression guidance. | 0 |
| Security | Preview returned 44 findings; no audit was saved. Field-permission evidence is not a compliance certification. | 0 |
| Optimize | Preview returned 94 findings with no persistence warnings; unused candidates remained Unknown. | 0 |
| Deploy Compare | 1 changed (`DemoReleaseGate`), 1 added (`DemoReleaseAudit`), 0 observed removed; ReadinessBlocked with restricted/Unknown coverage. | 0 |
| AI Insights | `available=true` with model `gemini-3.5-flash-lite`. | 0 |
| Evidence control | `Current_Generation__c=a0Caj000039xm0IEAQ`; `Paused__c=false`; no Evidence refresh was triggered. | 0 |

`sf org list limits` reported `DataStorageMB` max 5 MB, remaining 4 MB. The nine pre-existing Evidence Run records remained unchanged. No existing records were deleted. The requested `demo/` directory and `docs/project-walkthrough-for-manager.md` were left untracked.
