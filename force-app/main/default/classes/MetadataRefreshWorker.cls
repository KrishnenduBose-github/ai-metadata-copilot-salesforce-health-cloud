public with sharing class MetadataRefreshWorker implements Database.Batchable<SObject>,Database.AllowsCallouts {
    private String token;
    private MetadataRefreshPlan planner;
    public MetadataRefreshWorker(String token,MetadataRefreshPlan planner) { this.token=token; this.planner=planner; }
    public Iterable<SObject> start(Database.BatchableContext context) { return new List<SObject>(); }
    public void execute(Database.BatchableContext context,List<SObject> scope) {}
    public void finish(Database.BatchableContext context) {
        // Callouts precede the savepoint inside step; each mutation branch is atomic.
        try { MetadataRefreshPreparation.step(token,context.getJobId(),planner); }
        catch(Exception failure) { MetadataRefreshPreparation.failed(token,context.getJobId(),failure); }
    }
}
