public without sharing class MetadataEvidenceStaging {
    public static final String VERSION='packed-work-v1';
    public static final String RULE_VERSION='evidence-v2-packed-work-v1';
    public static final Integer PAGE_SIZE=8;
    public class StagingException extends Exception {}
    public class Receipt {
        public Metadata_Evidence_Part__c page;
        public Map<String,Object> value;
        public String kind;
        public MetadataEvidenceModel.Identity identity() {
            return value.get('identity')==null?null:(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(value.get('identity')),MetadataEvidenceModel.Identity.class);
        }
        public String sourceId() {
            Map<String,Object> summary=(Map<String,Object>)value.get('summary');
            if(summary==null||summary.get('Id')==null) throw new StagingException('EVIDENCE_SOURCE_RECEIPT_MISSING');
            return String.valueOf((Id)(String)summary.get('Id'));
        }
        public String groupKey() {
            MetadataEvidenceModel.Identity item=identity();
            if(item==null) return null;
            if(item.kind=='CustomField'&&String.isBlank(item.ownerKey)) throw new StagingException('EVIDENCE_FIELD_OWNER_UNRESOLVED');
            return item.kind=='CustomField'?item.ownerKey:item.key;
        }
    }
    private Id generationId;
    private String generationKey;
    private Integer maximum;
    private List<Metadata_Evidence_Part__c> loadedPages;
    private Map<Id,List<Object>> decoded=new Map<Id,List<Object>>();
    public Map<Id,String> expectedDigests=new Map<Id,String>();
    public MetadataEvidenceStaging(Id generationId,Integer maximum) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Id visible=MetadataEvidenceAuthorization.visibleControl();
        Metadata_Evidence_Generation__c generation=[SELECT Id,Generation_Key__c,Org_Id__c,Run__r.Control__c,Status__c FROM Metadata_Evidence_Generation__c WHERE Id=:generationId];
        if(generation.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())||generation.Run__r.Control__c!=visible||generation.Status__c!='Staging')
            throw new MetadataEvidenceAuthorization.AccessException('EVIDENCE_STAGING_RESTRICTED');
        this.generationId=generationId; this.generationKey=generation.Generation_Key__c; this.maximum=maximum;
    }
    private List<Metadata_Evidence_Part__c> loadPages() {
        if(loadedPages==null) {
            loadedPages=[SELECT Id,Part_Key__c,Source_Key__c,Metadata_Kind__c,Sequence__c,Entry_Count__c,Payload__c,Payload_Digest__c
                FROM Metadata_Evidence_Part__c WHERE Generation__c=:generationId AND Part_Kind__c='Work' AND Sequence__c=0 ORDER BY Part_Key__c LIMIT 2001];
            if(loadedPages.size()>maximum) throw new StagingException('EVIDENCE_WORK_BUDGET');
        }
        return loadedPages;
    }
    public List<Metadata_Evidence_Part__c> pages() {
        List<Metadata_Evidence_Part__c> result=new List<Metadata_Evidence_Part__c>();
        for(Metadata_Evidence_Part__c row:loadPages()) if(row.Sequence__c==0) result.add(row);
        return result;
    }
    public List<Object> entries(Metadata_Evidence_Part__c page) {
        if(!decoded.containsKey(page.Id)) {
            List<Object> values=MetadataEvidencePacking.unpack(page.Payload__c,page.Payload_Digest__c);
            if(values.isEmpty()||values.size()>PAGE_SIZE||values.size()!=page.Entry_Count__c) throw new StagingException('EVIDENCE_RECEIPT_PAGE_INVALID');
            decoded.put(page.Id,values);
        }
        return decoded.get(page.Id);
    }
    public List<Receipt> receipts() {
        List<Receipt> result=new List<Receipt>(); Set<String> sources=new Set<String>();
        for(Metadata_Evidence_Part__c page:pages()) for(Object raw:entries(page)) {
            Receipt receipt=new Receipt(); receipt.page=page; receipt.kind=page.Metadata_Kind__c;
            receipt.value=(Map<String,Object>)raw;
            if(receipt.kind!='Object'&&!sources.add(receipt.sourceId())) throw new StagingException('EVIDENCE_DUPLICATE_SOURCE');
            result.add(receipt);
        }
        return result;
    }
    public List<MetadataEvidenceModel.Identity> catalog() {
        List<MetadataEvidenceModel.Identity> result=new List<MetadataEvidenceModel.Identity>(); Set<String> keys=new Set<String>();
        Map<String,MetadataEvidenceModel.Identity> members=new Map<String,MetadataEvidenceModel.Identity>();
        for(Receipt receipt:receipts()) {
            MetadataEvidenceModel.Identity item=receipt.identity();
            if(receipt.value.get('ownerException')!=null) {
                if(item!=null) throw new StagingException('EVIDENCE_EXCEPTION_RECEIPT_INVALID');
                continue;
            }
            if(item==null||item.kind!=receipt.kind||item.orgId!=String.valueOf(UserInfo.getOrganizationId())
                ||item.key!=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonical(item))||!keys.add(item.key))
                throw new StagingException('EVIDENCE_IDENTITY_COLLISION');
            result.add(item); members.put(item.key,item);
        }
        for(MetadataEvidenceModel.Identity item:result) if(item.kind=='CustomField') {
            MetadataEvidenceModel.Identity owner=members.get(item.ownerKey);
            if(owner==null||owner.kind!='Object'||!item.qualifiedName.startsWith(owner.qualifiedName+'.')) throw new StagingException('EVIDENCE_FIELD_OWNER_UNRESOLVED');
        }
        return result;
    }
    public Metadata_Evidence_Part__c replacePage(Metadata_Evidence_Part__c page,List<Object> values) {
        if(page.Id!=null&&!expectedDigests.containsKey(page.Id)) expectedDigests.put(page.Id,page.Payload_Digest__c);
        return encodeReceiptPage(page,values);
    }
    // Pure codec: changes only the supplied in-memory row, never Salesforce data.
    public static Metadata_Evidence_Part__c encodeReceiptPage(Metadata_Evidence_Part__c page,List<Object> values) {
        if(values.isEmpty()||values.size()>PAGE_SIZE) throw new StagingException('EVIDENCE_RECEIPT_PAGE_INVALID');
        List<String> payloads=MetadataEvidencePacking.pack(values);
        if(payloads.size()!=1) throw new StagingException('EVIDENCE_RECEIPT_PAGE_TOO_LARGE');
        page.Payload__c=payloads[0]; page.Payload_Digest__c=MetadataEvidenceModel.digest(page.Payload__c); page.Entry_Count__c=values.size();
        return page;
    }
    public List<Metadata_Evidence_Part__c> append(String kind,List<Object> summaries) {
        List<Metadata_Evidence_Part__c> kindPages=new List<Metadata_Evidence_Part__c>();
        Set<String> existing=new Set<String>();
        for(Receipt receipt:receipts()) if(receipt.kind!='Object') existing.add(receipt.sourceId());
        for(Metadata_Evidence_Part__c page:pages()) if(page.Metadata_Kind__c==kind) kindPages.add(page);
        Map<String,Metadata_Evidence_Part__c> bySourceKey=new Map<String,Metadata_Evidence_Part__c>();
        for(Metadata_Evidence_Part__c page:kindPages) bySourceKey.put(page.Source_Key__c,page);
        Integer count=0; for(Metadata_Evidence_Part__c page:kindPages) count+=entries(page).size();
        List<Metadata_Evidence_Part__c> changed=new List<Metadata_Evidence_Part__c>();
        List<Object> buffer; Metadata_Evidence_Part__c current;
        for(Object raw:summaries) {
            Map<String,Object> summary=(Map<String,Object>)raw;
            if(!existing.add(String.valueOf((Id)(String)summary.get('Id')))) throw new StagingException('EVIDENCE_DUPLICATE_SOURCE');
            Integer ordinal=count/PAGE_SIZE;
            String key='receipts:'+kind+':'+ordinal;
            if(current==null||current.Source_Key__c!=key) {
                if(current!=null) changed.add(replacePage(current,buffer));
                current=bySourceKey.get(key);
                if(current==null) {
                    buffer=new List<Object>(); current=new Metadata_Evidence_Part__c(Generation__c=generationId,Org_Id__c=UserInfo.getOrganizationId(),
                        Part_Kind__c='Work',Source_Key__c=key,Metadata_Kind__c=kind,Sequence__c=0,
                        Part_Key__c=MetadataEvidenceModel.digest(JSON.serialize(new List<Object>{generationKey,'Work',key,null,0})));
                } else buffer=new List<Object>(entries(current));
            }
            buffer.add(new Map<String,Object>{'summary'=>summary,'phase'=>'enumerated','kind'=>kind,'type'=>'sourceReceipt'}); count++;
        }
        if(current!=null) changed.add(replacePage(current,buffer));
        return changed;
    }
    public List<Metadata_Evidence_Part__c> mergeOwners(Map<String,MetadataEvidenceModel.Identity> additions,List<MetadataEvidenceCoverage.Pin> exclusions) {
        List<String> refs=new List<String>(); Set<String> uniqueRefs=new Set<String>();
        if(!exclusions.isEmpty()) MetadataEvidenceCoverage.validate(exclusions);
        Set<String> excludedIds=new Set<String>(); for(MetadataEvidenceCoverage.Pin pin:exclusions) excludedIds.add(String.valueOf((Id)pin.sourceId));
        Map<String,Metadata_Evidence_Part__c> ownerPages=new Map<String,Metadata_Evidence_Part__c>();
        Map<String,Receipt> captured=new Map<String,Receipt>();
        for(Receipt receipt:receipts()) {
            if(receipt.kind=='CustomField') {
                if(excludedIds.contains(receipt.sourceId())) continue;
                String raw=(String)((Map<String,Object>)receipt.value.get('summary')).get('TableEnumOrId');
                uniqueRefs.add(raw.startsWith('01I')?raw.substring(0,15):raw);
            } else if(receipt.kind=='Object') {
                MetadataEvidenceModel.Identity item=receipt.identity(); captured.put(item.key,receipt);
                ownerPages.put(receipt.page.Source_Key__c,receipt.page);
            }
        }
        refs.addAll(uniqueRefs); refs.sort();
        Map<String,List<Object>> buffers=new Map<String,List<Object>>();
        Map<String,Metadata_Evidence_Part__c> changed=new Map<String,Metadata_Evidence_Part__c>();
        Set<String> incomingKeys=new Set<String>();
        for(String ref:additions.keySet()) {
            MetadataEvidenceModel.Identity item=additions.get(ref);
            if(!incomingKeys.add(item.key)) throw new StagingException('EVIDENCE_IDENTITY_COLLISION');
            if(captured.containsKey(item.key)) {
                if(MetadataEvidenceModel.captured(captured.get(item.key).identity())!=MetadataEvidenceModel.captured(item)) throw new StagingException('EVIDENCE_IDENTITY_COLLISION');
                continue;
            }
            Integer position=refs.indexOf(ref);
            if(position<0) throw new StagingException('EVIDENCE_OWNER_RECEIPT_MISSING');
            String key='owners:'+position/PAGE_SIZE;
            Metadata_Evidence_Part__c page=changed.get(key);
            if(page==null) {
                page=ownerPages.get(key);
                if(page==null) {
                    page=new Metadata_Evidence_Part__c(Generation__c=generationId,Org_Id__c=UserInfo.getOrganizationId(),Part_Kind__c='Work',
                        Source_Key__c=key,Metadata_Kind__c='Object',Sequence__c=0,
                        Part_Key__c=MetadataEvidenceModel.digest(JSON.serialize(new List<Object>{generationKey,'Work',key,null,0})));
                    buffers.put(key,new List<Object>());
                } else buffers.put(key,new List<Object>(entries(page)));
                changed.put(key,page);
            }
            buffers.get(key).add(new Map<String,Object>{'identity'=>item,'ref'=>ref,'phase'=>'owner','type'=>'ownerReceipt','group'=>item.key});
        }
        List<Metadata_Evidence_Part__c> result=new List<Metadata_Evidence_Part__c>();
        for(String key:changed.keySet()) result.add(replacePage(changed.get(key),buffers.get(key)));
        return result;
    }
    public List<Object> groupEntries(String groupKey) {
        Map<String,Object> entries=new Map<String,Object>();
        Set<String> streams=new Set<String>();
        for(Receipt receipt:receipts()) {
            MetadataEvidenceModel.Identity item=receipt.identity();
            if(item!=null&&receipt.groupKey()==groupKey) {
                streams.add(receipt.page.Source_Key__c);
                String key='identity:'+item.key;
                if(entries.containsKey(key)) throw new StagingException('EVIDENCE_COMPACTION_DUPLICATE');
                entries.put(key,new Map<String,Object>{'type'=>'identity','identity'=>item,'group'=>groupKey});
            }
        }
        List<Metadata_Evidence_Part__c> observations=[SELECT Source_Key__c,Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:generationId AND Part_Kind__c='Work' AND Sequence__c>0 AND Source_Key__c IN :streams ORDER BY Part_Key__c LIMIT 2001];
        if(observations.size()>maximum) throw new StagingException('EVIDENCE_WORK_BUDGET');
        for(Metadata_Evidence_Part__c row:observations) for(Object raw:MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)) {
            Map<String,Object> entry=(Map<String,Object>)raw;
            String entryGroup=(String)entry.get('group');
            if(entryGroup==null) entryGroup=row.Source_Key__c;
            if(entryGroup!=groupKey) continue;
            Map<String,Object> observation=(Map<String,Object>)entry.get('observation');
            String key='observation:'+(String)observation.get('key');
            if(entries.containsKey(key)) throw new StagingException('EVIDENCE_COMPACTION_DUPLICATE');
            entries.put(key,new Map<String,Object>{'type'=>'observation','observation'=>observation});
        }
        List<String> keys=new List<String>(entries.keySet()); keys.sort(); List<Object> result=new List<Object>();
        for(String key:keys) result.add(entries.get(key)); return result;
    }
    public Integer verifyObservationWork() {
        Map<String,Receipt> sources=new Map<String,Receipt>(); Set<String> seen=new Set<String>();
        Set<String> members=new Set<String>(); for(MetadataEvidenceModel.Identity item:catalog()) members.add(item.key);
        for(Receipt receipt:receipts()) if(receipt.kind!='Object'&&receipt.identity()!=null) sources.put(receipt.identity().key,receipt);
        List<Metadata_Evidence_Part__c> observations=[SELECT Source_Key__c,Payload__c,Payload_Digest__c,Entry_Count__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:generationId AND Part_Kind__c='Work' AND Sequence__c>0 ORDER BY Part_Key__c LIMIT 2001];
        if(observations.size()>maximum) throw new StagingException('EVIDENCE_WORK_BUDGET');
        for(Metadata_Evidence_Part__c row:observations) {
            List<Object> values=MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c);
            if(values.size()!=row.Entry_Count__c) throw new StagingException('EVIDENCE_READBACK_MISMATCH');
            for(Object raw:values) {
                Map<String,Object> entry=(Map<String,Object>)raw;
                MetadataEvidenceModel.Observation observation=(MetadataEvidenceModel.Observation)JSON.deserialize(JSON.serialize(entry.get('observation')),MetadataEvidenceModel.Observation.class);
                Receipt source=observation==null?null:sources.get(observation.sourceKey);
                String entryGroup=(String)entry.get('group'); if(entryGroup==null) entryGroup=row.Source_Key__c;
                if(source==null||row.Source_Key__c!=source.page.Source_Key__c||entryGroup!=source.groupKey()||!seen.add(observation.key))
                    throw new StagingException('EVIDENCE_ORPHAN_OBSERVATION');
                if(observation.candidates.isEmpty()) throw new StagingException('EVIDENCE_ORPHAN_OBSERVATION');
                for(String target:observation.candidates) if(!members.contains(target)) throw new StagingException('EVIDENCE_ORPHAN_OBSERVATION');
            }
            if(Limits.getHeapSize()>9000000) throw new StagingException('EVIDENCE_COMPACTION_BUDGET');
        }
        return seen.size();
    }
    public List<Object> verificationEntries() {
        Map<String,Object> bySource=new Map<String,Object>();
        for(Receipt receipt:receipts()) if(receipt.kind!='Object') {
            String source=MetadataEvidenceModel.digest(receipt.kind+':'+receipt.sourceId());
            bySource.put(source,new Map<String,Object>{'source'=>source,'kind'=>receipt.kind,
                'summaryDigest'=>MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(receipt.value.get('summary'))),
                'definitionDigest'=>receipt.value.get('fingerprint'),'identity'=>receipt.identity()==null?null:receipt.identity().key,
                'excluded'=>receipt.value.get('ownerException')!=null});
        }
        List<String> keys=new List<String>(bySource.keySet()); keys.sort(); List<Object> result=new List<Object>();
        for(String key:keys) result.add(bySource.get(key)); return result;
    }
    public String inventoryRoot() {
        List<String> leaves=new List<String>();
        for(Object raw:verificationEntries()) {
            Map<String,Object> entry=(Map<String,Object>)raw; leaves.add((String)entry.get('source')+':'+(String)entry.get('summaryDigest'));
        }
        leaves.sort(); return MetadataEvidenceModel.digest(JSON.serialize(leaves));
    }
    public String definitionRoot() {
        List<String> leaves=new List<String>();
        for(Object raw:verificationEntries()) {
            Map<String,Object> entry=(Map<String,Object>)raw;
            if(entry.get('definitionDigest')==null) throw new StagingException('EVIDENCE_SOURCE_NOT_REVALIDATED');
            leaves.add((String)entry.get('source')+':'+(String)entry.get('definitionDigest'));
        }
        leaves.sort(); return MetadataEvidenceModel.digest(JSON.serialize(leaves));
    }
}
