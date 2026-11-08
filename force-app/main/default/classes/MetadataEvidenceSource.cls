public with sharing class MetadataEvidenceSource {
    public class SourceException extends Exception {}

    public class Cursor {
        public String orgId;
        public String principalId;
        public String metadataKind;
        public String apiVersion;
        public Integer expectedTotal;
        public Integer rowsRead;
        public Integer pagesRead;
        public String nextRecordsUrl;
    }

    public class SourcePage {
        public String orgId;
        public String principalId;
        public String metadataKind;
        public Integer expectedTotal;
        public Integer rowsRead;
        public Integer pagesRead;
        public Boolean enumerationFinished;
        public String relationshipCoverage = 'Unknown';
        public List<Object> records;
        public Cursor next;
    }

    private static final Map<String, String> QUERIES = new Map<String, String>{
        'ApexClass' => 'SELECT Id, Name, NamespacePrefix, Status, LastModifiedDate FROM ApexClass ORDER BY Id',
        'Flow' => 'SELECT Id, DefinitionId, Definition.DeveloperName, Definition.NamespacePrefix, VersionNumber, Status, LastModifiedDate FROM Flow ORDER BY Id',
        'CustomField' => 'SELECT Id, DeveloperName, NamespacePrefix, TableEnumOrId, LastModifiedDate FROM CustomField ORDER BY Id'
    };
    private static final Map<String, String> PREFIXES = new Map<String, String>{
        'ApexClass' => '01p', 'Flow' => '301', 'CustomField' => '00N'
    };
    private MetadataToolingApiClient client;
    private String principalId;

    public MetadataEvidenceSource() {
        client = new MetadataToolingApiClient();
    }

    public MetadataEvidenceSource(String expectedPrincipalId) {
        this();
        principalId = expectedPrincipalId;
    }
    public void verifyMetadataAccess() { verifiedOrg(); client.verifyMetadataAccess(); }

    // Internal worker surface, not an Aura/invocable or viewer payload interface.
    public SourcePage readPage(String metadataKind, Cursor previous) {
        requireKind(metadataKind);
        validateCursor(metadataKind, previous);
        String orgId = verifiedOrg();
        if (previous != null && previous.orgId != orgId) {
            throw new SourceException('EVIDENCE_CURSOR_ORG_MISMATCH');
        }
        if (previous != null && previous.principalId != principalId) {
            throw new SourceException('EVIDENCE_SOURCE_PRINCIPAL_CHANGED');
        }
        MetadataToolingApiClient.ToolingQueryResult result = client.runBoundedQuery(
            QUERIES.get(metadataKind), previous == null ? null : previous.nextRecordsUrl
        );
        Integer priorRows = previous == null ? 0 : previous.rowsRead;
        if (previous != null && result.totalSize != previous.expectedTotal) {
            throw new SourceException('EVIDENCE_SOURCE_TOTAL_CHANGED');
        }
        if (result.records.size() > result.totalSize - priorRows) {
            throw new SourceException('EVIDENCE_SOURCE_COUNT_MISMATCH');
        }
        Integer rowsRead = priorRows + result.records.size();
        if ((result.done && rowsRead != result.totalSize)
            || (!result.done && (result.records.isEmpty() || rowsRead >= result.totalSize))) {
            throw new SourceException('EVIDENCE_SOURCE_COUNT_MISMATCH');
        }
        Set<String> pageIds = new Set<String>();
        for (Object raw : result.records) {
            Map<String, Object> record = (Map<String, Object>) raw;
            String sourceId = requireSourceId(metadataKind, record.get('Id'));
            if (!pageIds.add(sourceId)) {
                throw new SourceException('EVIDENCE_DUPLICATE_SOURCE');
            }
            requireSummary(metadataKind, record);
        }
        SourcePage page = new SourcePage();
        page.orgId = orgId;
        page.principalId = principalId;
        page.metadataKind = metadataKind;
        page.expectedTotal = result.totalSize;
        page.rowsRead = rowsRead;
        page.pagesRead = previous == null ? 1 : previous.pagesRead + 1;
        page.records = result.records;
        page.enumerationFinished = result.done;
        if (!result.done) {
            validateProgress(previous, result.nextRecordsUrl, rowsRead);
            page.next = new Cursor();
            page.next.orgId = orgId;
            page.next.principalId = principalId;
            page.next.metadataKind = metadataKind;
            page.next.apiVersion = MetadataToolingApiClient.sourceApiVersion();
            page.next.expectedTotal = result.totalSize;
            page.next.rowsRead = rowsRead;
            page.next.pagesRead = page.pagesRead;
            page.next.nextRecordsUrl = result.nextRecordsUrl;
        }
        return page;
    }

    // Exactly one definition per call; raw definitions are never persisted here.
    public Map<String, Object> readDefinition(String metadataKind, String sourceId) {
        requireKind(metadataKind);
        sourceId = requireSourceId(metadataKind, sourceId);
        verifiedOrg();
        String fields = metadataKind == 'ApexClass'
            ? 'Id, Name, NamespacePrefix, Body, LastModifiedDate'
            : 'Id, FullName, Metadata, LastModifiedDate';
        MetadataToolingApiClient.ToolingQueryResult result = client.runBoundedQuery(
            'SELECT ' + fields + ' FROM ' + metadataKind + ' WHERE Id = \''
                + String.escapeSingleQuotes(sourceId) + '\'', null
        );
        if (!result.done || result.totalSize != 1 || result.records.size() != 1) {
            throw new SourceException('EVIDENCE_DEFINITION_UNAVAILABLE');
        }
        Map<String, Object> record = (Map<String, Object>) result.records[0];
        if (requireSourceId(metadataKind, record.get('Id')) != sourceId) {
            throw new SourceException('EVIDENCE_DEFINITION_ID_MISMATCH');
        }
        requireText(record.get('LastModifiedDate'));
        if (metadataKind == 'ApexClass') {
            requireText(record.get('Name'));
            if (!(record.get('Body') instanceof String)) {
                throw new SourceException('EVIDENCE_DEFINITION_UNAVAILABLE');
            }
        } else {
            requireText(record.get('FullName'));
            if (!(record.get('Metadata') instanceof Map<String, Object>)) {
                throw new SourceException('EVIDENCE_DEFINITION_UNAVAILABLE');
            }
        }
        return record;
    }

    // Tooling can serialize a custom metadata owner's suffix as __c. Accept that
    // representation only when FieldDefinition binds the same native field ID.
    public Map<String,Object> canonicalFieldDefinition(Map<String,Object> summary,Map<String,Object> definition,MetadataEvidenceModel.Identity owner) {
        String fullName=(String)definition.get('FullName');
        if(owner==null||String.isBlank(fullName)) throw new SourceException('EVIDENCE_FIELD_OWNER_UNRESOLVED');
        if(fullName.startsWith(owner.qualifiedName+'.')) return definition;
        if(!owner.qualifiedName.endsWith('__mdt')||fullName.substringBefore('.')!=owner.qualifiedName.removeEnd('__mdt')+'__c')
            throw new SourceException('EVIDENCE_FIELD_OWNER_UNRESOLVED');
        String orgId=verifiedOrg();
        if(owner.orgId!=orgId) throw new SourceException('EVIDENCE_SOURCE_ORG_MISMATCH');
        String fieldName=fullName.substringAfter('.');
        String sourceId=requireSourceId('CustomField',summary.get('Id'));
        MetadataToolingApiClient.ToolingQueryResult result=client.runBoundedQuery(
            'SELECT DurableId, QualifiedApiName FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName = \''
            +String.escapeSingleQuotes(owner.qualifiedName)+'\' AND QualifiedApiName = \''+String.escapeSingleQuotes(fieldName)+'\'',null);
        if(!result.done||result.totalSize!=1||result.records.size()!=1) throw new SourceException('EVIDENCE_FIELD_BINDING_UNVERIFIABLE');
        Map<String,Object> field=(Map<String,Object>)result.records[0];
        String durableId=(String)field.get('DurableId');
        String nativeId=durableId==null?null:durableId.substringAfterLast('.');
        if(nativeId==null||nativeId.length()<15||!nativeId.substring(0,15).equals(sourceId.substring(0,15))
            ||(String)field.get('QualifiedApiName')!=fieldName) throw new SourceException('EVIDENCE_FIELD_BINDING_UNVERIFIABLE');
        Map<String,Object> canonical=new Map<String,Object>(definition);
        canonical.put('FullName',owner.qualifiedName+'.'+fieldName); return canonical;
    }
    public MetadataEvidenceModel.Identity readFieldOwner(String tableEnumOrId) {
        if (String.isBlank(tableEnumOrId) || !Pattern.matches('[A-Za-z0-9_]{1,255}', tableEnumOrId)) {
            throw new SourceException('EVIDENCE_FIELD_OWNER_UNRESOLVED');
        }
        String orgId = verifiedOrg();
        // EntityDefinition uses the 15-character custom-object DurableId.
        String durableId = Pattern.matches('01I[A-Za-z0-9]{12}([A-Za-z0-9]{3})?', tableEnumOrId)
            ? tableEnumOrId.substring(0, 15) : tableEnumOrId;
        MetadataToolingApiClient.ToolingQueryResult result = client.runBoundedQuery(
            'SELECT DurableId, QualifiedApiName, NamespacePrefix FROM EntityDefinition WHERE DurableId = \''
                + String.escapeSingleQuotes(durableId) + '\'', null
        );
        if (!result.done || result.totalSize != 1 || result.records.size() != 1) {
            throw new SourceException('EVIDENCE_FIELD_OWNER_UNRESOLVED');
        }
        Map<String, Object> record = (Map<String, Object>) result.records[0];
        requireText(record.get('QualifiedApiName'));
        return MetadataEvidenceModel.identity(orgId, 'Object', (String) record.get('NamespacePrefix'),
            (String) record.get('QualifiedApiName'), null);
    }

    private String verifiedOrg() {
        String orgId = String.valueOf((Id) client.readOrganizationId());
        if (orgId != String.valueOf(UserInfo.getOrganizationId())) {
            throw new SourceException('EVIDENCE_SOURCE_ORG_MISMATCH');
        }
        String actualPrincipal = client.readPrincipalId(orgId);
        if (principalId != null && principalId != actualPrincipal) {
            throw new SourceException('EVIDENCE_SOURCE_PRINCIPAL_CHANGED');
        }
        principalId = actualPrincipal;
        return orgId;
    }

    private static void requireKind(String metadataKind) {
        if (!QUERIES.containsKey(metadataKind)) {
            throw new SourceException('EVIDENCE_UNSUPPORTED_KIND');
        }
    }

    private static String requireSourceId(String metadataKind, Object value) {
        if (!(value instanceof String) || !Pattern.matches(
            PREFIXES.get(metadataKind) + '[A-Za-z0-9]{12}([A-Za-z0-9]{3})?', (String) value
        )) {
            throw new SourceException('EVIDENCE_INVALID_SOURCE_ID');
        }
        return String.valueOf((Id) ((String) value));
    }

    private static void requireSummary(String metadataKind, Map<String, Object> record) {
        requireText(record.get('LastModifiedDate'));
        if (metadataKind == 'ApexClass') {
            requireText(record.get('Name'));
        } else if (metadataKind == 'CustomField') {
            requireText(record.get('DeveloperName'));
            requireText(record.get('TableEnumOrId'));
        } else {
            requireText(record.get('DefinitionId'));
            if (!(record.get('Definition') instanceof Map<String, Object>)
                || !(record.get('VersionNumber') instanceof Integer)
                || (Integer) record.get('VersionNumber') < 1) {
                throw new SourceException('EVIDENCE_INVALID_SOURCE_RECORD');
            }
            requireText(((Map<String, Object>) record.get('Definition')).get('DeveloperName'));
        }
    }

    private static void requireText(Object value) {
        if (!(value instanceof String) || String.isBlank((String) value)) {
            throw new SourceException('EVIDENCE_INVALID_SOURCE_RECORD');
        }
    }

    private static void validateCursor(String metadataKind, Cursor cursor) {
        if (cursor != null && (cursor.metadataKind != metadataKind
            || cursor.apiVersion != MetadataToolingApiClient.sourceApiVersion()
            || String.isBlank(cursor.orgId) || String.isBlank(cursor.principalId) || String.isBlank(cursor.nextRecordsUrl)
            || cursor.expectedTotal == null || cursor.rowsRead == null || cursor.pagesRead == null
            || cursor.rowsRead < 1 || cursor.rowsRead >= cursor.expectedTotal
            || cursor.pagesRead < 1 || cursor.pagesRead > cursor.rowsRead)) {
            throw new SourceException('EVIDENCE_INVALID_CURSOR');
        }
    }

    private static void validateProgress(Cursor previous, String continuation, Integer rowsRead) {
        Integer separator = continuation.lastIndexOf('-');
        Long offset = Long.valueOf(continuation.substring(separator + 1));
        if (offset != Long.valueOf(String.valueOf(rowsRead))) {
            throw new SourceException('EVIDENCE_CURSOR_OFFSET_MISMATCH');
        }
        if (previous != null && continuation.substring(0, separator)
            != previous.nextRecordsUrl.substring(0, previous.nextRecordsUrl.lastIndexOf('-'))) {
            throw new SourceException('EVIDENCE_QUERY_LOCATOR_CHANGED');
        }
    }
}
