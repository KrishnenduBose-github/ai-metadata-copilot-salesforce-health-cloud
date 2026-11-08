public without sharing class MetadataSnapshotCleanup implements Queueable {
    private Id runId; private Integer attempt;
    public MetadataSnapshotCleanup(Id runId,Integer attempt) { this.runId=runId; this.attempt=attempt; }
    public void execute(QueueableContext context) {
        // At most five jobs, including retries; never take storage credit for deletes.
        if(MetadataSnapshotLifecycle.cleanup(runId)&&attempt<4) System.enqueueJob(new MetadataSnapshotCleanup(runId,attempt+1));
    }
}
