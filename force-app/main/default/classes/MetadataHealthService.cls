public with sharing class MetadataHealthService {
    public class HealthStatus {
        @AuraEnabled public Boolean isHealthy;
        @AuraEnabled public Integer indexedItemCount;
        @AuraEnabled public Integer usageRecordCount;
        @AuraEnabled public Integer snapshotCount;
        @AuraEnabled public String lastRefreshLabel;
        @AuraEnabled public Datetime lastRefreshOn;
        @AuraEnabled public Boolean storageRecoveryApplied;
        @AuraEnabled public Boolean optionalWritesDisabled;
        @AuraEnabled public Boolean snapshotPersistenceAvailable;
        @AuraEnabled public String lastSuccessfulRefreshStatus;
        @AuraEnabled public String lastPartialRefreshReason;
        @AuraEnabled public Integer generatedRecordCount;
        @AuraEnabled public List<String> warnings;
        @AuraEnabled public List<String> recommendations;

        public HealthStatus() {
            this.warnings = new List<String>();
            this.recommendations = new List<String>();
        }
    }

    public static HealthStatus check() {
        HealthStatus status = new HealthStatus();
        status.isHealthy = true;
        status.generatedRecordCount = MetadataRetentionService.countGeneratedRecords();
        status.optionalWritesDisabled = !MetadataRetentionService.optionalWritesAllowed();
        status.storageRecoveryApplied = false;
        status.snapshotPersistenceAvailable = !MetadataRetentionService.storagePressureLikely();
        status.lastSuccessfulRefreshStatus = 'Unknown';

        status.indexedItemCount = Database.countQuery('SELECT COUNT() FROM Metadata_Item__c');
        status.usageRecordCount = Database.countQuery('SELECT COUNT() FROM Metadata_Usage__c');

        if (status.indexedItemCount == 0) {
            status.isHealthy = false;
            status.warnings.add('No legacy metadata items exist. Verified evidence capture is not yet available.');
        }

        if (status.usageRecordCount == 0) {
            status.isHealthy = false;
            status.warnings.add('No historical usage records exist. This does not establish absence of usage.');
        }

        List<Metadata_Snapshot__c> snapshots = [
            SELECT Id, Snapshot_Key__c, Snapshot_Type__c, Source_Org_Label__c, Completed_On__c
            FROM Metadata_Snapshot__c
            ORDER BY Completed_On__c DESC
            LIMIT 1
        ];

        status.snapshotCount = Database.countQuery('SELECT COUNT() FROM Metadata_Snapshot__c');

        if (!snapshots.isEmpty()) {
            status.lastRefreshLabel = snapshots[0].Snapshot_Type__c + ': ' + snapshots[0].Source_Org_Label__c;
            status.lastRefreshOn = snapshots[0].Completed_On__c;
            status.lastSuccessfulRefreshStatus = 'Unverified';
        } else {
            status.warnings.add('No snapshots exist. Legacy refresh remains paused.');
            status.lastPartialRefreshReason = 'Snapshot history is unavailable or was skipped to preserve storage.';
        }

        if (status.optionalWritesDisabled) {
            status.isHealthy = false;
            status.warnings.add('Optional history writes are disabled because safe storage headroom is unavailable.');
            status.recommendations.add('Review org Storage Usage and capacity. Protected history will not be deleted.');
        }

        if (Schema.sObjectType.Metadata_Usage__c.isAccessible()) {
            status.recommendations.add('Use FieldUsage queries for custom field analysis. Use ObjectUsage for object-level impact.');
        }

        status.isHealthy = false;
        status.warnings.add('Legacy index is unverified. Refresh is paused pending an approved verified Evidence Generation implementation.');
        return status;
    }
}
