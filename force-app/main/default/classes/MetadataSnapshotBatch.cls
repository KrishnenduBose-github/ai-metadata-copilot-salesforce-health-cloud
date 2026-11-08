public without sharing class MetadataSnapshotBatch implements Database.Batchable<SObject>,Database.AllowsCallouts {
    private Id runId; private String stage; private String token;
    public MetadataSnapshotBatch(Id runId,String stage,String token) { this.runId=runId; this.stage=stage; this.token=token; }
    public Iterable<SObject> start(Database.BatchableContext context) {
        try { return MetadataSnapshotLifecycle.work(runId,stage,context.getJobId(),token); }
        catch(Exception failure) { MetadataSnapshotLifecycle.fail(runId,context.getJobId(),MetadataSnapshotCodec.failureCode(failure.getMessage())); return new List<SObject>(); }
    }
    public void execute(Database.BatchableContext context,List<SObject> items) {
        try {
            MetadataSnapshotCodec.require(items.size()==1,'SNAPSHOT_WORK_SCOPE');
            MetadataSnapshotLifecycle.execute(runId,stage,context.getJobId(),token,(Metadata_Snapshot_Part__c)items[0]);
        } catch(Exception failure) { MetadataSnapshotLifecycle.fail(runId,context.getJobId(),MetadataSnapshotCodec.failureCode(failure.getMessage())); }
    }
    public void finish(Database.BatchableContext context) {
        try { MetadataSnapshotLifecycle.advance(runId,stage,context.getJobId(),token); }
        catch(Exception failure) { MetadataSnapshotLifecycle.fail(runId,context.getJobId(),MetadataSnapshotCodec.failureCode(failure.getMessage())); }
        MetadataSnapshotLifecycle.scheduleCleanup(runId);
    }
}
