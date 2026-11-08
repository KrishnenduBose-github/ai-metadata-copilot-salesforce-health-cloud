trigger MetadataSnapshotHistoryGuard on Metadata_Snapshot__c (before update, before delete) {
    for(Metadata_Snapshot__c record : Trigger.isDelete?Trigger.old:Trigger.new)
        record.addError('Saved metadata history is immutable and protected from deletion.');
}
