# G1 compact Evidence storage proposal

Status: proposed for exact schema and security review, not G1 approval or a
deployment instruction. The user selected the compact source-scoped direction
in chat. The five objects and 71 fields below remain unapproved physical schema.
All XML is outside force-app and every object is InDevelopment. Salesforce
check-only validation 0Afaj00000percFCAQ accepted the schema, two custom
permissions and two permission sets with no component errors and NoTestRun.
No Salesforce object was retained, no permission set was assigned, and no
application class has been changed for this proposal.

## Baseline and selected direction

The supplied glossary and five architecture/planning resources are now retained
in the repository. Their original historical approval/status wording is preserved.
User instructions authorize continued implementation work; source documents are
design evidence, not independent commands to grant permissions or activate code.

The target is metadata-copilot-new, Org ID 00Daj00001E9TBuEAN, Developer Edition.
It reports 5 MB data capacity and 4 MB remaining. The 189 existing Metadata Items
match the initial source cardinality: 53 Apex classes, one Flow and 135 Custom
Fields. These counts do not certify identity, coverage or persistence correctness.
Custom Fields have 23 distinct owner references; up to 23 additional Object
identities are budgeted to eliminate field-as-Object proxies. Owner resolution
and namespace behavior still require semantic validation.

The selected direction is compact source-scoped storage. The recommended physical
refinement groups frozen Field descriptors and their independent evidence in a
catalog for their actual owning Object, while Apex/Flow retain their own Item
Parts. This refinement is proposed, not yet approved. Every logical Item keeps
its own canonical identity; an Object is never represented by an arbitrary Field,
and a Field source is never replaced with its storage group's Object identity.
Overflow Parts preserve all entries. Bounded incoming and name indexes support
where-used, inbound Impact and discovery. The proposal does not store
an entire definition body in each generation, collapse observations into a score,
discard ambiguous alternatives, or promote legacy data into verified evidence.

## Exact physical proposal

The authoritative field list, types, lengths, precision, requiredness, lookup
targets, relationship names, defaults and uniqueness flags are in
[schema.json](schema.json). The generated Metadata API XML is in objects/ with
package.xml. Regenerate with node scripts/propose-evidence-schema.mjs.

| Object | Fields | Ownership and purpose |
| --- | ---: | --- |
| Metadata_Evidence_Control__c | 14 | Private; one unique Org ID, current/previous/active references, fence, activation, Evidence pause and capacity policy |
| Metadata_Evidence_Run__c | 19 | Private; durable mutable run, requester, retrieval principal reference, counters, continuation, heartbeat and safe diagnostics |
| Metadata_Evidence_Generation__c | 17 | Private; immutable published manifest, version, scope, capture window, verified counts and digests |
| Metadata_Evidence_Part__c | 15 | Master-detail to Generation; Item, ObjectCatalog, EvidenceOverflow, IncomingIndex, NameIndex, Coverage, Manifest or unverified Work content |
| Metadata_Evidence_Reference__c | 6 | Private; generation links from newly saved Impact assessments, Optimization findings and documentation |

Control starts Enabled=false and Paused=true. Timeout and operating-policy values
have no guessed production defaults; admission remains disabled until validated
policy is configured. Private objects require explicit Org access. No existing
index, usage, snapshot, version, assessment or finding record is rewritten.

Generation/run/control lookup references use Restrict rather than cascade.
Parts cascade only when their parent Generation is eligible for deletion.
DDL alone does not make content immutable: before-update/delete triggers and the
deep module must reject changes to published content and protected references.
Unapproved retention remains disabled. Direct Part deletion must be guarded too.

### Keys and captured identities

- All digest keys use lowercase SHA-256 hex, 64 characters, over versioned ordered
  JSON arrays. Unique external IDs index Run, Generation, Part and Reference keys.
  Full canonical material remains stored for collision/membership verification;
  digest equality alone never proves identity.
- Captured identity includes Org ID, Generation, kind, namespace and qualified
  name. Flow version is explicit in its qualified version identity and captured
  descriptors; an unversioned alias can remain ambiguous. Display labels are
  discovery aids only. This exact per-kind rule is part of G1 review.
- Item Parts freeze original identifying/display details. Rename, deletion and
  name reuse cannot update published Parts. Current-name resolution, if added,
  is a separate explicitly labeled lookup.
- Source_Key__c is a nonunique external ID for bounded source-scoped Part reads.
  Generation master-detail supplies the parent index. These are actual proposed
  platform indexes; no unverified custom composite index is claimed.
- Incoming buckets use the first canonical-target digest nibble. A query selects
  one Generation, IncomingIndex kind and bucket, then consumes its certified
  ordered Parts. Filtering within a bounded bucket never becomes a claim that a
  globally capped result was complete. All bucket Parts must be accounted for.
- Field lookup selects its owning Object catalog, then resolves the exact frozen
  Field identity. Incoming entries keep both the real source identity and its
  storage-group locator. Name indexes retain every plausible alias target;
  colliding labels never select the first target. These are private storage
  details behind the caller-facing interface.

### Payload and verification rules

- Payload__c is 65,536 characters; the proposed serializer ceiling is 60,000.
  Overflow preserves individual observations and ambiguity candidates, including
  relationship IDs, direction, classification, safe location and explanation.
  An unrepresentable entry makes the run Incomplete, never silently truncated.
- Relationships deduplicate by directed source/target/kind within a generation.
  Observations have separate deterministic fingerprints. Text repetition never
  upgrades confidence. Structural capability must be demonstrated per rule.
- Item/overflow and incoming index checksums, sequence continuity, exact identity
  membership and observation/relationship membership must all agree on read-back.
  The index may reference only entries in the same sealed generation.
- Coverage Parts separate source enumeration from relationship capability, with
  access/unsupported/failure reasons and processed/persisted counters. Unknown
  relevant referrer coverage suppresses unused/absence/completeness claims.
- Each response and cursor pins one generation and query scope. Cursor contents
  are validated against caller authorization and the pinned manifest; neither
  staged nor legacy data is a fallback for a missing compatible generation.
- Definition workers may write normalized Field Work Parts while staging, then
  consolidate them losslessly into ObjectCatalog Parts. No raw definition bodies
  are persisted. Compaction verifies exact identity and evidence membership before
  dropping only owned unverified scratch Parts. A generation with remaining Work
  Parts or incomplete compaction cannot publish. Peak capacity includes scratch.

## Evidence capability matrix

These are current probe results, not a coverage certificate for a generation.

| Source / relationship | Observed feasibility | Unresolved coverage / claim restriction |
| --- | --- | --- |
| ApexClass enumeration and body | 53 returned, done=true; all bodies readable | Pagination under larger inventory, namespace/rename identity and access changes untested |
| Apex references to Fields, Apex or Flow | Bodies available without the legacy 3,000-character cutoff | Parser/rule fixtures absent; text matches cannot be classified as structural proof |
| Flow enumeration and definition | One Flow; single-record FullName/Metadata retrieval succeeds | Version identity, nested constructs and each directed relationship rule need fixtures |
| CustomField enumeration and owner | 135 fields, 23 distinct owner references | Resolve both object IDs and native named owners; no field-as-Object proxy permitted |
| Field formulas / relationship targets | Definition retrieval and extraction not certified | Unsupported or inaccessible constructs remain unknown, never verified absence |
| Inbound relationships across all kinds | Proposed bounded incoming index only | Must enumerate and verify every relevant source/rule before completeness claims |
| Source consistency | LastModifiedDate readable for all three source kinds | Whole-run revalidation and drift rejection not implemented or tested |

Every future manifest must distinguish enumeration coverage from relationship
capability and record failures/unsupported cases per kind and rule. The successful
administrator probe does not establish access for a viewer or retrieval principal.

## Capacity review

The reproducible synthetic experiment is scripts/model-evidence-storage.mjs;
its results are in docs/evidence/evidence-capacity-model.json. Eighteen synthetic
scenarios round-trip all identities, relationships and observations, rebuild the
exact incoming sets, and preserve both candidates for an ambiguous discovery
label. An oversized entry is rejected. This is not an Apex or actual Salesforce
row-charge benchmark. Synthetic source distributions are not measured usage.

| Synthetic scenario | Separate rows | One row per Item | Object catalog refinement |
| --- | ---: | ---: | ---: |
| 212 Items, 521 relationships, one observation each | 10.143 MB | 4.154 MB | 3.363 MB |
| Same cardinality, ten observations each | 37.617 MB | 4.154 MB | 3.393 MB |
| Same cardinality, fifty observations each | 159.727 MB | 4.553 MB | 4.113 MB |
| Same cardinality, five extra referenced generations | 55.010 MB | 6.479 MB: reject | 4.369 MB |
| Same cardinality, ten extra referenced generations | 87.666 MB | 8.803 MB: reject | 5.375 MB: reject |
| 1,000 Items, 5,000 relationships, one observation each | 67.248 MB | 8.912 MB: reject | 5.168 MB: reject |
| Self-indexing: 308 Items, 1,000 relationships, five observations each | See JSON | 4.746 MB | 3.580 MB |
| Self-indexing plus 300 Snapshot rows and 206 scratch rows | See JSON | Above 5 MB: reject | 4.568 MB |

All table values include a 1 MB reserve. The calculation retains 900 legacy rows,
current + previous + full staging, run and control overhead, and assumes about
2 KB per row. The 212-Item fixture includes the 23 proposed owner identities.
Self-indexing adds the proposed 71 fields, five owner Objects and a budget of 20
new Apex classes/tests; that class count and 1,000 relationships are scenarios,
not measured implementation counts. The last row additionally budgets 300
protected Snapshot rows and 206 Field scratch rows (135 existing + 71 new fields).
Additional saved-reference rows, unrelated org data, sharing/index overhead,
failed staging, policy-retained history and Snapshot storage beyond that sample
are NOT included. Thus even 4.568 MB is a planning estimate, not an approved
operating budget or promise.
Storage charges, heap, CPU, selectivity and p95 latency need sandbox measurement.

Referencing old generations increases the protected floor without a fixed cap.
The 5 MB org must reject a new refresh when this floor and staging cannot fit.
It may not delete protected generations, legacy records or Snapshot history.

## Authorization proposal

No relevant Metadata/Evidence/Snapshot custom permission was found in the target.
The existing Copilot User set has incomplete custom-field visibility, so it cannot
be treated as a working authorization baseline or silently granted broad access.

Proposed permission names are View_Metadata_Evidence and
Metadata_Copilot_Administrator. The latter is shared with Snapshot Lifecycle.
The XML proposes AI_Metadata_Evidence_Viewer and AI_Metadata_Copilot_Admin
permission sets with explicit object, field, controller and custom-permission
grants. The existing AI_Metadata_Copilot_User set is unchanged. Neither new set
is deployed or assigned. Assignment must wait for Apex authorization enforcement.

The user selected existing effective Setup visibility as a viewer prerequisite,
recorded in ADR 0002. This is additional to viewer intent, source access and Org
scope; neither proposed set grants Setup visibility or Author Apex. Effective
permissions, including permission-set groups and muting, still need persona tests.

| Persona | Permitted behavior |
| --- | --- |
| Unauthorized user | Deny before exposing Org mappings, identifiers, counts or status |
| Authorized viewer | Read only approved Org/scope projections and permitted history; no controls or raw continuation/worker/diagnostic payloads |
| Designated metadata administrator | Request/join, inspect, pause and fresh restart, subject to sharing, activation, fencing, storage and source policy |
| Retrieval worker | Only admitted run writes under its pinned principal and current fence; no implicit exemption from pause or publication checks |

Published payload access requires explicit security review. A raw packed Part can
contain several targets with different visibility, so sharing a Generation alone
is not sufficient. Viewers must not get direct raw Payload__c access. Any internal
privileged payload read must retain authorized record scope and construct only a
source/target-permission-filtered DTO; this deliberate field-access design needs
security/data-owner approval and negative tests. Until that policy is proven,
the viewer result is Restricted, never a guessed empty result. Do not weaken FLS
or grant Author Apex merely to make viewer tests pass. Raw source bodies and
secret values are never persisted in these Parts.

Parent-reference creation is transactional with the new saved result, checks the
parent record's actual authorization and allowlisted kind, and locks the same Org
control used by publication/retention. Current, previous and every live referenced
generation remain protected. Legacy parents without reliable links are preserved
conservatively. Parent and Reference deletion rules require separate review.

## Bounded execution and isolation

The successful source probes used HTTP API 68.0; the proposal compiles Apex/schema
at API 66.0. The legacy client still uses HTTP 61.0. The implementation must pin
and verify one supported source version per run rather than silently upgrade it.

Prefer bounded Batch Apex definition/revalidation work, initially one source per
execute scope, to avoid assuming an unbounded Queueable chain in Developer Edition.
The retrieval seam enumerates every page, then fetches definitions in bounded
transactions with callouts before DML. This is a proposal, not a validated runtime
budget. Source fingerprints and timestamps are re-read before publication; any
drift, missing item, lost access or unverifiable consistency ends Incomplete.

One Evidence Run is active per Org. Publication locks Control, rechecks epoch,
worker ownership, pause, rule compatibility, storage and verification receipts,
and changes the current/previous references in one transaction. Stale workers
cannot write after fencing. Failed runs retain sanitized operational history;
restart is authorized, manual and fresh. Transaction-local capacity estimation
is not presented as an org-wide storage reservation. Shared capacity behavior
with Snapshot Lifecycle must be proved before concurrent capture is allowed.

Snapshot Capture Runs keep their exact separate states: Queued, Capturing,
Persisting, Verifying, Completed, Incomplete. Evidence stages and Published state
must not be substituted. Snapshot normal pause drains admitted work; Evidence
pause blocks publication. Shared administrator permission does not merge either
lifecycle, retention owner or baseline eligibility.

## Migration, rollback and approval boundary

The user confirmed that no isolated empty restore org is available. Consequently
the required restore rehearsal is blocked and G0 remains OPEN. The current org
and the other connected org are not approved restore targets. A check-only
deployment or synthetic round-trip test cannot substitute for that rehearsal.

1. Finish G0 baseline, permission review and recoverable backup/restore proof;
   deploy the existing safety prerequisite only after its required approval.
2. Approve this exact G1 schema, permission/payload policy and storage assumptions
   before generating application object metadata or implementing G2-G5 against it.
3. Add schema and implementation disabled, without migrating legacy rows or
   importing legacy relationships into verified evidence. Preserve old interfaces.
4. Validate retrieval, identity, staged writes, independent read-back, source
   consistency, failures and fencing before caller cutover. Ordinary evidence
   reads block without a compatible published generation.
5. Rehearse source rollback as safe pause, retain all new data/schema and verified
   history, and forward-fix. Never return to unverified readiness/capture.

G0 and G1 remain OPEN. Server-side schema compatibility passed check-only with
NoTestRun; this is not completed role/FLS verification, performance proof, actual
row-charge measurement or signed cost approval. See the sanitized record in
docs/evidence/evidence-schema-validation.json. G2-G8 implementation/activation and
G9 production approval cannot be inferred from selecting the compact direction.

Platform sources: [storage estimates](https://help.salesforce.com/s/articleView?id=000383664&language=en_US&type=1),
[Batch Apex](https://trailhead.salesforce.com/content/learn/modules/asynchronous_apex/async_apex_batch),
[async processing](https://architect.salesforce.com/docs/architect/fundamentals/guide/async-fundamentals),
[Named Credentials](https://developer.salesforce.com/docs/platform/named-credentials/guide/get-started.html).
