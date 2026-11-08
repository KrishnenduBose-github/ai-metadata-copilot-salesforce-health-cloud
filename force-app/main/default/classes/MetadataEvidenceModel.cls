public class MetadataEvidenceModel {
    public class EvidenceException extends Exception {}
    public static final String VERSION = 'evidence-v2';

    public class Identity {
        @AuraEnabled public String orgId;
        @AuraEnabled public String kind;
        @AuraEnabled public String namespacePrefix;
        @AuraEnabled public String qualifiedName;
        @AuraEnabled public String sourceId;
        @AuraEnabled public String ownerKey;
        @AuraEnabled public String label;
        @AuraEnabled public Integer flowVersion;
        @AuraEnabled public String key;
    }

    public class Observation {
        public String key;
        public String sourceKey;
        public String targetKey;
        public String classification;
        public String rule;
        public String location;
        public List<String> candidates = new List<String>();
    }

    public static String digest(String value) {
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(value))).toLowerCase();
    }
    public static Boolean sameAsyncJob(String stored,String callback) {
        if(String.isBlank(stored)||String.isBlank(callback)) return false;
        try {
            Id storedId=Id.valueOf(stored);
            return storedId.getSObjectType()==AsyncApexJob.SObjectType&&storedId==Id.valueOf(callback);
        } catch(StringException invalid) { return false; }
    }

    public static String canonicalJson(Object value) {
        if (value instanceof Map<String,Object>) {
            Map<String,Object> values=(Map<String,Object>)value;
            List<String> keys=new List<String>(values.keySet());
            keys.sort();
            List<String> fields=new List<String>();
            for(String key:keys) fields.add(JSON.serialize(key)+':'+canonicalJson(values.get(key)));
            return '{'+String.join(fields,',')+'}';
        }
        if(value instanceof List<Object>) {
            List<String> entries=new List<String>();
            for(Object entry:(List<Object>)value) entries.add(canonicalJson(entry));
            return '['+String.join(entries,',')+']';
        }
        return JSON.serialize(value);
    }

    public static String canonical(Identity item) {
        return JSON.serialize(new List<Object>{VERSION, item.orgId, item.kind,
            item.namespacePrefix, item.qualifiedName, item.flowVersion});
    }
    public static String captured(Identity item) {
        return JSON.serialize(new List<Object>{canonical(item),item.sourceId,item.ownerKey,item.label});
    }

    public static Identity identity(String orgId, String kind, String namespacePrefix,
        String qualifiedName, Integer flowVersion) {
        if (String.isBlank(orgId) || !Pattern.matches('00D[A-Za-z0-9]{12}([A-Za-z0-9]{3})?', orgId)
            || !new Set<String>{'Object','CustomField','ApexClass','Flow'}.contains(kind)
            || String.isBlank(qualifiedName) || qualifiedName.length() > 255
            || !Pattern.matches('[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)?', qualifiedName)
            || (kind == 'CustomField' && !qualifiedName.contains('.'))
            || (kind == 'Object' && qualifiedName.contains('.'))
            || (kind == 'Flow' && (flowVersion == null || flowVersion < 1))
            || (kind != 'Flow' && flowVersion != null)
            || (namespacePrefix != null && namespacePrefix != ''
                && !Pattern.matches('[A-Za-z][A-Za-z0-9_]*', namespacePrefix))) {
            throw new EvidenceException('EVIDENCE_INVALID_IDENTITY');
        }
        Identity item = new Identity();
        item.orgId = String.valueOf((Id) orgId);
        item.kind = kind;
        item.namespacePrefix = namespacePrefix == null ? '' : namespacePrefix;
        item.qualifiedName = qualifiedName;
        item.label = qualifiedName;
        item.flowVersion = flowVersion;
        item.key = digest(canonical(item));
        return item;
    }

    public static Identity normalize(String orgId, String kind, Map<String, Object> summary,
        Map<String, Object> definition, Identity owner) {
        String ns = (String) summary.get('NamespacePrefix');
        String name;
        Integer version;
        if (kind == 'ApexClass') {
            name = (String) summary.get('Name');
            if((String)definition.get('Name')!=name||(String)definition.get('NamespacePrefix')!=ns) {
                throw new EvidenceException('EVIDENCE_SOURCE_IDENTITY_CHANGED');
            }
            if (!String.isBlank(ns)) name = ns + '.' + name;
        } else if (kind == 'CustomField') {
            name = (String) definition.get('FullName');
            if (owner == null || owner.kind != 'Object' || owner.orgId != String.valueOf((Id) orgId)
                || String.isBlank(name) || !name.startsWith(owner.qualifiedName + '.')) {
                throw new EvidenceException('EVIDENCE_FIELD_OWNER_UNRESOLVED');
            }
        } else if (kind == 'Flow') {
            Map<String, Object> flow = (Map<String, Object>) summary.get('Definition');
            if (flow == null || !flow.containsKey('NamespacePrefix')) {
                throw new EvidenceException('EVIDENCE_FLOW_NAMESPACE_UNKNOWN');
            }
            ns = (String) flow.get('NamespacePrefix');
            name = (String) flow.get('DeveloperName');
            if (!String.isBlank(ns)) name = ns + '__' + name;
            version = (Integer) summary.get('VersionNumber');
        } else {
            throw new EvidenceException('EVIDENCE_UNSUPPORTED_KIND');
        }
        Identity item = identity(orgId, kind, ns, name, version);
        item.sourceId = (String) summary.get('Id');
        item.ownerKey = owner == null ? null : owner.key;
        item.label = name;
        if(definition.get('Metadata') instanceof Map<String,Object>) {
            Object capturedLabel=((Map<String,Object>)definition.get('Metadata')).get('label');
            if(capturedLabel instanceof String) item.label=(String)capturedLabel;
        }
        return item;
    }

    public static Map<String, List<Identity>> aliases(List<Identity> items) {
        Map<String, List<Identity>> index = new Map<String, List<Identity>>();
        for (Identity item : items) {
            addAlias(index, item.qualifiedName, item);
            if (item.qualifiedName.contains('.')) {
                addAlias(index, item.qualifiedName.substringAfterLast('.'), item);
            }
        }
        return index;
    }

    private static void addAlias(Map<String, List<Identity>> index, String alias, Identity item) {
        alias=alias.toLowerCase();
        if (!index.containsKey(alias)) index.put(alias, new List<Identity>());
        for (Identity existing : index.get(alias)) {
            if (existing.key == item.key) return;
        }
        index.get(alias).add(item);
    }

    public static List<Observation> observe(Identity source, Map<String, Object> definition,
        Map<String, List<Identity>> catalog) {
        Map<String, Observation> observations = new Map<String, Observation>();
        if (source.kind == 'ApexClass') {
            textMatches(source, (String) definition.get('Body'), 'Apex.Text', 'body', catalog, observations);
        } else {
            Map<String, Object> metadata = (Map<String, Object>) definition.get('Metadata');
            if (metadata == null) throw new EvidenceException('EVIDENCE_DEFINITION_UNAVAILABLE');
            if (source.kind == 'CustomField') {
                Object referenceTo = metadata.get('referenceTo');
                if (referenceTo instanceof String) {
                    match(source, (String) referenceTo, 'Object', 'Structural', 'Field.ReferenceTo',
                        'referenceTo', catalog, observations);
                }
                textMatches(source, (String) metadata.get('formula'), 'Field.FormulaText', 'formula', catalog, observations);
            } else if (source.kind == 'Flow') {
                for (String collection : new List<String>{'recordLookups','recordCreates','recordUpdates','recordDeletes'}) {
                    Object elements = metadata.get(collection);
                    if (elements == null) continue;
                    List<Object> nodes = elements instanceof List<Object> ? (List<Object>) elements : new List<Object>{elements};
                    Integer index = 0;
                    for (Object raw : nodes) {
                        if (!(raw instanceof Map<String, Object>)) throw new EvidenceException('EVIDENCE_INVALID_FLOW_NODE');
                        Map<String, Object> node = (Map<String, Object>) raw;
                        String objectName = (String) node.get('object');
                        String location = collection + '[' + index++ + ']';
                        match(source, objectName, 'Object', 'Structural', 'Flow.RecordObject', location + '.object', catalog, observations);
                        for (String fieldCollection : new List<String>{'filters','inputAssignments'}) {
                            Object fields = node.get(fieldCollection);
                            if (fields == null || String.isBlank(objectName)) continue;
                            List<Object> entries = fields instanceof List<Object> ? (List<Object>) fields : new List<Object>{fields};
                            Integer position = 0;
                            for (Object entry : entries) {
                                if (!(entry instanceof Map<String, Object>)) throw new EvidenceException('EVIDENCE_INVALID_FLOW_NODE');
                                String field = (String) ((Map<String, Object>) entry).get('field');
                                if (!String.isBlank(field)) match(source, objectName + '.' + field, 'CustomField', 'Structural',
                                    'Flow.RecordField', location + '.' + fieldCollection + '[' + position + '].field', catalog, observations);
                                position++;
                            }
                        }
                    }
                }
            }
        }
        return observations.values();
    }

    private static void textMatches(Identity source, String text, String rule, String path,
        Map<String, List<Identity>> catalog, Map<String, Observation> observations) {
        if (String.isBlank(text)) return;
        Matcher matcher = Pattern.compile('[A-Za-z][A-Za-z0-9_]*(?:\\.[A-Za-z][A-Za-z0-9_]*){0,2}').matcher(text);
        while (matcher.find()) {
            String token = matcher.group();
            String location = path + ':' + matcher.start();
            match(source, token, null, 'TextMatch', rule, location, catalog, observations);
            if (token.contains('.') && !catalog.containsKey(token.toLowerCase())) {
                match(source, token.substringAfterLast('.'), 'CustomField', 'TextMatch', rule, location, catalog, observations);
            }
            if (token.contains('.')) match(source, token.substringBeforeLast('.'), null,
                'TextMatch', rule, location, catalog, observations);
            if (observations.size() > 2000) throw new EvidenceException('EVIDENCE_OBSERVATION_BUDGET');
        }
    }

    private static void match(Identity source, String alias, String targetKind, String confidence,
        String rule, String location, Map<String, List<Identity>> catalog, Map<String, Observation> observations) {
        if(String.isBlank(alias)) return;
        alias=alias.toLowerCase();
        if (!catalog.containsKey(alias)) return;
        List<String> targets = new List<String>();
        for (Identity candidate : catalog.get(alias)) {
            if (candidate.orgId != source.orgId) throw new EvidenceException('EVIDENCE_CATALOG_ORG_MISMATCH');
            if ((targetKind == null || candidate.kind == targetKind) && candidate.key != source.key) targets.add(candidate.key);
        }
        if (targets.isEmpty()) return;
        targets.sort();
        Observation observation = new Observation();
        observation.sourceKey = source.key;
        observation.targetKey = targets.size() == 1 ? targets[0] : null;
        observation.candidates = targets;
        observation.classification = targets.size() == 1 ? confidence : 'Ambiguous';
        observation.rule = rule;
        observation.location = location;
        observation.key = digest(JSON.serialize(new List<Object>{VERSION, source.key, targets, rule, location}));
        observations.put(observation.key, observation);
    }
}
