trigger DeploymentAssessmentHistoryGuard on Deployment_Assessment__c (before update, before delete) {
    for(Deployment_Assessment__c record : Trigger.isDelete?Trigger.old:Trigger.new)
        record.addError('Saved metadata history is immutable and protected from deletion.');
}
