# Authorized fresh refresh: findings and evidence

Target: metadata-copilot-new / 00Daj00001E9TBuEAN. Date: 4 November 2026.
User authorization: one fresh manual refresh after corrected deployed-code checks.
That authorization was consumed by Run a0Faj00000Qkr0jEAB. No subagents were used.

## Results

| Check | Status | Evidence and limits |
| --- | --- | --- |
| Authorized fresh admission | PASS | One new Run, separate from a0Faj00000Qkq33EAB; prior failed history retained |
| Enumeration | PASS | 69 ApexClass, one Flow, 206 CustomField, all 1/1/2 pages |
| Full refresh | FAIL | NORMALIZE stopped with EVIDENCE_FIELD_OWNER_UNRESOLVED; no generation published |
| Native worker fencing | PASS observed | Worker executed normalization after prior job-ID correction; full chain remains unproven |
| Failure containment | PASS | Run/Generation Incomplete, active owner null, reservation zero, Current null, subsequent explicit pause |
| Batch completion | PASS job termination only | 276 work items processed, zero platform errors; remaining stale items stop after failure; not evidence success |
| Custom-object owner lookup | PASS correction | Native 18-character TableEnumOrId / 15-character DurableId confirmed; red 0Afaj00000qNiQbCAK, green 0Afaj00000qNivFCAS |
| Candidate validation | PASS | 123 Apex tests, zero test/component errors |
| Corrective deployment | PASS | 0Afaj00000qNBGACA4, checkOnly=false, zero component errors |
| Deployed-code tests | PASS | 707aj00001PsBcd: 126 CLI-reported passing entries, zero failures |
| Real deployed owner probe | PASS expected capability result | Named Credential Source enumerates both field pages and queries all 28 owners; 26 resolve, exactly Goal/Metric unresolved; zero DML |
| Complete owner coverage | OPEN / publication blocked | Goal.OrigGoalId__c and Metric.OrigMetricId__c definitions readable, authoritative EntityDefinition owners unavailable |
| Retention | PASS containment only | Both incomplete Runs/Generations and 283 staged Parts retained; no cleanup or second retry |
| Storage readiness | OPEN | DataStorageMB max 5 / remaining 3, versus remaining 4 before capture; coarse counters do not prove per-row billing or peak capacity |
| Successful published caller / UI validation | OPEN | No current verified generation; no fallback to legacy history |
| Recovery / broad security-persona / concurrency / accessibility / G9 | OPEN | No new evidence closing these gates; recovery environment deferred to Phase 2 |

All failures remain visible and protected. A paused reader without a published
generation cannot produce verified results. No unused, no-usage, impact-complete
or deletion-safe conclusion is enabled by the observed enumeration.

## Confirmed defects and missing evidence

The source lookup in MetadataEvidenceSource.readFieldOwner previously compared
an 18-character custom-object reference to EntityDefinition's 15-character text
DurableId. It now queries the canonical 15-character custom-object ID and still
requires exactly one authoritative row. Native names and namespaces are retained;
there is no inferred-name or unavailable-owner fallback. The public Source seam's
regression covers both ID forms and verifies that a missing owner still fails.

The missing Goal and Metric owners are a separate capability/visibility blocker.
Their two field FullNames are confirmed through individual Tooling v61 definition
reads. No EntityDefinition is returned by DurableId/QualifiedApiName in Tooling
v61, standard REST v61, or Tooling v68. Cause (feature/license/visibility or other
platform condition) is unverified. The exact field that first triggered the run
failure was not independently identified; the shared failure code alone cannot
establish that attribution.

The read-only deployed probe repeats owner resolution through the same pinned
Org/principal Named Credential client used by capture. It asserts 206 enumerated
fields, 28 distinct owner references, 26 unique resolved identities, exactly the
two unavailable owners, zero DML and no additional Run. This is real capability
evidence, not a mocked successful capture or a permission bypass.

Direct anonymous/API attempts to query Continuation__c are restricted by field
access. Monitoring uses permitted status fields; no private-field grants or raw
source/payload/continuation/token exports were added to bypass this boundary.

## Next decision

The user chose to keep the approved strict scope and investigate org visibility.
The [draft two-field coverage exception](../proposals/evidence-owner-coverage-exception.md)
is parked and unapproved. The [visibility investigation](goal-metric-visibility-investigation.md)
records additional read-only checks and a support case draft. There is no
permission/license change, scope exclusion, API-version fallback or new refresh.

The exact source/test hashes, changed-file inventory, final history verification
and sanitized results are in phase1-fresh-refresh.json. Prior deployment evidence
is historical and is not a claim that the current refresh succeeded.
