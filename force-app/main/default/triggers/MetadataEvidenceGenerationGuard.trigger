trigger MetadataEvidenceGenerationGuard on Metadata_Evidence_Generation__c (before insert, before update, before delete) {
    MetadataEvidenceGuard.generation(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.isInsert ? null : Trigger.oldMap, Trigger.isDelete);
}
