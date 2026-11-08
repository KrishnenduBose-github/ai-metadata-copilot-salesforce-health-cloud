trigger MetadataSnapshotAssessmentGuard on Deployment_Assessment__c (before insert) {
    MetadataSnapshotGuard.assessments(Trigger.new);
}
