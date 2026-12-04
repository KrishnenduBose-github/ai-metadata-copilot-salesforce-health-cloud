public with sharing class MetadataEvidenceBatch implements Database.Batchable<SObject>,Database.AllowsCallouts {
    private Id runId;
    private String stage;
    public MetadataEvidenceBatch(Id runId,String stage) { this.runId=runId; this.stage=stage; }
    public Iterable<SObject> start(Database.BatchableContext context) {
        try { return MetadataEvidenceCapture.workItems(runId,stage,context.getJobId()); }
        catch(Exception failure) { MetadataEvidenceCapture.fail(runId,context.getJobId(),failure); return new List<SObject>(); }
    }
    public void execute(Database.BatchableContext context,List<SObject> items) {
        try {
            if(items.size()!=1) throw new MetadataEvidenceCapture.CaptureException('EVIDENCE_BATCH_SCOPE');
            MetadataEvidenceCapture.executeWork(runId,stage,items[0],context.getJobId());
        } catch(Exception failure) { MetadataEvidenceCapture.fail(runId,context.getJobId(),failure); }
    }
    public void finish(Database.BatchableContext context) {
        try { MetadataEvidenceCapture.advance(runId,stage,context.getJobId()); }
        catch(Exception failure) { MetadataEvidenceCapture.fail(runId,context.getJobId(),failure); }
        MetadataRefreshPreparation.afterCapture(runId,context.getJobId());
    }
}
