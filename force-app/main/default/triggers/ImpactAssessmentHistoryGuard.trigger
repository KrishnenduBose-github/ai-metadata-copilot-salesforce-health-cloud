trigger ImpactAssessmentHistoryGuard on Impact_Assessment__c (before update, before delete) {
    for(Impact_Assessment__c record : Trigger.old) record.addError('Saved metadata history is immutable and protected from deletion.');
}
