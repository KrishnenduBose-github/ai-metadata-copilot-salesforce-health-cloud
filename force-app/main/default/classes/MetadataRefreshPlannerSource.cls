public without sharing class MetadataRefreshPlannerSource {
    public static Map<String,Object> collect(Integer requestedOffset,Integer requestedLimit) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Id visibleControl=MetadataEvidenceAuthorization.visibleControl();
        Metadata_Evidence_Control__c control=[SELECT Policy__c FROM Metadata_Evidence_Control__c WHERE Id=:visibleControl];
        List<MetadataEvidenceCoverage.Pin> pins=MetadataEvidenceCoverage.policy((Map<String,Object>)JSON.deserializeUntyped(control.Policy__c),String.valueOf(UserInfo.getOrganizationId()));
        Map<String,MetadataEvidenceCoverage.Pin> pinsById=new Map<String,MetadataEvidenceCoverage.Pin>();
        for(MetadataEvidenceCoverage.Pin pin:pins) pinsById.put(pin.sourceId,pin);
        MetadataEvidenceSource reader=new MetadataEvidenceSource();
        MetadataToolingApiClient client=new MetadataToolingApiClient();
        List<String> sourceIds=new List<String>();
        Map<String,String> kinds=new Map<String,String>();
        Map<String,Map<String,Object>> summaries=new Map<String,Map<String,Object>>();
        Map<String,String> ownerRefs=new Map<String,String>();
        Map<String,List<String>> fieldsByOwner=new Map<String,List<String>>();
        List<String> inventoryLeaves=new List<String>();
        Map<String,Integer> kindCounts=new Map<String,Integer>();
        for(String kind:new List<String>{'ApexClass','Flow','CustomField'}) {
            MetadataEvidenceSource.Cursor cursor;
            do {
                MetadataEvidenceSource.SourcePage page=reader.readPage(kind,cursor);
                for(Object raw:page.records) {
                    Map<String,Object> summary=(Map<String,Object>)raw;
                    String id=(String)summary.get('Id');
                    System.assert(!summaries.containsKey(id),'PLANNER_DUPLICATE_SOURCE');
                    summaries.put(id,summary); kinds.put(id,kind); sourceIds.add(id);
                    inventoryLeaves.add(MetadataEvidenceModel.digest(kind+':'+id)+':'+MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(summary)));
                    if(kind=='CustomField') {
                        String owner=(String)summary.get('TableEnumOrId');
                        String ref=owner.startsWith('01I')?owner.substring(0,15):owner;
                        if(!pinsById.containsKey(id)) {
                            ownerRefs.put(ref,owner);
                            if(!fieldsByOwner.containsKey(ref)) fieldsByOwner.put(ref,new List<String>());
                            fieldsByOwner.get(ref).add(id);
                        } else System.assertEquals(pinsById.get(id).summaryDigest,MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(summary)),'PLANNER_EXCEPTION_CHANGED');
                    }
                }
                cursor=page.next;
                if(page.enumerationFinished) kindCounts.put(kind,page.rowsRead);
            } while(cursor!=null);
        }
        System.assert(sourceIds.size()<=512&&requestedOffset>=0&&requestedOffset<=sourceIds.size()
            &&requestedLimit>0&&requestedLimit<=16,'PLANNER_SCOPE_LIMIT');
        List<String> quotedRefs=new List<String>();
        for(String ref:ownerRefs.keySet()) quotedRefs.add('\''+String.escapeSingleQuotes(ref)+'\'');
        Map<String,MetadataEvidenceModel.Identity> owners=new Map<String,MetadataEvidenceModel.Identity>();
        if(!quotedRefs.isEmpty()) {
            MetadataToolingApiClient.ToolingQueryResult result=client.runBoundedQuery('SELECT DurableId,QualifiedApiName,NamespacePrefix FROM EntityDefinition WHERE DurableId IN ('+String.join(quotedRefs,',')+')',null);
            System.assert(result.done,'PLANNER_OWNER_PAGE_INCOMPLETE');
            for(Object raw:result.records) {
                Map<String,Object> row=(Map<String,Object>)raw;
                String ref=(String)row.get('DurableId');
                System.assert(ownerRefs.containsKey(ref)&&!owners.containsKey(ref),'PLANNER_OWNER_MEMBERSHIP');
                owners.put(ref,MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Object',(String)row.get('NamespacePrefix'),(String)row.get('QualifiedApiName'),null));
            }
        }
        System.assertEquals(ownerRefs.size(),owners.size(),'PLANNER_MISSING_OWNER');
        Map<String,String> fieldNames=new Map<String,String>();
        for(String ref:owners.keySet()) {
            Set<String> wanted=new Set<String>();
            for(String id:fieldsByOwner.get(ref)) wanted.add(id.substring(0,15));
            MetadataToolingApiClient.ToolingQueryResult result;
            String next;
            Integer read=0;
            do {
                result=client.runBoundedQuery('SELECT DurableId,QualifiedApiName FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName = \''+String.escapeSingleQuotes(owners.get(ref).qualifiedName)+'\'',next);
                read+=result.records.size();
                System.assert(read<=2000,'PLANNER_FIELD_CATALOG_LIMIT');
                for(Object raw:result.records) {
                    Map<String,Object> row=(Map<String,Object>)raw;
                    String nativeId=((String)row.get('DurableId')).substringAfterLast('.');
                    if(wanted.contains(nativeId)) {
                        System.assert(!fieldNames.containsKey(nativeId),'PLANNER_DUPLICATE_NATIVE_FIELD');
                        fieldNames.put(nativeId,(String)row.get('QualifiedApiName'));
                    }
                }
                next=result.nextRecordsUrl;
            } while(!result.done);
        }
        Map<String,MetadataEvidenceModel.Identity> identities=new Map<String,MetadataEvidenceModel.Identity>();
        Map<String,String> groups=new Map<String,String>();
        List<MetadataEvidenceModel.Identity> catalog=new List<MetadataEvidenceModel.Identity>();
        Set<String> identityKeys=new Set<String>();
        List<Object> ownerMetrics=new List<Object>();
        for(MetadataEvidenceModel.Identity owner:owners.values()) {
            System.assert(identityKeys.add(owner.key),'PLANNER_DUPLICATE_OWNER'); catalog.add(owner);
            List<Object> ownerNames=new List<Object>();
            for(String name:new List<String>{owner.qualifiedName,owner.key}) ownerNames.add(new Map<String,Object>{
                'key'=>MetadataEvidenceModel.digest(name+':'+owner.key),'bucket'=>MetadataEvidenceModel.digest(name).substring(0,1),
                'length'=>JSON.serialize(new Map<String,Object>{'alias'=>name,'identity'=>owner,'group'=>owner.key}).length()});
            ownerMetrics.add(new Map<String,Object>{'key'=>owner.key,'receiptLength'=>JSON.serialize(new Map<String,Object>{'type'=>'ownerReceipt','identity'=>owner,'phase'=>'owner','group'=>owner.key}).length(),
                'identityLength'=>JSON.serialize(new Map<String,Object>{'type'=>'identity','identity'=>owner,'group'=>owner.key}).length(),'names'=>ownerNames});
            groups.put(owner.key,owner.key);
        }
        for(String id:sourceIds) {
            Map<String,Object> summary=summaries.get(id); String kind=kinds.get(id);
            if(pinsById.containsKey(id)) continue;
            MetadataEvidenceModel.Identity identity;
            String groupKey;
            if(kind=='CustomField') {
                String owner=(String)summary.get('TableEnumOrId'); String ref=owner.startsWith('01I')?owner.substring(0,15):owner;
                String field=fieldNames.get(id.substring(0,15)); System.assertNotEquals(null,field,'PLANNER_FIELD_BINDING_MISSING');
                MetadataEvidenceModel.Identity parent=owners.get(ref);
                identity=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),kind,(String)summary.get('NamespacePrefix'),parent.qualifiedName+'.'+field,null);
                identity.sourceId=id; identity.ownerKey=parent.key; groupKey=parent.key;
            } else {
                Map<String,Object> definition=kind=='Flow'?reader.readDefinition(kind,id):new Map<String,Object>{'Name'=>summary.get('Name'),'NamespacePrefix'=>summary.get('NamespacePrefix')};
                identity=MetadataEvidenceModel.normalize(UserInfo.getOrganizationId(),kind,summary,definition,null); groupKey=identity.key;
            }
            System.assert(identityKeys.add(identity.key),'PLANNER_IDENTITY_COLLISION');
            identities.put(id,identity); groups.put(identity.key,groupKey); catalog.add(identity);
        }
        Map<String,List<MetadataEvidenceModel.Identity>> aliases=MetadataEvidenceModel.aliases(catalog);
        inventoryLeaves.sort(); List<String> catalogKeys=new List<String>(identityKeys); catalogKeys.sort();
        List<Object> metrics=new List<Object>();
        for(Integer index=requestedOffset;index<Math.min(requestedOffset+requestedLimit,sourceIds.size());index++) {
            String id=sourceIds[index]; String kind=kinds.get(id); Map<String,Object> summary=summaries.get(id);
            // Definition retrieval uses three callouts. A CustomField may need three more
            // to verify its native binding. Leave one callout for the final Org check.
            Integer requiredCalls=kind=='CustomField'?7:4;
            if(Limits.getLimitCallouts() - Limits.getCallouts()<requiredCalls) break;
            if(metrics.size()>=8 && (Limits.getHeapSize()>Limits.getLimitHeapSize()/2
                ||Limits.getCpuTime()>Limits.getLimitCpuTime()/2)) break;
            String sourceKey=MetadataEvidenceModel.digest(kind+':'+id);
            Map<String,Object> definition=reader.readDefinition(kind,id);
            String fingerprint=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(definition));
            MetadataEvidenceCoverage.Pin excluded=MetadataEvidenceCoverage.match(pins,kind,summary,definition);
            Map<String,Object> receipt=new Map<String,Object>{'type'=>'sourceReceipt','kind'=>kind,'summary'=>summary,'fingerprint'=>fingerprint,'phase'=>'recounted'};
            Map<String,Object> result=new Map<String,Object>{'position'=>index,'source'=>sourceKey,'kind'=>kind,'definitionDigest'=>fingerprint};
            if(excluded!=null) {
                receipt.put('ownerException',excluded); result.put('excluded',true);
            } else {
                MetadataEvidenceModel.Identity expected=identities.get(id); MetadataEvidenceModel.Identity parent;
                Map<String,Object> canonical=definition;
                if(kind=='CustomField') {
                    String owner=(String)summary.get('TableEnumOrId'); parent=owners.get(owner.startsWith('01I')?owner.substring(0,15):owner);
                    canonical=reader.canonicalFieldDefinition(summary,definition,parent);
                }
                MetadataEvidenceModel.Identity identity=MetadataEvidenceModel.normalize(UserInfo.getOrganizationId(),kind,summary,canonical,parent);
                System.assertEquals(expected.key,identity.key,'PLANNER_SOURCE_IDENTITY_CHANGED');
                String groupKey=groups.get(identity.key); receipt.put('identity',identity); receipt.put('group',groupKey);
                result.put('identity',identity.key); result.put('group',groupKey);
                result.put('identityLength',JSON.serialize(new Map<String,Object>{'type'=>'identity','identity'=>identity,'group'=>groupKey}).length());
                List<Object> nameMetrics=new List<Object>(); List<String> names=new List<String>{identity.qualifiedName,identity.key};
                if(kind=='Flow') names.add(identity.qualifiedName+'@'+identity.flowVersion);
                if(identity.qualifiedName.contains('.')) names.add(identity.qualifiedName.substringAfterLast('.'));
                for(String name:names) nameMetrics.add(new Map<String,Object>{'key'=>MetadataEvidenceModel.digest(name+':'+identity.key),'bucket'=>MetadataEvidenceModel.digest(name).substring(0,1),
                    'length'=>JSON.serialize(new Map<String,Object>{'alias'=>name,'identity'=>identity,'group'=>groupKey}).length()});
                result.put('names',nameMetrics);
                List<MetadataEvidenceModel.Observation> observations=MetadataEvidenceModel.observe(identity,definition,aliases);
                Map<String,MetadataEvidenceModel.Observation> byKey=new Map<String,MetadataEvidenceModel.Observation>();
                for(MetadataEvidenceModel.Observation observation:observations) byKey.put(observation.key,observation);
                List<String> ordered=new List<String>(byKey.keySet()); ordered.sort();
                List<Object> observationMetrics=new List<Object>(); Map<String,Object> edges=new Map<String,Object>();
                for(String key:ordered) {
                    MetadataEvidenceModel.Observation observation=byKey.get(key);
                    observationMetrics.add(new Map<String,Object>{'key'=>key,'workLength'=>JSON.serialize(new Map<String,Object>{'type'=>'observation','observation'=>observation,'group'=>groupKey}).length(),
                        'finalLength'=>JSON.serialize(new Map<String,Object>{'type'=>'observation','observation'=>observation}).length()});
                    for(String target:observation.candidates) {
                        String relationship=MetadataEvidenceModel.digest(identity.key+':'+target);
                        Map<String,Object> existing=(Map<String,Object>)edges.get(relationship);
                        if(existing!=null&&((String)existing.get('confidence')=='Structural'||observation.classification!='Structural')) continue;
                        edges.put(relationship,new Map<String,Object>{'key'=>relationship,'bucket'=>target.substring(0,1),'confidence'=>observation.classification,
                            'length'=>JSON.serialize(new Map<String,Object>{'source'=>identity.key,'target'=>target,'group'=>groupKey,'confidence'=>observation.classification,
                                'relationship'=>relationship,'rule'=>observation.rule,'location'=>observation.location}).length()});
                    }
                }
                result.put('observations',observationMetrics); result.put('edges',edges.values());
            }
            Metadata_Evidence_Part__c encoded=MetadataEvidenceStaging.encodeReceiptPage(new Metadata_Evidence_Part__c(),new List<Object>{receipt});
            result.put('receiptLength',encoded.Payload__c.length()-2);
            result.put('verificationLength',JSON.serialize(new Map<String,Object>{'source'=>sourceKey,'kind'=>kind,'summaryDigest'=>MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(summary)),
                'definitionDigest'=>fingerprint,'identity'=>result.get('identity'),'excluded'=>excluded!=null}).length());
            metrics.add(result);
        }
        System.assertEquals(0,Limits.getDmlStatements());
        System.assertEquals(String.valueOf(UserInfo.getOrganizationId()),client.readOrganizationId());
        return new Map<String,Object>{'model'=>'packed-staging-proposal-v1','identityVersion'=>MetadataEvidenceModel.VERSION,
            'sourceCount'=>sourceIds.size(),'counts'=>kindCounts,'inventoryRoot'=>MetadataEvidenceModel.digest(JSON.serialize(inventoryLeaves)),
            'catalogRoot'=>MetadataEvidenceModel.digest(JSON.serialize(catalogKeys)),'controlPolicyDigest'=>MetadataEvidenceModel.digest(control.Policy__c),
            'policyDigest'=>MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(new Map<String,Object>{'ownerExceptions'=>pins,
                'exceptionVersion'=>MetadataEvidenceCoverage.POLICY_VERSION,'orgId'=>UserInfo.getOrganizationId(),'identityVersion'=>MetadataEvidenceModel.VERSION,
                'sourceApiVersion'=>MetadataToolingApiClient.sourceApiVersion(),'rowCap'=>400,'layoutVersion'=>'packed-work-v1'})),
            'owners'=>ownerMetrics,'metrics'=>metrics,'expectedExceptions'=>pins.size(),'queries'=>Limits.getQueries(),'callouts'=>Limits.getCallouts(),'heap'=>Limits.getHeapSize(),'cpu'=>Limits.getCpuTime(),'dml'=>Limits.getDmlStatements()};
    }
}
