trigger MetadataSnapshotPublicationGuard on Metadata_Snapshot__c (before insert) {
    MetadataSnapshotGuard.headers(Trigger.new);
}
