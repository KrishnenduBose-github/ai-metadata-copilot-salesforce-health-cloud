public without sharing class MetadataRefreshPreparation {
    @TestVisible private static Boolean writing=false;
    @TestVisible private static Boolean dispatchJobs=true;
    private static Boolean starting=false;
    public class State {
        public String token;
        public String stage;
        public String message;
        public String jobId;
        public String wakeupId;
        public Id requestedBy;
        public Datetime startedAt;
        public Datetime nextCheckAt;
        public String policyDigest;
        public Id current;
        public Boolean cleanupOnly=false;
        public String observation;
        public Decimal availableKb;
        public Decimal requiredKb;
    }
    public static Boolean internalWrite() { return writing; }
    public static Boolean startingCapture() { return starting; }
    public static Boolean active(State state) { return state!=null&&new Set<String>{'Cleanup','Planning','WaitingForStorage'}.contains(state.stage); }
    public static State decode(String payload) { return String.isBlank(payload)?null:(State)JSON.deserialize(payload,State.class); }
    public static State read() {
        Id visible=MetadataEvidenceAuthorization.visibleControl();
        return decode([SELECT Refresh_Preparation__c FROM Metadata_Evidence_Control__c WHERE Id=:visible].Refresh_Preparation__c);
    }
    public static Boolean blocksWrites() {
        if(writing||starting) return false;
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Evidence_Control__c> controls=[SELECT Refresh_Preparation__c FROM Metadata_Evidence_Control__c WHERE Org_Id__c=:orgId];
        return !controls.isEmpty()&&active(decode(controls[0].Refresh_Preparation__c));
    }
    public static void request(Boolean cleanupOnly) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg();
        Metadata_Evidence_Control__c control=load(ledger.Id);
        MetadataSnapshotCodec.require(control.Id==MetadataEvidenceAuthorization.visibleControl(),'EVIDENCE_RESTRICTED');
        State previous=decode(control.Refresh_Preparation__c);
        if(control.Active_Run__c!=null||active(previous)) return;
        MetadataSnapshotCodec.require(control.Enabled__c&&!control.Paused__c&&control.Refresh_Storage_Enabled__c&&control.Reserved_KB__c==0,'EVIDENCE_PAUSED');
        idleSnapshots();
        State state=new State(); state.token=EncodingUtil.convertToHex(Crypto.generateAesKey(128));
        state.stage='Cleanup'; state.message=control.Current_Generation__c==null?'Preparing storage before the first verified refresh.':'Preparing storage. Current verified results remain available.';
        state.startedAt=System.now(); state.requestedBy=UserInfo.getUserId(); state.cleanupOnly=cleanupOnly;
        state.policyDigest=MetadataEvidenceModel.digest(control.Policy__c); state.current=control.Current_Generation__c;
        control.Previous_Generation__c=null;
        // One watchdog bounds a lost or failed queue chain; the same slot handles measurement waits.
        Savepoint before=Database.setSavepoint();
        try { state.wakeupId=schedule(state,60); enqueue(control,state,null); save(control,state); }
        catch(Exception failure) { Database.rollback(before); throw failure; }
    }
    public static void cancel() {
        MetadataEvidenceAuthorization.requireAdministrator(); Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg();
        State state=read(); if(!active(state)) return;
        state.stage='Cancelled'; state.message='Preparation cancelled. Current verified metadata is retained.';
        stopWakeup(state); save(load(ledger.Id),state);
    }
    public static void wake(String token) {
        if(!System.isScheduled()) MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg();
        Metadata_Evidence_Control__c control=load(ledger.Id); State state=decode(control.Refresh_Preparation__c);
        if(!active(state)||state.token!=token||state.requestedBy!=UserInfo.getUserId()) return;
        if(state.stage=='WaitingForStorage'&&state.nextCheckAt!=null&&System.now()<state.nextCheckAt) return;
        if(state.stage!='WaitingForStorage'&&System.now()<state.startedAt.addMinutes(60)) return;
        if(System.now()>=state.startedAt.addMinutes(60)||state.stage!='WaitingForStorage') {
            state.stage='Failed'; state.message='Storage preparation timed out. Current metadata is retained. Start a new refresh to try again.';
            state.wakeupId=null; state.nextCheckAt=null; save(control,state); return;
        }
        state.wakeupId=scheduleAt(state,state.startedAt.addMinutes(60));
        state.nextCheckAt=null; enqueue(control,state,null); save(control,state);
    }
    public static void step(String token,String jobId,MetadataRefreshPlan planner) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Id visible=MetadataEvidenceAuthorization.visibleControl(); Metadata_Evidence_Control__c initial=load(visible);
        State state=decode(initial.Refresh_Preparation__c);
        if(!active(state)||state.token!=token||!sameJob(state.jobId,jobId)) return;
        Map<String,Object> report;
        if(state.stage=='Planning') {
            System.OrgLimit api=OrgLimits.getMap().get('DailyApiRequests');
            MetadataSnapshotCodec.require(api!=null&&api.getLimit()-api.getValue()>=6000,'EVIDENCE_API_HEADROOM');
            if(planner==null) planner=new MetadataRefreshPlan();
            report=MetadataRefreshPlannerSource.collect(planner.offset(),16);
        }
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg(); Metadata_Evidence_Control__c control=load(ledger.Id);
        State locked=decode(control.Refresh_Preparation__c);
        if(!active(locked)||locked.token!=token||!sameJob(locked.jobId,jobId)) return;
        MetadataSnapshotCodec.require(System.now()<state.startedAt.addMinutes(60),'PREPARATION_TIMEOUT');
        MetadataSnapshotCodec.require(control.Enabled__c&&!control.Paused__c&&control.Refresh_Storage_Enabled__c&&control.Active_Run__c==null
            &&control.Reserved_KB__c==0&&control.Current_Generation__c==state.current
            &&MetadataEvidenceModel.digest(control.Policy__c)==state.policyDigest,'PREPARATION_STATE_CHANGED');
        idleSnapshots();
        Savepoint before=Database.setSavepoint();
        writing=true;
        try {
            if(state.stage=='Cleanup') {
                if(MetadataEvidenceRetention.removeBatch()>0) { enqueue(control,state,null); save(control,state); return; }
                if(state.cleanupOnly) { state.stage='Completed'; state.message='Eligible old metadata payloads removed. Referenced history is retained.'; finish(control,state); return; }
                state.stage='Planning'; state.message='Planning refresh against current org metadata.'; enqueue(control,state,new MetadataRefreshPlan()); save(control,state); return;
            }
            if(state.stage=='WaitingForStorage') {
                MetadataStorageBudget.reconcileRefresh((Map<String,Object>)JSON.deserializeUntyped(state.observation),state.token);
                state.observation=null; state.stage='Planning'; state.message='Storage measured. Rechecking the metadata plan.';
                enqueue(control,state,new MetadataRefreshPlan()); save(control,state); return;
            }
            planner.append(report);
            if(!planner.complete()) { enqueue(control,state,planner); save(control,state); return; }
            Map<String,Object> plan=planner.finish();
            MetadataSnapshotCodec.require(plan.get('fitsCandidateBudget')==true,'EVIDENCE_PLANNER_BUDGET');
            Integer rows=(Integer)plan.get('admittedRows');
            MetadataRetentionService.CapacityPolicy budget=MetadataEvidenceCapture.storagePolicy(false);
            System.OrgLimit nativeLimit=OrgLimits.getMap().get('DataStorageMB');
            Decimal reserve=Math.max(Math.max(1024,nativeLimit.getLimit()*1024*0.1),
                Math.max(budget.reserveKb,MetadataStorageBudget.snapshotPolicy().reserveKb));
            state.requiredKb=rows*MetadataRetentionService.ESTIMATED_RECORD_KB+reserve;
            state.availableKb=nativeLimit.getLimit()*1024 - Math.max(nativeLimit.getValue()*1024,budget.accountedKb);
            if(!MetadataRetentionService.canStoreEvidenceRecords(rows,control.Storage_Reserve_KB__c)) {
                // Never give deletion credit or lower the reserve to admit a run.
                state.observation=JSON.serialize(MetadataStorageBudget.observeRefresh(state.token));
                state.stage='WaitingForStorage'; state.message='Waiting for stable storage measurements. Current metadata remains available.';
                MetadataSnapshotCodec.require(System.now().addMinutes(15)<state.startedAt.addMinutes(60),'PREPARATION_TIMEOUT');
                state.nextCheckAt=System.now().addMinutes(15); stopWakeup(state); state.wakeupId=scheduleAt(state,state.nextCheckAt); save(control,state); return;
            }
            Map<String,Object> policy=(Map<String,Object>)JSON.deserializeUntyped(control.Policy__c);
            policy.put('packedPlan',plan); policy.put('maxStagingRows',rows-2);
            // The source ceiling stays administrator-controlled; planning cannot broaden it.
            MetadataSnapshotCodec.require((Integer)policy.get('maxItems')>=(Integer)plan.get('sourceCount'),'EVIDENCE_INVENTORY_BUDGET');
            control.Policy__c=JSON.serialize(policy); control.Policy_Version__c='managed-refresh-v1:'+state.token;
            state.stage='Capture'; state.message='Capacity verified. Refresh capture started.'; finish(control,state);
            starting=true;
            try { MetadataEvidenceCapture.request(); } finally { starting=false; }
        } catch(Exception failure) {
            Database.rollback(before);
            state.stage='Failed'; state.message=failureMessage(failure,state);
            finish(load(ledger.Id),state);
            throw failure;
        }
        finally { writing=false; }
    }
    public static void failed(String token,String jobId,Exception failure) {
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg(); Metadata_Evidence_Control__c control=load(ledger.Id);
        State state=decode(control.Refresh_Preparation__c);
        if(!active(state)||state.token!=token||!sameJob(state.jobId,jobId)||state.requestedBy!=UserInfo.getUserId()) return;
        state.stage='Failed'; state.message=failureMessage(failure,state); finish(control,state);
    }
    public static void cleanupFailed(Exception failure) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg(); Metadata_Evidence_Control__c control=load(ledger.Id);
        State state=decode(control.Refresh_Preparation__c); if(active(state)||control.Active_Run__c!=null) return;
        if(state==null) state=new State(); state.stage='CleanupWarning';
        state.message='Refresh finished; old payload cleanup failed: '+failure.getMessage(); save(control,state);
    }
    public static void wakeupFailed(String token,Exception failure) {
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg(); Metadata_Evidence_Control__c control=load(ledger.Id);
        State state=decode(control.Refresh_Preparation__c);
        if(!active(state)||state.token!=token||state.requestedBy!=UserInfo.getUserId()) return;
        state.stage='Failed'; state.message='Storage continuation failed: '+failure.getMessage();
        state.wakeupId=null; state.nextCheckAt=null; save(control,state);
    }
    private static void save(Metadata_Evidence_Control__c control,State state) {
        Boolean prior=writing; writing=true;
        try { control.Refresh_Preparation__c=JSON.serialize(state); update control; } finally { writing=prior; }
    }
    @TestVisible private static Boolean sameJob(String stored,String callback) {
        return stored==callback||MetadataEvidenceModel.sameAsyncJob(stored,callback);
    }
    private static void finish(Metadata_Evidence_Control__c control,State state) { stopWakeup(state); state.nextCheckAt=null; save(control,state); }
    private static String failureMessage(Exception failure,State state) {
        String code=failure.getMessage();
        if(code=='RECONCILIATION_NO_SAFE_REDUCTION') return 'Insufficient verified storage capacity. This refresh requires '+state.requiredKb
            +' KB including reserve; '+state.availableKb+' KB is available before reserve. No safe accounting reduction was established. Current metadata is retained.';
        if(code=='EVIDENCE_API_HEADROOM') return 'Refresh requires at least 6,000 available API requests before planning can continue. Current metadata is retained.';
        if(code=='RECONCILIATION_MEASUREMENT_CHANGED'||code=='RECONCILIATION_STATE_CHANGED') return 'Storage or protected data changed during measurement. Start a new refresh to obtain a fresh observation. Current metadata is retained.';
        return code;
    }
    private static void enqueue(Metadata_Evidence_Control__c control,State state,MetadataRefreshPlan planner) {
        state.jobId=dispatchJobs?String.valueOf(Database.executeBatch(new MetadataRefreshWorker(state.token,planner),1)):'test-refresh-job';
    }
    private static String schedule(State state,Integer minutes) { return scheduleAt(state,System.now().addMinutes(minutes)); }
    private static String scheduleAt(State state,Datetime at) {
        if(!dispatchJobs) return null;
        return System.schedule('MetadataRefresh:'+state.token+':'+at.getTime(),cronAt(at),new MetadataRefreshWakeup(state.token));
    }
    @TestVisible private static String cronAt(Datetime at) { return at.addSeconds(1).format('s m H d M ? yyyy'); }
    private static void stopWakeup(State state) { if(state.wakeupId!=null) { System.abortJob(state.wakeupId); state.wakeupId=null; } }
    public static void afterCapture(Id runId,String jobId) {
        Metadata_Evidence_Run__c run=[SELECT Status__c,Control__c,Job_Id__c FROM Metadata_Evidence_Run__c WHERE Id=:runId];
        if(!MetadataEvidenceModel.sameAsyncJob(run.Job_Id__c,jobId)) return;
        Metadata_Evidence_Control__c control=load(run.Control__c);
        if(!control.Refresh_Storage_Enabled__c||control.Paused__c||control.Active_Run__c!=null
            ||!new Set<String>{'Published','Incomplete'}.contains(run.Status__c)) return;
        try { request(true); } catch(Exception failure) { cleanupFailed(failure); }
    }
    private static void idleSnapshots() {
        String orgId=UserInfo.getOrganizationId();
        for(Metadata_Snapshot_Control__c snapshot:[SELECT Active_Run__c,Reserved_KB__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId FOR UPDATE])
            MetadataSnapshotCodec.require(snapshot.Active_Run__c==null&&(snapshot.Reserved_KB__c==null||snapshot.Reserved_KB__c==0),'PREPARATION_SNAPSHOT_BUSY');
    }
    private static Metadata_Evidence_Control__c load(Id id) {
        return [SELECT Id,Enabled__c,Paused__c,Refresh_Storage_Enabled__c,Refresh_Preparation__c,Policy__c,Policy_Version__c,
            Current_Generation__c,Active_Run__c,Reserved_KB__c,Storage_Reserve_KB__c FROM Metadata_Evidence_Control__c WHERE Id=:id];
    }
}
