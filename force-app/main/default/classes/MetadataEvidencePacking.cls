public class MetadataEvidencePacking {
    public class PackingException extends Exception {}
    public static final Integer MAX_CHARACTERS = 60000;

    public static List<String> pack(List<Object> entries) {
        List<String> parts = new List<String>();
        List<String> current = new List<String>();
        Integer characters = 2;
        for (Object entry : entries) {
            String serialized = JSON.serialize(entry);
            if (serialized.length() + 2 > MAX_CHARACTERS) throw new PackingException('EVIDENCE_ENTRY_TOO_LARGE');
            Integer addition = serialized.length() + (current.isEmpty() ? 0 : 1);
            if (characters + addition > MAX_CHARACTERS) {
                parts.add('[' + String.join(current, ',') + ']');
                current.clear();
                characters = 2;
                addition = serialized.length();
            }
            current.add(serialized);
            characters += addition;
        }
        if (!current.isEmpty()) parts.add('[' + String.join(current, ',') + ']');
        return parts;
    }

    public static List<Object> unpack(String payload, String expectedDigest) {
        if (payload == null || payload.length() > MAX_CHARACTERS
            || MetadataEvidenceModel.digest(payload) != expectedDigest) {
            throw new PackingException('EVIDENCE_PAYLOAD_DIGEST_MISMATCH');
        }
        Object decoded;
        try {
            decoded = JSON.deserializeUntyped(payload);
        } catch (JSONException invalid) {
            throw new PackingException('EVIDENCE_PAYLOAD_INVALID');
        }
        if (!(decoded instanceof List<Object>)) throw new PackingException('EVIDENCE_PAYLOAD_INVALID');
        return (List<Object>) decoded;
    }

    public static Metadata_Evidence_Part__c part(Id generationId, String generationKey,
        String partKind, String sourceKey, String bucket, Integer sequence, List<Object> entries) {
        List<String> payloads = pack(entries);
        if (payloads.size() != 1) throw new PackingException('EVIDENCE_PART_REQUIRES_SPLIT');
        String payload = payloads[0];
        return new Metadata_Evidence_Part__c(
            Generation__c=generationId, Org_Id__c=UserInfo.getOrganizationId(), Part_Kind__c=partKind,
            Source_Key__c=sourceKey, Bucket__c=bucket, Sequence__c=sequence,
            Entry_Count__c=entries.size(), Payload__c=payload, Payload_Digest__c=MetadataEvidenceModel.digest(payload),
            Part_Key__c=MetadataEvidenceModel.digest(JSON.serialize(new List<Object>{
                generationKey, partKind, sourceKey, bucket, sequence
            }))
        );
    }
}
