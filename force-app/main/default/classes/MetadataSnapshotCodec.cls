public class MetadataSnapshotCodec {
    public class SnapshotException extends Exception {}
    public static final String VERSION='snapshot-packed-v1';
    public static final Integer MAX_SOURCES=512;
    public static String digest(Object value) {
        // Normalize typed Apex maps/DTOs before sorting keys, including nested policy pins.
        Object normalized=JSON.deserializeUntyped(JSON.serialize(value));
        return MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(normalized));
    }
    public static String identityKey(MetadataEvidenceModel.Identity identity) {
        return digest(new List<Object>{VERSION,identity.orgId,identity.kind,identity.namespacePrefix,identity.qualifiedName,identity.flowVersion});
    }
    public static List<String> pack(List<Object> entries,Integer entryLimit) {
        List<String> output=new List<String>(); List<String> current=new List<String>(); Integer length=2;
        for(Object entry:entries) {
            String value=MetadataEvidenceModel.canonicalJson(entry);
            require(value.length()<=entryLimit && value.length()+2<=60000,'SNAPSHOT_ENTRY_TOO_LARGE');
            if(current.size()==64 || length+value.length()+(current.isEmpty()?0:1)>60000) {
                output.add('['+String.join(current,',')+']'); current.clear(); length=2;
            }
            length+=value.length()+(current.isEmpty()?0:1); current.add(value);
        }
        if(!current.isEmpty()) output.add('['+String.join(current,',')+']');
        return output;
    }
    public static List<Object> unpack(Metadata_Snapshot_Part__c part) {
        require(part.Format_Version__c==VERSION && part.Payload__c!=null && part.Payload__c.length()<=60000
            && MetadataEvidenceModel.digest(part.Payload__c)==part.Payload_Digest__c,'SNAPSHOT_PART_CORRUPT');
        Object decoded;
        try { decoded=JSON.deserializeUntyped(part.Payload__c); }
        catch(System.JSONException malformed) { throw new SnapshotException('SNAPSHOT_PART_CORRUPT'); }
        require(decoded instanceof List<Object>,'SNAPSHOT_PART_CORRUPT');
        List<Object> values=(List<Object>)decoded;
        require(values.size()<=64 && values.size()==part.Entry_Count__c
            && part.Payload_Characters__c==part.Payload__c.length()
            && part.Payload_Bytes__c==Blob.valueOf(part.Payload__c).size(),'SNAPSHOT_PART_CORRUPT');
        return values;
    }
    public static String definitionHash(String kind,Map<String,Object> summary,Map<String,Object> definition) {
        Object content=kind=='ApexClass'?definition.get('Body'):definition.get('Metadata');
        require((kind=='ApexClass' && content instanceof String)
            || (kind!='ApexClass' && content instanceof Map<String,Object>),'SNAPSHOT_DEFINITION_UNAVAILABLE');
        return digest(new List<Object>{VERSION,kind,summary.get('Status'),summary.get('VersionNumber'),content});
    }
    public static String excerpt(String kind,Map<String,Object> definition) {
        String value=kind=='ApexClass'?(String)definition.get('Body'):MetadataEvidenceModel.canonicalJson(definition.get('Metadata'));
        return value.left(512);
    }
    public static String root(List<Metadata_Snapshot_Part__c> parts) {
        List<String> values=new List<String>();
        for(Metadata_Snapshot_Part__c part:parts) values.add(part.Part_Key__c+':'+part.Payload_Digest__c);
        values.sort(); return digest(values);
    }
    public static void require(Boolean condition,String code) {
        if(condition!=true) throw new SnapshotException(code);
    }
    public static String failureCode(String message) {
        return message!=null&&Pattern.matches('(SNAPSHOT|EVIDENCE|TOOLING)_[A-Z0-9_]{1,64}',message)?message:'SNAPSHOT_CAPTURE_FAILED';
    }
}
