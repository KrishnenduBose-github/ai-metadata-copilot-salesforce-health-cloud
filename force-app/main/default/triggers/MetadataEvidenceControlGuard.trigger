trigger MetadataEvidenceControlGuard on Metadata_Evidence_Control__c (before insert, before update, before delete) {
    MetadataEvidenceGuard.control(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.isInsert ? null : Trigger.oldMap, Trigger.isDelete);
}
