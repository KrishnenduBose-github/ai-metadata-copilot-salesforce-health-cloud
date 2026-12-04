public without sharing class MetadataLegacyRetirement {
    private static Set<Id> deletingIds=new Set<Id>();
    private static final Set<String> OBJECTS=new Set<String>{'Metadata_Usage__c','Metadata_Item__c','Metadata_Component_Version__c','Metadata_Snapshot__c'};
    public class ArchivePage {
        public String payload;
        public String digest;
        public Id afterId;
        public Integer count;
    }
    public static Boolean permitsDeletion(Id id) { return deletingIds.contains(id); }
    public static ArchivePage preview(String objectName,Id afterId) {
        authorize(objectName);
        String predicate=objectName=='Metadata_Snapshot__c'?'Format_Version__c=null':'Id!=null';
        if(afterId!=null) predicate+=' AND Id > :afterId';
        List<SObject> records=Database.query('SELECT '+fields(objectName)+' FROM '+objectName+' WHERE '+predicate+' ORDER BY Id LIMIT 25');
        return describe(objectName,records);
    }
    public static ArchivePage review(String objectName,List<Id> ids) {
        authorize(objectName); validateIds(objectName,ids);
        if(objectName=='Metadata_Snapshot__c') checkSnapshotReferences(ids);
        return describe(objectName,Database.query('SELECT '+fields(objectName)+' FROM '+objectName+' WHERE Id IN :ids ORDER BY Id'));
    }
    public static Integer removeReviewedBatch(String objectName,List<Id> ids,String expectedDigest) {
        authorize(objectName); validateIds(objectName,ids);
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg();
        Metadata_Evidence_Control__c control=[SELECT Paused__c,Active_Run__c,Reserved_KB__c,Refresh_Preparation__c,Current_Generation__c
            FROM Metadata_Evidence_Control__c WHERE Id=:ledger.Id];
        MetadataSnapshotCodec.require(control.Paused__c&&control.Active_Run__c==null&&control.Reserved_KB__c==0
            &&!MetadataRefreshPreparation.active(MetadataRefreshPreparation.decode(control.Refresh_Preparation__c))
            &&control.Current_Generation__c!=null,'RETIREMENT_REQUIRES_IDLE_PAUSE');
        String orgId=UserInfo.getOrganizationId();
        for(Metadata_Snapshot_Control__c snapshot:[SELECT Active_Run__c,Reserved_KB__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId FOR UPDATE])
            MetadataSnapshotCodec.require(snapshot.Active_Run__c==null&&(snapshot.Reserved_KB__c==null||snapshot.Reserved_KB__c==0),'RETIREMENT_SNAPSHOT_BUSY');
        List<SObject> records=Database.query('SELECT '+fields(objectName)+' FROM '+objectName+' WHERE Id IN :ids ORDER BY Id');
        MetadataSnapshotCodec.require(records.size()==ids.size()&&describe(objectName,records).digest==expectedDigest,'RETIREMENT_REVIEW_CHANGED');
        if(objectName=='Metadata_Item__c') MetadataSnapshotCodec.require([SELECT COUNT() FROM Metadata_Usage__c WHERE Source_Metadata__c IN :ids OR Target_Metadata__c IN :ids]==0,'RETIREMENT_DEPENDENCIES');
        if(objectName=='Metadata_Snapshot__c') {
            checkSnapshotReferences(ids);
            Set<String> keys=new Set<String>();
            for(SObject record:records) {
                MetadataSnapshotCodec.require(record.get('Format_Version__c')==null,'RETIREMENT_PROTECTED_SNAPSHOT'); keys.add((String)record.get('Snapshot_Key__c'));
            }
            MetadataSnapshotCodec.require([SELECT COUNT() FROM Metadata_Component_Version__c WHERE Snapshot_Key__c IN :keys]==0
                &&[SELECT COUNT() FROM Deployment_Assessment__c WHERE Source_Snapshot__c IN :ids OR Target_Snapshot__c IN :ids]==0,
                'RETIREMENT_DEPENDENCIES');
        }
        Savepoint before=Database.setSavepoint();
        try { deletingIds.addAll(ids); delete records; }
        catch(Exception failure) { Database.rollback(before); throw failure; }
        finally { deletingIds.clear(); }
        return records.size();
    }
    private static void checkSnapshotReferences(List<Id> ids) {
        MetadataSnapshotCodec.require([SELECT COUNT() FROM Deployment_Assessment__c WHERE Source_Snapshot__c IN :ids OR Target_Snapshot__c IN :ids]==0
            &&[SELECT COUNT() FROM Metadata_Snapshot_Control__c WHERE Current_Snapshot__c IN :ids OR Previous_Snapshot__c IN :ids]==0
            &&[SELECT COUNT() FROM Metadata_Snapshot_Run__c WHERE Snapshot__c IN :ids]==0
            &&[SELECT COUNT() FROM Metadata_Snapshot_Part__c WHERE Snapshot__c IN :ids]==0,'RETIREMENT_DEPENDENCIES');
    }
    private static void authorize(String objectName) {
        MetadataEvidenceAuthorization.requireAdministrator(); MetadataEvidenceAuthorization.visibleControl();
        MetadataSnapshotCodec.require(OBJECTS.contains(objectName),'RETIREMENT_OBJECT');
    }
    private static void validateIds(String objectName,List<Id> ids) {
        MetadataSnapshotCodec.require(ids!=null&&!ids.isEmpty()&&ids.size()<=25&&new Set<Id>(ids).size()==ids.size(),'RETIREMENT_BATCH');
        for(Id id:ids) MetadataSnapshotCodec.require(id!=null&&id.getSObjectType().getDescribe().getName()==objectName,'RETIREMENT_OBJECT');
    }
    private static String fields(String objectName) {
        List<String> names=new List<String>(Schema.getGlobalDescribe().get(objectName).getDescribe().fields.getMap().keySet()); names.sort(); return String.join(names,',');
    }
    private static ArchivePage describe(String objectName,List<SObject> records) {
        ArchivePage page=new ArchivePage(); page.count=records.size();
        page.payload=MetadataEvidenceModel.canonicalJson(JSON.deserializeUntyped(JSON.serialize(new Map<String,Object>{
            'format'=>'metadata-legacy-archive-v1','orgId'=>UserInfo.getOrganizationId(),'object'=>objectName,'records'=>records})));
        page.digest=MetadataEvidenceModel.digest(page.payload); if(!records.isEmpty()) page.afterId=records[records.size()-1].Id;
        return page;
    }
}
