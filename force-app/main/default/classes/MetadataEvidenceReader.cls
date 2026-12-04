public without sharing class MetadataEvidenceReader {
    public static void invalidate() { pinned=null; pinnedUser=null; }
    private static Context pinned;
    private static Id pinnedUser;
    public class ReadException extends Exception {}
    public class Hit {
        @AuraEnabled public String key;
        @AuraEnabled public MetadataEvidenceModel.Identity source;
        @AuraEnabled public MetadataEvidenceModel.Identity target;
        @AuraEnabled public String confidence;
        @AuraEnabled public String rule;
        @AuraEnabled public String location;
    }
    public class Result {
        @AuraEnabled public String status;
        @AuraEnabled public String message;
        @AuraEnabled public Id generationId;
        @AuraEnabled public String generationKey;
        @AuraEnabled public Boolean paused;
        @AuraEnabled public Datetime lastVerified;
        @AuraEnabled public String coverage='Unknown';
        @AuraEnabled public String nextCursor;
        @AuraEnabled public Boolean pageComplete=false;
        @AuraEnabled public List<Hit> rows=new List<Hit>();
        @AuraEnabled public List<String> candidates=new List<String>();
        @AuraEnabled public Map<String,Integer> sourceTypeCounts=new Map<String,Integer>();
        @AuraEnabled public Map<String,Integer> usageTypeCounts=new Map<String,Integer>();
    }
    public class Context {
        public Metadata_Evidence_Generation__c generation;
        public Boolean paused;
        public String cursorKey;
        public Map<String,MetadataEvidenceModel.Identity> catalog=new Map<String,MetadataEvidenceModel.Identity>();
        public Map<String,List<String>> aliases=new Map<String,List<String>>();
        public Map<String,String> groups=new Map<String,String>();
        public Boolean hasOwnerExceptions=false;
    }
    public static MetadataTargetPage targets(String kind,String objectApiName,String queryText,Id expectedGenerationId,String cursor,Integer pageSize) {
        MetadataTargetPage page=new MetadataTargetPage();
        try {
            Id visible=MetadataEvidenceAuthorization.visibleControl();
            Metadata_Evidence_Control__c control=[SELECT Current_Generation__c,Paused__c FROM Metadata_Evidence_Control__c WHERE Id=:visible];
            page.paused=control.Paused__c;
            String query=String.isBlank(queryText)?'':queryText.trim().toLowerCase();
            Integer size = pageSize == null ? 20 : pageSize;
            if((kind!='Object'&&kind!='CustomField')||(queryText!=null&&queryText.length()>80)||size<1||size>50
                ||(kind=='CustomField'&&String.isBlank(objectApiName))||(cursor!=null&&expectedGenerationId==null)) {
                page.status='InvalidRequest'; page.message='Choose an object or field and a valid catalog page.'; return page;
            }
            if(control.Current_Generation__c==null) {
                page.status='Unavailable'; page.message='Verified catalog unavailable. Review evidence diagnostics with a metadata administrator.'; return page;
            }
            if(expectedGenerationId!=null&&expectedGenerationId!=control.Current_Generation__c) {
                page.status='GenerationChanged'; page.message='The verified catalog changed. Choose your metadata again.'; return page;
            }
            Context scope=context();
            if(scope.generation.Id!=control.Current_Generation__c) {
                page.status='GenerationChanged'; page.message='The verified catalog changed. Choose your metadata again.'; return page;
            }
            String ownerKey;
            if(kind=='CustomField') {
                List<String> owners=resolve(scope,'Object',objectApiName);
                if(owners.size()!=1) { page.status='InvalidRequest'; page.message='Choose an available object first.'; return page; }
                ownerKey=owners[0];
            }
            Map<String,MetadataEvidenceModel.Identity> ordered=new Map<String,MetadataEvidenceModel.Identity>();
            Map<String,String> labels=new Map<String,String>();
            Map<String,Schema.SObjectType> objectTypes=kind=='Object'?Schema.getGlobalDescribe():null;
            for(MetadataEvidenceModel.Identity item:scope.catalog.values()) {
                if(item.kind!=kind||(kind=='CustomField'&&item.ownerKey!=ownerKey)) continue;
                if(!MetadataEvidenceAuthorization.canInspect(item)) continue;
                String label=kind=='Object'?objectTypes.get(item.qualifiedName).getDescribe().getLabel():item.label;
                if(!item.qualifiedName.toLowerCase().contains(query)&&(label==null||!label.toLowerCase().contains(query))) continue;
                labels.put(item.key,String.isBlank(label)?item.qualifiedName:label);
                ordered.put(item.qualifiedName.toLowerCase()+':'+item.key,item);
            }
            List<String> keys=new List<String>(ordered.keySet()); keys.sort();
            // Visible membership binds pagination to current authorization without exposing hidden totals.
            String queryKey=MetadataEvidenceModel.digest(JSON.serialize(new List<Object>{'target-catalog-v1',UserInfo.getOrganizationId(),
                UserInfo.getUserId(),kind,objectApiName==null?null:objectApiName.toLowerCase(),query,keys}));
            Integer start=decodeCursor(scope,cursor,queryKey);
            if(start>keys.size()) throw new ReadException('EVIDENCE_CURSOR_INVALID');
            for(Integer index=start;index<Math.min(start+size,keys.size());index++) {
                MetadataEvidenceModel.Identity item=ordered.get(keys[index]);
                MetadataTargetOption option=new MetadataTargetOption(); option.key=item.key; option.kind=item.kind;
                option.label=labels.get(item.key); option.qualifiedName=item.qualifiedName;
                option.ownerName=item.kind=='CustomField'?scope.catalog.get(ownerKey).qualifiedName:null;
                page.options.add(option);
            }
            if(start+size<keys.size()) page.nextCursor=encodeCursor(scope,queryKey,start+size);
            page.status='Available'; page.generationId=scope.generation.Id; page.lastVerified=scope.generation.Verified_At__c;
            page.message=(page.paused?'Paused: showing the last compatible verified catalog. ':'')+'Catalog membership is not evidence of usage; relevant coverage remains unknown.';
            if(scope.hasOwnerExceptions) page.message+=MetadataEvidenceCoverage.note();
        } catch(MetadataEvidenceAuthorization.AccessException denied) {
            page=new MetadataTargetPage(); page.status='Restricted'; page.message='Catalog access is restricted. Contact your metadata administrator.';
        } catch(ReadException invalid) {
            page.options.clear(); page.nextCursor=null;
            page.status='Unavailable'; page.message='The catalog is unavailable or the page expired. Choose metadata again or review diagnostics.';
        } catch(MetadataEvidencePacking.PackingException corrupt) {
            page=new MetadataTargetPage(); page.status='Unavailable'; page.message='The verified catalog failed integrity checks. Contact your metadata administrator.';
        }
        return page;
    }
    public static Context context() {
        return context(null);
    }
    public static Context context(String cursor) {
        Id visible=MetadataEvidenceAuthorization.visibleControl();
        Metadata_Evidence_Control__c control=[SELECT Org_Id__c,Current_Generation__c,Paused__c FROM Metadata_Evidence_Control__c WHERE Id=:visible];
        Id requested=control.Current_Generation__c;
        if(cursor!=null) {
            if(cursor.length()>2048||cursor.split('\\.').size()!=2) throw new ReadException('EVIDENCE_CURSOR_INVALID');
            try {
                List<Object> unsigned=(List<Object>)JSON.deserializeUntyped(EncodingUtil.base64Decode(cursor.split('\\.')[0]).toString());
                requested=(Id)((String)unsigned[0]);
            } catch(Exception invalid) { throw new ReadException('EVIDENCE_CURSOR_INVALID'); }
        }
        if(requested==null) throw new ReadException('EVIDENCE_UNAVAILABLE');
        if(pinned!=null&&pinnedUser==UserInfo.getUserId()&&(cursor==null||pinned.generation.Id==requested)) {
            pinned.paused=control.Paused__c; return pinned;
        }
        Context result=new Context();
        List<Metadata_Evidence_Generation__c> generations=[SELECT Id,Generation_Key__c,Status__c,Schema_Version__c,Rule_Version__c,Org_Id__c,Item_Count__c,Relationship_Count__c,
            Manifest_Digest__c,Part_Count__c,Verified_At__c,Payload_Retired_At__c,Run__r.Worker_Token__c FROM Metadata_Evidence_Generation__c WHERE Id=:requested];
        if(generations.size()!=1) throw new ReadException('EVIDENCE_UNAVAILABLE');
        result.generation=generations[0];
        if(result.generation.Payload_Retired_At__c!=null) throw new ReadException('EVIDENCE_HISTORY_RETIRED');
        if(result.generation.Status__c!='Published'||result.generation.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())
            ||result.generation.Schema_Version__c!=MetadataEvidenceModel.VERSION
            ||(result.generation.Rule_Version__c!=MetadataEvidenceModel.VERSION
                &&result.generation.Rule_Version__c!=MetadataEvidenceStaging.RULE_VERSION
                &&result.generation.Rule_Version__c!=MetadataEvidenceCapture.RULE_VERSION)) {
            throw new ReadException('EVIDENCE_INCOMPATIBLE');
        }
        result.paused=control.Paused__c;
        result.cursorKey=result.generation.Run__r.Worker_Token__c;
        List<Object> manifest=new List<Object>();
        List<Metadata_Evidence_Part__c> sealed=[SELECT Part_Key__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:requested AND Part_Kind__c!='Work' ORDER BY Part_Key__c LIMIT 2001];
        if(sealed.size()>2000||sealed.size()!=result.generation.Part_Count__c) throw new ReadException('EVIDENCE_MANIFEST_INVALID');
        for(Metadata_Evidence_Part__c row:sealed) manifest.add(new List<Object>{row.Part_Key__c,row.Payload_Digest__c});
        if(MetadataEvidenceModel.digest(JSON.serialize(manifest))!=result.generation.Manifest_Digest__c) throw new ReadException('EVIDENCE_MANIFEST_INVALID');
        for(Metadata_Evidence_Part__c row:[SELECT Source_Key__c,Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:requested AND Part_Kind__c='NameIndex' ORDER BY Bucket__c,Sequence__c]) {
            for(Object raw:MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)) {
                Map<String,Object> entry=(Map<String,Object>)raw;
                MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(entry.get('identity')),MetadataEvidenceModel.Identity.class);
                if(identity.orgId!=control.Org_Id__c||identity.key!=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonical(identity))) throw new ReadException('EVIDENCE_IDENTITY_INVALID');
                result.catalog.put(identity.key,identity);
                result.groups.put(identity.key,(String)entry.get('group'));
                String alias=((String)entry.get('alias')).toLowerCase();
                if(!result.aliases.containsKey(alias)) result.aliases.put(alias,new List<String>());
                result.aliases.get(alias).add(identity.key);
            }
            if(result.catalog.size()>612||Limits.getHeapSize()>4500000) throw new ReadException('EVIDENCE_READ_BUDGET');
        }
        if(result.catalog.size()!=result.generation.Item_Count__c) throw new ReadException('EVIDENCE_IDENTITY_MEMBERSHIP_MISMATCH');
        List<MetadataEvidenceCoverage.Pin> exceptionPins=new List<MetadataEvidenceCoverage.Pin>();
        for(Metadata_Evidence_Part__c coverage:[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
            WHERE Generation__c=:requested AND Part_Kind__c='Coverage']) {
            for(Object raw:MetadataEvidencePacking.unpack(coverage.Payload__c,coverage.Payload_Digest__c)) {
                Map<String,Object> entry=(Map<String,Object>)raw;
                if((String)entry.get('type')!='ownerException') continue;
                if((String)entry.get('policyVersion')!=MetadataEvidenceCoverage.POLICY_VERSION||(String)entry.get('coverage')!='Unknown'
                    ||entry.get('negativeClaimsAllowed')!=false) throw new ReadException('EVIDENCE_COVERAGE_INVALID');
                exceptionPins.add((MetadataEvidenceCoverage.Pin)JSON.deserialize(JSON.serialize(entry.get('pin')),MetadataEvidenceCoverage.Pin.class));
            }
        }
        if(!exceptionPins.isEmpty()) {
            try { MetadataEvidenceCoverage.validate(exceptionPins); }
            catch(MetadataEvidenceCoverage.CoverageException invalid) { throw new ReadException('EVIDENCE_COVERAGE_INVALID'); }
            result.hasOwnerExceptions=true;
        }
        pinned=result; pinnedUser=UserInfo.getUserId();
        return result;
    }

    public static Result whereUsed(String kind,String alias,String cursor,Integer pageSize,List<String> sourceTypes,List<String> usageTypes) {
        Result result=new Result();
        try {
            Context scope=context(cursor);
            List<String> matches=resolve(scope,kind,alias);
            if(scope.hasOwnerExceptions&&new Set<String>{'goal','metric','goal.origgoalid__c','metric.origmetricid__c','origgoalid__c','origmetricid__c'}.contains(alias.toLowerCase())) {
                result.status='CoverageUnknown'; result.message=MetadataEvidenceCoverage.note(); return result;
            }
            if(matches.size()!=1) {
                result.status=matches.isEmpty()?'Unresolved':'Ambiguous';
                result.message='Choose an exact captured metadata identity; no usage conclusion is available.';
                for(String key:matches) result.candidates.add(scope.catalog.get(key).qualifiedName);
                return result;
            }
            Integer limitSize=pageSize==null?100:pageSize;
            if(limitSize<1||limitSize>100) throw new ReadException('EVIDENCE_PAGE_SIZE_INVALID');
            result.status='VerifiedEvidence';
            result.message=(scope.paused?'Paused: showing compatible verified read-only evidence. ':'')
                +'Published generation '+scope.generation.Generation_Key__c+'; last verified '+scope.generation.Verified_At__c
                +'. Relevant dynamic and unsupported relationship coverage remains unknown.';
            if(scope.hasOwnerExceptions) result.message+=MetadataEvidenceCoverage.note();
            result.generationId=scope.generation.Id;
            result.generationKey=scope.generation.Generation_Key__c;
            result.paused=scope.paused;
            result.lastVerified=scope.generation.Verified_At__c;
            String target=matches[0];
            List<String> types=sourceTypes==null?new List<String>():sourceTypes.clone(); types.sort();
            List<String> usages=usageTypes==null?new List<String>():usageTypes.clone(); usages.sort();
            String queryKey=MetadataEvidenceModel.digest(JSON.serialize(new List<Object>{kind,alias,types,usages,UserInfo.getUserId()}));
            Integer start=decodeCursor(scope,cursor,queryKey);
            Integer position=0;
            Integer nextPosition;
            Boolean hasMore=false;
            String bucket=target.substring(0,1);
            for(Metadata_Evidence_Part__c row:[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
                WHERE Generation__c=:scope.generation.Id AND Part_Kind__c='IncomingIndex' AND Bucket__c=:bucket ORDER BY Sequence__c]) {
                for(Object raw:MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)) {
                    position++;
                    Map<String,Object> entry=(Map<String,Object>)raw;
                    if((String)entry.get('target')!=target) continue;
                    MetadataEvidenceModel.Identity source=scope.catalog.get((String)entry.get('source'));
                    if(source==null||!MetadataEvidenceAuthorization.canInspect(source)) throw new MetadataEvidenceAuthorization.AccessException('EVIDENCE_RESTRICTED');
                    String usage='Uses'+scope.catalog.get(target).kind.replace('CustomField','Field');
                    result.sourceTypeCounts.put(source.kind,(result.sourceTypeCounts.containsKey(source.kind)?result.sourceTypeCounts.get(source.kind):0)+1);
                    result.usageTypeCounts.put(usage,(result.usageTypeCounts.containsKey(usage)?result.usageTypeCounts.get(usage):0)+1);
                    if(position<=start) continue;
                    if((!types.isEmpty()&&!types.contains(source.kind))||(!usages.isEmpty()&&!usages.contains(usage))) continue;
                    if(result.rows.size()<limitSize) {
                        result.rows.add(hit(scope,entry));
                        if(result.rows.size()==limitSize) nextPosition=position;
                    } else hasMore=true;
                }
                if(Limits.getHeapSize()>4500000) throw new ReadException('EVIDENCE_READ_BUDGET');
            }
            if(position<start) throw new ReadException('EVIDENCE_CURSOR_INVALID');
            result.pageComplete=!hasMore;
            if(hasMore) result.nextCursor=encodeCursor(scope,queryKey,nextPosition);
            return result;
        } catch(MetadataEvidenceAuthorization.AccessException denied) {
            return unavailable('Restricted','Evidence access is restricted.');
        } catch(ReadException notAvailable) {
            return unavailable('Unavailable',notAvailable.getMessage());
        } catch(MetadataEvidencePacking.PackingException corrupt) {
            return unavailable('Unavailable','EVIDENCE_PAYLOAD_INVALID');
        }
    }

    public static List<String> resolve(Context scope,String kind,String alias) {
        List<String> matches=new List<String>();
        if(String.isBlank(alias)) throw new ReadException('EVIDENCE_TARGET_REQUIRED');
        List<String> keys=scope.aliases.get(alias.toLowerCase());
        if(keys==null) return matches;
        Set<String> unique=new Set<String>();
        for(String key:keys) {
            MetadataEvidenceModel.Identity item=scope.catalog.get(key);
            if(item.kind!=kind) continue;
            if(!MetadataEvidenceAuthorization.canInspect(item)) throw new MetadataEvidenceAuthorization.AccessException('EVIDENCE_RESTRICTED');
            if(unique.add(key)) matches.add(key);
        }
        return matches;
    }
    public static Hit hit(Context scope,Map<String,Object> entry) {
        Hit result=visibleHit(scope,entry);
        if(result==null) throw new MetadataEvidenceAuthorization.AccessException('EVIDENCE_RESTRICTED');
        return result;
    }
    public static Hit visibleHit(Context scope,Map<String,Object> entry) {
        Hit result=new Hit();
        result.key=(String)entry.get('relationship');
        result.source=scope.catalog.get((String)entry.get('source'));
        result.target=scope.catalog.get((String)entry.get('target'));
        if(result.source==null||result.target==null) throw new ReadException('EVIDENCE_ORPHAN_INDEX');
        // A hidden endpoint is filtered; missing canonical membership is an integrity failure.
        if(!MetadataEvidenceAuthorization.canInspect(result.source)||!MetadataEvidenceAuthorization.canInspect(result.target)) return null;
        result.confidence=(String)entry.get('confidence'); result.rule=(String)entry.get('rule'); result.location=(String)entry.get('location');
        return result;
    }
    public static Result unavailable(String status,String message) {
        Result result=new Result(); result.status=status; result.message=message; return result;
    }
    private static String encodeCursor(Context scope,String queryKey,Integer position) {
        String payload=EncodingUtil.base64Encode(Blob.valueOf(JSON.serialize(new List<Object>{scope.generation.Id,queryKey,position})));
        String mac=EncodingUtil.convertToHex(Crypto.generateMac('HmacSHA256',Blob.valueOf(payload),EncodingUtil.convertFromHex(scope.cursorKey)));
        return payload+'.'+mac;
    }
    private static Integer decodeCursor(Context scope,String cursor,String queryKey) {
        if(cursor==null) return 0;
        if(cursor.length()>2048||cursor.split('\\.').size()!=2) throw new ReadException('EVIDENCE_CURSOR_INVALID');
        List<String> pieces=cursor.split('\\.');
        if(!Pattern.matches('[0-9a-f]{64}',pieces[1])||!Crypto.verifyHMac('hmacSHA256',Blob.valueOf(pieces[0]),
            EncodingUtil.convertFromHex(scope.cursorKey),EncodingUtil.convertFromHex(pieces[1]))) throw new ReadException('EVIDENCE_CURSOR_INVALID');
        List<Object> decoded;
        try { decoded=(List<Object>)JSON.deserializeUntyped(EncodingUtil.base64Decode(pieces[0]).toString()); }
        catch(Exception invalid) { throw new ReadException('EVIDENCE_CURSOR_INVALID'); }
        if(decoded.size()!=3||(String)decoded[0]!=String.valueOf(scope.generation.Id)||(String)decoded[1]!=queryKey
            ||!(decoded[2] instanceof Integer)||(Integer)decoded[2]<0) throw new ReadException('EVIDENCE_CURSOR_INVALID');
        return (Integer)decoded[2];
    }
}
