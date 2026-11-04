# Goal and Metric: strict-scope visibility investigation

Date: 4 November 2026. Org: 00Daj00001E9TBuEAN (metadata-copilot-new).
Authorization: investigate org visibility while keeping the approved strict scope.
All additional investigation is read-only. No subagents or external messages.

## Findings

| Observation | Evidence | Conclusion / limit |
| --- | --- | --- |
| Fields are enumerated | Both Tooling v61 CustomField pages include Goal.OrigGoalId__c and Metric.OrigMetricId__c; individual Id/FullName queries return one definition each | Real metadata listings; not invented names |
| Owner catalog lacks both | EntityDefinition DurableId and QualifiedApiName queries return no Goal/Metric at Tooling v61/v68 or standard REST v61 | Current capture cannot establish authoritative owners |
| Older version does not restore this principal's access | Tooling v53 EntityDefinition query returns Account positive control, not Goal/Metric; both object describes return NOT_FOUND at v53 and v61 | No demonstrated supported older-version workaround; capture API remains v61 |
| Current principal | System Administrator, Standard UserType, effective Setup and app administrator intent verified; UserPermissionsWorkDotComUserFeature=false | Broad Setup visibility does not prove WDC entitlement |
| Current profile object permissions | ObjectPermissions filtered to the current profile and Goal/Metric returns zero rows | Does not establish a safe grant or entitlement fix; not a test of a newly licensed persona |
| License inventory | Work.com Only: three licenses, zero used; no Work-named PermissionSetLicense returned | Available license rows do not prove modern Goal/Metric API support or entitlement of the current principal |
| App's actual client | Read-only Named Credential Source probe resolves 26 of 28 owners; only Goal/Metric fail, zero DML | Confirms the capability boundary through the actual capture client |
| Data safety | Both failed Runs/Generations, 283 Parts and original 900 history records retained; Control paused, no Current or active owner, reservation zero | Strict scope remains enforced; no publication fallback |

## Primary Salesforce documentation

Salesforce's [Phased WDC retirement article](https://help.salesforce.com/s/articleView?id=000389052&language=en_US&type=1)
and [Spring 22 release note](https://help.salesforce.com/s/articleView?id=release-notes.rn_sales_productivity_WDC_EOL.htm&language=en_US&release=236&type=5)
describe the retirement of legacy WDC Goals/Coaching/Feedback/Performance/Rewards
around Spring 22. Its [Goal reporting article](https://help.salesforce.com/s/articleView?id=000387234&language=en_US&type=1)
explicitly notes that the original WDC feature is unavailable and the Goal object
is unavailable from API 54.0. These are source claims, not a live diagnosis of
this org's two retained custom field definitions.

Some Salesforce Help pages still present WDC setup/how-to instructions with newer
publication dates. Those generic instructions do not establish that these legacy
objects can be restored in this org. The specific retirement/API warning and live
negative probes warrant escalation rather than speculative permission grants.

Inference: this is consistent with legacy WDC metadata remaining discoverable
after its owner objects became unavailable. The exact platform cause of the two
field listings, and whether an approved entitlement/visibility change can restore
authoritative owners, remain OPEN. No result proves a feature/license toggle will
fix it. No field is classified safe to delete.

## Support case draft: not submitted

Subject: Tooling lists two WDC custom fields whose EntityDefinition owners are
unavailable, blocking strict metadata-evidence publication.

Environment: Developer Edition, Org 00Daj00001E9TBuEAN. Integration principal is
the current System Administrator; app checks pin organization and principal.
Capture uses Tooling v61. No credentials, tokens or source bodies are included.

Reproduce read-only:

1. Enumerate every page of Tooling CustomField using Id, DeveloperName,
   TableEnumOrId and LastModifiedDate, ordered by Id. The complete inventory has
   206 rows and includes owner/developer-name pairs Goal/OrigGoalId and
   Metric/OrigMetricId. Filter the returned inventory locally to identify their
   source IDs; do not assume a server-side TableEnumOrId name filter reproduces
   the full listing.
2. Query each CustomField separately by its actual source ID, selecting Id and
   FullName. The names returned are Goal.OrigGoalId__c and Metric.OrigMetricId__c.
3. Query EntityDefinition by DurableId and QualifiedApiName for Goal and Metric
   at Tooling v61/v68 and standard REST v61. No rows are returned.
4. Query EntityDefinition at Tooling v53 for Goal, Metric and Account together.
   Account returns as a positive control; Goal/Metric do not.
5. Describe Goal and Metric at standard REST v61 and v53 under the same principal.
   Both return NOT_FOUND. The current user has WorkDotComUserFeature=false.

Questions for Salesforce:

- Are these two discoverable field definitions expected remnants of retired WDC,
  and why are their owner definitions absent from the supported owner catalog?
- Is any supported, non-destructive read-only API able to resolve their current
  authoritative owners without inferring names or narrowing capture scope?
- Can an authorized entitlement/visibility configuration restore the owners in
  this org and API version? Identify the exact prerequisite and its implications
  before any change; unused Work.com Only license rows alone are insufficient.
- If this is an inconsistent catalog, what supported remediation preserves the
  two field definitions, business data and protected metadata/snapshot history?

No deletion, cleanup, feature enablement, permission/license assignment or remote
data modification is authorized by this case draft. No case, email, forum post or
other external communication has been sent.

## Operational outcome

Strict publication remains blocked. Keep the org paused, retain failed evidence
and do not retry until authoritative owner availability is resolved and a fresh
run is manually authorized. An external Salesforce determination is needed to
choose a safe remediation under this unchanged scope. The parked scope-exception
proposal is not the selected path and is not approved.
