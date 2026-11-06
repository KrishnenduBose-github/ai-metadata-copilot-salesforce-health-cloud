# Guided Metadata Navigator interface

Implemented locally on 6 November 2026. Salesforce deployment is a separate gate.
No subagents were used. Existing documentation generation remains unchanged and
is deliberately outside the UI.

The user later approved deployment to metadata-copilot-new. Source commit
72154a2 deployed successfully with 128 passing Apex tests; see
[deployment evidence](evidence/ui-redesign/deployment.json). The validation record
below preserves the pre-deployment review state. Live browser/accessibility and
evidence activation gates remain OPEN.

## User journeys

The full workspace opens on Home, with six task cards and the existing Search,
Impact, Security, Deploy, Optimize and Admin navigation values. Cards only
navigate. Opening a screen does not run analyses, capture snapshots or refresh
metadata. Deploy state loads lazily and coalesces duplicate navigation reads.

Search and Impact default to metadata selection. Users choose an object, then a
captured custom field, or select object usage. Manual API-name entry and natural
language remain available. The smaller Navigator supports selection and manual
entry. Object display labels use the current authorized schema; field labels and
identity membership come from the published catalog. Qualified names distinguish
otherwise identical labels and are the values used for analysis.

Search can hand its completed target to Impact without running it. A later edited
draft cannot replace the handed-off target. Selected actions validate both the
identity key and generation in the server request before calling existing domain
services. Expired selections are cleared and their catalog is reread, without an
automatic analysis retry. Drafts remain in component memory; no local/session
storage or persistent recent-history feature is added.

Filters, graph settings and explanatory help use disclosures. Results retain
signed cursor pagination and add explicit Load more buttons. Desktop tables and
mobile disclosure cards share the returned records. Confidence is shown separately
from impact level, and empty/restricted/unavailable results never certify absence
of usage or safety. Unknown diagnostics remain Unknown, including failed health
requests. Refresh is separated from read-only status checks and remains a guarded
administrator action. Snapshot capture/compare remains explicit and protected.

## API and authorization

The new catalog entrypoint is
`MetadataNavigatorController.getMetadataTargets(kind, objectApiName, queryText, expectedGenerationId, cursor, pageSize)`.
It delegates through MetadataUsageEvidence to the shared Reader. MetadataTargetPage
and MetadataTargetOption are top-level whitelist DTOs for the LWC boundary.

The response contains status/message, generation ID, paused state, last-verified
time, options and next cursor. Options contain only key, kind, label, qualified
name and owner name. Status is Available, Restricted, Unavailable,
GenerationChanged or InvalidRequest. No raw source IDs, payloads, continuation,
worker tokens or hidden totals are returned.

Only Object and CustomField targets are supported. Field lookup requires a
selected object; Apex and Flow remain source filters and graph targets, not
invented object proxies. Query text is limited to 80 characters, default page
size is 20 and maximum is 50. Typing is debounced by 300 ms. Sorting uses qualified
name plus identity key. Signed cursors bind purpose, Org, user, generation,
filters and visible membership. Current CRUD/FLS and native field-ID checks run
before projection; a changed/recreated field is not silently reused.

Selection uses only a compatible published current generation and the existing
viewer intent, effective Setup visibility and visible current-Org Control. Paused
compatible catalog reads remain possible. Missing publication returns an explicit
unavailable state, with no legacy catalog fallback. No new capture path, object,
field, permission assignment, browser cache or Salesforce data row is introduced
by browsing. The two new DTO Apex definitions would themselves become inventory
after a future deployment; capacity must still be rechecked before activation.

New selected-action entrypoints use primitive inputs and JSON strings of the
existing projected response DTOs:

- MetadataNavigatorController.searchSelectedMetadata: query text/type plus expected
  generation and identity key.
- AiMetadataCopilotController.searchMetadataSelected: the same selection plus the
  existing source/usage filters.
- AiMetadataCopilotController.analyzeImpactSelected: the validated selection.

The small metadataSelectionWire module decodes these responses and rejects
malformed results without rendering raw payloads. This avoids introducing new
inner-class RPC inputs/outputs while preserving every existing public signature.
Salesforce documents that [inner Apex classes are not supported as direct LWC
parameters or return types](https://developer.salesforce.com/docs/platform/lwc/guide/apex-expose-method.html).
Older endpoints retain their existing contracts; their live Lightning/LWS behavior
still requires browser validation. Selected analyses preserve existing optional,
authorized persistence behavior; only catalog browsing is asserted read-only.

## Verification and gates

Exact final test IDs, working-file hashes and inventory are recorded in
`evidence/ui-redesign/validation.json`. Tests cover the public catalog/selected
action boundaries and the components' public events, including cursor replay,
FLS/native-ID denial, generation change, paused reads, no catalog DML, stale UI
responses, keyboard submission, target handoff and lazy navigation.

The local preview compiles the actual production LWC JS/HTML/CSS with simulated
Lightning controls and Apex services. Its banner explicitly identifies this.
It produces Home/Search desktop, Search mobile and basic Navigator desktop images;
the local browser check records errors, overflow and keyboard task activation.
It is not a live Salesforce, Lightning Web Security or screen-reader assessment.

Regenerate with the existing project dependencies and an optional Playwright
runtime (Microsoft Edge installed):

```powershell
node scripts/ui-preview.mjs <runtime-node_modules-containing-playwright>
```

Without the runtime argument it writes `.sf/ui-preview/preview.html`. The harness
has no Salesforce connection and never runs real operations. It adds no project
package dependencies or production assets.

The current org's Goal/Metric strict-scope blocker is unchanged. Deployment,
activation, a fresh evidence run, real Lightning keyboard/accessibility checks,
the broader security-persona/concurrency matrix, measured capacity and release
sign-offs remain separate gates. Backup/restore remains deferred to Phase 2.

## Review record

The implementing agent reviewed standards and specification conformance against
base commit 111205d. No subagents or independent reviewers were used. The review
covered authorization before catalog projection, cursor isolation, generation
pinning, public-contract preservation, asynchronous response fences, explicit
operation triggers, confidence wording and protected lifecycle boundaries.
It identified the new inner-class transport risk; the final implementation uses
top-level catalog DTOs and primitive selected-action RPCs. No remaining blocking
defect was identified in the local review. That conclusion does not close the
live environment and accessibility gates listed above.
