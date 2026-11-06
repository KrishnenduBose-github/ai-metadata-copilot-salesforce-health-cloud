public class MetadataTargetPage {
    @AuraEnabled public String status;
    @AuraEnabled public String message;
    @AuraEnabled public Id generationId;
    @AuraEnabled public Boolean paused;
    @AuraEnabled public Datetime lastVerified;
    @AuraEnabled public List<MetadataTargetOption> options=new List<MetadataTargetOption>();
    @AuraEnabled public String nextCursor;
}
