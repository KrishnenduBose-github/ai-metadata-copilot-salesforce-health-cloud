# Packed staging implementation evidence

Target: metadata-copilot-new, Developer Edition, Org 00Daj00001E9TBuEAN.
Historical checkpoint: 7 November 2026, before the user's subsequent fresh-refresh
approval. No subagents were used. This checkpoint covered code deployment paused
and read-only planning. The user later approved one refresh, which published;
see [live refresh evidence](../packed-live-refresh-2026-11-07/README.md) for current
status, the UI correction and remaining demo limits.

## Implemented change

One deep staging module packs complete receipts eight per Work page and packs
distinct observations across each source page. Capture retains fenced ownership,
complete paging/recount, independently verified native identities, immutable
source proofs and atomic publication. It binds the admitted source inventory,
definitions and catalog to the read-only capacity plan. Public identity/schema
remain evidence-v2; the capture rule is evidence-v2-packed-work-v1. Published
reader DTOs and UI are unchanged. See [ADR](../../adr/0004-pack-source-receipts-and-pin-capacity-plans.md).

## Validation

| Requirement | Status | Evidence and limit |
| --- | --- | --- |
| Final code deployment | PASS | 0Afaj00000qiHK9CAM, five Apex components, RunLocalTests, 148 tests, zero errors |
| LWC regressions | PASS | 29 tests in three existing suites; no LWC edits |
| Planner aggregation | PASS | Seven Node tests: exact bounds, overflow, full overlap, missing/duplicate sources, continuation budget, source/policy drift and scope membership |
| Packed writer and publication fixtures | PASS | Native Apex tests include short pages, duplicate receipts, oversized/malformed payloads, owner packing/idempotence, outsider denial, planner admission, 200-source recount and negative publication proofs |
| Original protected history | PASS | 900 records in the four originally nonempty sets retain counts and ID/LastModifiedDate digests |
| Final native source planner | PASS | All 282 sources across 36 batches; 306 identities, 3,986 distinct observations and 1,215 incoming index entries including ambiguous candidate edges; zero DML |
| Native admission with unchanged reserve | PASS | 272 admitted rows / 544 KB estimated, 1024 KB reserve; native counter 3 MB used / 5 MB maximum; admission true |
| Successful live packed capture/publication | OPEN | No fresh refresh authorized or started; previous Incomplete runs retained |
| Live Search/Impact against packed publication | OPEN | No current published generation |
| Snapshot comparison capacity | OPEN | Separate protected Snapshot Lifecycle footprint; no migration or cleanup included |
| Production release resources | OPEN | Backup/restore, real security personas, concurrency, complete browser/accessibility validation and release sign-offs are not established by these tests |

The Apex deployment tests use isolated test records and mocks. They do not prove
real environment concurrency, security personas, complete worker performance or
native measured storage consumption. The native planner exercises real source
retrieval, normalization and observation modeling but performs no capture writes.

## Complete capacity result

[Plan](plan.json) counts 252 rows plus 20 extra rows, including all transient/final
overlap: 37 source pages, four owner pages, 49 observation Work pages, 119 final
Item/ObjectCatalog parts, 16 name parts, 16 incoming parts, three scope/exception
parts, two source-verification parts, four verification/policy allowance rows and
Run/Generation. The 272-row admission is below the 400-row ceiling; the
continuation bound is 28,217 characters, below 30,000. Exactly two sources retain
approved Unknown exclusions. Identity and definition roots bind the final
deployed source window; any later metadata deployment requires replanning.

The original plan artifact is preserved as admitted. Its `relationships` field
was a misleading name for all incoming index entries, including ambiguity. The
live audit found 662 relationships (10 Structural and 652 TextMatch) plus 553
ambiguous candidate edges. The planner reporting fix now separates these counts;
packing, admitted rows, scope roots and the installed policy are unchanged.

The native storage service admits this 544 KB estimate with the unchanged
1024 KB reserve. This reduces the estimated allocation from 1796 KB by 1252 KB
(about 70%); it does not report reclaimed or measured Salesforce storage.
The native counters remain coarse and may lag. Actual complete-capture footprint
and governor behavior remain OPEN until a live refresh succeeds.

The final read-only check found three Runs, three Generations and 571 retained
Parts, no active Run or current/previous Generation, zero reserved KB and pause enabled.
The existing policy version/digest remain unchanged. API use was 6520 / 15000 at
that checkpoint. A local proposed policy preserves all existing scope/exception
fields, sets maxStagingRows to 270 (plus Run/Generation = 272) and embeds the
complete plan. It has not been applied. Snapshot-pair storage is excluded; with
282 sources the unchanged snapshot path estimates 566 rows / 1132 KB for two
fresh snapshots, before findings and assessments. That separate admission is OPEN.

[Validation](validation.json) retains deployment, capacity, protected-history,
planner resource maxima and source hashes. Raw source bodies and raw planner
logs are not exported into these artifacts.

## Review and changed files

Manual review covered standards and specification compliance; no independent
agent review is claimed. The review checked the single capture path, existing
public contracts, administrator/current-org scope, page digest fencing, exact
exception partition, deterministic indexes, complete source verification and
preservation of historical/protected records. No unresolved local defect was
identified; the unverified behaviors above remain OPEN.

Application changes: MetadataEvidenceCapture.cls, MetadataEvidenceReader.cls,
MetadataEvidenceStaging.cls and its metadata descriptor. Test changes:
MetadataEvidenceLifecycleTest.cls, MetadataEvidenceStagingTest.cls and its
descriptor. Tooling changes: scripts/plan-packed-evidence.apex,
scripts/plan-packed-evidence.mjs, scripts/lib/packed-evidence-plan.mjs and its
tests. Documentation changes: ADR 0004, the approved proposal, this evidence,
implementation progress and the demo runbook. No schema, permissions or LWC
components changed. Unrelated graphify-out/ remains untouched.

## Authorization boundary at this checkpoint (subsequently approved)

After the final plan and native admission pass, present the exact measured
allocation and ask to apply its packed policy, unpause and start one fresh
refresh. The original failed-refresh guardrail requires fresh manual restart
authorization. Do not retry automatically. A failed bound leaves publication
unavailable and retains its Run/Generation; previous verified generations remain
protected. The existing Control policy stays unchanged until that authorization.
