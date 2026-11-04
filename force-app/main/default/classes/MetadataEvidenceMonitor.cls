public with sharing class MetadataEvidenceMonitor implements Schedulable {
    public void execute(SchedulableContext context) {
        MetadataEvidenceCapture.expireUnhealthyRun();
    }
}
