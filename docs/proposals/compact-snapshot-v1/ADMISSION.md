# Snapshot storage admission

Status: Developer Edition disabled pilot deployment PASS. Snapshot activation remains OPEN. See the verification receipt follow-up for the current Evidence restart status.

The Deploy workspace previews the same storage and capture policy checks that
Snapshot Lifecycle re-evaluates under the shared Evidence Control lock. The
workspace reports a blocker and gives administrators a read-only availability
check. Existing verified comparisons stay available when capture is blocked.

An authorized administrator records a current-org data storage reading with
`MetadataStorageBudget.recordMeasuredFloor`. Keep the supporting reading, Org ID
and measurement time in the rollout record. Supply a reliable KB-level reading
or documented conservative upper bound. A rounded MB display alone is
insufficient. The Apex operation checks the native limit, rejects active capture
owners, rounds upward to the storage field's precision and preserves the higher
of the new floor and prior accounting. It relies on the administrator to
validate the reading's source.

The unused reading is tracked in `Snapshot_Storage_Measured_At__c` on Evidence
Control. Direct record edits cannot set or clear it. The transaction that creates
the Run, reserves its remaining capacity and queues the first job consumes it.
Rejection, rollback and joining an existing Run do not spend another reading.
A committed start consumes it even if the Run subsequently fails. For a stalled
owner, use the authorized emergency stop to release ownership, obtain a new
reading and explicitly restart. Ordinary budget charges do not attest to storage.

## Candidate inventory

- Snapshot Lifecycle, Storage Budget, Evidence Guard, Deploy workspace Apex
  state and LWC now implement or present the admission check.
- One additive DateTime field is included in the [restricted deployment
  manifest](../../../manifest/compact-snapshot-disabled-pilot.xml) and
  [schema inventory](schema.json). No new permission grants are required for
  the internal field.
- Apex lifecycle tests exercise the workspace, capture, restart and administrator
  interfaces. LWC tests cover recovery guidance and existing comparisons while
  capture is blocked. The local schema checker and generator account for all
  80 additive fields.

## Validation

| Check | Result |
| --- | --- |
| Apex red regression | Confirmed in `0Afaj00000qpcIDCAY`. An enabled workspace incorrectly reported ready without a reading. |
| LWC red regression | Confirmed. The failed-capture view did not show the new-reading prerequisite or disable restart. |
| Final restricted Salesforce check-only | **PASS** in `0Afaj00000qpdJ7CAI`. 120 metadata components, 175 of 175 Apex tests passed, zero component errors, 85.87% reported coverage. |
| LWC, grammar and XML | **PASS**. All 35 LWC tests, 98 Apex and trigger files parsed, 406 XML files well-formed. |
| Live readback after check-only validation | Evidence stayed enabled, unpaused and idle with the same published generation. The three Snapshot objects were absent at that point. |
| Live measurement, independent-session concurrency and actual failure injection | **OPEN**. The rolled-back Apex tests verify application behavior in test transactions. They do not establish these live results. |

The focused green run `0Afaj00000qpcbZCAQ` passed all nine selected tests.
Salesforce rejected that partial suite for package coverage. The first full
attempt `0Afaj00000qpVIMCA2` found two test-source syntax errors, corrected in
the final successful check. The [validation record](local-validation.json)
lists the exact manifest digest and changed files.

## Disabled pilot deployment

On 8 November 2026, the user authorized pausing Evidence refresh and deploying
the disabled package to `metadata-copilot-new` (`00Daj00001E9TBuEAN`). The local
source and manifest hashes matched the validated candidate before deployment.
The guarded pause verified no active Evidence Run and preserved generation
`a0Caj00002wCA1aEAG`. Salesforce deployment `0Afaj00000qpfHhCAI` succeeded with
120 components and 175 of 175 Apex tests. This was an actual deployment.

Post-deployment read-only checks passed:

- Search returned eight references and Impact returned nine nodes and eight
  edges for `Metadata_Item__c.Api_Name__c` against the same paused generation.
  Impact completeness remains false.
- There were zero Snapshot Control, Run and Part rows, zero assignments of the
  two Snapshot permission sets, no unused storage reading and no Evidence
  reservation. Deploy returned `SNAPSHOT_RESTRICTED` for the current operator
  without the Snapshot viewer assignment.
- All 900 legacy rows, four Evidence Runs and Generations, and 571 older
  Evidence Parts matched the baseline counts. The smoke test performed zero
  DML. Its initial direct probe of the protected reading field was rejected by
  Apex and was replaced by the existing budget read operation without adding
  any permission grant.
- The native data meter reported 3 MB used of 5 MB. This remains a coarse
  measurement for the activation gate.

The authorized deployment left Evidence refresh paused. Snapshot activation,
assignment, capture, cleanup and scheduling remain separate.

## Evidence refresh preflight

The post-deployment planner completed 47 read-only batches covering all 372
sources (85 Apex classes, one Flow and 286 custom fields). The two approved
owner exceptions remained the only exclusions. All batches performed zero DML.

| Gate | Result |
| --- | --- |
| Complete read-only source plan | **PASS**. 399 projected identities, 5,350 observations and 718 relationships. |
| Native Evidence capacity check | **PASS on the native meter**. 330 staging rows estimated at 660 KB with the unchanged 1,024 KB reserve, zero outstanding reservation and 3 MB reported used of 5 MB. This does not certify precise usage or Snapshot capacity. |
| Evidence verification state | **FAIL**. The plan forecasts 31,701 characters against the guarded 30,000-character limit. |
| Evidence restart | **BLOCKED**. The prior policy remains installed and no new Run was started. |

The planner and native preflight read the same installed policy digest. A
refresh must preserve all part key and payload digest checks. The next
engineering step is to validate a compact representation for those verification
receipts within the existing limit, then repeat the full preflight. Snapshot
activation and production release gates are independent.

The [compact verification receipt follow-up](../../evidence/evidence-verification-receipts.md)
is deployed. The new post-deployment preflight passes the verification
budget. Evidence refresh remains paused pending sufficient API quota and
separate restart authorization.

## Remaining live gates

1. Recheck Evidence API headroom and plan freshness. Separately authorize
   installing the plan and running a fresh Evidence refresh after those
   checks pass.
2. Verify the Named Credential principal, the two Snapshot exception pins and
   the real administrator and viewer grants before activation.
3. Verify the complete demo forecast using current storage, both writers'
   reservations, protected history, the next capture, retained failure exposure
   and saved comparison costs. Data already present in the measured total is
   counted once. The reserve remains at least 1 MB or 10%, or the greater
   configured amount. The compact 96-row capture bound remains an estimate of
   192 KB until live storage is measured.
4. After separate activation and capture authorization, record one reading for
   the baseline. Wait for verified publication. Remeasure and confirm capacity
   before separately authorizing the current snapshot. Stop at either admission
   failure. Keep the approved Goal and Metric exceptions visible as Unknown,
   with operational readiness unscored.
5. Verify independent-session reservation races, live capture/recovery, real
   permissions, runtime limits and browser accessibility. Keep isolated
   backup/restore and production sign-offs OPEN.
