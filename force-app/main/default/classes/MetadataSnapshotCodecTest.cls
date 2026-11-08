@IsTest
private class MetadataSnapshotCodecTest {
    @IsTest static void fullDefinitionAndEscapes() {
        String prefix=''; for(Integer i=0;i<3100;i++) prefix+='a';
        Map<String,Object> summary=new Map<String,Object>{'Status'=>'Active'};
        String first=MetadataSnapshotCodec.definitionHash('ApexClass',summary,new Map<String,Object>{'Body'=>prefix+'one'});
        String second=MetadataSnapshotCodec.definitionHash('ApexClass',summary,new Map<String,Object>{'Body'=>prefix+'two'});
        System.assertNotEquals(first,second,'Changes beyond the legacy excerpt must be detected.');
        List<Object> entries=new List<Object>();
        for(Integer i=0;i<65;i++) entries.add(new Map<String,Object>{'id'=>i,'excerpt'=>'"\\\n'});
        List<String> payloads=MetadataSnapshotCodec.pack(entries,8192);
        System.assertEquals(2,payloads.size());
        Metadata_Snapshot_Part__c part=new Metadata_Snapshot_Part__c(Format_Version__c=MetadataSnapshotCodec.VERSION,
            Payload__c=payloads[0],Payload_Digest__c=MetadataEvidenceModel.digest(payloads[0]),Entry_Count__c=64,
            Payload_Characters__c=payloads[0].length(),Payload_Bytes__c=Blob.valueOf(payloads[0]).size());
        System.assertEquals(64,MetadataSnapshotCodec.unpack(part).size());
        part.Payload_Digest__c='bad';
        try { MetadataSnapshotCodec.unpack(part); System.assert(false); }
        catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('SNAPSHOT_PART_CORRUPT',expected.getMessage()); }
    }
    @IsTest static void metadataAndBounds() {
        Map<String,Object> definition=new Map<String,Object>{'Metadata'=>new Map<String,Object>{'formula'=>'1'}};
        String before=MetadataSnapshotCodec.definitionHash('CustomField',new Map<String,Object>(),definition);
        definition.put('Metadata',new Map<String,Object>{'formula'=>'2'});
        System.assertNotEquals(before,MetadataSnapshotCodec.definitionHash('CustomField',new Map<String,Object>(),definition));
        try { MetadataSnapshotCodec.pack(new List<Object>{'too long'},2); System.assert(false); }
        catch(MetadataSnapshotCodec.SnapshotException expected) { System.assertEquals('SNAPSHOT_ENTRY_TOO_LARGE',expected.getMessage()); }
    }
    @IsTest static void canonicalIdentityAndNonSemanticEnvelope() {
        MetadataEvidenceModel.Identity first=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Flow',null,'Example',1);
        MetadataEvidenceModel.Identity next=MetadataEvidenceModel.identity(UserInfo.getOrganizationId(),'Flow',null,'Example',2);
        System.assertNotEquals(MetadataSnapshotCodec.identityKey(first),MetadataSnapshotCodec.identityKey(next),'Flow versions must remain distinct.');
        Map<String,Object> summary=new Map<String,Object>{'Status'=>'Active'};
        String one=MetadataSnapshotCodec.definitionHash('ApexClass',summary,new Map<String,Object>{'Body'=>'complete','LastModifiedDate'=>'one','Id'=>'first'});
        String two=MetadataSnapshotCodec.definitionHash('ApexClass',summary,new Map<String,Object>{'Body'=>'complete','LastModifiedDate'=>'two','Id'=>'second'});
        System.assertEquals(one,two,'Transport identity/timestamp must not create semantic changes. Raw revalidation hashes remain separate.');
    }
    @IsTest static void typedAndUntypedMapsHaveTheSameDigest() {
        Map<String,Integer> typed=new Map<String,Integer>{'Flow'=>1,'ApexClass'=>3};
        Map<String,Object> decoded=new Map<String,Object>{'ApexClass'=>3,'Flow'=>1};
        System.assertEquals(MetadataSnapshotCodec.digest(typed),MetadataSnapshotCodec.digest(decoded));
    }
}
