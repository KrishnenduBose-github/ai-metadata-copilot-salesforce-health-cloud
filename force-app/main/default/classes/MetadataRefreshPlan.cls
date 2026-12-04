public class MetadataRefreshPlan {
    public class PlanException extends Exception {}
    private Map<String,Object> baseline;
    private Integer position=0;
    private Integer excluded=0;
    private Map<String,Integer> counts=new Map<String,Integer>();
    private Set<String> sources=new Set<String>();
    private Set<String> identities=new Set<String>();
    private Set<String> owners=new Set<String>();
    private List<String> definitions=new List<String>();
    private Map<String,List<Integer>> receipts=new Map<String,List<Integer>>();
    private List<Integer> ownerReceipts=new List<Integer>();
    private List<Integer> verification=new List<Integer>();
    private Map<String,Map<String,Integer>> work=new Map<String,Map<String,Integer>>();
    private Map<String,Map<String,Integer>> items=new Map<String,Map<String,Integer>>();
    private Map<String,Map<String,Integer>> names=new Map<String,Map<String,Integer>>();
    private Map<String,Map<String,Integer>> incoming=new Map<String,Map<String,Integer>>();
    public Integer offset() { return position; }
    public Boolean complete() { return baseline!=null&&position==number(baseline.get('sourceCount')); }
    public void append(Map<String,Object> report) {
        require(report.get('model')=='packed-staging-proposal-v1'&&number(report.get('dml'))==0,'PLANNER_MODEL');
        if(baseline==null) {
            baseline=new Map<String,Object>(report); baseline.remove('metrics');
            require(number(baseline.get('sourceCount'))>=0&&number(baseline.get('sourceCount'))<=512,'PLANNER_SCOPE_LIMIT');
            require(new Set<Integer>{0,2}.contains(number(baseline.get('expectedExceptions'))),'PLANNER_EXCEPTIONS');
            for(Object raw:asList(report.get('owners'))) {
                Map<String,Object> owner=asMap(raw); String key=digest(owner.get('key'));
                require(owners.add(key)&&identities.add(key),'PLANNER_DUPLICATE_OWNER');
                ownerReceipts.add(number(owner.get('receiptLength'))+320);
                put(items,key,'identity:'+key,number(owner.get('identityLength'))); addNames(asList(owner.get('names')));
            }
        }
        for(String key:new List<String>{'inventoryRoot','catalogRoot','policyDigest','controlPolicyDigest'})
            require(digest(report.get(key))==digest(baseline.get(key)),'PLANNER_SOURCE_CHANGED');
        for(String key:new List<String>{'sourceCount','expectedExceptions','identityVersion','counts','owners'})
            require(windowValue(key,report.get(key))==windowValue(key,baseline.get(key)),'PLANNER_CATALOG_CHANGED');
        List<Object> metrics=asList(report.get('metrics'));
        require(metrics.size()>0||complete(),'PLANNER_NO_PROGRESS');
        for(Object raw:metrics) {
            Map<String,Object> source=asMap(raw); String kind=(String)source.get('kind');
            require(number(source.get('position'))==position&&position<number(baseline.get('sourceCount')),'PLANNER_RANGE');
            require(new Set<String>{'ApexClass','Flow','CustomField'}.contains(kind),'PLANNER_KIND');
            String key=digest(source.get('source')); require(sources.add(key),'PLANNER_DUPLICATE_SOURCE');
            definitions.add(key+':'+digest(source.get('definitionDigest')));
            Integer ordinal=counts.containsKey(kind)?counts.get(kind):0; counts.put(kind,ordinal+1);
            if(!receipts.containsKey(kind)) receipts.put(kind,new List<Integer>());
            receipts.get(kind).add(number(source.get('receiptLength'))+64);
            verification.add(number(source.get('verificationLength'))); position++;
            if(source.get('excluded')==true) {
                require(source.get('identity')==null,'PLANNER_EXCLUDED_IDENTITY'); excluded++; continue;
            }
            String identity=digest(source.get('identity')),groupKey=digest(source.get('group'));
            require(identities.add(identity),'PLANNER_IDENTITY_COLLISION');
            require(kind=='CustomField'?owners.contains(groupKey):groupKey==identity,'PLANNER_ORPHAN_GROUP');
            put(items,groupKey,'identity:'+identity,number(source.get('identityLength'))); addNames(asList(source.get('names')));
            String stream=kind+':'+(ordinal/8);
            for(Object entry:asList(source.get('observations'))) {
                Map<String,Object> observation=asMap(entry); String observationKey=digest(observation.get('key'));
                put(work,stream,observationKey,number(observation.get('workLength')));
                put(items,groupKey,'observation:'+observationKey,number(observation.get('finalLength')));
            }
            for(Object entry:asList(source.get('edges'))) {
                Map<String,Object> edge=asMap(entry);
                require(new Set<String>{'Structural','TextMatch','Inferred','Ambiguous'}.contains((String)edge.get('confidence')),'PLANNER_EDGE');
                put(incoming,bucket(edge.get('bucket')),digest(edge.get('key')),number(edge.get('length')));
            }
        }
    }
    public Map<String,Object> finish() {
        require(complete()&&excluded==number(baseline.get('expectedExceptions'))&&identities.size()<=612,'PLANNER_INCOMPLETE');
        Map<String,Object> expected=asMap(baseline.get('counts'));
        Integer sourceRows=0;
        for(String kind:new List<String>{'ApexClass','Flow','CustomField'}) {
            require((counts.containsKey(kind)?counts.get(kind):0)==number(expected.get(kind)),'PLANNER_KIND_COUNT');
            if(receipts.containsKey(kind)) sourceRows+=pages(receipts.get(kind),8);
        }
        Set<String> buckets=new Set<String>(names.keySet()); buckets.addAll(incoming.keySet());
        for(String key:buckets) require((names.containsKey(key)?names.get(key).size():0)+(incoming.containsKey(key)?incoming.get(key).size():0)<=4000,'PLANNER_INDEX_BUDGET');
        Map<String,Integer> rows=new Map<String,Integer>{'sourceReceipts'=>sourceRows,'ownerReceipts'=>pages(ownerReceipts,8),
            'observationWork'=>packed(work),'finalItems'=>packed(items),'nameIndexes'=>packed(names),'incomingIndexes'=>packed(incoming),
            'coverage'=>1+excluded,'sourceVerification'=>pages(verification,2147483647),'verificationAndPolicyAllowance'=>4,'runAndGeneration'=>2};
        Integer total=20; for(Integer count:rows.values()) total+=count;
        Integer verified=rows.get('finalItems')+rows.get('nameIndexes')+rows.get('incomingIndexes')+rows.get('coverage')+rows.get('sourceVerification')+4+20;
        Integer characters=4096+4*((verified*64+2)/3);
        definitions.sort();
        return new Map<String,Object>{'status'=>'COMPLETE_READ_ONLY_PLAN','model'=>'packed-staging-proposal-v2',
            'identityVersion'=>baseline.get('identityVersion'),'sourceCount'=>position,'counts'=>expected,'identities'=>identities.size(),
            'inventoryRoot'=>baseline.get('inventoryRoot'),'catalogRoot'=>baseline.get('catalogRoot'),'definitionRoot'=>MetadataEvidenceModel.digest(JSON.serialize(definitions)),
            'policyDigest'=>baseline.get('policyDigest'),'controlPolicyDigest'=>baseline.get('controlPolicyDigest'),'rows'=>rows,'extraRows'=>20,
            'admittedRows'=>total,'estimatedKB'=>total*2,'rowCap'=>400,'verificationReceiptFormat'=>'sha256-pairs-base64-v1',
            'verifiedPartAllowance'=>verified,'stateCharacters'=>characters,'fitsStateBudget'=>characters<=30000,
            'fitsCandidateBudget'=>total<=400&&characters<=30000,'readyForActivation'=>false};
    }
    private void addNames(List<Object> entries) {
        for(Object raw:entries) { Map<String,Object> name=asMap(raw); put(names,bucket(name.get('bucket')),digest(name.get('key')),number(name.get('length'))); }
    }
    private static void put(Map<String,Map<String,Integer>> groups,String groupKey,String key,Integer length) {
        require(length>0&&length+2<=60000,'PLANNER_ENTRY_SIZE');
        if(!groups.containsKey(groupKey)) groups.put(groupKey,new Map<String,Integer>());
        require(!groups.get(groupKey).containsKey(key),'PLANNER_DUPLICATE_ENTRY'); groups.get(groupKey).put(key,length);
    }
    private static Integer packed(Map<String,Map<String,Integer>> groups) {
        Integer total=0;
        for(Map<String,Integer> entries:groups.values()) {
            List<String> keys=new List<String>(entries.keySet()); keys.sort(); List<Integer> lengths=new List<Integer>();
            for(String key:keys) lengths.add(entries.get(key)); total+=pages(lengths,2147483647);
        }
        return total;
    }
    @TestVisible private static Integer pages(List<Integer> lengths,Integer maximumEntries) {
        Integer rows=0,characters=2,entries=0;
        for(Integer length:lengths) {
            require(length>0&&length+2<=60000,'PLANNER_ENTRY_SIZE');
            if(entries>0&&(entries>=maximumEntries||characters+1+length>60000)) { rows++; characters=2; entries=0; }
            characters+=length+(entries>0?1:0); entries++;
        }
        return rows+(entries>0?1:0);
    }
    private static String canonical(Object value) { return MetadataEvidenceModel.canonicalJson(JSON.deserializeUntyped(JSON.serialize(value))); }
    private static String windowValue(String key,Object value) {
        if(key!='owners') return canonical(value);
        Map<String,Object> byKey=new Map<String,Object>();
        for(Object raw:asList(value)) {
            String owner=digest(asMap(raw).get('key')); require(!byKey.containsKey(owner),'PLANNER_DUPLICATE_OWNER'); byKey.put(owner,raw);
        }
        return canonical(byKey);
    }
    private static String digest(Object value) { String key=(String)value; require(key!=null&&Pattern.matches('[a-f0-9]{64}',key),'PLANNER_DIGEST'); return key; }
    private static String bucket(Object value) { String key=(String)value; require(key!=null&&Pattern.matches('[a-f0-9]',key),'PLANNER_BUCKET'); return key; }
    private static Integer number(Object value) { require(value!=null,'PLANNER_NUMBER'); return Integer.valueOf(String.valueOf(value)); }
    private static Map<String,Object> asMap(Object value) { return (Map<String,Object>)value; }
    private static List<Object> asList(Object value) { return (List<Object>)value; }
    private static void require(Boolean condition,String reason) { if(!condition) throw new PlanException(reason); }
}
