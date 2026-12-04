public without sharing class MetadataEvidenceCapture {
    public static final String RULE_VERSION='evidence-v2-packed-work-v2';
    public static final String VERIFICATION_RECEIPT_FORMAT='sha256-pairs-base64-v1';
    private static final Integer MAX_CONTINUATION_CHARACTERS=30000;
    private static final Integer MAX_CONTINUATION_METADATA_CHARACTERS=4096;
    private static final Integer RECEIPT_BYTES=64;
    public class CaptureException extends Exception {}
    @TestVisible private static Boolean writing=false;
    public static Boolean internalWrite() { return writing; }
    private static final List<String> KINDS=new List<String>{'ApexClass','Flow','CustomField'};
    private static final List<String> STAGES=new List<String>{'ENUMERATE','NORMALIZE','ANALYZE','COMPACT','VERIFYCOMPACTION','INDEX','REVALIDATE','RECOUNT','VERIFY','VERIFYINDEX','PUBLISH'};

    public class State {
        public String apiVersion=MetadataToolingApiClient.sourceApiVersion();
        public String claimedJobId;
        public String principalId;
        public Integer kind=0;
        public Integer sourceCount=0;
        public Integer rowsUsed=0;
        public Integer maxItems;
        public Integer maxRows;
        public MetadataEvidenceSource.Cursor cursor;
        public String verified='';
        public Map<String,Integer> counts=new Map<String,Integer>();
        public Integer identities=0;
        public Integer observations=0;
        public Integer relationships=0;
        public Integer ambiguities=0;
        public Set<String> verifiedBuckets=new Set<String>();
        public List<MetadataEvidenceCoverage.Pin> ownerExceptions=new List<MetadataEvidenceCoverage.Pin>();
        public String policyDigest;
        public String plannedInventoryRoot;
        public String plannedDefinitionRoot;
        public String plannedCatalogRoot;
        public Integer plannedSourceCount;
        public Integer workObservationCount;
        public Map<String,Integer> plannedCounts=new Map<String,Integer>();

        public Map<String,String> verificationReceipts() {
            Map<String,String> receipts=new Map<String,String>();
            if(verified==null||verified.length()>MAX_CONTINUATION_CHARACTERS)
                throw new CaptureException('EVIDENCE_VERIFICATION_RECEIPTS_INVALID');
            if(verified=='') return receipts;
            Blob bytes;
            try { bytes=EncodingUtil.base64Decode(verified); }
            catch(StringException malformed) { throw new CaptureException('EVIDENCE_VERIFICATION_RECEIPTS_INVALID'); }
            if(bytes.size()==0||Math.mod(bytes.size(),RECEIPT_BYTES)!=0||maxRows==null
                ||bytes.size()/RECEIPT_BYTES>maxRows||!EncodingUtil.base64Encode(bytes).equals(verified))
                throw new CaptureException('EVIDENCE_VERIFICATION_RECEIPTS_INVALID');
            String hex=EncodingUtil.convertToHex(bytes);
            for(Integer offset=0;offset<hex.length();offset+=128) {
                String key=hex.substring(offset,offset+64);
                if(receipts.containsKey(key)) throw new CaptureException('EVIDENCE_VERIFICATION_RECEIPTS_INVALID');
                receipts.put(key,hex.substring(offset+64,offset+128));
            }
            return receipts;
        }

        public void setVerificationReceipts(Map<String,String> receipts) {
            if(receipts.isEmpty()) { verified=''; return; }
            // Two fixed-width binary SHA-256 values per receipt, with no truncation.
            List<String> pairs=new List<String>();
            for(String key:receipts.keySet()) {
                String digest=receipts.get(key);
                if(key==null||digest==null||!Pattern.matches('[a-f0-9]{64}',key)||!Pattern.matches('[a-f0-9]{64}',digest))
                    throw new CaptureException('EVIDENCE_VERIFICATION_RECEIPTS_INVALID');
                pairs.add(key+digest);
            }
            verified=EncodingUtil.base64Encode(EncodingUtil.convertFromHex(String.join(pairs,'')));
        }
    }
    private class Prepared {
        public List<Metadata_Evidence_Part__c> rows=new List<Metadata_Evidence_Part__c>();
        public Metadata_Evidence_Part__c primary;
        public String expectedDigest;
        public State enumeration;
        public Set<String> identityKeys=new Set<String>();
        public Integer observations=0;
        public Integer relationships=0;
        public Integer ambiguities=0;
        public Map<Id,String> pageDigests=new Map<Id,String>();
        public Map<String,MetadataEvidenceModel.Identity> owners=new Map<String,MetadataEvidenceModel.Identity>();
    }

    public static Boolean configured() {
        String orgId=UserInfo.getOrganizationId();
        return [SELECT COUNT() FROM Metadata_Evidence_Control__c WHERE Org_Id__c=:orgId]>0;
    }

    public static Id request() {
        MetadataEvidenceAuthorization.requireAdministrator();
        if(MetadataRefreshPreparation.blocksWrites()) throw new CaptureException('EVIDENCE_PREPARATION_ACTIVE');
        Id visible=MetadataEvidenceAuthorization.visibleControl();
        Metadata_Evidence_Control__c control=lockControl(visible);
        requireEnabled(control);
        if(control.Active_Run__c!=null) {
            Metadata_Evidence_Run__c active=run(control.Active_Run__c);
            if(active.Status__c=='Incomplete'||active.Status__c=='Published'||expired(control,active)||workerFailed(active)) {
                throw new CaptureException('EVIDENCE_MANUAL_RECOVERY_REQUIRED');
            }
            return active.Id;
        }
        Map<String,Object> policy;
        try { policy=(Map<String,Object>)JSON.deserializeUntyped(control.Policy__c); }
        catch(JSONException invalid) { throw new CaptureException('EVIDENCE_POLICY_REQUIRED'); }
        if(policy==null||String.isBlank(control.Policy_Version__c)||control.Scope_Version__c!=MetadataEvidenceModel.VERSION
            || !(policy.get('maxItems') instanceof Integer)||!(policy.get('maxStagingRows') instanceof Integer)) {
            throw new CaptureException('EVIDENCE_POLICY_REQUIRED');
        }
        State state=new State();
        state.maxItems=(Integer)policy.get('maxItems');
        state.maxRows=(Integer)policy.get('maxStagingRows');
        state.ownerExceptions=MetadataEvidenceCoverage.policy(policy,String.valueOf(UserInfo.getOrganizationId()));
        state.policyDigest=MetadataEvidenceModel.digest(control.Policy__c);
        if(state.maxItems<1||state.maxItems>512||state.maxRows<1||state.maxRows>398) {
            throw new CaptureException('EVIDENCE_POLICY_INVALID');
        }
        if(!capacity(control,state.maxRows+2)) throw new CaptureException('EVIDENCE_STORAGE_BLOCKED');
        pinPlan(state,policy);
        Savepoint before=Database.setSavepoint();
        try {
            control.Fence__c=(control.Fence__c==null?0:control.Fence__c)+1;
            Metadata_Evidence_Run__c evidenceRun=new Metadata_Evidence_Run__c(
                Run_Key__c=nonce(),Org_Id__c=UserInfo.getOrganizationId(),Control__c=control.Id,
                Status__c='Queued',Stage__c='ENUMERATE',Fence__c=control.Fence__c,
                Worker_Token__c=nonce(),Requested_By__c=UserInfo.getUserId(),
                Started_At__c=System.now(),Heartbeat_At__c=System.now(),
                Correlation_Id__c=nonce(),Continuation__c=serialized(state)
            );
            save(evidenceRun);
            Metadata_Evidence_Generation__c generation=new Metadata_Evidence_Generation__c(
                Generation_Key__c=nonce(),Org_Id__c=UserInfo.getOrganizationId(),Run__c=evidenceRun.Id,
                Status__c='Staging',Schema_Version__c=MetadataEvidenceModel.VERSION,Rule_Version__c=RULE_VERSION,
                Capture_Started_At__c=System.now(),Declared_Scope__c=JSON.serialize(new Map<String,Object>{
                    'kinds'=>KINDS,'version'=>MetadataEvidenceModel.VERSION,'policyVersion'=>control.Policy_Version__c,
                    'ownerExceptions'=>state.ownerExceptions,'negativeClaimsAllowed'=>false,'captureRule'=>RULE_VERSION,
                    'stagingLayout'=>MetadataEvidenceStaging.VERSION,'verificationReceiptFormat'=>VERIFICATION_RECEIPT_FORMAT,
                    'plannedInventoryRoot'=>state.plannedInventoryRoot,
                    'plannedDefinitionRoot'=>state.plannedDefinitionRoot,'plannedCatalogRoot'=>state.plannedCatalogRoot,'admittedRows'=>state.maxRows+2})
            );
            save(generation);
            evidenceRun.Generation__c=generation.Id;
            save(evidenceRun);
            control.Active_Run__c=evidenceRun.Id;
            control.Reserved_KB__c=state.maxRows*MetadataRetentionService.ESTIMATED_RECORD_KB;
            save(control);
            MetadataStorageBudget.charge(2);
            enqueue(evidenceRun);
            return evidenceRun.Id;
        } catch(Exception failure) {
            Database.rollback(before);
            throw failure;
        }
    }

    public static void pause() {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Control__c control=lockControl(MetadataEvidenceAuthorization.visibleControl());
        if(MetadataRefreshPreparation.active(MetadataRefreshPreparation.decode(control.Refresh_Preparation__c))) {
            MetadataRefreshPreparation.cancel(); control=lockControl(control.Id);
        }
        control.Paused__c=true;
        if(control.Active_Run__c!=null) endIncomplete(control,run(control.Active_Run__c),'EVIDENCE_PAUSED');
        else save(control);
    }

    public static void recover() {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Control__c control=lockControl(MetadataEvidenceAuthorization.visibleControl());
        if(control.Active_Run__c==null) throw new CaptureException('EVIDENCE_NO_ACTIVE_RUN');
        Metadata_Evidence_Run__c active=run(control.Active_Run__c);
        if(!expired(control,active)&&!workerFailed(active)) throw new CaptureException('EVIDENCE_RUN_NOT_EXPIRED');
        endIncomplete(control,active,'EVIDENCE_MANUAL_RECOVERY');
    }

    public static List<SObject> workItems(Id runId,String stage,String jobId) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Run__c evidenceRun=run(runId);
        assertWorker(evidenceRun,stage,jobId);
        Metadata_Evidence_Control__c control=lockControl(evidenceRun.Control__c);
        assertOwnership(control,evidenceRun);
        State claimed=state(evidenceRun); claimed.claimedJobId=jobId;
        evidenceRun.Continuation__c=serialized(claimed); evidenceRun.Heartbeat_At__c=System.now(); save(evidenceRun);
        if(stage=='ENUMERATE'||stage=='RECOUNT'||stage=='PUBLISH') return new List<SObject>{evidenceRun};
        if(stage=='INDEX'||stage=='VERIFYINDEX') {
            List<SObject> buckets=new List<SObject>();
            for(Integer index=0;index<16;index++) buckets.add(new Metadata_Evidence_Part__c(Bucket__c='0123456789abcdef'.substring(index,index+1)));
            return buckets;
        }
        Id generation=evidenceRun.Generation__c;
        String filter=stage=='VERIFY'?'Part_Kind__c != \'Work\'':'Part_Kind__c = \'Work\' AND Sequence__c = 0';
        List<SObject> records=Database.query('SELECT Id FROM Metadata_Evidence_Part__c WHERE Generation__c = :generation AND '+filter+' ORDER BY Id LIMIT 2001');
        if(records.size()>2000) throw new CaptureException('EVIDENCE_WORK_BUDGET');
        return records;
    }

    public static void executeWork(Id runId,String stage,SObject item,String jobId) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Run__c evidenceRun=run(runId);
        assertWorker(evidenceRun,stage,jobId);
        Metadata_Evidence_Generation__c generation=generation(evidenceRun.Generation__c);
        State state=state(evidenceRun);
        if(generation.Schema_Version__c!=MetadataEvidenceModel.VERSION||generation.Rule_Version__c!=RULE_VERSION
            ||state.apiVersion!=MetadataToolingApiClient.sourceApiVersion()) throw new CaptureException('EVIDENCE_INCOMPATIBLE');
        if(stage=='PUBLISH') { publish(evidenceRun,generation,state); return; }
        String expectedContinuation=evidenceRun.Continuation__c;
        Prepared prepared=prepare(evidenceRun,generation,state,stage,item);
        Metadata_Evidence_Control__c control=lockControl(evidenceRun.Control__c);
        evidenceRun=run(runId);
        assertWorker(evidenceRun,stage,jobId);
        assertOwnership(control,evidenceRun);
        State current=state(evidenceRun);
        if(!prepared.pageDigests.isEmpty()) {
            Set<Id> ids=prepared.pageDigests.keySet();
            List<Metadata_Evidence_Part__c> pages=[SELECT Id,Payload_Digest__c FROM Metadata_Evidence_Part__c WHERE Id IN :ids AND Generation__c=:generation.Id];
            if(pages.size()!=ids.size()) throw new CaptureException('EVIDENCE_WORK_RECEIPT_CHANGED');
            for(Metadata_Evidence_Part__c page:pages) if(page.Payload_Digest__c!=prepared.pageDigests.get(page.Id)) throw new CaptureException('EVIDENCE_WORK_RECEIPT_CHANGED');
        }
        if(prepared.primary!=null) {
            Metadata_Evidence_Part__c latest=part(prepared.primary.Id);
            if(latest.Payload_Digest__c!=prepared.expectedDigest) throw new CaptureException('EVIDENCE_WORK_RECEIPT_CHANGED');
        }
        if(prepared.enumeration!=null && evidenceRun.Continuation__c!=expectedContinuation) {
            throw new CaptureException('EVIDENCE_ENUMERATION_RECEIPT_CHANGED');
        }
        if(!prepared.owners.isEmpty()) prepared.rows.addAll(new MetadataEvidenceStaging(generation.Id,current.maxRows).mergeOwners(prepared.owners,current.ownerExceptions));
        Integer inserted=0;
        for(Metadata_Evidence_Part__c row:prepared.rows) if(row.Id==null) inserted++;
        if(current.rowsUsed+inserted>current.maxRows||!capacity(control,inserted)) throw new CaptureException('EVIDENCE_STORAGE_BLOCKED');
        Savepoint before=Database.setSavepoint();
        try {
            if(!prepared.rows.isEmpty()) saveParts(prepared.rows);
            MetadataStorageBudget.charge(inserted);
            if(prepared.enumeration!=null) current=prepared.enumeration;
            evidenceRun.Retrieval_Principal__c=current.principalId;
            current.rowsUsed+=inserted;
            if(stage=='VERIFY') {
                Metadata_Evidence_Part__c verified=prepared.primary;
                Map<String,String> receipts=current.verificationReceipts();
                if(receipts.containsKey(verified.Part_Key__c)) {
                    if(receipts.get(verified.Part_Key__c)!=verified.Payload_Digest__c)
                        throw new CaptureException('EVIDENCE_READBACK_MISMATCH');
                    return;
                }
                Set<String> identities=identityReceipt(evidenceRun);
                for(String key:prepared.identityKeys) if(!identities.add(key)) throw new CaptureException('EVIDENCE_DUPLICATE_CAPTURED_IDENTITY');
                List<String> ordered=new List<String>(identities); ordered.sort();
                String encoded=ordered.isEmpty()?'':EncodingUtil.base64Encode(EncodingUtil.convertFromHex(String.join(ordered,'')));
                evidenceRun.Counters__c=JSON.serialize(new Map<String,Object>{'identities'=>encoded});
                if(evidenceRun.Counters__c.length()>30000) throw new CaptureException('EVIDENCE_RECEIPT_BUDGET');
                current.identities+=prepared.identityKeys.size();
                current.observations+=prepared.observations;
                current.relationships+=prepared.relationships;
                current.ambiguities+=prepared.ambiguities;
                receipts.put(verified.Part_Key__c,verified.Payload_Digest__c);
                current.setVerificationReceipts(receipts);
            }
            if(stage=='VERIFYINDEX') current.verifiedBuckets.add((String)item.get('Bucket__c'));
            evidenceRun.Continuation__c=serialized(current);
            evidenceRun.Heartbeat_At__c=System.now();
            evidenceRun.Status__c=statusFor(stage);
            save(evidenceRun);
            control.Reserved_KB__c=Math.max(0,(current.maxRows-current.rowsUsed)*MetadataRetentionService.ESTIMATED_RECORD_KB);
            save(control);
        } catch(Exception failure) { Database.rollback(before); throw failure; }
    }

    public static void advance(Id runId,String stage,String jobId) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Run__c evidenceRun=run(runId);
        if(evidenceRun.Status__c=='Incomplete'||evidenceRun.Status__c=='Published') return;
        assertWorker(evidenceRun,stage,jobId);
        Metadata_Evidence_Control__c control=lockControl(evidenceRun.Control__c);
        assertOwnership(control,evidenceRun);
        State current=state(evidenceRun);
        if((stage=='ENUMERATE'||stage=='RECOUNT')&&current.kind<3) { enqueue(evidenceRun); return; }
        if(stage=='NORMALIZE'||stage=='ANALYZE'||stage=='REVALIDATE'||stage=='RECOUNT') {
            String expected=stage=='NORMALIZE'?'normalized':stage=='ANALYZE'?'analyzed':stage=='REVALIDATE'?'revalidated':'recounted';
            Integer sources=0;
            for(MetadataEvidenceStaging.Receipt receipt:new MetadataEvidenceStaging(evidenceRun.Generation__c,current.maxRows).receipts()) {
                if(receipt.kind=='Object') continue;
                if((String)receipt.value.get('phase')!=expected) throw new CaptureException('EVIDENCE_STAGE_INCOMPLETE');
                sources++;
            }
            if(sources!=current.sourceCount) throw new CaptureException('EVIDENCE_SOURCE_COUNT_MISMATCH');
        }
        MetadataEvidenceStaging staged=new MetadataEvidenceStaging(evidenceRun.Generation__c,current.maxRows);
        if(stage=='ENUMERATE'&&(current.sourceCount!=current.plannedSourceCount||staged.inventoryRoot()!=current.plannedInventoryRoot)) throw new CaptureException('EVIDENCE_PLANNER_SOURCE_CHANGED');
        if(stage=='NORMALIZE') verifyPlan(staged,current);
        if(stage=='ANALYZE') current.workObservationCount=staged.verifyObservationWork();
        Integer next=STAGES.indexOf(stage)+1;
        if(next>=STAGES.size()) return;
        evidenceRun.Stage__c=STAGES[next];
        if(evidenceRun.Stage__c=='RECOUNT') { current.kind=0; current.cursor=null; }
        evidenceRun.Status__c=statusFor(evidenceRun.Stage__c);
        evidenceRun.Continuation__c=serialized(current);
        save(evidenceRun);
        enqueue(evidenceRun);
    }

    public static void fail(Id runId,String jobId) {
        fail(runId,jobId,null);
    }
    public static void fail(Id runId,String jobId,Exception failure) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Run__c evidenceRun=run(runId);
        if(evidenceRun.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())||evidenceRun.Requested_By__c!=UserInfo.getUserId()
            ||!sameJob(evidenceRun.Job_Id__c,jobId)||evidenceRun.Status__c=='Published'||evidenceRun.Status__c=='Incomplete') return;
        Metadata_Evidence_Control__c control=lockControl(evidenceRun.Control__c);
        String reason='EVIDENCE_STAGE_FAILED';
        if(failure!=null&&!String.isBlank(failure.getMessage())&&Pattern.matches('(EVIDENCE|TOOLING)_[A-Z0-9_]{1,60}',failure.getMessage())) reason=failure.getMessage();
        if(failure instanceof DmlException) {
            DmlException rejected=(DmlException)failure;
            reason='EVIDENCE_PERSISTENCE_FAILED';
            for(Integer index=0;index<rejected.getNumDml();index++) {
                if(rejected.getDmlType(index)==StatusCode.DUPLICATE_VALUE) reason='EVIDENCE_DUPLICATE_IDENTITY';
                if(rejected.getDmlType(index)==StatusCode.STORAGE_LIMIT_EXCEEDED) reason='EVIDENCE_STORAGE_BLOCKED';
            }
        }
        if(control.Active_Run__c==runId&&control.Fence__c==evidenceRun.Fence__c) endIncomplete(control,evidenceRun,reason);
    }

    private static Prepared prepare(Metadata_Evidence_Run__c evidenceRun,Metadata_Evidence_Generation__c generation,
        State current,String stage,SObject item) {
        Prepared prepared=new Prepared();
        if(stage=='ENUMERATE'||stage=='RECOUNT') {
            MetadataEvidenceSource.SourcePage page=new MetadataEvidenceSource(current.principalId).readPage(KINDS[current.kind],current.cursor);
            current.principalId=page.principalId;
            if(stage=='ENUMERATE') current.counts.put(KINDS[current.kind],page.expectedTotal);
            MetadataEvidenceStaging staging=new MetadataEvidenceStaging(generation.Id,current.maxRows);
            if(stage=='ENUMERATE') {
                if(current.sourceCount+page.records.size()>current.maxItems) throw new CaptureException('EVIDENCE_INVENTORY_BUDGET');
                prepared.rows.addAll(staging.append(KINDS[current.kind],page.records)); current.sourceCount+=page.records.size();
            } else {
                Map<String,MetadataEvidenceStaging.Receipt> receipts=new Map<String,MetadataEvidenceStaging.Receipt>();
                for(MetadataEvidenceStaging.Receipt receipt:staging.receipts()) if(receipt.kind==KINDS[current.kind]) receipts.put(receipt.sourceId(),receipt);
                Map<Id,Metadata_Evidence_Part__c> changed=new Map<Id,Metadata_Evidence_Part__c>();
                for(Object raw:page.records) {
                    Map<String,Object> summary=(Map<String,Object>)raw;
                    MetadataEvidenceStaging.Receipt receipt=receipts.get(String.valueOf((Id)(String)summary.get('Id')));
                    if(receipt==null||!MetadataEvidenceModel.canonicalJson(summary).equals(MetadataEvidenceModel.canonicalJson(receipt.value.get('summary')))
                        ||(String)receipt.value.get('phase')!='revalidated') throw new CaptureException('EVIDENCE_SOURCE_CHANGED');
                    receipt.value.put('phase','recounted'); changed.put(receipt.page.Id,receipt.page);
                }
                for(Metadata_Evidence_Part__c changedPage:changed.values()) prepared.rows.add(staging.replacePage(changedPage,staging.entries(changedPage)));
            }
            prepared.pageDigests.putAll(staging.expectedDigests);
            current.cursor=page.next;
            if(page.enumerationFinished) {
                if(stage=='RECOUNT'&&current.counts.get(KINDS[current.kind])!=page.rowsRead) throw new CaptureException('EVIDENCE_SOURCE_COUNT_MISMATCH');
                current.kind++;
            }
            if(stage=='ENUMERATE'&&current.kind==3) prepared.rows.add(MetadataEvidencePacking.part(generation.Id,generation.Generation_Key__c,
                'Coverage',null,null,0,new List<Object>{new Map<String,Object>{'counts'=>current.counts,
                'enumeration'=>'AllDeclaredPagesRetrieved','relationships'=>'Unknown','negativeClaimsAllowed'=>false,
                'captureRule'=>RULE_VERSION,'stagingLayout'=>MetadataEvidenceStaging.VERSION,
                'plannedInventoryRoot'=>current.plannedInventoryRoot,'plannedDefinitionRoot'=>current.plannedDefinitionRoot,
                'plannedCatalogRoot'=>current.plannedCatalogRoot,'admittedRows'=>current.maxRows+2,
                'rules'=>new List<String>{'Apex.Text','Field.ReferenceTo','Field.FormulaText','Flow.RecordObject','Flow.RecordField'}}}));
            if(stage=='RECOUNT'&&current.kind==3) {
                Integer sequence=0;
                for(String payload:MetadataEvidencePacking.pack(staging.verificationEntries())) prepared.rows.add(MetadataEvidencePacking.part(generation.Id,
                    generation.Generation_Key__c,'Coverage','source-verification',null,sequence++,(List<Object>)JSON.deserializeUntyped(payload)));
            }
            prepared.enumeration=current;
            return prepared;
        }
        if(stage=='INDEX') { prepared.rows.addAll(indexBucket(generation,(String)item.get('Bucket__c'),current)); return prepared; }
        if(stage=='VERIFYINDEX') {
            String bucket=(String)item.get('Bucket__c');
            Map<String,String> expected=new Map<String,String>();
            for(Metadata_Evidence_Part__c row:indexBucket(generation,bucket,current)) expected.put(row.Part_Key__c,row.Payload_Digest__c);
            List<Metadata_Evidence_Part__c> actual=[SELECT Part_Key__c,Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
                WHERE Generation__c=:generation.Id AND Bucket__c=:bucket AND Part_Kind__c IN ('IncomingIndex','NameIndex') LIMIT 2001];
            if(actual.size()!=expected.size()) throw new CaptureException('EVIDENCE_INDEX_MEMBERSHIP_MISMATCH');
            for(Metadata_Evidence_Part__c row:actual) {
                MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c);
                if(expected.get(row.Part_Key__c)!=row.Payload_Digest__c) throw new CaptureException('EVIDENCE_INDEX_MEMBERSHIP_MISMATCH');
            }
            return prepared;
        }
        Metadata_Evidence_Part__c source=part((Id)item.get('Id'));
        if(stage=='VERIFY') {
            prepared.primary=source; prepared.expectedDigest=source.Payload_Digest__c;
            List<Object> entries=MetadataEvidencePacking.unpack(source.Payload__c,source.Payload_Digest__c);
            if(entries.size()!=source.Entry_Count__c||source.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())) {
                throw new CaptureException('EVIDENCE_READBACK_MISMATCH');
            }
            Map<String,String> captured=new Map<String,String>();
            for(MetadataEvidenceModel.Identity identity:catalog(generation.Id,current)) captured.put(identity.key,MetadataEvidenceModel.captured(identity));
            for(Object raw:entries) {
                if(!(raw instanceof Map<String,Object>)) throw new CaptureException('EVIDENCE_READBACK_MISMATCH');
                Map<String,Object> entry=(Map<String,Object>)raw;
                if(source.Part_Kind__c=='Item'||source.Part_Kind__c=='ObjectCatalog') {
                    if((String)entry.get('type')=='identity') {
                        MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(entry.get('identity')),MetadataEvidenceModel.Identity.class);
                        if(identity==null||!MetadataEvidenceModel.captured(identity).equals(captured.get(identity.key))||!prepared.identityKeys.add(identity.key)) {
                            throw new CaptureException('EVIDENCE_IDENTITY_COLLISION');
                        }
                    } else {
                        MetadataEvidenceModel.Observation observation=(MetadataEvidenceModel.Observation)JSON.deserialize(JSON.serialize(entry.get('observation')),MetadataEvidenceModel.Observation.class);
                        if(observation==null||!captured.containsKey(observation.sourceKey)||observation.candidates.isEmpty()) throw new CaptureException('EVIDENCE_ORPHAN_OBSERVATION');
                        for(String target:observation.candidates) if(!captured.containsKey(target)) throw new CaptureException('EVIDENCE_ORPHAN_OBSERVATION');
                        prepared.observations++;
                        if(observation.classification=='Ambiguous') prepared.ambiguities++;
                    }
                } else if(source.Part_Kind__c=='IncomingIndex') {
                    if(!captured.containsKey((String)entry.get('source'))||!captured.containsKey((String)entry.get('target'))) throw new CaptureException('EVIDENCE_ORPHAN_INDEX');
                    if((String)entry.get('confidence')!='Ambiguous') prepared.relationships++;
                } else if(source.Part_Kind__c=='NameIndex') {
                    MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(entry.get('identity')),MetadataEvidenceModel.Identity.class);
                    if(identity==null||!MetadataEvidenceModel.captured(identity).equals(captured.get(identity.key))) throw new CaptureException('EVIDENCE_ORPHAN_INDEX');
                }
            }
            return prepared;
        }
        prepared.primary=source; prepared.expectedDigest=source.Payload_Digest__c;
        MetadataEvidenceStaging staging=new MetadataEvidenceStaging(generation.Id,current.maxRows);
        List<Object> values=staging.entries(source);
        if(stage=='COMPACT'||stage=='VERIFYCOMPACTION') {
            if(source.Metadata_Kind__c!='CustomField') for(Object raw:values) {
                Map<String,Object> value=(Map<String,Object>)raw;
                if(value.get('ownerException')!=null) continue;
                MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(value.get('identity')),MetadataEvidenceModel.Identity.class);
                if(stage=='COMPACT') prepared.rows.addAll(compact(generation,identity.key,current));
                else verifyCompaction(generation.Id,identity.key,current);
            }
            return prepared;
        }
        if(source.Metadata_Kind__c=='Object') return prepared;
        if(String.isBlank(current.principalId)) throw new CaptureException('EVIDENCE_PRINCIPAL_REQUIRED');
        String targetPhase=stage=='NORMALIZE'?'normalized':stage=='ANALYZE'?'analyzed':'revalidated';
        Boolean completed=true;
        for(Object raw:values) if((String)((Map<String,Object>)raw).get('phase')!=targetPhase) completed=false;
        if(completed) return prepared;
        MetadataEvidenceSource sourceReader=new MetadataEvidenceSource(current.principalId);
        List<MetadataEvidenceModel.Identity> members=stage=='ANALYZE'?catalog(generation.Id,current):null;
        Map<String,List<MetadataEvidenceModel.Identity>> aliases=members==null?null:MetadataEvidenceModel.aliases(members);
        Map<String,Object> observations=new Map<String,Object>();
        for(Object raw:values) {
            Map<String,Object> captured=(Map<String,Object>)raw;
            Map<String,Object> summary=(Map<String,Object>)captured.get('summary');
            MetadataEvidenceModel.Identity identity=captured.get('identity')==null?null:
                (MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(captured.get('identity')),MetadataEvidenceModel.Identity.class);
            Map<String,Object> definition=sourceReader.readDefinition(source.Metadata_Kind__c,(String)summary.get('Id'));
            if((String)definition.get('LastModifiedDate')!=(String)summary.get('LastModifiedDate')) throw new CaptureException('EVIDENCE_SOURCE_CHANGED');
            String fingerprint=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(definition));
            MetadataEvidenceCoverage.Pin excluded=MetadataEvidenceCoverage.match(current.ownerExceptions,source.Metadata_Kind__c,summary,definition);
            if(excluded!=null) {
                if(stage=='NORMALIZE') {
                    captured.put('ownerException',excluded); captured.put('fingerprint',fingerprint);
                    prepared.rows.add(MetadataEvidencePacking.part(generation.Id,generation.Generation_Key__c,'Coverage',excluded.sourceId,null,0,
                        new List<Object>{new Map<String,Object>{'type'=>'ownerException','policyVersion'=>MetadataEvidenceCoverage.POLICY_VERSION,
                            'pin'=>excluded,'coverage'=>'Unknown','negativeClaimsAllowed'=>false}}));
                } else if(MetadataEvidenceModel.canonicalJson(captured.get('ownerException'))!=MetadataEvidenceModel.canonicalJson(JSON.deserializeUntyped(JSON.serialize(excluded)))
                    ||fingerprint!=(String)captured.get('fingerprint')) throw new CaptureException('EVIDENCE_EXCEPTION_RECEIPT_INVALID');
            } else {
                if(captured.get('ownerException')!=null) throw new CaptureException('EVIDENCE_EXCEPTION_SOURCE_CHANGED');
                if(stage=='NORMALIZE') {
                    MetadataEvidenceModel.Identity owner;
                    if(source.Metadata_Kind__c=='CustomField') owner=sourceReader.readFieldOwner((String)summary.get('TableEnumOrId'));
                    identity=MetadataEvidenceModel.normalize(UserInfo.getOrganizationId(),source.Metadata_Kind__c,summary,
                        owner==null?definition:sourceReader.canonicalFieldDefinition(summary,definition,owner),owner);
                    captured.put('identity',identity); captured.put('fingerprint',fingerprint);
                    captured.put('group',owner==null?identity.key:owner.key);
                    if(owner!=null) {
                        String ref=(String)summary.get('TableEnumOrId'); if(ref.startsWith('01I')) ref=ref.substring(0,15);
                        if(prepared.owners.containsKey(ref)&&MetadataEvidenceModel.captured(prepared.owners.get(ref))!=MetadataEvidenceModel.captured(owner))
                            throw new CaptureException('EVIDENCE_IDENTITY_COLLISION');
                        prepared.owners.put(ref,owner);
                    }
                } else {
                    if(fingerprint!=(String)captured.get('fingerprint')) throw new CaptureException('EVIDENCE_SOURCE_CHANGED');
                    if(stage=='REVALIDATE'&&source.Metadata_Kind__c=='CustomField') {
                        MetadataEvidenceModel.Identity owner=sourceReader.readFieldOwner((String)summary.get('TableEnumOrId'));
                        MetadataEvidenceModel.Identity checked=MetadataEvidenceModel.normalize(UserInfo.getOrganizationId(),source.Metadata_Kind__c,summary,
                            sourceReader.canonicalFieldDefinition(summary,definition,owner),owner);
                        if(MetadataEvidenceModel.captured(checked)!=MetadataEvidenceModel.captured(identity)) throw new CaptureException('EVIDENCE_SOURCE_IDENTITY_CHANGED');
                    }
                    if(stage=='ANALYZE') for(MetadataEvidenceModel.Observation observation:MetadataEvidenceModel.observe(identity,definition,aliases)) {
                        if(observations.containsKey(observation.key)) throw new CaptureException('EVIDENCE_COMPACTION_DUPLICATE');
                        observations.put(observation.key,new Map<String,Object>{'type'=>'observation','observation'=>observation,
                            'group'=>identity.kind=='CustomField'?identity.ownerKey:identity.key});
                    }
                }
            }
            captured.put('phase',targetPhase);
            if(Limits.getHeapSize()>9000000) throw new CaptureException('EVIDENCE_COMPACTION_BUDGET');
        }
        List<String> ordered=new List<String>(observations.keySet()); ordered.sort(); List<Object> entries=new List<Object>();
        for(String key:ordered) entries.add(observations.get(key));
        Integer sequence=1;
        for(String payload:MetadataEvidencePacking.pack(entries)) {
            Metadata_Evidence_Part__c row=MetadataEvidencePacking.part(generation.Id,generation.Generation_Key__c,'Work',source.Source_Key__c,null,sequence++,
                (List<Object>)JSON.deserializeUntyped(payload));
            row.Metadata_Kind__c=source.Metadata_Kind__c; prepared.rows.add(row);
        }
        prepared.rows.add(staging.replacePage(source,values)); prepared.pageDigests.putAll(staging.expectedDigests);
        return prepared;
    }

    private static List<Metadata_Evidence_Part__c> compact(Metadata_Evidence_Generation__c generation,String groupKey,State current) {
        List<Object> entries=new MetadataEvidenceStaging(generation.Id,current.maxRows).groupEntries(groupKey);
        Boolean objectCatalog=false;
        for(Object raw:entries) {
            Map<String,Object> entry=(Map<String,Object>)raw;
            if((String)entry.get('type')=='identity') {
                MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(entry.get('identity')),MetadataEvidenceModel.Identity.class);
                objectCatalog=objectCatalog||identity.kind=='Object';
            }
        }
        List<Metadata_Evidence_Part__c> parts=new List<Metadata_Evidence_Part__c>();
        Integer sequence=0;
        for(String payload:MetadataEvidencePacking.pack(entries)) parts.add(MetadataEvidencePacking.part(generation.Id,generation.Generation_Key__c,
            objectCatalog?'ObjectCatalog':'Item',groupKey,null,sequence++,(List<Object>)JSON.deserializeUntyped(payload)));
        return parts;
    }
    private static void verifyCompaction(Id generationId,String groupKey,State current) {
        Set<String> expected=new Set<String>();
        Set<String> actual=new Set<String>();
        for(Object raw:new MetadataEvidenceStaging(generationId,current.maxRows).groupEntries(groupKey)) {
            Map<String,Object> entry=(Map<String,Object>)raw;
            if((String)entry.get('type')=='identity') {
                MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(entry.get('identity')),MetadataEvidenceModel.Identity.class);
                if(!expected.add('identity:'+MetadataEvidenceModel.captured(identity))) throw new CaptureException('EVIDENCE_COMPACTION_DUPLICATE');
            } else {
                if(!expected.add('observation:'+MetadataEvidenceModel.canonicalJson(entry.get('observation')))) throw new CaptureException('EVIDENCE_COMPACTION_DUPLICATE');
            }
            if(Limits.getHeapSize()>9000000) throw new CaptureException('EVIDENCE_COMPACTION_BUDGET');
        }
        for(Metadata_Evidence_Part__c row:[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:generationId AND Part_Kind__c IN ('Item','ObjectCatalog') AND Source_Key__c=:groupKey]) {
            for(Object raw:MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)) {
                Map<String,Object> entry=(Map<String,Object>)raw;
                String key;
                if((String)entry.get('type')=='identity') {
                    MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(entry.get('identity')),MetadataEvidenceModel.Identity.class);
                    key='identity:'+MetadataEvidenceModel.captured(identity);
                } else key='observation:'+MetadataEvidenceModel.canonicalJson(entry.get('observation'));
                if(!actual.add(key)) throw new CaptureException('EVIDENCE_COMPACTION_DUPLICATE');
            }
            if(Limits.getHeapSize()>9000000) throw new CaptureException('EVIDENCE_COMPACTION_BUDGET');
        }
        if(actual.size()!=expected.size()||!actual.containsAll(expected)) throw new CaptureException('EVIDENCE_COMPACTION_MEMBERSHIP_MISMATCH');
    }

    private static List<Metadata_Evidence_Part__c> indexBucket(Metadata_Evidence_Generation__c generation,String bucket,State current) {
        Map<String,Object> incoming=new Map<String,Object>();
        Map<String,Object> names=new Map<String,Object>();
        Map<String,String> chosen=new Map<String,String>();
        Id afterId;
        while(true) {
            Id generationId=generation.Id;
            List<Metadata_Evidence_Part__c> parts=Database.query('SELECT Id,Source_Key__c,Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c '
                +'WHERE Generation__c=:generationId AND Part_Kind__c IN (\'Item\',\'ObjectCatalog\') '
                +(afterId==null?'':'AND Id>:afterId ')+'ORDER BY Id LIMIT 10');
            if(parts.isEmpty()) break;
            for(Metadata_Evidence_Part__c part:parts) {
                afterId=part.Id;
                for(Object raw:MetadataEvidencePacking.unpack(part.Payload__c,part.Payload_Digest__c)) {
                    Map<String,Object> entry=(Map<String,Object>)raw;
                    if((String)entry.get('type')=='identity') {
                        MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(entry.get('identity')),MetadataEvidenceModel.Identity.class);
                        List<String> aliases=new List<String>{identity.qualifiedName,identity.key};
                        if(identity.kind=='Flow') aliases.add(identity.qualifiedName+'@'+identity.flowVersion);
                        if(identity.qualifiedName.contains('.')) aliases.add(identity.qualifiedName.substringAfterLast('.'));
                        for(String alias:aliases) if(MetadataEvidenceModel.digest(alias).startsWith(bucket)) {
                            names.put(MetadataEvidenceModel.digest(alias+':'+identity.key),new Map<String,Object>{'alias'=>alias,'identity'=>identity,'group'=>part.Source_Key__c});
                        }
                    } else {
                        MetadataEvidenceModel.Observation observation=(MetadataEvidenceModel.Observation)JSON.deserialize(JSON.serialize(entry.get('observation')),MetadataEvidenceModel.Observation.class);
                        for(String target:observation.candidates) if(target.startsWith(bucket)) {
                            String key=MetadataEvidenceModel.digest(observation.sourceKey+':'+target);
                            Map<String,Object> existing=(Map<String,Object>)incoming.get(key);
                            String confidence=observation.classification;
                            if(existing!=null) {
                                Boolean previousStructural=(String)existing.get('confidence')=='Structural';
                                Boolean nextStructural=confidence=='Structural';
                                if((previousStructural&&!nextStructural)||(previousStructural==nextStructural&&observation.key.compareTo(chosen.get(key))>=0)) continue;
                            }
                            chosen.put(key,observation.key);
                            incoming.put(key,new Map<String,Object>{'source'=>observation.sourceKey,'target'=>target,'group'=>part.Source_Key__c,
                                'confidence'=>confidence,'relationship'=>key,'rule'=>observation.rule,'location'=>observation.location});
                        }
                    }
                }
                if(incoming.size()+names.size()>4000) throw new CaptureException('EVIDENCE_INDEX_BUDGET');
            }
        }
        List<Metadata_Evidence_Part__c> result=new List<Metadata_Evidence_Part__c>();
        for(String kind:new List<String>{'IncomingIndex','NameIndex'}) {
            Integer sequence=0;
            Map<String,Object> values=kind=='IncomingIndex'?incoming:names;
            List<String> keys=new List<String>(values.keySet()); keys.sort(); List<Object> ordered=new List<Object>();
            for(String key:keys) ordered.add(values.get(key));
            for(String payload:MetadataEvidencePacking.pack(ordered)) {
                result.add(MetadataEvidencePacking.part(generation.Id,generation.Generation_Key__c,kind,null,bucket,sequence++,(List<Object>)JSON.deserializeUntyped(payload)));
            }
        }
        return result;
    }

    private static void publish(Metadata_Evidence_Run__c evidenceRun,Metadata_Evidence_Generation__c generation,State current) {
        Metadata_Evidence_Control__c control=lockControl(evidenceRun.Control__c);
        assertOwnership(control,evidenceRun);
        List<Metadata_Evidence_Part__c> parts=[SELECT Part_Key__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:generation.Id AND Part_Kind__c!='Work' ORDER BY Part_Key__c LIMIT 2001];
        Map<String,String> receipts=current.verificationReceipts();
        if(parts.size()>current.maxRows||parts.size()!=receipts.size()||current.verifiedBuckets.size()!=16) throw new CaptureException('EVIDENCE_VERIFICATION_INCOMPLETE');
        List<Object> manifest=new List<Object>();
        for(Metadata_Evidence_Part__c part:parts) {
            if(!receipts.containsKey(part.Part_Key__c)||receipts.get(part.Part_Key__c)!=part.Payload_Digest__c)
                throw new CaptureException('EVIDENCE_VERIFICATION_INCOMPLETE');
            manifest.add(new List<Object>{part.Part_Key__c,part.Payload_Digest__c});
        }
        List<Metadata_Evidence_Part__c> work=[SELECT Id FROM Metadata_Evidence_Part__c WHERE Generation__c=:generation.Id AND Part_Kind__c='Work' LIMIT 2001];
        if(work.size()>current.maxRows) throw new CaptureException('EVIDENCE_WORK_BUDGET');
        Integer verifiedSources=0;
        Set<String> excludedSources=new Set<String>();
        MetadataEvidenceStaging staging=new MetadataEvidenceStaging(generation.Id,current.maxRows);
        for(MetadataEvidenceStaging.Receipt source:staging.receipts()) {
            if(source.kind!='Object'&&(String)source.value.get('phase')!='recounted') throw new CaptureException('EVIDENCE_SOURCE_NOT_REVALIDATED');
            if(source.kind!='Object') verifiedSources++;
            Map<String,Object> receipt=source.value;
            if(receipt.get('ownerException')!=null) {
                MetadataEvidenceCoverage.Pin pin=(MetadataEvidenceCoverage.Pin)JSON.deserialize(JSON.serialize(receipt.get('ownerException')),MetadataEvidenceCoverage.Pin.class);
                Boolean approved=false;
                for(MetadataEvidenceCoverage.Pin expected:current.ownerExceptions) if(MetadataEvidenceModel.canonicalJson(expected)==MetadataEvidenceModel.canonicalJson(pin)) approved=true;
                if(!approved) throw new CaptureException('EVIDENCE_EXCEPTION_RECEIPT_INVALID');
                if(!excludedSources.add(pin.sourceId)) throw new CaptureException('EVIDENCE_EXCEPTION_RECEIPT_INVALID');
            }
        }
        verifyExceptions(generation.Id,current,excludedSources);
        if(verifiedSources!=current.sourceCount) throw new CaptureException('EVIDENCE_SOURCE_COUNT_MISMATCH');
        verifyPlan(staging,current); verifySourceReceipts(generation.Id,staging);
        if(current.workObservationCount==null||current.observations!=current.workObservationCount) throw new CaptureException('EVIDENCE_COMPACTION_MEMBERSHIP_MISMATCH');
        Set<String> expectedIdentities=new Set<String>();
        for(MetadataEvidenceModel.Identity identity:catalog(generation.Id,current)) expectedIdentities.add(identity.key);
        Set<String> verifiedIdentities=identityReceipt(evidenceRun);
        if(verifiedIdentities.size()!=expectedIdentities.size()||!verifiedIdentities.containsAll(expectedIdentities)
            ||current.identities!=expectedIdentities.size()) throw new CaptureException('EVIDENCE_IDENTITY_MEMBERSHIP_MISMATCH');
        Savepoint before=Database.setSavepoint();
        try {
            writing=true;
            delete work;
            generation.Manifest_Digest__c=MetadataEvidenceModel.digest(JSON.serialize(manifest));
            generation.Part_Count__c=parts.size();
            generation.Item_Count__c=current.identities;
            generation.Observation_Count__c=current.observations;
            generation.Relationship_Count__c=current.relationships;
            generation.Ambiguity_Count__c=current.ambiguities;
            generation.Capture_Finished_At__c=System.now();
            generation.Verified_At__c=System.now();
            generation.Status__c='Verified';
            update generation;
            generation.Published_At__c=System.now();
            generation.Status__c='Published';
            update generation;
            control.Previous_Generation__c=control.Refresh_Storage_Enabled__c?null:control.Current_Generation__c;
            control.Current_Generation__c=generation.Id;
            control.Active_Run__c=null;
            control.Reserved_KB__c=0;
            update control;
            evidenceRun.Status__c='Published';
            evidenceRun.Finished_At__c=System.now();
            evidenceRun.Counters__c=JSON.serialize(new Map<String,Object>{'sourceCount'=>current.sourceCount,'parts'=>parts.size(),
                'identities'=>current.identities,'relationships'=>current.relationships,'observations'=>current.observations,'ambiguities'=>current.ambiguities,
                'captureRule'=>RULE_VERSION,'stagingLayout'=>MetadataEvidenceStaging.VERSION,'admittedRows'=>current.maxRows+2,
                'cumulativePartInserts'=>current.rowsUsed,'plannedInventoryRoot'=>current.plannedInventoryRoot,
                'plannedDefinitionRoot'=>current.plannedDefinitionRoot,'plannedCatalogRoot'=>current.plannedCatalogRoot});
            evidenceRun.Continuation__c=null;
            update evidenceRun;
        } catch(Exception failure) { Database.rollback(before); throw failure; }
        finally { writing=false; }
    }

    private static List<MetadataEvidenceModel.Identity> catalog(Id generationId,State current) {
        List<MetadataEvidenceModel.Identity> identities=new MetadataEvidenceStaging(generationId,current.maxRows).catalog();
        if(identities.size()>Math.min(612,current.maxItems+100)) throw new CaptureException('EVIDENCE_INVENTORY_BUDGET');
        return identities;
    }
    private static void pinPlan(State state,Map<String,Object> policy) {
        Map<String,Object> plan=(Map<String,Object>)policy.get('packedPlan');
        if(plan==null||(String)plan.get('model')!='packed-staging-proposal-v2'||(String)plan.get('status')!='COMPLETE_READ_ONLY_PLAN'
            ||plan.get('fitsCandidateBudget')!=true||(Integer)plan.get('admittedRows')!=state.maxRows+2
            ||(Integer)plan.get('rowCap')!=400||(String)plan.get('identityVersion')!=MetadataEvidenceModel.VERSION
            ||plan.get('verificationReceiptFormat')!=VERIFICATION_RECEIPT_FORMAT
            ||!(plan.get('verifiedPartAllowance') instanceof Integer)||!(plan.get('stateCharacters') instanceof Integer)
            ||(String)plan.get('policyDigest')!=planPolicyDigest(state.ownerExceptions)) throw new CaptureException('EVIDENCE_PLANNER_REQUIRED');
        Integer verifiedPartAllowance=(Integer)plan.get('verifiedPartAllowance');
        if(verifiedPartAllowance<0||verifiedPartAllowance>state.maxRows) throw new CaptureException('EVIDENCE_PLANNER_REQUIRED');
        Integer encodedLength=4*((verifiedPartAllowance*RECEIPT_BYTES+2)/3);
        Integer stateCharacters=MAX_CONTINUATION_METADATA_CHARACTERS+encodedLength;
        if(stateCharacters>MAX_CONTINUATION_CHARACTERS||stateCharacters!=(Integer)plan.get('stateCharacters'))
            throw new CaptureException('EVIDENCE_PLANNER_REQUIRED');
        for(String field:new List<String>{'inventoryRoot','definitionRoot','catalogRoot'}) {
            String value=(String)plan.get(field);
            if(value==null||!Pattern.matches('[a-f0-9]{64}',value)) throw new CaptureException('EVIDENCE_PLANNER_REQUIRED');
        }
        state.plannedSourceCount=(Integer)plan.get('sourceCount');
        if(state.plannedSourceCount==null||state.plannedSourceCount<0||state.plannedSourceCount>state.maxItems) throw new CaptureException('EVIDENCE_PLANNER_REQUIRED');
        state.plannedInventoryRoot=(String)plan.get('inventoryRoot'); state.plannedDefinitionRoot=(String)plan.get('definitionRoot');
        state.plannedCatalogRoot=(String)plan.get('catalogRoot');
        Map<String,Object> counts=(Map<String,Object>)plan.get('counts'); Integer total=0;
        if(counts==null||counts.size()!=3) throw new CaptureException('EVIDENCE_PLANNER_REQUIRED');
        for(String kind:KINDS) {
            Integer count=(Integer)counts.get(kind);
            if(count==null||count<0) throw new CaptureException('EVIDENCE_PLANNER_REQUIRED');
            state.plannedCounts.put(kind,count); total+=count;
        }
        if(total!=state.plannedSourceCount) throw new CaptureException('EVIDENCE_PLANNER_REQUIRED');
    }
    public static String planPolicyDigest(List<MetadataEvidenceCoverage.Pin> pins) {
        return MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(new Map<String,Object>{'ownerExceptions'=>pins,
            'exceptionVersion'=>MetadataEvidenceCoverage.POLICY_VERSION,'orgId'=>UserInfo.getOrganizationId(),'identityVersion'=>MetadataEvidenceModel.VERSION,
            'sourceApiVersion'=>MetadataToolingApiClient.sourceApiVersion(),'rowCap'=>400,'layoutVersion'=>MetadataEvidenceStaging.VERSION}));
    }
    private static void verifyPlan(MetadataEvidenceStaging staging,State state) {
        List<String> keys=new List<String>(); for(MetadataEvidenceModel.Identity item:staging.catalog()) keys.add(item.key); keys.sort();
        if(state.plannedInventoryRoot==null||staging.inventoryRoot()!=state.plannedInventoryRoot||staging.definitionRoot()!=state.plannedDefinitionRoot
            ||MetadataEvidenceModel.digest(JSON.serialize(keys))!=state.plannedCatalogRoot) throw new CaptureException('EVIDENCE_PLANNER_SOURCE_CHANGED');
        Map<String,Integer> counts=new Map<String,Integer>(); for(String kind:KINDS) counts.put(kind,0);
        for(MetadataEvidenceStaging.Receipt receipt:staging.receipts()) if(receipt.kind!='Object') counts.put(receipt.kind,counts.get(receipt.kind)+1);
        for(String kind:KINDS) if(counts.get(kind)!=state.plannedCounts.get(kind)||counts.get(kind)!=state.counts.get(kind)) throw new CaptureException('EVIDENCE_SOURCE_COUNT_MISMATCH');
    }
    private static void verifySourceReceipts(Id generationId,MetadataEvidenceStaging staging) {
        Map<String,String> expected=new Map<String,String>();
        for(Object raw:staging.verificationEntries()) expected.put((String)((Map<String,Object>)raw).get('source'),MetadataEvidenceModel.canonicalJson(raw));
        Set<String> actual=new Set<String>();
        for(Metadata_Evidence_Part__c row:[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:generationId AND Part_Kind__c='Coverage' AND Source_Key__c='source-verification']) {
            for(Object raw:MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)) {
                String key=(String)((Map<String,Object>)raw).get('source');
                if(expected.get(key)!=MetadataEvidenceModel.canonicalJson(raw)||!actual.add(key)) throw new CaptureException('EVIDENCE_SOURCE_RECEIPT_INVALID');
            }
        }
        if(actual.size()!=expected.size()) throw new CaptureException('EVIDENCE_SOURCE_RECEIPT_INVALID');
    }
    private static void verifyExceptions(Id generationId,State current,Set<String> excludedSources) {
        Map<String,String> expected=new Map<String,String>();
        for(MetadataEvidenceCoverage.Pin pin:current.ownerExceptions) expected.put(pin.sourceId,MetadataEvidenceModel.canonicalJson(pin));
        Set<String> actual=new Set<String>();
        for(Metadata_Evidence_Part__c row:[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:generationId AND Part_Kind__c='Coverage']) {
            for(Object raw:MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)) {
                Map<String,Object> entry=(Map<String,Object>)raw;
                if((String)entry.get('type')!='ownerException') continue;
                MetadataEvidenceCoverage.Pin pin=(MetadataEvidenceCoverage.Pin)JSON.deserialize(JSON.serialize(entry.get('pin')),MetadataEvidenceCoverage.Pin.class);
                if(pin==null||expected.get(pin.sourceId)!=MetadataEvidenceModel.canonicalJson(pin)||!actual.add(pin.sourceId)
                    ||(String)entry.get('policyVersion')!=MetadataEvidenceCoverage.POLICY_VERSION
                    ||(String)entry.get('coverage')!='Unknown'||entry.get('negativeClaimsAllowed')!=false)
                    throw new CaptureException('EVIDENCE_EXCEPTION_RECEIPT_INVALID');
            }
        }
        if(actual.size()!=expected.size()||!actual.containsAll(expected.keySet())||actual.size()!=excludedSources.size()
            ||!actual.containsAll(excludedSources)) throw new CaptureException('EVIDENCE_EXCEPTION_RECEIPT_INVALID');
    }

    private static Metadata_Evidence_Part__c part(Id id) {
        return [SELECT Id,Part_Key__c,Generation__c,Org_Id__c,Part_Kind__c,Source_Key__c,Metadata_Kind__c,
            Sequence__c,Entry_Count__c,Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c WHERE Id=:id];
    }
    private static Metadata_Evidence_Run__c run(Id id) {
        return [SELECT Id,Org_Id__c,Control__c,Generation__c,Status__c,Stage__c,Fence__c,Worker_Token__c,Requested_By__c,
            Job_Id__c,Heartbeat_At__c,Started_At__c,Continuation__c,Counters__c FROM Metadata_Evidence_Run__c WHERE Id=:id];
    }
    private static Set<String> identityReceipt(Metadata_Evidence_Run__c evidenceRun) {
        Set<String> keys=new Set<String>();
        if(String.isBlank(evidenceRun.Counters__c)) return keys;
        Map<String,Object> receipt=(Map<String,Object>)JSON.deserializeUntyped(evidenceRun.Counters__c);
        String encoded=(String)receipt.get('identities');
        if(String.isBlank(encoded)) return keys;
        String hex=EncodingUtil.convertToHex(EncodingUtil.base64Decode(encoded)).toLowerCase();
        if(Math.mod(hex.length(),64)!=0) throw new CaptureException('EVIDENCE_RECEIPT_INVALID');
        for(Integer offset=0;offset<hex.length();offset+=64) keys.add(hex.substring(offset,offset+64));
        return keys;
    }
    private static Metadata_Evidence_Generation__c generation(Id id) {
        return [SELECT Id,Generation_Key__c,Status__c,Org_Id__c,Schema_Version__c,Rule_Version__c,Payload_Retired_At__c FROM Metadata_Evidence_Generation__c WHERE Id=:id];
    }
    private static Metadata_Evidence_Control__c lockControl(Id id) {
        return [SELECT Id,Org_Id__c,Scope_Version__c,Current_Generation__c,Previous_Generation__c,Active_Run__c,Fence__c,
            Enabled__c,Paused__c,Reserved_KB__c,Storage_Reserve_KB__c,Policy_Version__c,Policy__c,
            Heartbeat_Timeout_Seconds__c,Queue_Timeout_Seconds__c,Refresh_Storage_Enabled__c,Refresh_Preparation__c FROM Metadata_Evidence_Control__c WHERE Id=:id FOR UPDATE];
    }
    private static State state(Metadata_Evidence_Run__c evidenceRun) {
        try { return (State)JSON.deserialize(evidenceRun.Continuation__c,State.class); }
        catch(JSONException malformed) { throw new CaptureException('EVIDENCE_VERIFICATION_RECEIPTS_INVALID'); }
    }
    private static String serialized(State current) {
        if(current.verified==null) throw new CaptureException('EVIDENCE_VERIFICATION_RECEIPTS_INVALID');
        String value=JSON.serialize(current);
        if(value.length()>MAX_CONTINUATION_CHARACTERS
            ||value.length()-current.verified.length()>MAX_CONTINUATION_METADATA_CHARACTERS)
            throw new CaptureException('EVIDENCE_RECEIPT_BUDGET');
        return value;
    }
    private static String nonce() { return EncodingUtil.convertToHex(Crypto.generateAesKey(256)).toLowerCase(); }
    private static Boolean sameJob(String stored,String callback) {
        return MetadataEvidenceModel.sameAsyncJob(stored,callback);
    }
    private static void requireEnabled(Metadata_Evidence_Control__c control) {
        if(control.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())||control.Scope_Version__c!=MetadataEvidenceModel.VERSION||!control.Enabled__c||control.Paused__c
            ||control.Heartbeat_Timeout_Seconds__c==null||control.Heartbeat_Timeout_Seconds__c<=0
            ||control.Queue_Timeout_Seconds__c==null||control.Queue_Timeout_Seconds__c<=0) {
            throw new CaptureException('EVIDENCE_PAUSED_OR_UNCONFIGURED');
        }
    }
    private static void assertWorker(Metadata_Evidence_Run__c evidenceRun,String stage,String jobId) {
        if(MetadataEvidenceAuthorization.visibleControl()!=evidenceRun.Control__c) throw new CaptureException('EVIDENCE_SCOPE_REVOKED');
        if(evidenceRun.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())||evidenceRun.Requested_By__c!=UserInfo.getUserId()
            ||!sameJob(evidenceRun.Job_Id__c,jobId)||evidenceRun.Stage__c!=stage
            ||evidenceRun.Status__c=='Published'||evidenceRun.Status__c=='Incomplete') throw new CaptureException('EVIDENCE_STALE_WORKER');
    }
    private static void assertOwnership(Metadata_Evidence_Control__c control,Metadata_Evidence_Run__c evidenceRun) {
        requireEnabled(control);
        State snapshot=state(evidenceRun);
        if(snapshot.policyDigest!=null&&snapshot.policyDigest!=MetadataEvidenceModel.digest(control.Policy__c)) throw new CaptureException('EVIDENCE_POLICY_CHANGED');
        if(control.Active_Run__c!=evidenceRun.Id||control.Fence__c!=evidenceRun.Fence__c) throw new CaptureException('EVIDENCE_STALE_WORKER');
        if(expired(control,evidenceRun)) throw new CaptureException('EVIDENCE_LEASE_EXPIRED');
    }
    private static Boolean expired(Metadata_Evidence_Control__c control,Metadata_Evidence_Run__c evidenceRun) {
        Boolean waiting=evidenceRun.Status__c=='Queued'||(!String.isBlank(evidenceRun.Continuation__c)&&!sameJob(evidenceRun.Job_Id__c,state(evidenceRun).claimedJobId));
        Decimal seconds=waiting?control.Queue_Timeout_Seconds__c:control.Heartbeat_Timeout_Seconds__c;
        return seconds==null||evidenceRun.Heartbeat_At__c==null||evidenceRun.Heartbeat_At__c.addSeconds(seconds.intValue())<System.now();
    }
    private static Boolean capacity(Metadata_Evidence_Control__c control,Integer requestedRecords) {
        return MetadataRetentionService.canStoreEvidenceRecords(requestedRecords,control.Storage_Reserve_KB__c);
    }
    private static String statusFor(String stage) {
        if(stage=='ENUMERATE') return 'Collecting';
        if(stage=='NORMALIZE'||stage=='ANALYZE') return 'Normalizing';
        if(stage=='COMPACT'||stage=='INDEX') return 'Persisting';
        return 'Verifying';
    }
    private static void enqueue(Metadata_Evidence_Run__c evidenceRun) {
        evidenceRun.Job_Id__c=Database.executeBatch(new MetadataEvidenceBatch(evidenceRun.Id,evidenceRun.Stage__c),1);
        evidenceRun.Heartbeat_At__c=System.now();
        save(evidenceRun);
    }
    private static void endIncomplete(Metadata_Evidence_Control__c control,Metadata_Evidence_Run__c evidenceRun,String reason) {
        evidenceRun.Status__c='Incomplete'; evidenceRun.Failure_Code__c=reason; evidenceRun.Finished_At__c=System.now();
        save(evidenceRun);
        Metadata_Evidence_Generation__c generation=generation(evidenceRun.Generation__c);
        if(generation.Status__c=='Staging') { generation.Status__c='Incomplete'; save(generation); }
        control.Fence__c=(control.Fence__c==null?0:control.Fence__c)+1;
        control.Active_Run__c=null; control.Reserved_KB__c=0; save(control);
    }
    private static void save(SObject record) {
        Boolean prior=writing; writing=true;
        try { upsert record; } finally { writing=prior; }
    }
    private static void saveParts(List<Metadata_Evidence_Part__c> rows) {
        Boolean prior=writing; writing=true;
        try { upsert rows; } finally { writing=prior; }
    }
    public static Decimal reservedCapacityKb(Boolean lockRecord) {
        return storagePolicy(lockRecord).reservedKb;
    }
    public static MetadataRetentionService.CapacityPolicy storagePolicy(Boolean lockRecord) {
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Evidence_Control__c> rows=lockRecord
            ?[SELECT Reserved_KB__c,Storage_Reserve_KB__c,Storage_High_Water_KB__c,Refresh_Preparation__c FROM Metadata_Evidence_Control__c WHERE Org_Id__c=:orgId FOR UPDATE]
            :[SELECT Reserved_KB__c,Storage_Reserve_KB__c,Storage_High_Water_KB__c,Refresh_Preparation__c FROM Metadata_Evidence_Control__c WHERE Org_Id__c=:orgId];
        MetadataRetentionService.CapacityPolicy policy=new MetadataRetentionService.CapacityPolicy();
        if(!rows.isEmpty()) {
            policy.configured=true; policy.reserveKb=rows[0].Storage_Reserve_KB__c;
            policy.preparationActive=MetadataRefreshPreparation.active(MetadataRefreshPreparation.decode(rows[0].Refresh_Preparation__c));
            policy.reservedKb=rows[0].Reserved_KB__c==null?0:rows[0].Reserved_KB__c;
            policy.accountedKb=rows[0].Storage_High_Water_KB__c==null?0:rows[0].Storage_High_Water_KB__c;
        }
        return policy;
    }
    private static Boolean workerFailed(Metadata_Evidence_Run__c evidenceRun) {
        List<AsyncApexJob> jobs=[SELECT Status FROM AsyncApexJob WHERE Id=:evidenceRun.Job_Id__c];
        return !jobs.isEmpty()&&new Set<String>{'Failed','Aborted'}.contains(jobs[0].Status);
    }
    public static void expireUnhealthyRun() {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Control__c control=lockControl(MetadataEvidenceAuthorization.visibleControl());
        if(control.Active_Run__c==null) return;
        Metadata_Evidence_Run__c active=run(control.Active_Run__c);
        if(expired(control,active)||workerFailed(active)) endIncomplete(control,active,'EVIDENCE_WORKER_TERMINATED_OR_EXPIRED');
    }
    public static void retain(Id generationId,String parentKind,Id parentId) {
        MetadataEvidenceAuthorization.requireViewer();
        Metadata_Evidence_Control__c control=lockControl(MetadataEvidenceAuthorization.visibleControl());
        Metadata_Evidence_Generation__c generation=generation(generationId);
        if(generation.Org_Id__c!=control.Org_Id__c||generation.Status__c!='Published'||generation.Payload_Retired_At__c!=null) throw new CaptureException('EVIDENCE_REFERENCE_UNAVAILABLE');
        Map<String,String> parents=new Map<String,String>{'ImpactAssessment'=>'Impact_Assessment__c',
            'OptimizationFinding'=>'Optimization_Finding__c','Documentation'=>'Documentation_Request__c'};
        if(!parents.containsKey(parentKind)||parentId==null) throw new CaptureException('EVIDENCE_REFERENCE_INVALID');
        List<SObject> parent=Database.query('SELECT Id FROM '+parents.get(parentKind)+' WHERE Id=:parentId WITH USER_MODE');
        if(parent.size()!=1) throw new CaptureException('EVIDENCE_REFERENCE_RESTRICTED');
        String key=MetadataEvidenceModel.digest(JSON.serialize(new List<Object>{generationId,parentKind,parentId}));
        List<Metadata_Evidence_Reference__c> references=[SELECT Generation__c,Parent_Kind__c,Parent_Record_Id__c FROM Metadata_Evidence_Reference__c WHERE Reference_Key__c=:key];
        if(!references.isEmpty()) {
            if(references.size()!=1||references[0].Generation__c!=generationId||references[0].Parent_Kind__c!=parentKind
                ||references[0].Parent_Record_Id__c!=String.valueOf(parentId)) throw new CaptureException('EVIDENCE_REFERENCE_COLLISION');
            return;
        }
        if(!MetadataRetentionService.reserveRecords(1)) throw new CaptureException('EVIDENCE_STORAGE_BLOCKED');
        save(new Metadata_Evidence_Reference__c(Reference_Key__c=key,Org_Id__c=control.Org_Id__c,
            Generation__c=generationId,Parent_Kind__c=parentKind,Parent_Record_Id__c=parentId,Recorded_At__c=System.now()));
    }
}
