trigger DeploymentAssessmentHistoryGuard on Deployment_Assessment__c (before update, before delete) {
    for(Deployment_Assessment__c record : Trigger.old) record.addError('Saved metadata history is immutable and protected from deletion.');
}
