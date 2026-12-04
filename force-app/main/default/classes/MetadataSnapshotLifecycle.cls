public without sharing class MetadataSnapshotLifecycle {
    @TestVisible private static Boolean writing=false;
    private static Boolean cleaning=false;
    public static Boolean internalWrite() { return writing; }
    public static Boolean cleanupWrite() { return cleaning; }
    private static final List<String> KINDS=new List<String>{'ApexClass','Flow','CustomField'};
    private static final Integer CAPTURE_ROWS=96;
    public class State {
        public String label;
        public Integer kind=0;
        public Integer sourceCount=0;
        public Integer included=0;
        public Integer excluded=0;
        public Integer rowBudget=CAPTURE_ROWS;
        public Integer rowsUsed=1;
        public MetadataEvidenceSource.Cursor cursor;
        public Map<String,Integer> counts=new Map<String,Integer>();
        public Set<Integer> done=new Set<Integer>();
        public List<MetadataEvidenceCoverage.Pin> pins=new List<MetadataEvidenceCoverage.Pin>();
        public Set<String> matchedPins=new Set<String>();
        public String policyJson;
        public Map<String,Object> policy() { return (Map<String,Object>)JSON.deserializeUntyped(policyJson); }
    }
    public static AiMetadataCopilotModels.DeploymentCaptureResponse request(String label) {
        MetadataEvidenceAuthorization.requireAdministrator(); MetadataSnapshotReader.requireOrg();
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg();
        Metadata_Snapshot_Control__c control=control(true);
        MetadataSnapshotCodec.require(control.Enabled__c,'SNAPSHOT_DISABLED');
        MetadataSnapshotCodec.require(!control.Paused__c && !control.Emergency_Stopped__c,'SNAPSHOT_PAUSED');
        if(control.Active_Run__c!=null) {
            Metadata_Snapshot_Run__c active=loadRun(control.Active_Run__c);
            MetadataSnapshotCodec.require(!terminal(active) && !expired(control,active),'SNAPSHOT_MANUAL_RESTART_REQUIRED');
            AiMetadataCopilotModels.DeploymentCaptureResponse joined=receipt(active); joined.joinedExistingRun=true;
            joined.message='Joined existing capture. '+joined.message; return joined;
        }
        State state=admitNewRun(control,ledger.Snapshot_Storage_Measured_At__c!=null);
        return start(control,state,label,false);
    }
    public static void describeAdmission(AiMetadataCopilotModels.DeploymentWorkspaceState workspace) {
        try {
            MetadataEvidenceAuthorization.requireAdministrator();
            Id visibleLedger=MetadataEvidenceAuthorization.visibleControl();
            Metadata_Snapshot_Control__c control=control(false);
            MetadataSnapshotCodec.require(control.Enabled__c,'SNAPSHOT_DISABLED');
            if(control.Active_Run__c!=null) {
                Metadata_Snapshot_Run__c active=loadRun(control.Active_Run__c);
                MetadataSnapshotCodec.require(!terminal(active) && !expired(control,active),'SNAPSHOT_MANUAL_RESTART_REQUIRED');
                workspace.captureBlockerCode='SNAPSHOT_CAPTURE_ACTIVE';
            } else {
                admitNewRun(control,MetadataStorageBudget.hasSnapshotReading(visibleLedger));
                workspace.snapshotRestartReady=true;
                workspace.paused=control.Paused__c || control.Emergency_Stopped__c;
                workspace.snapshotStorageReady=!workspace.paused;
                workspace.captureBlockerCode=workspace.paused?'SNAPSHOT_PAUSED':null;
            }
        } catch(MetadataEvidenceAuthorization.AccessException denied) {
            workspace.captureBlockerCode=denied.getMessage();
        } catch(MetadataSnapshotCodec.SnapshotException blocked) {
            workspace.captureBlockerCode=blocked.getMessage();
        }
        if(workspace.captureBlockerCode!=null) {
            String message=admissionMessage(workspace.captureBlockerCode);
            workspace.setupMessage=workspace.paused && workspace.captureBlockerCode!='SNAPSHOT_PAUSED'
                ? 'Capture is paused. '+message : message;
        }
    }
    private static String admissionMessage(String code) {
        switch on code {
            when 'SNAPSHOT_DISABLED' { return 'Compact snapshot capture is disabled.'; }
            when 'SNAPSHOT_PAUSED' { return 'Capture is paused. An administrator can explicitly start a fresh capture.'; }
            when 'SNAPSHOT_CAPTURE_ACTIVE' { return 'A snapshot capture is in progress.'; }
            when 'SNAPSHOT_MANUAL_RESTART_REQUIRED' { return 'Ask a metadata administrator to stop the stalled capture before recording a new storage reading.'; }
            when 'SNAPSHOT_STORAGE_MEASUREMENT_REQUIRED' { return 'A metadata administrator must record a new verified storage reading before starting a capture.'; }
            when 'SNAPSHOT_STORAGE_BLOCKED' { return 'There is insufficient storage for a new capture and the required reserve.'; }
            when 'SNAPSHOT_POLICY_REQUIRED', 'SNAPSHOT_EXCEPTION_POLICY_INVALID' { return 'Ask a metadata administrator to validate the snapshot capture policy.'; }
            when 'EVIDENCE_ADMIN_REQUIRED' { return 'Only a designated metadata administrator can start a capture.'; }
            when else { return 'Snapshot capture admission is unavailable. Ask a metadata administrator to check configuration and access.'; }
        }
    }
    private static State admitNewRun(Metadata_Snapshot_Control__c control,Boolean hasReading) {
        MetadataSnapshotCodec.require(hasReading,'SNAPSHOT_STORAGE_MEASUREMENT_REQUIRED');
        State state=new State();
        Map<String,Object> policy;
        try {
            Object decoded=String.isBlank(control.Policy__c)?null:JSON.deserializeUntyped(control.Policy__c);
            MetadataSnapshotCodec.require(decoded instanceof Map<String,Object>,'SNAPSHOT_POLICY_REQUIRED');
            policy=(Map<String,Object>)decoded;
        } catch(System.JSONException malformed) {
            throw new MetadataSnapshotCodec.SnapshotException('SNAPSHOT_POLICY_REQUIRED');
        }
        state.policyJson=JSON.serialize(policy);
        MetadataSnapshotCodec.require(policy.get('format')==MetadataSnapshotCodec.VERSION
            && policy.get('maxSources') instanceof Integer && (Integer)policy.get('maxSources')==512
            && policy.get('rowBudget') instanceof Integer && (Integer)policy.get('rowBudget')==CAPTURE_ROWS
            && control.Heartbeat_Timeout_Seconds__c>=300 && control.Queue_Timeout_Seconds__c>=control.Heartbeat_Timeout_Seconds__c
            && !String.isBlank(control.Policy_Version__c),'SNAPSHOT_POLICY_REQUIRED');
        if(policy.containsKey('ownerExceptions')) {
            MetadataSnapshotCodec.require(policy.get('exceptionVersion')=='snapshot-owner-exceptions-v1'
                && policy.get('exceptionOrgId')==String.valueOf(UserInfo.getOrganizationId()),'SNAPSHOT_EXCEPTION_POLICY_INVALID');
            try {
                state.pins=(List<MetadataEvidenceCoverage.Pin>)JSON.deserialize(JSON.serialize(policy.get('ownerExceptions')),List<MetadataEvidenceCoverage.Pin>.class);
                MetadataEvidenceCoverage.validate(state.pins);
            } catch(System.JSONException malformed) {
                throw new MetadataSnapshotCodec.SnapshotException('SNAPSHOT_EXCEPTION_POLICY_INVALID');
            } catch(MetadataEvidenceCoverage.CoverageException invalid) {
                throw new MetadataSnapshotCodec.SnapshotException('SNAPSHOT_EXCEPTION_POLICY_INVALID');
            }
        }
        MetadataSnapshotCodec.require(MetadataRetentionService.canStoreRecords(state.rowBudget),'SNAPSHOT_STORAGE_BLOCKED');
        return state;
    }
    private static AiMetadataCopilotModels.DeploymentCaptureResponse start(Metadata_Snapshot_Control__c control,State state,String label,Boolean restart) {
        state.label=String.isBlank(label)?'Release Snapshot':label.trim().left(80);
        Metadata_Snapshot_Run__c run=new Metadata_Snapshot_Run__c(Run_Key__c=nonce(),Org_Id__c=UserInfo.getOrganizationId(),Control__c=control.Id,
            Status__c='Queued',Stage__c='ENUMERATE',Fence__c=(control.Fence__c==null?0:control.Fence__c)+1,Worker_Token__c=nonce(),
            Requested_By__c=UserInfo.getUserId(),Started_At__c=System.now(),Heartbeat_At__c=System.now(),
            Continuation__c=encode(state),Policy_Digest__c=MetadataSnapshotCodec.digest(state.policy()),Cleanup_State__c='NotNeeded',Inserted_Rows__c=1);
        Savepoint before=Database.setSavepoint();
        try {
            save(run);
            Boolean prior=writing; writing=true;
            try { MetadataStorageBudget.chargeSnapshotStart(); } finally { writing=prior; }
            if(restart) { control.Paused__c=false; control.Emergency_Stopped__c=false; }
            control.Fence__c=run.Fence__c; control.Active_Run__c=run.Id;
            control.Reserved_KB__c=(state.rowBudget-1)*MetadataRetentionService.ESTIMATED_RECORD_KB; save(control);
            enqueue(run); return receipt(run);
        } catch(Exception failure) { Database.rollback(before); throw failure; }
    }
    public static AiMetadataCopilotModels.DeploymentCaptureResponse status(Id runId) {
        MetadataSnapshotReader.requireOrg();
        Metadata_Snapshot_Run__c run=loadRun(runId);
        MetadataSnapshotCodec.require(run.Org_Id__c==UserInfo.getOrganizationId(),'SNAPSHOT_RESTRICTED');
        return receipt(run);
    }
    private static AiMetadataCopilotModels.DeploymentCaptureResponse receipt(Metadata_Snapshot_Run__c run) {
        return receipt(run,true);
    }
    private static AiMetadataCopilotModels.DeploymentCaptureResponse receipt(Metadata_Snapshot_Run__c run,Boolean includeSnapshot) {
        AiMetadataCopilotModels.DeploymentCaptureResponse result=new AiMetadataCopilotModels.DeploymentCaptureResponse();
        result.contractVersion=MetadataSnapshotCodec.VERSION; result.runId=run.Id; result.state=run.Status__c;
        result.stage=run.Stage__c;
        result.joinedExistingRun=false; result.saved=run.Status__c=='Completed'; result.verified=result.saved;
        result.blockerCodes=new List<String>();
        result.message=run.Status__c=='Incomplete'?'Capture incomplete; an authorized fresh restart is required.':
            (result.saved?'Verified snapshot saved.':'Snapshot '+run.Status__c.toLowerCase()+'; stage '+run.Stage__c+'. Previous verified results remain available.');
        if(run.Status__c=='Incomplete') result.blockerCodes.add(run.Failure_Code__c);
        if(result.saved&&includeSnapshot) result.snapshot=MetadataSnapshotReader.summary(run.Snapshot__c);
        return result;
    }
    public static AiMetadataCopilotModels.DeploymentCaptureHistory history(Id afterRunId) {
        MetadataSnapshotReader.requireOrg(); Metadata_Snapshot_Control__c owner=control(false);
        Datetime cutoff=System.now().addSeconds(1); Id cursorId;
        if(afterRunId!=null) {
            Metadata_Snapshot_Run__c cursor=loadRun(afterRunId);
            MetadataSnapshotCodec.require(cursor.Control__c==owner.Id&&cursor.Org_Id__c==owner.Org_Id__c,'SNAPSHOT_CURSOR_RESTRICTED');
            cutoff=[SELECT CreatedDate FROM Metadata_Snapshot_Run__c WHERE Id=:afterRunId].CreatedDate; cursorId=afterRunId;
        }
        List<Metadata_Snapshot_Run__c> rows=[SELECT Id,Status__c,Stage__c,Failure_Code__c,Snapshot__c FROM Metadata_Snapshot_Run__c
            WHERE Control__c=:owner.Id AND Org_Id__c=:owner.Org_Id__c
            AND (CreatedDate<:cutoff OR (CreatedDate=:cutoff AND Id<:cursorId)) ORDER BY CreatedDate DESC,Id DESC LIMIT 21];
        AiMetadataCopilotModels.DeploymentCaptureHistory result=new AiMetadataCopilotModels.DeploymentCaptureHistory();
        result.runs=new List<AiMetadataCopilotModels.DeploymentCaptureResponse>();
        Integer size=Math.min(20,rows.size());
        for(Integer i=0;i<size;i++) result.runs.add(receipt(rows[i],false));
        if(rows.size()>20) result.nextRunId=rows[19].Id;
        return result;
    }
    public static Iterable<SObject> work(Id runId,String stage,String jobId,String token) {
        MetadataEvidenceAuthorization.requireAdministrator(); MetadataSnapshotReader.requireOrg();
        Metadata_Snapshot_Run__c run=loadRun(runId); check(run,stage,jobId,token);
        List<SObject> work=new List<SObject>();
        if(stage=='CAPTURE' || stage=='REVALIDATE') {
            List<Object> batchEntries=new List<Object>(); Integer sequence=0;
            for(Object raw:entries(runId,'Inventory')) {
                batchEntries.add(raw);
                if(batchEntries.size()==8) { work.add(new Metadata_Snapshot_Part__c(Sequence__c=sequence++,Payload__c=JSON.serialize(batchEntries))); batchEntries.clear(); }
            }
            if(!batchEntries.isEmpty()) work.add(new Metadata_Snapshot_Part__c(Sequence__c=sequence,Payload__c=JSON.serialize(batchEntries)));
        } else work.add(new Metadata_Snapshot_Part__c(Sequence__c=0));
        return work;
    }
    public static void execute(Id runId,String stage,String jobId,String token,Metadata_Snapshot_Part__c work) {
        Datetime executionStarted=System.now();
        MetadataEvidenceAuthorization.requireAdministrator(); MetadataSnapshotReader.requireOrg();
        Metadata_Snapshot_Run__c run=loadRun(runId); check(run,stage,jobId,token);
        String continuation=run.Continuation__c; State state=decode(run);
        MetadataEvidenceSource source=new MetadataEvidenceSource(run.Principal_Id__c);
        List<Object> additions=new List<Object>(); String partKind;
        Integer unit=work.Sequence__c.intValue();
        if((stage=='CAPTURE'||stage=='REVALIDATE') && state.done.contains(unit)) return;
        if(stage=='ENUMERATE'||stage=='REENUMERATE') {
            if(state.kind==0&&state.cursor==null) source.verifyMetadataAccess();
            MetadataEvidenceSource.SourcePage page=source.readPage(KINDS[state.kind],state.cursor);
            run.Principal_Id__c=page.principalId;
            if(stage=='ENUMERATE') {
                run.Status__c='Capturing';
                for(Object raw:page.records) additions.add(new Map<String,Object>{'kind'=>KINDS[state.kind],'summary'=>raw});
                state.sourceCount+=page.records.size(); state.counts.put(KINDS[state.kind],page.rowsRead);
                MetadataSnapshotCodec.require(state.sourceCount<=512,'SNAPSHOT_SOURCE_BOUND'); partKind='Inventory';
            } else {
                Map<String,String> originals=new Map<String,String>();
                for(Object raw:entries(runId,'Inventory')) {
                    Map<String,Object> old=(Map<String,Object>)raw;
                    if((String)old.get('kind')==KINDS[state.kind]) {
                        Map<String,Object> summary=(Map<String,Object>)old.get('summary');
                        MetadataSnapshotCodec.require(!originals.containsKey((String)summary.get('Id')),'SNAPSHOT_DUPLICATE_SOURCE');
                        originals.put((String)summary.get('Id'),MetadataSnapshotCodec.digest(summary));
                    }
                }
                MetadataSnapshotCodec.require(page.expectedTotal==originals.size(),'SNAPSHOT_SOURCE_CHANGED');
                for(Object raw:page.records) {
                    Map<String,Object> current=(Map<String,Object>)raw;
                    String id=(String)current.get('Id');
                    MetadataSnapshotCodec.require(originals.get(id)==MetadataSnapshotCodec.digest(current)
                        && state.matchedPins.add(id),'SNAPSHOT_SOURCE_CHANGED');
                }
            }
            state.cursor=page.next;
            if(page.enumerationFinished) { state.kind++; state.cursor=null; }
        } else if(stage=='CAPTURE'||stage=='REVALIDATE') {
            for(Object raw:(List<Object>)JSON.deserializeUntyped(work.Payload__c)) {
                Map<String,Object> entry=(Map<String,Object>)raw;
                String kind=(String)entry.get('kind'); Map<String,Object> summary=(Map<String,Object>)entry.get('summary');
                Map<String,Object> definition=source.readDefinition(kind,(String)summary.get('Id'));
                MetadataSnapshotCodec.require(summary.get('LastModifiedDate')==definition.get('LastModifiedDate'),'SNAPSHOT_SOURCE_CHANGED');
                String rawDigest=MetadataSnapshotCodec.digest(definition);
                if(stage=='REVALIDATE') {
                    additions.add(new Map<String,Object>{'sourceId'=>summary.get('Id'),'definitionDigest'=>rawDigest,'summaryDigest'=>MetadataSnapshotCodec.digest(summary)});
                    continue;
                }
                MetadataEvidenceCoverage.Pin excluded=MetadataEvidenceCoverage.match(state.pins,kind,summary,definition);
                if(excluded!=null) {
                    MetadataSnapshotCodec.require(state.matchedPins.add(excluded.sourceId),'SNAPSHOT_DUPLICATE_SOURCE'); state.excluded++;
                    continue;
                }
                MetadataEvidenceModel.Identity owner;
                if(kind=='CustomField') {
                    owner=source.readFieldOwner((String)summary.get('TableEnumOrId'));
                    definition=source.canonicalFieldDefinition(summary,definition,owner);
                }
                MetadataEvidenceModel.Identity identity=MetadataEvidenceModel.normalize(UserInfo.getOrganizationId(),kind,summary,definition,owner);
                identity.key=MetadataSnapshotCodec.identityKey(identity);
                identity.ownerKey=owner==null?null:MetadataSnapshotCodec.identityKey(owner);
                Map<String,Object> item=new Map<String,Object>{'identity'=>JSON.deserializeUntyped(JSON.serialize(identity)),
                    'definitionDigest'=>rawDigest,'summaryDigest'=>MetadataSnapshotCodec.digest(summary),
                    'checksum'=>MetadataSnapshotCodec.definitionHash(kind,summary,definition),'excerpt'=>MetadataSnapshotCodec.excerpt(kind,definition)};
                item.put('entryDigest',MetadataSnapshotCodec.digest(item)); additions.add(item); state.included++;
            }
            state.done.add(unit); partKind=stage=='CAPTURE'?'Items':'Revalidation';
        }
        MetadataStorageBudget.lockOrg(); Metadata_Snapshot_Control__c control=control(true);
        MetadataSnapshotCodec.require(executionStarted.addSeconds(control.Heartbeat_Timeout_Seconds__c.intValue())>=System.now(),'SNAPSHOT_WORKER_TIMEOUT');
        Metadata_Snapshot_Run__c latest=loadRun(runId); check(latest,stage,jobId,token);
        MetadataSnapshotCodec.require(latest.Continuation__c==continuation,'SNAPSHOT_CHECKPOINT_CHANGED');
        Savepoint before=Database.setSavepoint();
        try {
            if(!additions.isEmpty()) append(run,state,partKind,additions);
            if(stage=='VERIFY') verify(run,state);
            if(stage=='PUBLISH') { publish(run,state,control); return; }
            run.Continuation__c=encode(state); run.Source_Count__c=state.sourceCount;
            run.Inserted_Rows__c=state.rowsUsed; run.Heartbeat_At__c=System.now(); save(run);
            control.Reserved_KB__c=(state.rowBudget-state.rowsUsed)*2; save(control);
        } catch(Exception failure) { Database.rollback(before); throw failure; }
    }
    public static void advance(Id runId,String stage,String jobId,String token) {
        MetadataStorageBudget.lockOrg(); Metadata_Snapshot_Control__c control=control(true);
        Metadata_Snapshot_Run__c run=loadRun(runId);
        if(terminal(run)) return;
        check(run,stage,jobId,token);
        List<AsyncApexJob> jobs=[SELECT NumberOfErrors FROM AsyncApexJob WHERE Id=:jobId];
        MetadataSnapshotCodec.require(jobs.size()==1 && jobs[0].NumberOfErrors==0,'SNAPSHOT_WORKER_FAILED');
        State state=decode(run);
        if(stage=='ENUMERATE' && state.kind==3) {
            state.kind=0; state.done.clear(); run.Stage__c='CAPTURE'; run.Status__c='Capturing';
        } else if(stage=='CAPTURE') {
            MetadataSnapshotCodec.require(state.done.size()==(state.sourceCount+7)/8
                && state.included+state.excluded==state.sourceCount && state.matchedPins.size()==state.pins.size(),'SNAPSHOT_INVENTORY_MISMATCH');
            run.Stage__c='REENUMERATE'; run.Status__c='Persisting'; state.kind=0; state.cursor=null; state.done.clear(); state.matchedPins.clear();
            append(run,state,'Manifest',new List<Object>{new Map<String,Object>{'format'=>MetadataSnapshotCodec.VERSION,'policy'=>state.policy(),
                'sourceApiVersion'=>MetadataToolingApiClient.sourceApiVersion(),'identityVersion'=>'snapshot-identity-v1',
                'checksumVersion'=>'snapshot-definition-sha256-v1','canonicalizationVersion'=>'snapshot-json-v1','excerptCharacters'=>512,
                'counts'=>state.counts,'principal'=>run.Principal_Id__c,'orgId'=>run.Org_Id__c}});
            append(run,state,'Coverage',new List<Object>{new Map<String,Object>{'status'=>state.excluded>0?'Unknown':'Complete','excluded'=>state.pins,'negativeClaimsAllowed'=>false}});
        } else if(stage=='REENUMERATE' && state.kind==3) {
            MetadataSnapshotCodec.require(state.matchedPins.size()==state.sourceCount,'SNAPSHOT_SOURCE_CHANGED');
            state.matchedPins.clear(); run.Stage__c='REVALIDATE'; run.Status__c='Verifying';
        } else if(stage=='REVALIDATE') {
            MetadataSnapshotCodec.require(state.done.size()==(state.sourceCount+7)/8,'SNAPSHOT_REVALIDATION_MISSING');
            run.Capture_Ended_At__c=System.now(); run.Stage__c='VERIFY'; state.done.clear();
        } else if(stage=='VERIFY') run.Stage__c='PUBLISH';
        run.Continuation__c=encode(state); run.Inserted_Rows__c=state.rowsUsed; save(run);
        control.Reserved_KB__c=(state.rowBudget-state.rowsUsed)*2; save(control); enqueue(run);
    }
    private static void verify(Metadata_Snapshot_Run__c run,State state) {
        Map<String,String> inventory=new Map<String,String>(); Map<String,String> definitions=new Map<String,String>();
        for(Object raw:entries(run.Id,'Inventory')) {
            Map<String,Object> summary=(Map<String,Object>)((Map<String,Object>)raw).get('summary'); String id=(String)summary.get('Id');
            MetadataSnapshotCodec.require(!inventory.containsKey(id),'SNAPSHOT_DUPLICATE_SOURCE'); inventory.put(id,MetadataSnapshotCodec.digest(summary));
        }
        Set<String> identities=new Set<String>(); Set<String> sources=new Set<String>();
        for(Object raw:entries(run.Id,'Items')) {
            Map<String,Object> item=(Map<String,Object>)raw; String entryDigest=(String)item.remove('entryDigest');
            MetadataSnapshotCodec.require(entryDigest==MetadataSnapshotCodec.digest(item),'SNAPSHOT_ENTRY_CORRUPT');
            MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(item.get('identity')),MetadataEvidenceModel.Identity.class);
            MetadataSnapshotCodec.require(identity.orgId==run.Org_Id__c && identity.key==MetadataSnapshotCodec.identityKey(identity)
                && identities.add(identity.key) && sources.add(identity.sourceId) && inventory.get(identity.sourceId)==(String)item.get('summaryDigest'),'SNAPSHOT_IDENTITY_MISMATCH');
            definitions.put(identity.sourceId,(String)item.get('definitionDigest'));
        }
        for(MetadataEvidenceCoverage.Pin pin:state.pins) {
            MetadataSnapshotCodec.require(sources.add(pin.sourceId) && inventory.get(pin.sourceId)==pin.summaryDigest,'SNAPSHOT_EXCEPTION_SOURCE_CHANGED');
            definitions.put(pin.sourceId,pin.definitionDigest);
        }
        Set<String> revalidated=new Set<String>();
        for(Object raw:entries(run.Id,'Revalidation')) {
            Map<String,Object> receipt=(Map<String,Object>)raw; String id=(String)receipt.get('sourceId');
            MetadataSnapshotCodec.require(revalidated.add(id) && definitions.get(id)==(String)receipt.get('definitionDigest')
                && inventory.get(id)==(String)receipt.get('summaryDigest'),'SNAPSHOT_SOURCE_CHANGED');
        }
        MetadataSnapshotCodec.require(sources==inventory.keySet() && revalidated==sources && inventory.size()==state.sourceCount
            && identities.size()==state.included,'SNAPSHOT_INVENTORY_MISMATCH');
        run.Inventory_Root__c=MetadataSnapshotCodec.digest(inventory); run.Definition_Root__c=MetadataSnapshotCodec.digest(definitions);
        List<Metadata_Snapshot_Part__c> parts=partHeaders(run.Id);
        run.Part_Count__c=parts.size(); run.Content_Root__c=MetadataSnapshotCodec.root(parts);
        List<Object> manifests=entries(run.Id,'Manifest'); List<Object> coverage=entries(run.Id,'Coverage');
        MetadataSnapshotCodec.require(manifests.size()==1 && coverage.size()==1,'SNAPSHOT_MANIFEST_MISSING');
        Map<String,Object> manifest=(Map<String,Object>)manifests[0]; Map<String,Object> scope=(Map<String,Object>)coverage[0];
        MetadataSnapshotCodec.require((String)manifest.get('format')==MetadataSnapshotCodec.VERSION && (String)manifest.get('orgId')==run.Org_Id__c
            && (String)manifest.get('sourceApiVersion')==MetadataToolingApiClient.sourceApiVersion()
            && (String)manifest.get('identityVersion')=='snapshot-identity-v1' && (String)manifest.get('checksumVersion')=='snapshot-definition-sha256-v1'
            && (String)manifest.get('principal')==run.Principal_Id__c && MetadataSnapshotCodec.digest(manifest.get('policy'))==run.Policy_Digest__c
            && MetadataSnapshotCodec.digest(manifest.get('counts'))==MetadataSnapshotCodec.digest(state.counts)
            && (String)scope.get('status')==(state.excluded>0?'Unknown':'Complete')
            && MetadataSnapshotCodec.digest(scope.get('excluded'))==MetadataSnapshotCodec.digest(JSON.deserializeUntyped(JSON.serialize(state.pins)))
            && scope.get('negativeClaimsAllowed')==false,'SNAPSHOT_MANIFEST_MISMATCH');
        run.Manifest_Digest__c=MetadataSnapshotCodec.digest(manifests[0]);
    }
    private static void publish(Metadata_Snapshot_Run__c run,State state,Metadata_Snapshot_Control__c control) {
        List<Metadata_Snapshot_Part__c> parts=partHeaders(run.Id);
        MetadataSnapshotCodec.require(run.Content_Root__c!=null && parts.size()==run.Part_Count__c
            && MetadataSnapshotCodec.root(parts)==run.Content_Root__c && state.rowsUsed+1<=state.rowBudget
            && MetadataRetentionService.canConsumeSnapshotRecords(1),'SNAPSHOT_PUBLICATION_BLOCKED');
        Metadata_Snapshot__c header=new Metadata_Snapshot__c(Snapshot_Key__c=run.Run_Key__c,Snapshot_Type__c='EnvironmentCompare',
            Source_Org_Label__c=state.label,Status__c='Completed',Started_On__c=run.Started_At__c,Completed_On__c=System.now(),
            Item_Count__c=state.included,Org_Id__c=run.Org_Id__c,Capture_Run__c=run.Id,Format_Version__c=MetadataSnapshotCodec.VERSION,
            Manifest_Digest__c=run.Manifest_Digest__c,Inventory_Root__c=run.Inventory_Root__c,Definition_Root__c=run.Definition_Root__c,
            Content_Root__c=run.Content_Root__c,Coverage_Status__c=state.excluded>0?'Unknown':'Complete',Included_Count__c=state.included,
            Excluded_Count__c=state.excluded,Part_Count__c=parts.size(),Verified_At__c=System.now(),Principal_Id__c=run.Principal_Id__c);
        save(header); MetadataStorageBudget.charge(1);
        for(Metadata_Snapshot_Part__c part:parts) part.Snapshot__c=header.Id;
        writeParts(parts,false); run.Snapshot__c=header.Id; run.Status__c='Completed'; run.Finished_At__c=System.now();
        run.Inserted_Rows__c=state.rowsUsed+1; save(run);
        control.Previous_Snapshot__c=control.Current_Snapshot__c; control.Current_Snapshot__c=header.Id;
        control.Active_Run__c=null; control.Reserved_KB__c=0; save(control);
    }
    private static void append(Metadata_Snapshot_Run__c run,State state,String kind,List<Object> additions) {
        List<Metadata_Snapshot_Part__c> last=[SELECT Id,Sequence__c,Payload__c,Payload_Digest__c,Entry_Count__c,Payload_Characters__c,Payload_Bytes__c,Format_Version__c
            FROM Metadata_Snapshot_Part__c WHERE Run__c=:run.Id AND Part_Kind__c=:kind ORDER BY Sequence__c DESC LIMIT 1];
        List<Object> combined=new List<Object>(); Integer sequence=0;
        if(!last.isEmpty()) { combined.addAll(MetadataSnapshotCodec.unpack(last[0])); sequence=last[0].Sequence__c.intValue(); }
        combined.addAll(additions);
        Integer limitChars=kind=='Items'?8192:((kind=='Manifest'||kind=='Coverage')?59998:1024);
        List<String> payloads=MetadataSnapshotCodec.pack(combined,limitChars); List<Metadata_Snapshot_Part__c> updates=new List<Metadata_Snapshot_Part__c>();
        List<Metadata_Snapshot_Part__c> inserts=new List<Metadata_Snapshot_Part__c>();
        for(Integer i=0;i<payloads.size();i++) {
            String payload=payloads[i]; Metadata_Snapshot_Part__c part=new Metadata_Snapshot_Part__c(
                Part_Key__c=MetadataSnapshotCodec.digest(new List<Object>{MetadataSnapshotCodec.VERSION,run.Org_Id__c,'Run',run.Run_Key__c,kind,sequence+i}),
                Run__c=run.Id,Org_Id__c=run.Org_Id__c,Part_Kind__c=kind,Sequence__c=sequence+i,Payload__c=payload,
                Payload_Digest__c=MetadataEvidenceModel.digest(payload),Entry_Count__c=((List<Object>)JSON.deserializeUntyped(payload)).size(),
                Payload_Characters__c=payload.length(),Payload_Bytes__c=Blob.valueOf(payload).size(),Format_Version__c=MetadataSnapshotCodec.VERSION);
            if(i==0&&!last.isEmpty()) { part.Id=last[0].Id; updates.add(part); } else inserts.add(part);
        }
        MetadataSnapshotCodec.require(state.rowsUsed+inserts.size()+1<=state.rowBudget
            && MetadataRetentionService.canConsumeSnapshotRecords(inserts.size()),'SNAPSHOT_STORAGE_BLOCKED');
        writeParts(updates,false); writeParts(inserts,true); MetadataStorageBudget.charge(inserts.size()); state.rowsUsed+=inserts.size();
    }
    public static List<Object> entries(Id runId,String kind) {
        List<Object> result=new List<Object>();
        for(Metadata_Snapshot_Part__c part:[SELECT Payload__c,Payload_Digest__c,Entry_Count__c,Payload_Characters__c,Payload_Bytes__c,Format_Version__c
            FROM Metadata_Snapshot_Part__c WHERE Run__c=:runId AND Part_Kind__c=:kind ORDER BY Sequence__c]) result.addAll(MetadataSnapshotCodec.unpack(part));
        return result;
    }
    private static List<Metadata_Snapshot_Part__c> partHeaders(Id runId) {
        return [SELECT Id,Part_Key__c,Payload_Digest__c,Snapshot__c,Run__c FROM Metadata_Snapshot_Part__c WHERE Run__c=:runId ORDER BY Part_Key__c];
    }
    private static Metadata_Snapshot_Control__c control(Boolean locked) {
        String orgId=UserInfo.getOrganizationId();
        String query='SELECT Id,Org_Id__c,Enabled__c,Paused__c,Emergency_Stopped__c,Active_Run__c,Current_Snapshot__c,Previous_Snapshot__c,Fence__c,Reserved_KB__c,Policy__c,Policy_Version__c,Heartbeat_Timeout_Seconds__c,Queue_Timeout_Seconds__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId'+(locked?' FOR UPDATE':'');
        List<Metadata_Snapshot_Control__c> rows=Database.query(query);
        MetadataSnapshotCodec.require(rows.size()==1,'SNAPSHOT_NOT_CONFIGURED'); return rows[0];
    }
    private static Metadata_Snapshot_Run__c loadRun(Id runId) {
        List<Metadata_Snapshot_Run__c> rows=[SELECT Id,Run_Key__c,Org_Id__c,Control__c,Status__c,Stage__c,Fence__c,Worker_Token__c,Job_Id__c,Requested_By__c,Principal_Id__c,
            Started_At__c,Heartbeat_At__c,Finished_At__c,Capture_Ended_At__c,Snapshot__c,Manifest_Digest__c,Inventory_Root__c,Definition_Root__c,Content_Root__c,Policy_Digest__c,
            Source_Count__c,Part_Count__c,Inserted_Rows__c,Failure_Code__c,Continuation__c,Cleanup_State__c FROM Metadata_Snapshot_Run__c WHERE Id=:runId];
        MetadataSnapshotCodec.require(rows.size()==1,'SNAPSHOT_UNAVAILABLE'); return rows[0];
    }
    private static void check(Metadata_Snapshot_Run__c run,String stage,String jobId,String token) {
        Metadata_Snapshot_Control__c control=control(false);
        MetadataSnapshotCodec.require(!terminal(run) && run.Org_Id__c==UserInfo.getOrganizationId() && control.Active_Run__c==run.Id
            && control.Fence__c==run.Fence__c && !control.Emergency_Stopped__c && run.Stage__c==stage && MetadataEvidenceModel.sameAsyncJob(run.Job_Id__c,jobId)
            && !String.isBlank(run.Worker_Token__c) && run.Worker_Token__c==token && run.Policy_Digest__c==MetadataSnapshotCodec.digest(JSON.deserializeUntyped(control.Policy__c))
            && !expired(control,run),'SNAPSHOT_OWNERSHIP_LOST');
    }
    private static Boolean expired(Metadata_Snapshot_Control__c control,Metadata_Snapshot_Run__c run) {
        // Parent batch jobs can remain Processing while their next scope waits in queue.
        // Queue allowance bounds time since progress; each execution has its own heartbeat deadline.
        Decimal seconds=control.Queue_Timeout_Seconds__c;
        return seconds==null||run.Heartbeat_At__c==null||run.Heartbeat_At__c.addSeconds(seconds.intValue())<System.now();
    }
    private static Boolean terminal(Metadata_Snapshot_Run__c run) { return run.Status__c=='Completed'||run.Status__c=='Incomplete'; }
    private static State decode(Metadata_Snapshot_Run__c run) { return (State)JSON.deserialize(run.Continuation__c,State.class); }
    private static String encode(State state) {
        String value=JSON.serialize(state); MetadataSnapshotCodec.require(value.length()<=30000,'SNAPSHOT_STATE_BOUND'); return value;
    }
    private static String nonce() { return EncodingUtil.convertToHex(Crypto.generateAesKey(256)); }
    private static void enqueue(Metadata_Snapshot_Run__c run) {
        run.Job_Id__c=Database.executeBatch(new MetadataSnapshotBatch(run.Id,run.Stage__c,run.Worker_Token__c),1); run.Heartbeat_At__c=System.now(); save(run);
    }
    private static void save(SObject record) {
        Boolean prior=writing; writing=true; try { upsert record; } finally { writing=prior; }
    }
    private static void writeParts(List<Metadata_Snapshot_Part__c> parts,Boolean inserting) {
        if(parts.isEmpty()) return;
        Boolean prior=writing; writing=true;
        try { if(inserting) insert parts; else update parts; } finally { writing=prior; }
    }
    public static void fail(Id runId,String jobId) {
        fail(runId,jobId,'SNAPSHOT_CAPTURE_FAILED');
    }
    public static void fail(Id runId,String jobId,String reason) {
        MetadataStorageBudget.lockOrg(); Metadata_Snapshot_Control__c control=control(true); Metadata_Snapshot_Run__c run=loadRun(runId);
        if(terminal(run)||control.Active_Run__c!=run.Id||!MetadataEvidenceModel.sameAsyncJob(run.Job_Id__c,jobId)||run.Fence__c!=control.Fence__c) return;
        Savepoint before=Database.setSavepoint();
        try {
            run.Status__c='Incomplete'; run.Failure_Code__c=MetadataSnapshotCodec.failureCode(reason); run.Finished_At__c=System.now(); run.Cleanup_State__c='Pending'; save(run);
            control.Active_Run__c=null; control.Reserved_KB__c=0; control.Fence__c+=1; control.Paused__c=true; save(control);
        } catch(Exception failure) { Database.rollback(before); throw failure; }
    }
    public static void pause(Boolean emergency) {
        MetadataEvidenceAuthorization.requireAdministrator(); MetadataSnapshotReader.requireOrg(); MetadataStorageBudget.lockOrg(); Metadata_Snapshot_Control__c control=control(true);
        control.Paused__c=true;
        if(emergency && control.Active_Run__c!=null) {
            Metadata_Snapshot_Run__c run=loadRun(control.Active_Run__c); fail(run.Id,run.Job_Id__c); control=control(true);
        }
        control.Emergency_Stopped__c=emergency; save(control);
    }
    public static AiMetadataCopilotModels.DeploymentCaptureResponse restart(String label) {
        MetadataEvidenceAuthorization.requireAdministrator(); MetadataSnapshotReader.requireOrg();
        Metadata_Evidence_Control__c ledger=MetadataStorageBudget.lockOrg();
        Metadata_Snapshot_Control__c control=control(true);
        MetadataSnapshotCodec.require(control.Enabled__c,'SNAPSHOT_DISABLED');
        if(control.Active_Run__c!=null) {
            Metadata_Snapshot_Run__c active=loadRun(control.Active_Run__c);
            List<AsyncApexJob> jobs=[SELECT Status FROM AsyncApexJob WHERE Id=:active.Job_Id__c];
            MetadataSnapshotCodec.require(expired(control,active)||(!jobs.isEmpty()&&new Set<String>{'Failed','Aborted'}.contains(jobs[0].Status)),
                'SNAPSHOT_RUN_STILL_ACTIVE');
            throw new MetadataSnapshotCodec.SnapshotException('SNAPSHOT_MANUAL_RESTART_REQUIRED');
        }
        State state=admitNewRun(control,ledger.Snapshot_Storage_Measured_At__c!=null);
        return start(control,state,label,true);
    }
    public static Boolean cleanup(Id runId) {
        MetadataEvidenceAuthorization.requireAdministrator(); MetadataStorageBudget.lockOrg(); control(true);
        Metadata_Snapshot_Run__c run=loadRun(runId);
        MetadataSnapshotCodec.require(run.Org_Id__c==UserInfo.getOrganizationId()&&run.Status__c=='Incomplete'&&run.Snapshot__c==null,'SNAPSHOT_CLEANUP_RESTRICTED');
        List<Metadata_Snapshot_Part__c> staged=[SELECT Id,Run__c,Snapshot__c,Assessment__c,Org_Id__c,Format_Version__c,Part_Kind__c
            FROM Metadata_Snapshot_Part__c WHERE Run__c=:runId AND Snapshot__c=null AND Assessment__c=null LIMIT 25];
        Boolean prior=writing; writing=true; cleaning=true;
        Savepoint before=Database.setSavepoint();
        try {
            if(!staged.isEmpty()) delete staged;
            Integer remaining=[SELECT COUNT() FROM Metadata_Snapshot_Part__c WHERE Run__c=:runId];
            run.Cleanup_State__c=remaining==0?'Complete':'Pending'; update run;
            return remaining>0;
        } catch(DmlException failure) { Database.rollback(before); return true; }
        finally { writing=prior; cleaning=false; }
    }
    public static void scheduleCleanup(Id runId) {
        Metadata_Snapshot_Run__c run=loadRun(runId);
        if(run.Status__c=='Incomplete'&&decode(run).policy().get('automaticFailedStagingCleanup')==true)
            System.enqueueJob(new MetadataSnapshotCleanup(runId,0));
    }
}
