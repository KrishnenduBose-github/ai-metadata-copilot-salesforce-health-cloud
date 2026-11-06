# Unavailable field owners: decision proposal

Historical proposal: Path B was explicitly approved on 6 November 2026 for the
two exact fields and one validated fresh refresh. See
[the accepted decision](../adr/0003-bound-two-unavailable-owner-exceptions.md).
The following text records the proposal before that approval.

Original status: DRAFT for G1 scope/coverage review. Not approved or implemented. This
document is a proposal, not authorization to change scope, restart, or clean up.
Parked: the user selected investigation under the unchanged strict scope on
4 November 2026. Do not implement Path B without a new explicit design approval.

## Observed blocker

The one authorized fresh refresh, a0Faj00000Qkr0jEAB, enumerated all 276 sources
(69 ApexClass, one Flow, 206 CustomField), then stopped in NORMALIZE with
EVIDENCE_FIELD_OWNER_UNRESOLVED. Run/Generation are Incomplete; ownership and
reservation were released, Current remains null, and an explicit safe pause
was applied. The batch finished; its zero platform errors do not establish a
successful evidence capture. Its 283 Part rows remain protected staging history.

Custom-object TableEnumOrId references have 18 characters, while the actual
EntityDefinition.DurableId is 15 characters. The direct canonical lookup fix
preserves authoritative EntityDefinition resolution, namespaces, Org/principal
validation, and exact cardinality checks. It does not add an owner-name fallback.

After normalization, 26 of 28 distinct owners resolve. These two definitions
remain readable by exact CustomField ID but have no EntityDefinition returned
by either DurableId or QualifiedApiName, including standard REST v61 and
Tooling v61/v68 probes:

| FullName | TableEnumOrId | DeveloperName |
| --- | --- | --- |
| Goal.OrigGoalId__c | Goal | OrigGoalId |
| Metric.OrigMetricId__c | Metric | OrigMetricId |

The cause of their owner visibility/availability is not established. Do not
describe them as deleted, obsolete, safe to remove, or necessarily inaccessible
to every Salesforce principal. No field was deleted or changed.

## Path A: keep the approved strict scope

Keep refresh/publication paused and investigate the org's actual object
availability, feature/license configuration and authorized metadata visibility.
Use read-only checks first; any permission/feature changes require a separately
reviewed action. Resolve all owners through authoritative EntityDefinition before
another manually approved refresh. This preserves the approved architecture.

## Path B: review an explicit versioned coverage exception

This requires G1 design approval before implementation; it changes the approved
capture scope. It is not permission to skip arbitrary missing owners.

The proposed exception is limited to the two exact current-org field records
above. A reviewed policy would pin each source ID, FullName, owner reference and
reason; a changed/recreated field, additional missing owner or mismatched receipt
would stop capture. All Tooling pages would still be retrieved. Raw inventory
receipts, definition fingerprints and immutable coverage entries would account
for the two exceptions without constructing canonical owner/field identities.

Recount and revalidation would independently prove the complete enumerated set
and its explicit partition into included sources and the two approved exceptions.
The manifest would seal both partitions. Declared scope/policy version and reader
compatibility checks would change together. No partially verified generation
would publish under the old scope. Existing incomplete Runs/Generations/Parts,
legacy history and all snapshot baselines/assessments would remain protected.

Search/Impact requests for an excluded target would return explicit unavailable
or unsupported coverage, never empty verified usage. Relevant coverage would
remain Unknown; no unused, absence, impact-complete or deletion-safe claim would
be enabled. Optimization would retain its existing negative-claim prohibition.

Before approving implementation, review the exact policy/coverage representation,
storage forecast with retained failures, authorization, reader DTO/UI behavior,
migration and rollback plan. Acceptance must include scope tampering, an added or
recreated excluded field, extra missing owners, missing/altered exclusion receipts,
all-page recount, immutable publication and safe paused reads. These behaviors
are proposals and are currently untested. A new live refresh requires separate
manual authorization after implementation/validation.

## Capacity and release limits

Native DataStorageMB reports maximum 5 and remaining 3 after this failed run,
versus remaining 4 before capture. Those coarse counters do not establish exact
per-row billing. At the admission model's assumed 2 KB/row, the 283 retained Parts
alone reserve an estimated 566 KB of durable storage; this is an estimate, not a
measured Salesforce charge. Recalculate peak staging and protected generations
before another run. No history cleanup is authorized or proposed.

Backup/restore remains deferred to Phase 2. Browser/accessibility, the broader
real-persona/concurrency/fault matrix, full successful capture and production
sign-offs remain OPEN. This proposal does not close those gates.
