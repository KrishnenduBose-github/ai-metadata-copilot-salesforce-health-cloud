public without sharing class MetadataEvidenceRetention {
    private static Set<Id> deletingIds=new Set<Id>();
    private static Set<Id> retiringIds=new Set<Id>();
    public static Boolean permitsDeletion(Id id) { return deletingIds.contains(id); }
    public static Boolean permitsRetirement(Id id) { return retiringIds.contains(id); }
    // All callers serialize against admission and reference creation using the org lock.
    public static Integer removeBatch() {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg();
        Id visible=MetadataEvidenceAuthorization.visibleControl();
        Metadata_Evidence_Control__c control=[SELECT Current_Generation__c,Active_Run__c,Reserved_KB__c,Refresh_Storage_Enabled__c
            FROM Metadata_Evidence_Control__c WHERE Id=:ledger.Id];
        MetadataSnapshotCodec.require(MetadataRefreshPreparation.internalWrite()&&visible==ledger.Id&&control.Refresh_Storage_Enabled__c&&control.Active_Run__c==null
            &&control.Reserved_KB__c==0,'RETENTION_REQUIRES_IDLE');
        String orgId=UserInfo.getOrganizationId(); Id current=control.Current_Generation__c;
        List<Metadata_Evidence_Generation__c> eligible=[SELECT Id,Status__c,Run__r.Status__c,Run__r.Control__c,Run__r.Generation__c,Payload_Retired_At__c
            FROM Metadata_Evidence_Generation__c WHERE Org_Id__c=:orgId AND Id!=:current
            AND Status__c IN ('Published','Incomplete')
            AND Id IN (SELECT Generation__c FROM Metadata_Evidence_Part__c)
            AND Id NOT IN (SELECT Generation__c FROM Metadata_Evidence_Reference__c) LIMIT 1 FOR UPDATE];
        if(eligible.isEmpty()) return 0;
        Metadata_Evidence_Generation__c generation=eligible[0];
        MetadataSnapshotCodec.require(generation.Run__r.Status__c==generation.Status__c&&generation.Run__r.Control__c==ledger.Id
            &&generation.Run__r.Generation__c==generation.Id,'RETENTION_PARENT_MISMATCH');
        List<Metadata_Evidence_Part__c> parts=[SELECT Id FROM Metadata_Evidence_Part__c WHERE Generation__c=:generation.Id ORDER BY Id LIMIT 25];
        try {
            if(generation.Payload_Retired_At__c==null) {
                retiringIds.add(generation.Id); generation.Payload_Retired_At__c=System.now(); update generation;
                MetadataEvidenceReader.invalidate();
            }
            deletingIds.addAll(new Map<Id,Metadata_Evidence_Part__c>(parts).keySet());
            delete parts;
        } finally { deletingIds.clear(); retiringIds.clear(); }
        return Math.max(1,parts.size());
    }
}
