trigger DeploymentFindingHistoryGuard on Deployment_Finding__c (before update, before delete) {
    for(Deployment_Finding__c record : Trigger.old) record.addError('Saved metadata history is immutable and protected from deletion.');
}
