trigger MetadataEvidenceRunGuard on Metadata_Evidence_Run__c (before insert, before update, before delete) {
    MetadataEvidenceGuard.runs(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.isInsert ? null : Trigger.oldMap, Trigger.isDelete);
}
