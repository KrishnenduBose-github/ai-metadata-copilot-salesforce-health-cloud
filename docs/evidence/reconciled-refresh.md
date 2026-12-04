# One authorized refresh after measured reconciliation - 11 November 2026

## Scope and preflight

The user approved installing the fresh plan, clearing pause and starting exactly
one manual Evidence refresh after final preflight. No subagents, code deployment,
permission assignments, Snapshot activation or unrelated cleanup are included.
No automatic retry is authorized after a failed refresh.

Final read-only preflight passed with zero DML: all 381 source summaries matched
the complete plan's inventory root; three kind counts matched; writer format,
scope/policy and current published generation matched. The 342-row / 684 KB
forecast and 22,188-character verification estimate passed their bounds. Native
storage was 2 MB / 5 MB, the reconciled ledger 3,076 KB, reserve 1,024 KB and
API requests remaining 11,044. Audit rows remained two; legacy and durable
history were preserved. Source hashes matched the validated deployed package.
Receipt: [reconciled-refresh-preflight.json](reconciled-refresh-preflight.json).

One transaction installed the exact reviewed plan, set
`pilot-2026-11-11-reconciled-capacity-v2`, cleared pause and queued Run
`a0Faj00000QyFwTEAV`, with staging Generation `a0Caj00002yra6oEAA`.
The previous published generation `a0Caj00002wCA1aEAG` remains selected until
complete verification and atomic publication. The new Control policy sets
maxStagingRows=340 plus the two admitted Run/Generation headers, for 342 total
estimated rows. The existing owner exceptions remain exactly the approved
Goal.OrigGoalId__c and Metric.OrigMetricId__c, with explicit Unknown coverage.
Receipt: [reconciled-refresh-start.json](reconciled-refresh-start.json).

## Monitoring

The run-bound monitor checks publication ownership, durable status, current job
errors, storage, reservations and API headroom. Monitor transactions assert zero
DML; samples are in
[reconciled-refresh-status.jsonl](reconciled-refresh-status.jsonl).
The watcher only permits failure-triggered safe pause; it cannot restart,
install another policy, delete data or publish evidence itself. Monitoring
transport failures can retry read-only checks; mutation outcomes cannot retry
automatically. The start operation has a local duplicate-attempt marker.

The refresh completed all stages and published successfully at 07:35:44 UTC
(13:05:44 IST), 25 minutes 46 seconds after starting. Run and Generation status
are Published. Current is `a0Caj00002yra6oEAA`; previous is protected generation
`a0Caj00002wCA1aEAG`. Pause is false, active ownership null and reservations zero.

All 188 final persisted Parts passed verification before atomic publication.
The normal publication transaction removed only its own 128 temporary Work
Parts. The previous generation's 156 live Parts remain, all four older
Incomplete headers remain, and the legacy 900 rows and two reconciliation
audit rows were preserved. There are now six durable Runs and Generations.
No failed-generation cleanup or second refresh occurred in this procedure.

The new verified generation has 409 identities, 5,873 observations, 779 directed
relationships and an ambiguity count of 1,724. Relationship counts include
their recorded confidence/evidence kinds and do not imply all are structural
or complete. Both approved field exceptions and dynamic/unsupported referrer
coverage remain Unknown; unused and deletion-safe claims remain unavailable.

The writer inserted 316 Parts cumulatively, plus two Run/Generation headers:
318 estimated rows / 636 KB in the existing accounting model, below 342 rows /
684 KB admitted. These are model costs, not precise measured Salesforce billing.
Highest sampled native storage was 3 MB / 5 MB; it returned to 2 MB after
publication. The accounting high-water floor is 3,712 KB, with the 1,024 KB reserve
unchanged. Monitoring samples do not establish a continuous physical-byte peak.

## Final read-only validation

- PASS: healthy Published evidence, not paused, no active Run, zero reservation.
- PASS: all 381 source counts and published planned inventory/definition/catalog
  roots bind to the exact reviewed plan and capture rule.
- PASS: selected field search returns eight verified references from the new
  generation; target selection and pagination return five plus three unique hits.
- PASS: using a cursor for a different target scope returns Unavailable with no
  results or continuation; it cannot leak the first target's results.
- PASS: Impact returns nine nodes/eight edges and complete=false.
- PASS: both exact owner-exception lookups and unused-candidate lookup return
  CoverageUnknown, preserving truthful unknown coverage.
- PASS: legacy counts 189 Items / 521 Usage / 189 Component Versions / one
  Snapshot; six Runs/Generations; previous Parts and publication retained.
- PASS: all verification transactions assert zero DML; no post-publication writes.

Receipts: [publication](reconciled-refresh-publication.json),
[selected reader and cursor checks](reconciled-refresh-reader-check.json),
[health/capacity readiness](reconciled-refresh-readiness.json),
[published roots](reconciled-refresh-roots.json).

## Remaining limits

The one authorized refresh and publication are complete. Another refresh
currently fails numeric storage admission: `3,712 + 684 + 1,024 = 5,420 KB`,
exceeding the 5,120 KB limit by 300 KB under the retained high-water policy.
The final readiness check also reported 5,666 API requests available, below the
6,000-request start threshold used by this controlled procedure. No second run
was started, no reserve was lowered and no protected generation was removed.
Current verified Search/Impact results remain available, and small optional
writes pass the existing admission guard. Repeated refresh capacity requires a
separate review; this success does not authorize further ledger reductions.

No application files changed and no unit/LWC tests were rerun for these data
operations; the deployed package's 189-test check-only validation is unchanged.
Existing UI/browser/persona, concurrency, exact storage billing, backup/restore
and production release gates are not established by this single refresh.
