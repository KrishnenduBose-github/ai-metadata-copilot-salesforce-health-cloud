public without sharing class MetadataUsageEvidence {
    public static void validateSelection(Id generationId,String identityKey,String kind,String alias) {
        MetadataEvidenceReader.Context scope=MetadataEvidenceReader.context();
        List<String> targets=MetadataEvidenceReader.resolve(scope,kind,alias);
        if(generationId==null||scope.generation.Id!=generationId||targets.size()!=1||targets[0]!=identityKey) {
            throw new AuraHandledException('The verified catalog changed. Choose your metadata again.');
        }
    }
    public static MetadataTargetPage findTargets(String kind,String objectApiName,String queryText,Id expectedGenerationId,String cursor,Integer pageSize) {
        return MetadataEvidenceReader.targets(kind,objectApiName,queryText,expectedGenerationId,cursor,pageSize);
    }
    public class RunStatus {
        @AuraEnabled public Id runId;
        @AuraEnabled public String status;
        @AuraEnabled public String stage;
        @AuraEnabled public String failureCode;
        @AuraEnabled public Boolean paused;
        @AuraEnabled public Id currentGenerationId;
        @AuraEnabled public Datetime lastVerified;
        @AuraEnabled public Boolean preparing;
        @AuraEnabled public String preparationStage;
        @AuraEnabled public String preparationMessage;
        @AuraEnabled public Datetime nextCheckAt;
        @AuraEnabled public Decimal availableKb;
        @AuraEnabled public Decimal requiredKb;
        @AuraEnabled public Datetime payloadRetiredAt;
    }
    public static RunStatus requestRefresh() {
        Id visible=MetadataEvidenceAuthorization.visibleControl();
        Metadata_Evidence_Control__c control=[SELECT Refresh_Storage_Enabled__c FROM Metadata_Evidence_Control__c WHERE Id=:visible];
        if(control.Refresh_Storage_Enabled__c) MetadataRefreshPreparation.request(false);
        else MetadataEvidenceCapture.request();
        return status();
    }
    public static void pause() { MetadataEvidenceCapture.pause(); }
    public static void recoverExpiredRun() { MetadataEvidenceCapture.recover(); }
    public static RunStatus status() {
        Id controlId=MetadataEvidenceAuthorization.visibleControl();
        Metadata_Evidence_Control__c control=[SELECT Refresh_Preparation__c,Active_Run__c,Paused__c,Current_Generation__c,Current_Generation__r.Verified_At__c
            FROM Metadata_Evidence_Control__c WHERE Id=:controlId];
        RunStatus result=new RunStatus();
        result.paused=control.Paused__c; result.currentGenerationId=control.Current_Generation__c;
        result.lastVerified=control.Current_Generation__r==null?null:control.Current_Generation__r.Verified_At__c;
        result.runId=control.Active_Run__c;
        result.status=control.Paused__c?'Paused':control.Current_Generation__c==null?'Unavailable':'Published';
        if(result.runId!=null) {
            Metadata_Evidence_Run__c evidenceRun=[SELECT Status__c,Stage__c,Failure_Code__c FROM Metadata_Evidence_Run__c WHERE Id=:result.runId];
            result.status=evidenceRun.Status__c; result.stage=evidenceRun.Stage__c; result.failureCode=evidenceRun.Failure_Code__c;
        }
        MetadataRefreshPreparation.State preparation=MetadataRefreshPreparation.decode(control.Refresh_Preparation__c);
        result.preparing=MetadataRefreshPreparation.active(preparation);
        if(preparation!=null) {
            result.preparationStage=preparation.stage; result.preparationMessage=preparation.message;
            result.nextCheckAt=preparation.nextCheckAt; result.availableKb=preparation.availableKb; result.requiredKb=preparation.requiredKb;
            if(result.preparing) result.status='Preparing';
        }
        return result;
    }
    public static List<RunStatus> history() {
        Id controlId=MetadataEvidenceAuthorization.visibleControl();
        List<RunStatus> history=new List<RunStatus>();
        for(Metadata_Evidence_Run__c evidenceRun:[SELECT Id,Status__c,Stage__c,Failure_Code__c,Generation__r.Payload_Retired_At__c FROM Metadata_Evidence_Run__c
            WHERE Control__c=:controlId ORDER BY CreatedDate DESC LIMIT 50]) {
            RunStatus result=new RunStatus(); result.runId=evidenceRun.Id; result.status=evidenceRun.Status__c;
            result.stage=evidenceRun.Stage__c; result.failureCode=evidenceRun.Failure_Code__c;
            result.payloadRetiredAt=evidenceRun.Generation__r==null?null:evidenceRun.Generation__r.Payload_Retired_At__c; history.add(result);
        }
        return history;
    }
    public static MetadataEvidenceReader.Result whereUsed(String kind,String alias,String cursor,Integer pageSize,
        List<String> sourceTypes,List<String> usageTypes) {
        return MetadataEvidenceReader.whereUsed(kind,alias,cursor,pageSize,sourceTypes,usageTypes);
    }
    public static MetadataEvidenceReader.Result unusedCandidates() {
        try { MetadataEvidenceReader.context(); }
        catch(MetadataEvidenceAuthorization.AccessException denied) { return MetadataEvidenceReader.unavailable('Restricted','Evidence access is restricted.'); }
        catch(MetadataEvidenceReader.ReadException notAvailable) { return MetadataEvidenceReader.unavailable('Unavailable',notAvailable.getMessage()); }
        return MetadataEvidenceReader.unavailable('CoverageUnknown','Unused candidates are unavailable because relevant dynamic and unsupported referrer coverage remains unknown.');
    }
    public static AiMetadataCopilotModels.DependencyGraphResponse explore(String rootKey,Integer depth,String direction,
        List<String> metadataTypes,Boolean hideLowConfidence) {
        return new MetadataEvidenceGraph().build(rootKey,depth,direction,metadataTypes,hideLowConfidence);
    }
}
