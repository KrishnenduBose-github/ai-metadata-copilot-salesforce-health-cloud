public without sharing class MetadataEvidenceFailedStaging {
    public class CleanupException extends Exception {}
    private static Set<Id> deletingIds=new Set<Id>();
    public class Batch {
        public Integer rows;
        public String digest;
        public List<Id> partIds=new List<Id>();
    }
    public static Boolean permitsDeletion(Id partId) { return deletingIds.contains(partId); }

    public static Batch preview(Id generationId) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Control__c owner=MetadataStorageBudget.lockOrg();
        checkEligibility(owner,generationId);
        return describe(loadParts(generationId));
    }
    public static Integer removeReviewedBatch(Id generationId,String expectedDigest) {
        MetadataEvidenceAuthorization.requireAdministrator();
        Metadata_Evidence_Control__c owner=MetadataStorageBudget.lockOrg();
        checkEligibility(owner,generationId);
        List<Metadata_Evidence_Part__c> parts=loadParts(generationId);
        Batch reviewed=describe(parts);
        if(String.isBlank(expectedDigest)||!reviewed.digest.equals(expectedDigest))
            throw new CleanupException('CLEANUP_REVIEW_CHANGED');
        if(parts.isEmpty()) return 0;
        Savepoint before=Database.setSavepoint();
        try {
            deletingIds.addAll(reviewed.partIds);
            delete parts;
        } catch(Exception failed) {
            Database.rollback(before);
            throw failed;
        } finally { deletingIds.clear(); }
        // Deletion never lowers accounting or alters durable evidence history.
        return parts.size();
    }
    private static void checkEligibility(Metadata_Evidence_Control__c owner,Id generationId) {
        if(owner.Id!=MetadataEvidenceAuthorization.visibleControl()) throw new CleanupException('CLEANUP_RESTRICTED');
        Metadata_Evidence_Control__c control=[SELECT Paused__c,Active_Run__c,Reserved_KB__c,Current_Generation__c,Previous_Generation__c
            FROM Metadata_Evidence_Control__c WHERE Id=:owner.Id];
        if(!control.Paused__c||control.Active_Run__c!=null||control.Reserved_KB__c!=0)
            throw new CleanupException('CLEANUP_REQUIRES_IDLE_PAUSE');
        List<Metadata_Evidence_Generation__c> generations=[SELECT Id,Org_Id__c,Status__c,Run__c,
            Run__r.Status__c,Run__r.Control__c,Run__r.Generation__c FROM Metadata_Evidence_Generation__c WHERE Id=:generationId FOR UPDATE];
        if(generations.size()!=1) throw new CleanupException('CLEANUP_RESTRICTED');
        Metadata_Evidence_Generation__c generation=generations[0];
        if(generation.Org_Id__c!=UserInfo.getOrganizationId()||generation.Status__c!='Incomplete'
            ||generation.Run__r.Status__c!='Incomplete'||generation.Run__r.Control__c!=owner.Id
            ||generation.Run__r.Generation__c!=generationId||control.Current_Generation__c==generationId
            ||control.Previous_Generation__c==generationId
            ||[SELECT COUNT() FROM Metadata_Evidence_Reference__c WHERE Generation__c=:generationId]>0)
            throw new CleanupException('CLEANUP_PROTECTED_GENERATION');
    }
    private static List<Metadata_Evidence_Part__c> loadParts(Id generationId) {
        return [SELECT Id,Generation__c,Org_Id__c,Part_Key__c,Payload_Digest__c,Part_Kind__c,LastModifiedDate
            FROM Metadata_Evidence_Part__c WHERE Generation__c=:generationId ORDER BY Id LIMIT 25];
    }
    private static Batch describe(List<Metadata_Evidence_Part__c> parts) {
        Batch result=new Batch(); result.rows=parts.size(); List<Object> proof=new List<Object>();
        for(Metadata_Evidence_Part__c part:parts) {
            if(part.Org_Id__c!=UserInfo.getOrganizationId()) throw new CleanupException('CLEANUP_RESTRICTED');
            result.partIds.add(part.Id);
            proof.add(new List<Object>{part.Id,part.Generation__c,part.Part_Key__c,part.Payload_Digest__c,part.Part_Kind__c,part.LastModifiedDate});
        }
        result.digest=MetadataEvidenceModel.digest(JSON.serialize(proof)); return result;
    }
}
