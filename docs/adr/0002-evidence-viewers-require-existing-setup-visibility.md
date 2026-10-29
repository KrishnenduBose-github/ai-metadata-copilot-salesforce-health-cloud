---
status: accepted
---

# Evidence viewers require existing Setup visibility in the first release

The user selected this policy in chat on 29 October 2026: an Evidence viewer must
already have effective Salesforce Setup visibility, in addition to the app's
viewer intent permission and authorized Org scope. The app does not grant Setup
or Apex-authoring privileges merely to enable evidence viewing. Support for
lower-privilege field-scoped viewers is deferred because packed evidence needs
careful projection and source-visibility enforcement rather than raw payload
sharing. Per-kind source access, storage-field FLS, denied-user responses and
group/muting behavior still require actual G1/G6 validation.

This records viewer eligibility only. It does not approve the proposed physical
schema, permission assignments, payload-access implementation, or any deployment.
