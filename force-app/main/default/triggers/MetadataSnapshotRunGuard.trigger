trigger MetadataSnapshotRunGuard on Metadata_Snapshot_Run__c (before insert,before update,before delete) {
    MetadataSnapshotGuard.runs(Trigger.isDelete?Trigger.old:Trigger.new,Trigger.isInsert?null:Trigger.oldMap,Trigger.isDelete);
}
