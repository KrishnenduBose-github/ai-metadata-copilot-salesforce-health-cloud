public without sharing class MetadataStorageBudget {
    private static Boolean writing=false;
    public static Boolean internalWrite() { return writing; }
    public static Decimal highWater(Decimal reportedKb) {
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Evidence_Control__c> rows=[SELECT Storage_High_Water_KB__c FROM Metadata_Evidence_Control__c WHERE Org_Id__c=:orgId];
        return rows.isEmpty()?reportedKb:Math.max(reportedKb,rows[0].Storage_High_Water_KB__c==null?reportedKb:rows[0].Storage_High_Water_KB__c);
    }
    public static Decimal snapshotReservation() {
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot_Control__c> rows=[SELECT Reserved_KB__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId];
        Decimal reserved=rows.isEmpty()?0:(rows[0].Reserved_KB__c==null?0:rows[0].Reserved_KB__c);
        MetadataSnapshotCodec.require(reserved>=0,'SNAPSHOT_STORAGE_INVALID'); return reserved;
    }
    public static Decimal snapshotReserve() {
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot_Control__c> rows=[SELECT Storage_Reserve_KB__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId];
        return rows.isEmpty()?0:(rows[0].Storage_Reserve_KB__c==null?0:rows[0].Storage_Reserve_KB__c);
    }
    public static Metadata_Evidence_Control__c lockOrg() {
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Evidence_Control__c> rows=[SELECT Id,Active_Run__c,Reserved_KB__c,Storage_Reserve_KB__c,Storage_High_Water_KB__c,Storage_Observed_At__c
            FROM Metadata_Evidence_Control__c WHERE Org_Id__c=:orgId FOR UPDATE];
        MetadataSnapshotCodec.require(rows.size()==1,'SNAPSHOT_STORAGE_CONTROL_REQUIRED'); return rows[0];
    }
    public static void recordMeasuredFloor(Decimal measuredKb) {
        MetadataEvidenceAuthorization.requireAdministrator(); MetadataEvidenceAuthorization.visibleControl();
        Metadata_Evidence_Control__c ledger=lockOrg(); String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot_Control__c> controls=[SELECT Active_Run__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId FOR UPDATE];
        System.OrgLimit nativeLimit=OrgLimits.getMap().get('DataStorageMB');
        MetadataSnapshotCodec.require(ledger.Active_Run__c==null && (controls.isEmpty()||controls[0].Active_Run__c==null)
            && nativeLimit!=null && measuredKb!=null && measuredKb>=nativeLimit.getValue()*1024
            && measuredKb<=nativeLimit.getLimit()*1024,'SNAPSHOT_MEASUREMENT_REJECTED');
        ledger.Storage_High_Water_KB__c=Math.max(measuredKb,ledger.Storage_High_Water_KB__c==null?0:ledger.Storage_High_Water_KB__c);
        ledger.Storage_Observed_At__c=System.now(); Boolean prior=writing; writing=true;
        try { update ledger; } finally { writing=prior; }
    }
    public static void charge(Integer count) {
        if(count==0) return;
        MetadataSnapshotCodec.require(count>0,'SNAPSHOT_STORAGE_INVALID');
        Metadata_Evidence_Control__c ledger=lockOrg();
        System.OrgLimit nativeLimit=OrgLimits.getMap().get('DataStorageMB');
        MetadataSnapshotCodec.require(nativeLimit!=null,'SNAPSHOT_STORAGE_UNAVAILABLE');
        Decimal previous=ledger.Storage_High_Water_KB__c==null?0:ledger.Storage_High_Water_KB__c;
        ledger.Storage_High_Water_KB__c=Math.max(previous,nativeLimit.getValue()*1024)+count*MetadataRetentionService.ESTIMATED_RECORD_KB;
        ledger.Storage_Observed_At__c=System.now();
        Boolean prior=writing; writing=true;
        try { update ledger; } finally { writing=prior; }
    }
}
