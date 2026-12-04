trigger MetadataComponentVersionHistoryGuard on Metadata_Component_Version__c (before update, before delete) {
    for(Metadata_Component_Version__c record : Trigger.old) if(!(Trigger.isDelete&&MetadataLegacyRetirement.permitsDeletion(record.Id))) record.addError('Saved metadata history is immutable and protected from deletion.');
}
