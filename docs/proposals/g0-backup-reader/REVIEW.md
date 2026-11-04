# G0 backup-reader permission proposal

Status: proposed, check-only validated, not deployed or assigned. This is a G0
recovery prerequisite and does not approve the G1 evidence schema.

## Exact access change

AI_Metadata_Backup_Reader adds read permission for the 11 existing project data
objects and read-only field permissions for their 90 custom fields. The exact
objects, fields and types are in field-manifest.json. Read-only Tooling inventory
on 4 November 2026 found an exact match: no missing or extra project fields.

The intended assignee is the existing connected administrator,
krishnendu.bose.a912f0396751@agentforce.com, in Org 00Daj00001E9TBuEAN.
On that date, REST describe for Metadata_Item__c exposed nine standard fields
and zero custom fields. An export through that identity cannot currently be
claimed complete. No grant is applied by this proposal.

This set contains no create, edit, delete, View All, Modify All, Apex class,
custom control permission or Setup grants. Permission sets are additive: this
does not revoke privileges already held by the assignee, make their whole
account read-only or prove access to every record. Effective FLS, sharing and
record completeness require verification after any approved assignment.

Stored source snippets, prompts, summaries and assessment content can be
sensitive. This proposal exposes those stored fields to the named backup
operator. Their handling and the backup destination need administrator/data-owner
review. Other viewer access remains unchanged.

## Validation and approval boundary

Check-only job 0Afaj00000qLeEDCA0 succeeded with zero component errors,
NoTestRun and no metadata retained. Static checks confirmed 11 read-only object
grants, 90 read-only field grants, exact manifest membership and no control,
write or sharing-bypass grants. These checks are not runtime security tests.

The package is outside force-app. Deployment and assignment are separate actions
requiring explicit approval under the user's gate instructions. Deploying this
permission set must not include the evidence schema or the safety patch.
After an approved assignment, re-describe every object and reconcile all fields
before exporting. Revoke this assignment after the authorized backup window;
retain backups according to the agreed recovery policy. Revocation does not
erase exported data or reverse other existing permissions.

The backup/restore procedure and remaining G0 requirements are in
[the recovery runbook](../../g0-recovery-runbook.md).
