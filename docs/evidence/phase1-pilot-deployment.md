# Phase 1 pilot deployment evidence

Target: metadata-copilot-new / 00Daj00001E9TBuEAN, Developer Edition.

Historical deployment checkpoint: the later authorized refresh and owner-ID
correction are recorded in [fresh refresh evidence](phase1-fresh-refresh.md).
The old pending restart question below was answered and consumed by that run.

The user authorized current-org deployment/runtime work and deferred the isolated
backup environment to Phase 2. This is a limited pilot exception, not production
approval or a passed backup/restore gate. No subagents were used.

## Results

| Requirement | Status | Evidence / limit |
| --- | --- | --- |
| Selective code/schema deployment | PASS | Final worker correction 0Afaj00000qNWCYCA4; checkOnly=false; zero component errors |
| Native candidate tests | PASS | 0Afaj00000qNXyECAW: 122 Apex tests, zero failures; 17 Jest tests |
| Deployed corrected-code tests | PASS | 707aj00001PsCa6: 125 passing CLI entries, zero failures; live paused/unavailable smoke assertions pass |
| Diagnostics | PASS for tested paths | Published/paused unit fixtures; live unavailable counts remain Unknown, without legacy fallback |
| Variable-qualified field text | PASS for tested grammar | Regression red 0Afaj00000qNVpxCAG, green full validation; ambiguous aliases retain candidates, exact fields do not add other owners |
| First live capture | FAIL | a0Faj00000Qkq33EAB; 15/18-character job-ID string mismatch rejected worker and failure handler; job completed with zero work items |
| Corrective worker fencing | PASS regression; OPEN full chain | Red 0Afaj00000qMtr9CAC; green final validation; uses AsyncApexJob ID equality for worker, failure and lease comparisons |
| Safe containment | PASS | Explicit pause: Run/Generation Incomplete, Current null, no active owner, reservation zero, zero Parts; failure code EVIDENCE_PAUSED records the containment action |
| Protected old history | PASS change-detection check | 900 records / 11 objects retain identical ID/LastModifiedDate digests; this is not field-content validation or a backup |
| Source pagination | PASS live enumeration only | 69 ApexClass / 1 Flow / 206 CustomField; pages 1/1/2; relationship and dynamic coverage remain Unknown |
| Full successful capture / Search / Impact / Optimization | OPEN | No published generation; a corrected fresh run requires explicit manual authorization |
| Storage/capacity | OPEN | Native 5 MB maximum / 4 MB remaining; unchanged coarse counters cannot prove per-row charges or peak staging/retained-generation capacity |
| Real security-persona / concurrency / fault matrix | OPEN | Native unit tests do not establish the full real-user/environment matrix |
| Browser / accessibility | OPEN | Computer-use and Node browser kernels cannot load local runtime assets; no visual/keyboard/screen-reader claim |
| Recovery | OPEN, Phase 2 deferred | No isolated restore environment or agreed encrypted backup destination/owner/retention |
| Monitoring schedule | OPEN | Monitor class deployed, no recurring job scheduled |
| Production G9 | OPEN | Explicit product, admin, security/data and QA/release approvals absent |

## Configuration and data boundaries

Only the named authenticated administrator received AI_Metadata_Copilot_Admin.
No broad Setup or Author Apex rights, other-user assignment, credential changes,
legacy edits, cleanup, backup export or recurring schedule were performed.
The pilot manifest excludes legacy object definitions and custom metadata records.
Control a0Baj00001PVdNxEAL uses scope evidence-v1 and policy pilot-2026-11-04-v1:
maxItems 512, maxStagingRows 896, reserve 1024 KB, queue timeout 1800 seconds,
heartbeat timeout 900 seconds. It is currently enabled and paused. No generation
is published; compatible verified read-only operation awaits the first success.

The native job-ID regression exercises public worker claim/failure behavior with
15-character storage and an 18-character callback. The existing replacement test
now asserts fresh Queued admission then explicitly pauses it, avoiding an
unsupported multi-job batch chain in Salesforce's unit runner while verifying
that the prior published generation survives. No test-only production bypass was
added. Live containment assertions run against the actual deployed application.

Manual standards/spec review found no remaining blocking defect in this scoped
correction. The privileged reader still enforces its explicit authorization seam;
no payload/continuation/token field grants were added to make monitoring work.
This review is not independent review and does not close the OPEN matrix above.

Exact changed application files, working-file SHA256 hashes and final deployed
checks are recorded in phase1-pilot-deployment.json. Old checkpoints in
implementation-progress.md are historical. The next action is one explicitly
authorized fresh refresh, followed by real generation/pagination/pause validation;
there is no automatic retry of this failed run.
