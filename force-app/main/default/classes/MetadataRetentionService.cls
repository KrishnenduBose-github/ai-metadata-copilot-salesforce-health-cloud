public with sharing class MetadataRetentionService {
    public class RetentionResult {
        @AuraEnabled public Boolean cleanupApplied = false;
        @AuraEnabled public Integer deletedRecords = 0;
        @AuraEnabled public List<String> messages = new List<String>();
    }

    // Platform measurements can lag; keep at least one MB and 10% unused.
    private static final Decimal MINIMUM_RESERVE_MB = 1;
    public static final Decimal ESTIMATED_RECORD_KB = 2;
    @TestVisible private static Decimal storageMaximumMb;
    @TestVisible private static Decimal storageUsedMb;
    private static Decimal admittedMb = 0;
    private static Integer lastSnapshotCount;
    private static Integer snapshotCountDml;
    private static Id snapshotCountUser;

    public class CapacityPolicy {
        public Boolean configured=false;
        public Decimal reserveKb=0;
        public Decimal reservedKb=0;
        public Decimal accountedKb=0;
        public Boolean preparationActive=false;
    }

    public RetentionResult cleanupBeforeRefresh() {
        RetentionResult result = new RetentionResult();
        result.messages.add('Automatic cleanup is disabled. Legacy metadata and protected history are preserved.');
        return result;
    }

    public static Boolean optionalWritesAllowed() {
        return canStoreRecords(1);
    }

    public static Boolean storagePressureLikely() {
        return !optionalWritesAllowed();
    }

    public static Boolean canStoreRecords(Integer recordCount) {
        return fits(recordCount,MetadataEvidenceCapture.storagePolicy(false));
    }

    // Capture consumes its own reservation; other writers must leave it intact.
    public static Boolean canStoreEvidenceRecords(Integer recordCount,Decimal configuredReserveKb) {
        if(configuredReserveKb==null||configuredReserveKb<0) return false;
        CapacityPolicy policy=MetadataEvidenceCapture.storagePolicy(false);
        if(policy.reserveKb==null) return false;
        policy.configured=true; policy.reserveKb=Math.max(policy.reserveKb,configuredReserveKb); policy.reservedKb=0;
        return fits(recordCount,policy);
    }

    private static Boolean fits(Integer recordCount,CapacityPolicy policy) {
        return fits(recordCount,policy,true);
    }
    public static Boolean canConsumeSnapshotRecords(Integer recordCount) {
        return fits(recordCount,MetadataEvidenceCapture.storagePolicy(false),false);
    }
    private static Boolean fits(Integer recordCount,CapacityPolicy policy,Boolean includeSnapshot) {
        if(policy.preparationActive&&!MetadataRefreshPreparation.internalWrite()&&!MetadataRefreshPreparation.startingCapture()) return false;
        if (recordCount == null || recordCount < 0) {
            throw new IllegalArgumentException('A nonnegative record count is required.');
        }
        Decimal maximumMb = storageMaximumMb;
        Decimal usedMb = storageUsedMb;
        if (maximumMb == null || usedMb == null) {
            System.OrgLimit storage = OrgLimits.getMap().get('DataStorageMB');
            if (storage == null) {
                return false;
            }
            maximumMb = storage.getLimit();
            usedMb = storage.getValue();
        }
        if (maximumMb <= 0 || usedMb < 0 || usedMb > maximumMb) {
            return false;
        }
        if((policy.configured&&(policy.reserveKb==null||policy.reserveKb<0))
            ||policy.reservedKb==null||policy.reservedKb<0||policy.accountedKb==null||policy.accountedKb<0) return false;
        CapacityPolicy snapshot=MetadataStorageBudget.snapshotPolicy();
        Decimal reserveMb = Math.max(Math.max(Math.max(MINIMUM_RESERVE_MB, maximumMb * 0.1),policy.reserveKb/1024),snapshot.reserveKb/1024);
        Decimal requestedMb = recordCount * ESTIMATED_RECORD_KB / 1024;
        Decimal reservedEvidenceMb=(policy.reservedKb+(includeSnapshot?snapshot.reservedKb:0))/1024;
        Decimal accountedMb=Math.max(usedMb*1024,policy.accountedKb)/1024;
        return accountedMb + admittedMb + requestedMb + reserveMb + reservedEvidenceMb <= maximumMb;
    }

    public static Boolean reserveRecords(Integer recordCount) {
        if (!fits(recordCount,MetadataEvidenceCapture.storagePolicy(true))) {
            return false;
        }
        if(MetadataEvidenceCapture.configured()) MetadataStorageBudget.charge(recordCount);
        else admittedMb += recordCount * ESTIMATED_RECORD_KB / 1024;
        return true;
    }

    public static Integer countGeneratedRecords() {
        lastSnapshotCount=[SELECT COUNT() FROM Metadata_Snapshot__c];
        snapshotCountDml=Limits.getDmlStatements(); snapshotCountUser=UserInfo.getUserId();
        // No snapshot Run/Part can exist without an undeletable org Control.
        Boolean snapshotsConfigured=MetadataStorageBudget.snapshotPolicy().configured;
        Integer snapshotRecords=snapshotsConfigured?([SELECT COUNT() FROM Metadata_Snapshot_Control__c]
            + [SELECT COUNT() FROM Metadata_Snapshot_Run__c]+[SELECT COUNT() FROM Metadata_Snapshot_Part__c]):0;
        return [SELECT COUNT() FROM Metadata_Item__c]
            + [SELECT COUNT() FROM Metadata_Usage__c]
            + [SELECT COUNT() FROM Metadata_Component_Version__c]
            + lastSnapshotCount
            + [SELECT COUNT() FROM Optimization_Finding__c]
            + [SELECT COUNT() FROM Documentation_Request__c]
            + [SELECT COUNT() FROM Deployment_Finding__c]
            + [SELECT COUNT() FROM Deployment_Assessment__c]
            + [SELECT COUNT() FROM Security_Finding__c]
            + [SELECT COUNT() FROM Security_Audit_Run__c]
            + [SELECT COUNT() FROM Impact_Assessment__c]
            + [SELECT COUNT() FROM Metadata_Evidence_Control__c]
            + [SELECT COUNT() FROM Metadata_Evidence_Run__c]
            + [SELECT COUNT() FROM Metadata_Evidence_Generation__c]
            + [SELECT COUNT() FROM Metadata_Evidence_Part__c]
            + [SELECT COUNT() FROM Metadata_Evidence_Reference__c]+snapshotRecords;
    }
    public static Integer generatedSnapshotCount() {
        if(lastSnapshotCount!=null&&snapshotCountDml==Limits.getDmlStatements()&&snapshotCountUser==UserInfo.getUserId()) return lastSnapshotCount;
        return [SELECT COUNT() FROM Metadata_Snapshot__c];
    }
}
