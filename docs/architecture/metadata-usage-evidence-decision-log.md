Metadata Usage Evidence — Pre-Implementation Decision Log

Status: Design decision record for planning; no code implementation authorized.
Related plan: metadata-usage-evidence-implementation-plan.md
Date opened: 29 October 2026

This document records user-approved decisions about how to execute the already approved Metadata Usage Evidence architecture. It does not override the 17 architectural decisions, the domain glossary, or the separately approved Snapshot Lifecycle design. New decisions are added as they are agreed.

Decision 1 — Additive, versioned evidence storage

Status: Accepted by user.

Decision: Introduce additive, versioned evidence storage to represent Evidence Runs, Evidence Generations, Coverage, relationships, and observations. Preserve current Metadata_Item__c and Metadata_Usage__c records as read-only, unverified legacy history. Do not silently promote legacy text matches into confirmed evidence, delete them to make room, or use them as a fallback for a verified current generation.

Reasoning / trade-off: Compared with modifying existing index/usage rows in place, the additive approach reduces the risk of losing historical results, allows a coherent publication cutover, and supports reversibility. It can consume additional Salesforce storage and require schema migration and access controls.

Conditions not yet satisfied: Exact Salesforce object/field design, field lengths, indexes, record/relationship counts, storage budget, safe migration/rollback mechanics, and security permissions must be validated and separately approved before code changes. This decision does not pre-approve an arbitrary number of new objects.

Rejected alternative: Extend the live legacy index/usage rows as the sole generation store, creating a higher risk of partial overwrites and misleading historical records.

Decision 2 — Preserve immutable historical Metadata Identity

Status: Accepted by user.

Decision: Every published Evidence Generation retains the immutable Metadata Identity and essential identifying/display details of each Metadata Item as captured at the time of that generation. If a Metadata Item is renamed later, historical Usage Evidence and Usage Relationships continue to refer to the original captured identity and details. The current identity/name may be resolved and shown separately, clearly labeled as current information; it must never silently rewrite or reinterpret the historical record.

Reasoning / trade-off: This preserves the meaning of old evidence and avoids misleading retroactive name changes without storing an entire duplicate definition body for every item in every generation. It requires additional small immutable identity descriptors and a deliberate historical-to-current identity mapping where appropriate.

Conditions not yet satisfied: Define precisely which identifying/display descriptors must be frozen for each supported metadata kind; verify rename, deletion, namespace, reuse, and cross-Org scenarios. Estimate record size and storage consumption in sandbox before finalizing schema.

Rejected alternatives: Full metadata-definition copies in every Evidence Generation (greater storage and processing) and display solely via the mutable current catalog (history can be silently reinterpreted).

Decision 3 — Show observed evidence with explicit incomplete-coverage warnings

Status: Accepted by user.

Decision: When a requested Search or Impact question extends beyond a published Evidence Generation's declared complete scope, show trustworthy available Usage Evidence with a prominent, specific warning about the unexamined metadata kinds/sources. Do not claim complete Impact, definitive no-usage, an Unused Metadata Candidate, or deletion safety while any relevant potential source coverage is incomplete or unknown. An empty set of observed relationships is not a verified absence unless relevant coverage is complete.

Reasoning / trade-off: This preserves useful findings and the existing Search/Impact experience without misleading users. Blocking all queries would withhold known positive observations; a separate preview would increase UI complexity. Truthful scoped coverage and confidence are required in the response and user-facing explanation.

Important distinction: Publication of an Evidence Generation still requires complete verification within its declared scope. This decision permits qualified answers when a user's question reaches outside that scope; it does not authorize publishing partially saved or failed generations as current.

Conditions not yet satisfied: Finalize the per-metadata-kind coverage matrix, query-to-required-referrer rules, wording for unknown/unsupported/inaccessible sources, and UI/regression tests before coding.

Rejected alternatives: Blocking all otherwise useful known observations in the main result, or moving qualified evidence into a separate preview. Treating missing coverage as verified non-usage remains prohibited by the approved architecture.

Decision 4 — Safe manual restart after evidence refresh failure

Status: Accepted by user.

Decision: A failed evidence refresh is marked Incomplete, with structured, sanitized diagnostics and accurate stage/progress counters. The previous published Current Evidence Generation remains available and unchanged. The run's active lock is released safely after verifying that stale work cannot later publish, and only an authorized administrator can initiate a new refresh from scratch. The failed run remains in history for investigation. No partial result is published.

Reasoning / trade-off: Fresh manual recovery avoids inconsistencies arising from resuming against Salesforce metadata that may have changed after the initial pages were captured. It avoids expensive uncontrolled automatic retries and mirrors the approved Snapshot Lifecycle recovery policy. The trade-off is operator intervention and repeated collection work.

Conditions not yet satisfied: Design and test durable ownership/fencing, heartbeat/stall detection, stale-worker suppression, idempotent terminal transitions, authorization, diagnostic sanitization, and resource cleanup. Releasing the active run must never permit two competing authoritative writers or publication from the failed run.

Rejected alternatives: Automatic checkpoint continuation and automatic full restart without administrator authorization.

Decision 5 — Shared metadata administrator authorization for evidence controls

Status: Accepted by user.

Decision: Use the same designated metadata administrator authorization established for Snapshot Lifecycle to control Metadata Usage evidence refresh, retry, and recovery. Other authorized viewers may inspect only the evidence, run status, and history they are permitted to see. Enforce the distinction in Apex on every control and read path; hiding a button in an LWC is not sufficient.

Reasoning / trade-off: Reusing one established control role provides consistent operator expectations and avoids an additional hypothetical permission grouping. A separate Evidence Operator role could allow more granular delegation but adds configuration, auditing, and administration. A viewer-submitted approval queue would introduce additional workflow and UI complexity not currently justified.

Conditions not yet satisfied: Map the conceptual authorization to the target Org's real permission sets/custom permissions, class access, object-level and field-level permissions, record sharing, history visibility, and security tests. Verify administrative background reads and ordinary viewer reads in the actual Apex version; never infer authorization from a friendly role label alone.

Rejected alternatives: A separate evidence-only operator permission or viewer-initiated administrator approval workflow without a demonstrated organizational need.

Decision 6 — Phased, capability-verified initial metadata coverage

Status: Accepted by user.

Decision: Initially cover the currently supported ApexClass, Flow, and CustomField metadata kinds. Retrieve every page in the declared scope and improve source-definition extraction wherever required for justified evidence claims. Publish an explicit per-kind evidence capability and coverage matrix, distinguishing successfully enumerated metadata from the ability to prove particular usage relationships. Mark unsupported, inaccessible, or unexamined relationships unknown, and prevent definitive negative/unused conclusions when the relevant potential referrers have not been covered. Add other metadata kinds only in later verified phases.

Reasoning / trade-off: This protects existing Search, Impact, and Optimization behavior without expanding the initial rollout to unverified metadata kinds or reducing scope to only the easiest types. Complete pagination does not by itself demonstrate complete relationship coverage; an extracted Flow summary cannot justify structural assertions about all references inside that Flow.

Conditions not yet satisfied: Define the precise source fields and structural evidence supported for each kind; confirm full Apex definition coverage beyond the current truncated search excerpt, Flow definition feasibility, Object identity resolution, supported namespaces, completeness counters, governor budgets, and user-facing coverage status in sandbox before coding.

Rejected alternatives: Expanding the initial release to additional metadata kinds before verifying extraction, or silently removing currently supported kinds from the user-facing experience.

Decision 7 — Protect current, previous, and referenced Evidence Generations

Status: Accepted by user.

Decision: For every Salesforce Org, protect the Current Evidence Generation, the immediately preceding verified Evidence Generation, and every Evidence Generation referenced by a saved finding or assessment. Only older unreferenced Evidence Generations may be considered for cleanup under a separately approved retention policy. If storage is insufficient to complete a new verified generation without deleting protected history, block the new refresh safely; never delete protected evidence, protected Snapshot Lifecycle baselines, or referenced assessments to free space, and never publish incomplete results.

Reasoning / trade-off: This retains a verified prior generation for recovery, preserves the evidence behind saved findings, and permits safe storage control. Indefinite retention of all generations increases Salesforce storage consumption; keeping only the current generation can undermine recovery and historical reproducibility.

Conditions not yet satisfied: Define what constitutes a saved reference, reference-index correctness, cleanup eligibility checks, the policy's age/storage thresholds, storage preflight, audit history, protection against concurrent publication/cleanup, and sandbox recovery tests. Retention must be coordinated with—never override—the independently approved Snapshot Lifecycle protections.

Rejected alternatives: Retain all verified generations indefinitely, or allow the immediately previous verified generation to be automatically cleaned solely because it is no longer current.

Decision 8 — Safe pause retains compatible verified read-only access

Status: Accepted by user.

Decision: A safe pause stops new evidence refreshes and all new-generation publication. Authorized viewers may continue to query the latest compatible verified Current Evidence Generation in read-only mode, with an unambiguous Paused indication and the last-verified timestamp. If there is no compatible verified generation, or access is not authorized, the normal evidence query is blocked with a truthful reason. A pause cannot trigger an unverified legacy fallback or publication of a staged/failed run.

Reasoning / trade-off: This retains useful trusted data for Search and Impact during operational incidents without trading away certainty. Blocking every read would unnecessarily remove safe functionality. Administrators still control pause, recovery, and resumption under the prior authorization decision.

Conditions not yet satisfied: Specify compatibility rules, visibility/aging indicators, read authorization, current-pointer selection during pause, run cancellation/fencing, monitoring triggers, and tests proving no concurrent old/new capture or publication occurs.

Rejected alternatives: Blocking all verified reads throughout a pause, or restricting verified read-only evidence to administrators without a demonstrated access-control need.

Decision-set completion

Eight pre-implementation policy decisions are accepted. These resolve storage strategy, historical identity, qualified incomplete-coverage queries, failed-run recovery, control permissions, initial metadata coverage, history retention, and safe-pause read behavior. They do not authorize Salesforce code edits, deployment, destructive migration, or production activation. The implementation plan's G0–G9 validation and sign-off gates remain mandatory; unresolved schema details, limits, metrics, and deployment logistics are engineering evidence to gather at those gates, not silently approved assumptions.