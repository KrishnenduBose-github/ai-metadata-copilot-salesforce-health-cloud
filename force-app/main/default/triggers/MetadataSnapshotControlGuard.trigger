trigger MetadataSnapshotControlGuard on Metadata_Snapshot_Control__c (before insert,before update,before delete) {
    MetadataSnapshotGuard.controls(Trigger.isDelete?Trigger.old:Trigger.new,Trigger.isInsert?null:Trigger.oldMap,Trigger.isDelete);
}
