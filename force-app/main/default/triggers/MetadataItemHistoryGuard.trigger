trigger MetadataItemHistoryGuard on Metadata_Item__c (before update, before delete) {
    for(Metadata_Item__c record : Trigger.old) record.addError('Saved metadata history is immutable and protected from deletion.');
}
