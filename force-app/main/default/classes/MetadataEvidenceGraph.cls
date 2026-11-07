public without sharing class MetadataEvidenceGraph {
    private Map<String,List<Map<String,Object>>> incoming=new Map<String,List<Map<String,Object>>>();
    private Map<String,List<Map<String,Object>>> outgoing=new Map<String,List<Map<String,Object>>>();
    public AiMetadataCopilotModels.DependencyGraphResponse build(String rootKey,Integer depth,String direction,
        List<String> metadataTypes,Boolean hideLowConfidence) {
        AiMetadataCopilotModels.DependencyGraphResponse response=new AiMetadataCopilotModels.DependencyGraphResponse();
        response.rootKey=rootKey; response.rootLabel=rootKey; response.complete=false;
        response.nodes=new List<AiMetadataCopilotModels.DependencyGraphNode>();
        response.edges=new List<AiMetadataCopilotModels.DependencyGraphEdge>();
        response.warnings=new List<String>();
        response.maxDepth=depth==null?2:Math.max(1,Math.min(5,depth));
        response.directDependencyCount=0; response.transitiveDependencyCount=0;
        try {
            if(rootKey==null||!rootKey.contains(':')) throw new MetadataEvidenceReader.ReadException('EVIDENCE_TARGET_REQUIRED');
            MetadataEvidenceReader.Context scope=MetadataEvidenceReader.context();
            List<String> roots=MetadataEvidenceReader.resolve(scope,rootKey.substringBefore(':'),rootKey.substringAfter(':'));
            if(roots.size()!=1) throw new MetadataEvidenceReader.ReadException('EVIDENCE_TARGET_UNRESOLVED_OR_AMBIGUOUS');
            Map<String,Integer> distances=new Map<String,Integer>{roots[0]=>0};
            List<String> queue=new List<String>{roots[0]};
            Set<String> seenEdges=new Set<String>();
            Set<String> selected=metadataTypes==null?new Set<String>():new Set<String>(metadataTypes);
            Boolean limited=false;
            while(!queue.isEmpty()) {
                if(Limits.getQueries()>80||Limits.getHeapSize()>4500000) { limited=true; break; }
                String source=queue.remove(0);
                if(distances.get(source)>=response.maxDepth) continue;
                List<Map<String,Object>> neighbors=new List<Map<String,Object>>();
                if(direction!='DependsOn') neighbors.addAll(inbound(scope,source));
                if(direction!='ReferencedBy') neighbors.addAll(outbound(scope,source));
                for(Map<String,Object> entry:neighbors) {
                    MetadataEvidenceReader.Hit hit=MetadataEvidenceReader.visibleHit(scope,entry);
                    if(hit==null) continue;
                    String target=hit.source.key==source?hit.target.key:hit.source.key;
                    MetadataEvidenceModel.Identity neighbor=scope.catalog.get(target);
                    if((!selected.isEmpty()&&!selected.contains(neighbor.kind))||(hideLowConfidence==true&&hit.confidence!='Structural')) continue;
                    if(!seenEdges.add(hit.key)) continue;
                    if(response.edges.size()>=200||distances.size()>=100) { limited=true; break; }
                    AiMetadataCopilotModels.DependencyGraphEdge edge=new AiMetadataCopilotModels.DependencyGraphEdge();
                    edge.key=hit.key; edge.sourceKey=display(hit.source); edge.targetKey=display(hit.target);
                    edge.relationshipType='Uses'+hit.target.kind.replace('CustomField','Field');
                    edge.direction=hit.source.key==source?'DependsOn':'ReferencedBy';
                    edge.confidence=hit.confidence; edge.evidence=hit.rule+' at '+hit.location;
                    response.edges.add(edge);
                    if(!distances.containsKey(target)) { distances.put(target,distances.get(source)+1); queue.add(target); }
                }
                if(limited) break;
            }
            for(String key:distances.keySet()) {
                MetadataEvidenceModel.Identity identity=scope.catalog.get(key);
                AiMetadataCopilotModels.DependencyGraphNode node=new AiMetadataCopilotModels.DependencyGraphNode();
                node.key=display(identity); node.label=identity.label; node.apiName=identity.qualifiedName;
                node.metadataType=identity.kind; node.category=identity.kind=='ApexClass'?'Code':identity.kind=='Flow'?'Automation':'Data Model'; node.depth=distances.get(key);
                node.direction=key==roots[0]?'Root':'Related'; node.confidence=key==roots[0]?'Root':'Evidence';
                node.evidence='Published generation '+scope.generation.Generation_Key__c;
                node.lastIndexedOn=scope.generation.Verified_At__c; response.nodes.add(node);
                if(node.depth==1) response.directDependencyCount++;
                if(node.depth>1) response.transitiveDependencyCount++;
            }
            response.warnings.add('Verified generation '+scope.generation.Generation_Key__c+'; last verified '+scope.generation.Verified_At__c+'. Relevant relationship coverage remains unknown.');
            if(scope.paused) response.warnings.add('Paused: showing compatible verified read-only evidence.');
            if(limited) response.warnings.add('Display limit reached; explore a narrower root or depth. This is not impact-complete.');
        } catch(MetadataEvidenceAuthorization.AccessException denied) {
            response.nodes.clear(); response.edges.clear(); response.warnings.add('Evidence access is restricted.');
        } catch(MetadataEvidenceReader.ReadException unavailable) {
            response.nodes.clear(); response.edges.clear(); response.warnings.add(unavailable.getMessage());
        } catch(MetadataEvidencePacking.PackingException corrupt) {
            response.nodes.clear(); response.edges.clear(); response.warnings.add('Evidence content failed integrity verification.');
        }
        return response;
    }
    private List<Map<String,Object>> inbound(MetadataEvidenceReader.Context scope,String target) {
        String bucket=target.substring(0,1);
        if(!incoming.containsKey(bucket)) {
            List<Map<String,Object>> entries=new List<Map<String,Object>>();
            for(Metadata_Evidence_Part__c row:[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
                WHERE Generation__c=:scope.generation.Id AND Part_Kind__c='IncomingIndex' AND Bucket__c=:bucket ORDER BY Sequence__c]) {
                for(Object raw:MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)) entries.add((Map<String,Object>)raw);
                if(entries.size()>4000||Limits.getHeapSize()>4500000) throw new MetadataEvidenceReader.ReadException('EVIDENCE_GRAPH_BUDGET');
            }
            incoming.put(bucket,entries);
        }
        List<Map<String,Object>> matches=new List<Map<String,Object>>();
        for(Map<String,Object> entry:incoming.get(bucket)) if((String)entry.get('target')==target) matches.add(entry);
        return matches;
    }
    private List<Map<String,Object>> outbound(MetadataEvidenceReader.Context scope,String source) {
        String groupKey=scope.groups.get(source);
        if(!outgoing.containsKey(groupKey)) {
            Map<String,Map<String,Object>> entries=new Map<String,Map<String,Object>>();
            for(Metadata_Evidence_Part__c row:[SELECT Payload__c,Payload_Digest__c FROM Metadata_Evidence_Part__c
                WHERE Generation__c=:scope.generation.Id AND Part_Kind__c IN ('Item','ObjectCatalog') AND Source_Key__c=:groupKey ORDER BY Sequence__c]) {
                for(Object raw:MetadataEvidencePacking.unpack(row.Payload__c,row.Payload_Digest__c)) {
                    Map<String,Object> entry=(Map<String,Object>)raw;
                    if((String)entry.get('type')!='observation') continue;
                    MetadataEvidenceModel.Observation observation=(MetadataEvidenceModel.Observation)JSON.deserialize(JSON.serialize(entry.get('observation')),MetadataEvidenceModel.Observation.class);
                    for(String target:observation.candidates) {
                        String key=MetadataEvidenceModel.digest(observation.sourceKey+':'+target);
                        Map<String,Object> old=entries.get(key);
                        if(old==null||observation.classification=='Structural') entries.put(key,new Map<String,Object>{'source'=>observation.sourceKey,'target'=>target,
                            'relationship'=>key,'confidence'=>observation.classification,'rule'=>observation.rule,'location'=>observation.location});
                    }
                }
                if(entries.size()>4000||Limits.getHeapSize()>4500000) throw new MetadataEvidenceReader.ReadException('EVIDENCE_GRAPH_BUDGET');
            }
            outgoing.put(groupKey,entries.values());
        }
        List<Map<String,Object>> matches=new List<Map<String,Object>>();
        for(Map<String,Object> entry:outgoing.get(groupKey)) if((String)entry.get('source')==source) matches.add(entry);
        return matches;
    }
    private static String display(MetadataEvidenceModel.Identity identity) {
        return identity.kind+':'+identity.qualifiedName+(identity.kind=='Flow'?'@'+identity.flowVersion:'');
    }
}
