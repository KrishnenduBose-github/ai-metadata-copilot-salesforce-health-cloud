trigger MetadataUsageHistoryGuard on Metadata_Usage__c (before update, before delete) {
    for(Metadata_Usage__c record : Trigger.old) record.addError('Saved metadata history is immutable and protected from deletion.');
}
