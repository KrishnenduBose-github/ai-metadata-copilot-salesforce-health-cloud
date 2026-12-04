public without sharing class MetadataStorageBudget {
    private static Boolean writing=false;
    private static Boolean reconciliationWriting=false;
    @TestVisible private static Decimal reconciliationUsedMb;
    @TestVisible private static Decimal reconciliationLimitMb;
    @TestVisible private static Datetime reconciliationNow;
    public class ReconciliationReview {
        public Id observationId;
        public String digest;
        public Decimal floorKb;
        public Datetime eligibleAt;
    }
    public static Boolean internalWrite() { return writing; }
    public static MetadataRetentionService.CapacityPolicy snapshotPolicy() {
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot_Control__c> rows=[SELECT Storage_Reserve_KB__c,Reserved_KB__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId];
        MetadataRetentionService.CapacityPolicy policy=new MetadataRetentionService.CapacityPolicy();
        if(!rows.isEmpty()) {
            policy.configured=true;
            policy.reserveKb=rows[0].Storage_Reserve_KB__c==null?0:rows[0].Storage_Reserve_KB__c;
            policy.reservedKb=rows[0].Reserved_KB__c==null?0:rows[0].Reserved_KB__c;
        }
        MetadataSnapshotCodec.require(policy.reserveKb>=0&&policy.reservedKb>=0,'SNAPSHOT_STORAGE_INVALID'); return policy;
    }
    public static Metadata_Evidence_Control__c lockOrg() {
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Evidence_Control__c> rows=[SELECT Id,Active_Run__c,Reserved_KB__c,Storage_Reserve_KB__c,Storage_High_Water_KB__c,Storage_Observed_At__c,Snapshot_Storage_Measured_At__c
            FROM Metadata_Evidence_Control__c WHERE Org_Id__c=:orgId FOR UPDATE];
        MetadataSnapshotCodec.require(rows.size()==1,'SNAPSHOT_STORAGE_CONTROL_REQUIRED'); return rows[0];
    }
    public static Boolean hasSnapshotReading(Id visibleLedgerId) {
        String orgId=UserInfo.getOrganizationId();
        return [SELECT COUNT() FROM Metadata_Evidence_Control__c
            WHERE Id=:visibleLedgerId AND Org_Id__c=:orgId AND Snapshot_Storage_Measured_At__c!=null]==1;
    }
    public static void recordMeasuredFloor(Decimal measuredKb) {
        MetadataEvidenceAuthorization.requireAdministrator(); MetadataEvidenceAuthorization.visibleControl();
        Metadata_Evidence_Control__c ledger=lockOrg(); String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot_Control__c> controls=[SELECT Active_Run__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId FOR UPDATE];
        System.OrgLimit nativeLimit=OrgLimits.getMap().get('DataStorageMB');
        Decimal usedKb=reconciliationUsedMb==null?(nativeLimit==null?null:nativeLimit.getValue()*1024):reconciliationUsedMb*1024;
        Decimal maximumKb=reconciliationLimitMb==null?(nativeLimit==null?null:nativeLimit.getLimit()*1024):reconciliationLimitMb*1024;
        MetadataSnapshotCodec.require(ledger.Active_Run__c==null && (controls.isEmpty()||controls[0].Active_Run__c==null)
            && nativeLimit!=null && measuredKb!=null && measuredKb>=usedKb
            && measuredKb<=maximumKb,'SNAPSHOT_MEASUREMENT_REJECTED');
        ledger.Storage_High_Water_KB__c=Math.max(measuredKb.setScale(0,System.RoundingMode.CEILING),
            ledger.Storage_High_Water_KB__c==null?0:ledger.Storage_High_Water_KB__c);
        ledger.Snapshot_Storage_Measured_At__c=System.now();
        ledger.Storage_Observed_At__c=ledger.Snapshot_Storage_Measured_At__c;
        writeLedger(ledger);
    }
    public static void charge(Integer count) {
        charge(count,false);
    }
    public static void chargeSnapshotStart() {
        MetadataSnapshotCodec.require(MetadataSnapshotLifecycle.internalWrite(),'SNAPSHOT_STORAGE_INVALID');
        charge(1,true);
    }
    private static void charge(Integer count,Boolean consumeSnapshotReading) {
        if(count==0) return;
        MetadataSnapshotCodec.require(count>0,'SNAPSHOT_STORAGE_INVALID');
        Metadata_Evidence_Control__c ledger=lockOrg();
        if(consumeSnapshotReading) {
            MetadataSnapshotCodec.require(ledger.Snapshot_Storage_Measured_At__c!=null,'SNAPSHOT_STORAGE_MEASUREMENT_REQUIRED');
            ledger.Snapshot_Storage_Measured_At__c=null;
        }
        System.OrgLimit nativeLimit=OrgLimits.getMap().get('DataStorageMB');
        MetadataSnapshotCodec.require(nativeLimit!=null,'SNAPSHOT_STORAGE_UNAVAILABLE');
        Decimal previous=ledger.Storage_High_Water_KB__c==null?0:ledger.Storage_High_Water_KB__c;
        Decimal usedKb=reconciliationUsedMb==null?nativeLimit.getValue()*1024:reconciliationUsedMb*1024;
        ledger.Storage_High_Water_KB__c=Math.max(previous,usedKb)+count*MetadataRetentionService.ESTIMATED_RECORD_KB;
        ledger.Storage_Observed_At__c=System.now();
        writeLedger(ledger);
    }
    private static void writeLedger(Metadata_Evidence_Control__c ledger) {
        Boolean prior=writing; writing=true;
        try { update ledger; } finally { writing=prior; }
    }

    public static ReconciliationReview observeReconciliation(List<Id> deletedPartIds,String cleanupDigest) {
        Metadata_Evidence_Control__c ledger=reconciliationLock();
        MetadataSnapshotCodec.require(cleanupDigest!=null&&Pattern.matches('[a-f0-9]{64}',cleanupDigest),'RECONCILIATION_CLEANUP_PROOF');
        List<Id> ids=validateDeletedParts(deletedPartIds,ledger.Id);
        Decimal used=nativeReconciliationKb(false),maximum=nativeReconciliationKb(true);
        Decimal floor=(used+1024+2*MetadataRetentionService.ESTIMATED_RECORD_KB).setScale(0,System.RoundingMode.CEILING);
        requireReconciliationCapacity(ledger,floor,maximum);
        Savepoint before=Database.setSavepoint();
        try {
            MetadataSnapshotCodec.require(MetadataRetentionService.reserveRecords(1),'RECONCILIATION_AUDIT_STORAGE');
            ledger=lockOrg();
            Map<String,Object> proof=new Map<String,Object>{'format'=>'storage-reconciliation-v1','orgId'=>UserInfo.getOrganizationId(),
                'cleanupDigest'=>cleanupDigest,'deletedPartIds'=>ids,'usedKb'=>used,'maximumKb'=>maximum,
                'measuredAt'=>reconciliationClock(),'stateDigest'=>reconciliationState(ledger),'floorKb'=>floor};
            Metadata_Storage_Reconciliation__c observation=new Metadata_Storage_Reconciliation__c(
                Reconciliation_Key__c=MetadataEvidenceModel.digest(EncodingUtil.convertToHex(Crypto.generateAesKey(128))),
                Org_Id__c=UserInfo.getOrganizationId(),Stage__c='Observed',Measured_At__c=reconciliationClock(),Floor_KB__c=floor,
                Proof__c=JSON.serialize(proof));
            observation.Proof_Digest__c=MetadataEvidenceModel.digest(observation.Proof__c);
            insertReconciliation(observation);
            ReconciliationReview result=new ReconciliationReview(); result.observationId=observation.Id;
            result.digest=observation.Proof_Digest__c; result.floorKb=floor; result.eligibleAt=observation.Measured_At__c.addMinutes(15);
            return result;
        } catch(Exception failed) { Database.rollback(before); throw failed; }
    }

    public static Map<String,Object> observeRefresh(String token) {
        MetadataSnapshotCodec.require(MetadataRefreshPreparation.internalWrite(),'RECONCILIATION_RESTRICTED');
        Metadata_Evidence_Control__c ledger=lockOrg();
        Decimal used=nativeReconciliationKb(false),maximum=nativeReconciliationKb(true);
        Decimal floor=used+1024+4;
        requireReconciliationCapacity(ledger,floor,maximum);
        MetadataSnapshotCodec.require(MetadataRetentionService.reserveRecords(1),'RECONCILIATION_AUDIT_STORAGE');
        ledger=lockOrg();
        Map<String,Object> proof=new Map<String,Object>{'format'=>'managed-refresh-storage-v1','token'=>token,
            'usedKb'=>used,'maximumKb'=>maximum,'floorKb'=>floor,'measuredAt'=>reconciliationClock(),
            'stateDigest'=>reconciliationState(ledger)};
        String payload=JSON.serialize(proof);
        insertReconciliation(new Metadata_Storage_Reconciliation__c(Reconciliation_Key__c=MetadataEvidenceModel.digest('refresh-observed:'+token),
            Org_Id__c=UserInfo.getOrganizationId(),Stage__c='Observed',Measured_At__c=reconciliationClock(),Floor_KB__c=floor,
            Proof__c=payload,Proof_Digest__c=MetadataEvidenceModel.digest(payload)));
        return proof;
    }
    public static void reconcileRefresh(Map<String,Object> proof,String token) {
        MetadataSnapshotCodec.require(MetadataRefreshPreparation.internalWrite()&&proof!=null
            &&proof.get('format')=='managed-refresh-storage-v1'&&proof.get('token')==token,'RECONCILIATION_RESTRICTED');
        String observedKey=MetadataEvidenceModel.digest('refresh-observed:'+token),appliedKey=MetadataEvidenceModel.digest('refresh-applied:'+token);
        List<Metadata_Storage_Reconciliation__c> observations=[SELECT Proof__c,Proof_Digest__c FROM Metadata_Storage_Reconciliation__c
            WHERE Reconciliation_Key__c=:observedKey AND Org_Id__c=:UserInfo.getOrganizationId()];
        MetadataSnapshotCodec.require(observations.size()==1
            &&observations[0].Proof_Digest__c==MetadataEvidenceModel.digest(observations[0].Proof__c)
            &&MetadataEvidenceModel.canonicalJson(JSON.deserializeUntyped(observations[0].Proof__c))==MetadataEvidenceModel.canonicalJson(proof)
            &&[SELECT COUNT() FROM Metadata_Storage_Reconciliation__c WHERE Reconciliation_Key__c=:appliedKey]==0,'RECONCILIATION_PROOF_INVALID');
        Datetime measured=(Datetime)JSON.deserialize(JSON.serialize(proof.get('measuredAt')),Datetime.class);
        MetadataSnapshotCodec.require(reconciliationClock()>=measured.addMinutes(15)&&reconciliationClock()<=measured.addMinutes(60),'RECONCILIATION_MEASUREMENT_WINDOW');
        Metadata_Evidence_Control__c ledger=lockOrg();
        MetadataSnapshotCodec.require((String)proof.get('stateDigest')==reconciliationState(ledger),'RECONCILIATION_STATE_CHANGED');
        Decimal used=nativeReconciliationKb(false),maximum=nativeReconciliationKb(true),floor=used+1024+4;
        MetadataSnapshotCodec.require(used==Decimal.valueOf(String.valueOf(proof.get('usedKb')))
            &&maximum==Decimal.valueOf(String.valueOf(proof.get('maximumKb'))),'RECONCILIATION_MEASUREMENT_CHANGED');
        requireReconciliationCapacity(ledger,floor,maximum);
        MetadataSnapshotCodec.require(MetadataRetentionService.reserveRecords(1),'RECONCILIATION_AUDIT_STORAGE');
        Decimal previous=ledger.Storage_High_Water_KB__c;
        ledger.Storage_High_Water_KB__c=floor; ledger.Storage_Observed_At__c=reconciliationClock(); ledger.Snapshot_Storage_Measured_At__c=null;
        writeLedger(ledger);
        String payload=JSON.serialize(new Map<String,Object>{'format'=>'managed-refresh-storage-v1','token'=>token,
            'previousFloorKb'=>previous,'floorKb'=>floor,'usedKb'=>used,'measurementHeadroomKb'=>1024,'auditRowsKb'=>4});
        insertReconciliation(new Metadata_Storage_Reconciliation__c(Reconciliation_Key__c=appliedKey,Observation_Key__c=observedKey,
            Org_Id__c=UserInfo.getOrganizationId(),Stage__c='Applied',Measured_At__c=reconciliationClock(),Floor_KB__c=floor,
            Proof__c=payload,Proof_Digest__c=MetadataEvidenceModel.digest(payload)));
    }

    public static ReconciliationReview reconcile(Id observationId,String expectedDigest) {
        Metadata_Evidence_Control__c ledger=reconciliationLock();
        List<Metadata_Storage_Reconciliation__c> rows=[SELECT Id,Org_Id__c,Stage__c,Measured_At__c,Floor_KB__c,
            Reconciliation_Key__c,Proof__c,Proof_Digest__c FROM Metadata_Storage_Reconciliation__c WHERE Id=:observationId];
        MetadataSnapshotCodec.require(rows.size()==1,'RECONCILIATION_PROOF_REQUIRED');
        Metadata_Storage_Reconciliation__c observation=rows[0];
        String appliedKey=MetadataEvidenceModel.digest('applied:'+observation.Reconciliation_Key__c);
        MetadataSnapshotCodec.require([SELECT COUNT() FROM Metadata_Storage_Reconciliation__c WHERE Reconciliation_Key__c=:appliedKey]==0,
            'RECONCILIATION_ALREADY_APPLIED');
        MetadataSnapshotCodec.require(observation.Org_Id__c==UserInfo.getOrganizationId()&&observation.Stage__c=='Observed'
            &&expectedDigest!=null&&expectedDigest.equals(observation.Proof_Digest__c)
            &&expectedDigest.equals(MetadataEvidenceModel.digest(observation.Proof__c)),'RECONCILIATION_PROOF_INVALID');
        Datetime measured=observation.Measured_At__c;
        MetadataSnapshotCodec.require(reconciliationClock()>=measured.addMinutes(15)&&reconciliationClock()<=measured.addMinutes(60),
            'RECONCILIATION_MEASUREMENT_WINDOW');
        Map<String,Object> proof=(Map<String,Object>)JSON.deserializeUntyped(observation.Proof__c);
        MetadataSnapshotCodec.require(proof.get('format')=='storage-reconciliation-v1'&&proof.get('orgId')==UserInfo.getOrganizationId(),
            'RECONCILIATION_PROOF_INVALID');
        List<Id> ids=new List<Id>(); for(Object id:(List<Object>)proof.get('deletedPartIds')) ids.add((Id)String.valueOf(id));
        validateDeletedParts(ids,ledger.Id);
        MetadataSnapshotCodec.require(String.valueOf(proof.get('stateDigest')).equals(reconciliationState(ledger)),
            'RECONCILIATION_STATE_CHANGED');
        Decimal used=nativeReconciliationKb(false),maximum=nativeReconciliationKb(true);
        MetadataSnapshotCodec.require(used==Decimal.valueOf(String.valueOf(proof.get('usedKb')))
            &&maximum==Decimal.valueOf(String.valueOf(proof.get('maximumKb'))),'RECONCILIATION_MEASUREMENT_CHANGED');
        Decimal floor=(used+1024+2*MetadataRetentionService.ESTIMATED_RECORD_KB).setScale(0,System.RoundingMode.CEILING);
        MetadataSnapshotCodec.require(floor==observation.Floor_KB__c,'RECONCILIATION_PROOF_INVALID');
        requireReconciliationCapacity(ledger,floor,maximum);
        Decimal previous=ledger.Storage_High_Water_KB__c;
        Savepoint before=Database.setSavepoint();
        try {
            MetadataSnapshotCodec.require(MetadataRetentionService.reserveRecords(1),'RECONCILIATION_AUDIT_STORAGE');
            ledger.Storage_High_Water_KB__c=floor; ledger.Storage_Observed_At__c=reconciliationClock();
            ledger.Snapshot_Storage_Measured_At__c=null;
            writeLedger(ledger);
            Metadata_Storage_Reconciliation__c applied=new Metadata_Storage_Reconciliation__c(Reconciliation_Key__c=appliedKey,
                Org_Id__c=UserInfo.getOrganizationId(),Stage__c='Applied',Measured_At__c=reconciliationClock(),Floor_KB__c=floor,
                Observation_Key__c=observation.Reconciliation_Key__c,Proof__c=JSON.serialize(new Map<String,Object>{
                    'observationId'=>observation.Id,'observationDigest'=>expectedDigest,'previousFloorKb'=>previous,'floorKb'=>floor,
                    'usedKb'=>used,'measurementHeadroomKb'=>1024,'auditRowsKb'=>4,'stateDigest'=>proof.get('stateDigest')}));
            applied.Proof_Digest__c=MetadataEvidenceModel.digest(applied.Proof__c); insertReconciliation(applied);
            ReconciliationReview result=new ReconciliationReview(); result.observationId=observation.Id; result.digest=applied.Proof_Digest__c;
            result.floorKb=floor; return result;
        } catch(Exception failed) { Database.rollback(before); throw failed; }
    }

    private static Metadata_Evidence_Control__c reconciliationLock() {
        MetadataEvidenceAuthorization.requireAdministrator();
        Id visible=MetadataEvidenceAuthorization.visibleControl(); Metadata_Evidence_Control__c ledger=lockOrg();
        Metadata_Evidence_Control__c control=[SELECT Paused__c FROM Metadata_Evidence_Control__c WHERE Id=:ledger.Id];
        MetadataSnapshotCodec.require(visible==ledger.Id&&control.Paused__c&&ledger.Active_Run__c==null&&ledger.Reserved_KB__c==0,
            'RECONCILIATION_REQUIRES_IDLE_PAUSE');
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot_Control__c> snapshots=[SELECT Paused__c,Active_Run__c,Reserved_KB__c FROM Metadata_Snapshot_Control__c
            WHERE Org_Id__c=:orgId FOR UPDATE];
        for(Metadata_Snapshot_Control__c snapshot:snapshots) MetadataSnapshotCodec.require(snapshot.Paused__c
            &&snapshot.Active_Run__c==null&&(snapshot.Reserved_KB__c==null||snapshot.Reserved_KB__c==0),'RECONCILIATION_REQUIRES_IDLE_PAUSE');
        return ledger;
    }
    private static List<Id> validateDeletedParts(List<Id> ids,Id controlId) {
        MetadataSnapshotCodec.require(ids!=null&&!ids.isEmpty()&&ids.size()<=1000,'RECONCILIATION_CLEANUP_PROOF');
        Set<Id> uniqueIds=new Set<Id>(ids);
        MetadataSnapshotCodec.require(uniqueIds.size()==ids.size(),'RECONCILIATION_CLEANUP_PROOF');
        List<Metadata_Evidence_Part__c> deleted=[SELECT Id,IsDeleted,Org_Id__c,Generation__c,Generation__r.Org_Id__c,Generation__r.Status__c,
            Generation__r.Run__r.Org_Id__c,Generation__r.Run__r.Status__c,Generation__r.Run__r.Control__c,Generation__r.Run__r.Generation__c
            FROM Metadata_Evidence_Part__c WHERE Id IN :uniqueIds ALL ROWS];
        MetadataSnapshotCodec.require(deleted.size()==ids.size(),'RECONCILIATION_CLEANUP_PROOF');
        String orgId=UserInfo.getOrganizationId();
        MetadataSnapshotCodec.require([SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Org_Id__c=:orgId
            AND Generation__r.Status__c='Incomplete' AND IsDeleted=true ALL ROWS]==ids.size(),
            'RECONCILIATION_CLEANUP_PROOF');
        Set<Id> generations=new Set<Id>();
        for(Metadata_Evidence_Part__c part:deleted) {
            MetadataSnapshotCodec.require(part.IsDeleted&&part.Org_Id__c==UserInfo.getOrganizationId()
                &&part.Generation__r.Org_Id__c==part.Org_Id__c&&part.Generation__r.Status__c=='Incomplete'
                &&part.Generation__r.Run__r.Org_Id__c==part.Org_Id__c&&part.Generation__r.Run__r.Status__c=='Incomplete'
                &&part.Generation__r.Run__r.Control__c==controlId&&part.Generation__r.Run__r.Generation__c==part.Generation__c,
                'RECONCILIATION_CLEANUP_PROOF');
            generations.add(part.Generation__c);
        }
        MetadataSnapshotCodec.require([SELECT COUNT() FROM Metadata_Evidence_Part__c WHERE Generation__c IN :generations]==0
            &&[SELECT COUNT() FROM Metadata_Evidence_Reference__c WHERE Generation__c IN :generations]==0,'RECONCILIATION_CLEANUP_PROOF');
        List<Id> result=new List<Id>(uniqueIds); result.sort(); return result;
    }
    private static void requireReconciliationCapacity(Metadata_Evidence_Control__c ledger,Decimal floor,Decimal maximum) {
        MetadataSnapshotCodec.require(ledger.Storage_Reserve_KB__c!=null&&ledger.Storage_Reserve_KB__c>=0,'RECONCILIATION_STORAGE_UNAVAILABLE');
        Decimal reserve=Math.max(Math.max(1024,maximum*0.1),Math.max(ledger.Storage_Reserve_KB__c==null?0:ledger.Storage_Reserve_KB__c,
            snapshotPolicy().reserveKb));
        MetadataSnapshotCodec.require(ledger.Storage_High_Water_KB__c!=null&&floor<ledger.Storage_High_Water_KB__c
            &&floor+reserve<=maximum,'RECONCILIATION_NO_SAFE_REDUCTION');
    }
    private static String reconciliationState(Metadata_Evidence_Control__c ledger) {
        List<Metadata_Evidence_Part__c> parts=[SELECT Id,Generation__c,Org_Id__c,Part_Key__c,Payload_Digest__c,LastModifiedDate
            FROM Metadata_Evidence_Part__c ORDER BY Id LIMIT 1001];
        List<Metadata_Snapshot_Part__c> snapshots=[SELECT Id,Snapshot__c,Assessment__c,Part_Key__c,Payload_Digest__c,LastModifiedDate
            FROM Metadata_Snapshot_Part__c ORDER BY Id LIMIT 1001];
        List<Metadata_Evidence_Reference__c> references=[SELECT Id,Generation__c,Reference_Key__c,LastModifiedDate
            FROM Metadata_Evidence_Reference__c ORDER BY Id LIMIT 1001];
        MetadataSnapshotCodec.require(parts.size()<=1000&&snapshots.size()<=1000&&references.size()<=1000,'RECONCILIATION_INVENTORY_BOUND');
        List<Object> state=new List<Object>{ledger,parts,snapshots,references,
            [SELECT Id,Enabled__c,Paused__c,Fence__c,Policy__c,Policy_Version__c,Current_Generation__c,Previous_Generation__c,Refresh_Storage_Enabled__c
                FROM Metadata_Evidence_Control__c WHERE Id=:ledger.Id],
            [SELECT Id,Paused__c,Active_Run__c,Reserved_KB__c,Storage_Reserve_KB__c,LastModifiedDate FROM Metadata_Snapshot_Control__c ORDER BY Id]};
        for(String name:new List<String>{'Metadata_Item__c','Metadata_Usage__c','Metadata_Component_Version__c','Metadata_Snapshot__c',
            'Metadata_Evidence_Run__c','Metadata_Evidence_Generation__c','Metadata_Snapshot_Run__c',
            'Impact_Assessment__c','Optimization_Finding__c','Security_Finding__c','Security_Audit_Run__c',
            'Deployment_Assessment__c','Deployment_Finding__c','Documentation_Request__c'}) {
            state.add(new List<Object>{name,Database.query('SELECT COUNT(Id) total,MAX(LastModifiedDate) modified FROM '+name)});
        }
        return MetadataSnapshotCodec.digest(state);
    }
    private static Decimal nativeReconciliationKb(Boolean maximum) {
        System.OrgLimit storage=OrgLimits.getMap().get('DataStorageMB');
        Decimal used=reconciliationUsedMb==null?(storage==null?null:storage.getValue()):reconciliationUsedMb;
        Decimal limitMb=reconciliationLimitMb==null?(storage==null?null:storage.getLimit()):reconciliationLimitMb;
        MetadataSnapshotCodec.require(used!=null&&limitMb!=null&&used>=0&&limitMb>0&&used<=limitMb,'RECONCILIATION_STORAGE_UNAVAILABLE');
        return (maximum?limitMb:used)*1024;
    }
    private static Datetime reconciliationClock() { return reconciliationNow==null?System.now():reconciliationNow; }
    private static void insertReconciliation(Metadata_Storage_Reconciliation__c receipt) {
        Boolean previous=reconciliationWriting; reconciliationWriting=true;
        try { insert receipt; } finally { reconciliationWriting=previous; }
    }
    public static void guardReconciliations(List<Metadata_Storage_Reconciliation__c> rows,Boolean inserting) {
        for(Metadata_Storage_Reconciliation__c row:rows) if(!inserting||!reconciliationWriting
            ||row.Org_Id__c!=UserInfo.getOrganizationId()) row.addError('Storage reconciliation receipts are immutable and budget-controlled.');
    }
}
