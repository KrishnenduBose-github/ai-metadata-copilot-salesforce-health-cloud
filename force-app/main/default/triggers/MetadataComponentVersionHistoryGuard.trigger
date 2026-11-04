trigger MetadataComponentVersionHistoryGuard on Metadata_Component_Version__c (before update, before delete) {
    for(Metadata_Component_Version__c record : Trigger.old) record.addError('Saved metadata history is immutable and protected from deletion.');
}
