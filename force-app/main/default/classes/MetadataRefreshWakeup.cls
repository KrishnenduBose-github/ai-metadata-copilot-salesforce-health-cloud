public with sharing class MetadataRefreshWakeup implements Schedulable {
    private String token;
    public MetadataRefreshWakeup(String token) { this.token=token; }
    public void execute(SchedulableContext context) {
        Savepoint before=Database.setSavepoint();
        try { MetadataRefreshPreparation.wake(token); }
        catch(Exception failure) { Database.rollback(before); MetadataRefreshPreparation.wakeupFailed(token,failure); }
    }
}
