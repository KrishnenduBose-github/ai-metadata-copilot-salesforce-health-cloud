trigger MetadataStorageReconciliationGuard on Metadata_Storage_Reconciliation__c (before insert,before update,before delete) {
    MetadataStorageBudget.guardReconciliations(Trigger.isDelete?Trigger.old:Trigger.new,Trigger.isInsert);
}
