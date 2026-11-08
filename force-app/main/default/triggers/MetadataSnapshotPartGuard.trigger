trigger MetadataSnapshotPartGuard on Metadata_Snapshot_Part__c (before insert,before update,before delete) {
    MetadataSnapshotGuard.parts(Trigger.isDelete?Trigger.old:Trigger.new,Trigger.isInsert?null:Trigger.oldMap,Trigger.isDelete);
}
