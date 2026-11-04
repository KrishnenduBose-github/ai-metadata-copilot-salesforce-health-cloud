trigger MetadataEvidenceReferenceGuard on Metadata_Evidence_Reference__c (before insert, before update, before delete) {
    MetadataEvidenceGuard.references(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.isInsert);
}
