public with sharing class EnvironmentSnapshotService {
    public MetadataSnapshotService.SnapshotResult captureCurrentEnvironment(String environmentLabel) {
        AiMetadataCopilotModels.DeploymentCaptureResponse receipt=MetadataSnapshotLifecycle.request(environmentLabel);
        MetadataSnapshotService.SnapshotResult result=new MetadataSnapshotService.SnapshotResult();
        result.saved=receipt.saved; result.runId=receipt.runId; result.state=receipt.state; result.messages.add(receipt.message);
        if(receipt.snapshot!=null) { result.snapshotKey=receipt.snapshot.snapshotKey; result.componentCount=receipt.snapshot.componentCount; }
        return result;
    }
}
