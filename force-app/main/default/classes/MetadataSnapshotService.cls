public with sharing class MetadataSnapshotService {
    public class SnapshotResult {
        @AuraEnabled public String snapshotKey;
        @AuraEnabled public Integer componentCount;
        @AuraEnabled public Boolean saved=false;
        @AuraEnabled public Id runId;
        @AuraEnabled public String state;
        @AuraEnabled public List<String> messages=new List<String>();
    }
    public SnapshotResult saveSnapshot(String snapshotType,String sourceOrgLabel,String targetOrgLabel,List<MetadataExtractionService.ExtractedMetadataItem> items) {
        SnapshotResult result=new SnapshotResult(); result.componentCount=items==null?0:items.size();
        result.messages.add('Legacy snapshot writes are disabled. Authorized capture access must use the verified Snapshot Lifecycle.');
        return result;
    }
    public Metadata_Snapshot__c getLatestSnapshot(String snapshotType) {
        MetadataSnapshotReader.requireOrg(); String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot__c> records=[SELECT Id,Snapshot_Key__c,Snapshot_Type__c,Source_Org_Label__c,Status__c,Completed_On__c
            FROM Metadata_Snapshot__c WHERE Snapshot_Type__c=:snapshotType AND Org_Id__c=:orgId AND Format_Version__c='snapshot-packed-v1'
            WITH USER_MODE ORDER BY Completed_On__c DESC LIMIT 1];
        if(records.isEmpty()) return null;
        MetadataSnapshotReader.read(records[0].Snapshot_Key__c); return records[0];
    }
    public List<Metadata_Component_Version__c> getSnapshotVersions(String snapshotKey) {
        return MetadataSnapshotReader.read(snapshotKey).versions;
    }
}
