# Metadata Copilot manager demo

Current status, 7 November 2026: NOT ready for the complete demo. The approved
exceptions and native custom-metadata field binding are deployed with 138 passing
Apex tests and 29 passing LWC tests. All 280 sources passed live read-only
normalization preflight. Security and Optimization actions passed in the live
browser. The one authorized fresh capture became Incomplete on the subsequently
fixed custom-metadata naming mismatch; nothing was published. Refresh is paused.
The final capacity check now rejects the configured staging allocation:
3 MB reported used + 1796 KB estimated staging + 1024 KB reserve exceeds 5 MB.
Search/Impact end-to-end and snapshot comparison remain OPEN. A storage solution
and new manual restart authorization are required before another fresh capture.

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
6. Deploy: capture a clearly labelled demo baseline, then Capture current +
   compare only if native storage admission permits both. With no intervening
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
