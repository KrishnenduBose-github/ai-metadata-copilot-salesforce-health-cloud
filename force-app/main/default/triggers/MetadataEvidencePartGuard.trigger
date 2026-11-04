trigger MetadataEvidencePartGuard on Metadata_Evidence_Part__c (before insert, before update, before delete) {
    MetadataEvidenceGuard.parts(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.isInsert ? null : Trigger.oldMap, Trigger.isDelete);
}
