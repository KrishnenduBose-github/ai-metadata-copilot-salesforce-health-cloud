# Metadata Copilot manager demo

See the [8 November disabled pilot rollout](proposals/compact-snapshot-v1/ADMISSION.md) for current refresh and snapshot status. The notes below record the 7 November demo baseline.

Current status, 7 November 2026: NOT ready for the complete demo. The one newly
authorized packed refresh published successfully at 12:13:59 IST: 306 identities,
3986 observations, 662 relationships and 553 ambiguous candidate index edges.
Native backend Search pagination/isolation and a read-only Impact graph pass.
The workspace tab, Unknown picklist and scoped graph corrections are deployed;
the final deployment passed 149 Apex tests. All 30 LWC and eight planner tests
pass. The native browser flow passes Search selection, eight references, Impact
handoff, graph details and mobile cards with zero browser errors/alerts. Security
and Optimization previously passed in the live browser.

The smaller post-fix policy is installed after a fresh complete read-only plan.
Refresh is unpaused and idle; the same last-verified generation serves compatible
Search/Impact. No second refresh was started. A new refresh requires an explicit
operator action and must pass source-window/capacity checks. Its 272-row
allocation estimates 544 KB, including headroom, with the unchanged 1024 KB reserve
(3 MB reported used / 5 MB limit). Protected history and failed runs remain.
Snapshot-pair admission FAILS: 566 estimated rows / 1132 KB do not fit safely.
Do not capture a demo baseline until the complete comparison budget is resolved.
See [live evidence](evidence/packed-live-refresh-2026-11-07/README.md). Record counts
are measured; KB figures are estimates rather than measured storage billing.

Target: metadata-copilot-new, Developer Edition. The user approved the exact
Goal/Metric coverage exception and one validated fresh refresh on 6 November
2026. Demo readiness is recorded separately from production release readiness.
Do not represent an active or failed refresh as published evidence.

## Demonstration sequence

1. Open Metadata Copilot and show Home. Explain that opening a task only navigates;
   scans and captures require an explicit action. Show last-verified time and any
   coverage limitations.
2. Search: choose the Metadata Item object and its API Name field
   (`Metadata_Item__c.Api_Name__c`), then Search. Inspect source type, relationship
   rule and evidence confidence. Use Load more references when available.
3. Use Explore impact for this target, then Analyze. Inspect a graph node and
   incoming/outgoing evidence. Text matches remain provisional; the graph cannot
   certify impact completeness or deletion safety.
4. Security: enter `Contact.Testing_Field_2__c`, then Audit. This scope produced a
   grounded finding in the live browser before the fresh evidence capture. Read
   the permission artifact and recommendation. The audit is not a compliance
   certification, and an empty result is not proof of safety.
5. Optimize: Run Scan and inspect findings/recommendations and persistence
   warnings. Unused candidates remain unavailable while relevant coverage is
   Unknown; do not present them as verified unused metadata.
6. Deploy: show the capacity limitation. Do not capture a baseline in the current
   org: complete snapshot-pair admission is false. After a separately approved
   storage solution, capture a clearly labelled demo baseline, then Capture
   current + compare only if native admission permits both. With no intervening
   metadata changes, no deltas are expected. The comparison score applies to the
   selected snapshot comparison; it is not production approval or rollback proof.
7. Admin: show the durable refresh history, publication status and coverage
   exception. Use the status icon for a read-only update. Do not start another
   refresh during the demo without checking its capacity and operator intent.

## Coverage and operational limits

Goal.OrigGoalId__c and Metric.OrigMetricId__c remain untouched and explicitly
excluded with Unknown coverage. Every inventory page remains required. Changed
or recreated exceptions and any additional unresolved owner stop publication.
Protected history, previous failures, baselines and assessments are retained.

The org has a 5 MB data-storage limit. Existing admission keeps at least 1 MB
reserved. If capture or comparison is blocked by safe headroom, stop that action;
do not delete protected data or reduce the reserve to force a demo.

Production sign-offs, recovery rehearsal, broader real-persona/concurrency and
assistive-technology validation remain separate open gates. Documentation
generation remains in the codebase and outside the redesigned UI.
