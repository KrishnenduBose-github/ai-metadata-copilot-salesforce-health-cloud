# Local G1/G2 retrieval implementation checkpoint

Historical foundation checkpoint (85905f6). The current implementation is
documented in [implementation progress](implementation-progress.md) and the
[operations runbook](evidence-operations-runbook.md). It now persists fenced work,
resolves real Field owners, verifies identities/compaction/indexes and integrates
the callers. MetadataEvidenceSource additionally verifies the OAuth userinfo
organization/user on every operation; cursors and durable state pin that actual
principal across kinds, pages, definition reads and jobs. Unverifiable or changed
principals fail closed, with no credential/configuration fallback. The unfinished
work described below records the foundation's original boundary, not today's
source status. Real environment validation and gate sign-offs remain OPEN.

Status: local source implemented and check-only tested, not deployed or activated.
G0/G1 remain OPEN and G2 is PARTIAL, not passed. The latest user request starts
local G1/G2 work; it does not certify the unresolved gates or authorize activation.

## External retrieval boundary

MetadataToolingApiClient retains runQuery(String) and ToolingQueryResult. The
legacy method retains the platform's normal page size; it does not become an
unbounded all-pages loop. Existing extraction/UI callers are not migrated here.

The additive runBoundedQuery(String, String) method returns one page, requests
batchSize=200 and rejects a response exceeding 200 records. A null continuation
starts the supplied query. A continuation accepts only a relative query-locator
path for the pinned v61.0 Tooling endpoint. Absolute URLs, other versions, REST
query routes, traversal, query strings, fragments and encoded path separators
are rejected. All requests use SalesforceTooling; no endpoint is taken from a UI.

Responses require a nonnegative integer totalSize, Boolean done, a list of object
records and a valid continuation for every nonterminal page. A terminal page
cannot retain a continuation. HTTP and callout failures expose sanitized error
codes rather than response bodies or exception messages that may contain secrets.

## Internal source operations

MetadataEvidenceSource is an internal worker surface with no Aura/invocable
entrypoint or new permission grant. It performs no DML and activates no capture.

- readPage(kind, cursor) supports ApexClass, Flow and CustomField summaries.
  It verifies the Named Credential's Organization ID against the execution org,
  then reads one page. Returned cursors pin kind, org, API version, reported
  total, page/record counters and the continuation. Input cursors are not mutated.
- Counts must reconcile on the terminal page; nonterminal pages must progress.
  Locator offsets must match the processed count and the query token must remain
  consistent. Missing required source fields, invalid kind-specific IDs,
  within-page duplicates, changed totals and invalid cursor scope fail explicitly.
- readDefinition(kind, id) fetches exactly one matching source, verifies readable
  definition data and a modification marker, and returns it only to the internal
  caller. Apex bodies are not truncated at 3,000 characters. Flow and CustomField
  Metadata/FullName retrieval uses an ID-constrained single-record query. Raw
  definitions are not persisted or logged by these operations.

Cursor DTOs are not authorization tokens. Future workers must load them from
owned, fenced durable run state rather than trust caller-supplied counters.
enumerationFinished means transport enumeration/count reconciliation only;
relationshipCoverage remains Unknown. It is not a verified Generation receipt,
proof of identity membership, source consistency or permission to claim unused.

## G1 alignment and remaining dependencies

The review-only schema remains five objects and 71 fields. Local checks reconcile
field names/types, unique external keys, restricted lookups and disabled/paused
defaults. Read-only API 61.0 probes accept the implemented summary queries and
single-record definitions for all three kinds in the current org. The source API
version is deliberately preserved; the Apex source still compiles at API 66.0.

Before G2 can pass: prove real multi-page behavior in an approved test environment,
persist bounded work/receipts, verify cross-page identity membership and implement
actual Field-owner resolution. None is inferred from the small live inventory.
Before publication: finish canonical identities, namespace/Flow-version semantics,
observation rules, full source revalidation, authorization, durable ownership,
storage admission, immutable verification and atomic publication. Search/Impact/
Optimization cutover and G6-G8 validation remain outstanding.

Tests and red/green job IDs are recorded in
[evidence-retrieval-validation.json](evidence/evidence-retrieval-validation.json).
The original 56 tests plus 19 new retrieval tests ran in a full check-only
regression. Test results do not substitute for G0 recovery or G1 sign-off.
