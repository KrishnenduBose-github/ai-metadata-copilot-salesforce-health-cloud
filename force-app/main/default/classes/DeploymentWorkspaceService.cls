public with sharing class DeploymentWorkspaceService {
    public AiMetadataCopilotModels.DeploymentWorkspaceState getState() {
        MetadataEvidenceAuthorization.requireViewer();
        AiMetadataCopilotModels.DeploymentWorkspaceState result=new AiMetadataCopilotModels.DeploymentWorkspaceState();
        result.snapshots=new List<AiMetadataCopilotModels.SnapshotSummary>();
        result.snapshotStorageReady=false; result.snapshotRestartReady=false; result.paused=true;
        if(!MetadataEvidenceAuthorization.canReadFields(Schema.sObjectType.Metadata_Snapshot_Control__c,
            new List<String>{'Org_Id__c','Paused__c','Enabled__c','Emergency_Stopped__c','Active_Run__c'})) {
            result.captureBlockerCode='SNAPSHOT_RESTRICTED';
            result.setupMessage='Snapshot viewer permissions and explicit org sharing are required. Existing history is preserved.'; return result;
        }
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot_Control__c> controls=[SELECT Id,Paused__c,Enabled__c,Emergency_Stopped__c,Active_Run__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId WITH USER_MODE];
        if(controls.isEmpty()) {
            result.captureBlockerCode='SNAPSHOT_NOT_CONFIGURED';
            result.setupMessage='Compact snapshot capture is not configured. Legacy history is unverified and preserved.'; return result;
        }
        result.paused=controls[0].Paused__c||controls[0].Emergency_Stopped__c;
        for(Metadata_Snapshot__c header:[SELECT Id,Snapshot_Key__c,Source_Org_Label__c,Completed_On__c,Status__c FROM Metadata_Snapshot__c
            WHERE Snapshot_Type__c='EnvironmentCompare' AND Org_Id__c=:orgId AND Format_Version__c='snapshot-packed-v1'
            WITH USER_MODE ORDER BY Completed_On__c DESC LIMIT 20]) {
            result.snapshots.add(MetadataSnapshotReader.safeSummary(header));
            if(result.lastVerifiedAt==null) result.lastVerifiedAt=header.Completed_On__c;
        }
        if(controls[0].Active_Run__c!=null) result.activeRun=MetadataSnapshotLifecycle.status(controls[0].Active_Run__c);
        result.setupMessage=result.snapshots.isEmpty()?'Capture a verified baseline to begin.':'Compare verified snapshots within the current org.';
        MetadataSnapshotLifecycle.describeAdmission(result);
        return result;
    }
    public AiMetadataCopilotModels.DeploymentCaptureResponse captureSnapshot(String label) {
        return MetadataSnapshotLifecycle.request(label);
    }
    public AiMetadataCopilotModels.DeploymentCaptureResponse captureAndCompare(String sourceSnapshotKey,String currentLabel,String targetEnvironment) {
        MetadataSnapshotReader.read(sourceSnapshotKey);
        // Comparison follows completion in the caller; never treat a queued capture as saved.
        return MetadataSnapshotLifecycle.request(currentLabel);
    }
}
