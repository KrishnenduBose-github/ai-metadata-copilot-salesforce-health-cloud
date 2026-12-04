trigger MetadataSnapshotHistoryGuard on Metadata_Snapshot__c (before update, before delete) {
    for(Metadata_Snapshot__c record : Trigger.isDelete?Trigger.old:Trigger.new)
        if(!(Trigger.isDelete&&record.Format_Version__c==null&&MetadataLegacyRetirement.permitsDeletion(record.Id))) record.addError('Saved metadata history is immutable and protected from deletion.');
}
