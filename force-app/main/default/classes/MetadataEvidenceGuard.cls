public without sharing class MetadataEvidenceGuard {
    public static void control(List<Metadata_Evidence_Control__c> rows,Map<Id,Metadata_Evidence_Control__c> oldRows,Boolean deleting) {
        if(deleting) { for(SObject row:rows) row.addError('Evidence control history cannot be deleted.'); return; }
        if(!MetadataEvidenceCapture.internalWrite()&&!MetadataStorageBudget.internalWrite()&&!MetadataRefreshPreparation.internalWrite()) MetadataEvidenceAuthorization.requireAdministrator();
        Set<Id> generationIds=new Set<Id>();
        for(Metadata_Evidence_Control__c row:rows) {
            if(row.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())) row.addError('Evidence org isolation violation.');
            Metadata_Evidence_Control__c old=oldRows==null?null:oldRows.get(row.Id);
            if(!MetadataStorageBudget.internalWrite()
                && row.Snapshot_Storage_Measured_At__c!=(old==null?null:old.Snapshot_Storage_Measured_At__c))
                row.addError('Snapshot storage readings are controlled by the budget module.');
            if(!MetadataRefreshPreparation.internalWrite()&&row.Refresh_Preparation__c!=(old==null?null:old.Refresh_Preparation__c))
                row.addError('Refresh preparation is controlled by the refresh module.');
            if(oldRows!=null) {
                if(!MetadataStorageBudget.internalWrite()&&(row.Storage_High_Water_KB__c!=old.Storage_High_Water_KB__c
                    ||row.Storage_Observed_At__c!=old.Storage_Observed_At__c)) row.addError('Storage accounting is controlled by the budget module.');
                if(!MetadataRefreshPreparation.internalWrite()&&MetadataRefreshPreparation.active(MetadataRefreshPreparation.decode(old.Refresh_Preparation__c))
                    &&(row.Enabled__c!=old.Enabled__c||row.Paused__c!=old.Paused__c||row.Policy__c!=old.Policy__c
                        ||row.Policy_Version__c!=old.Policy_Version__c||row.Scope_Version__c!=old.Scope_Version__c
                        ||row.Refresh_Storage_Enabled__c!=old.Refresh_Storage_Enabled__c||row.Storage_Reserve_KB__c!=old.Storage_Reserve_KB__c))
                    row.addError('Cancel refresh preparation before changing its policy.');
                if(old.Org_Id__c!=row.Org_Id__c) row.addError('Evidence org identity is immutable.');
                if(!MetadataEvidenceCapture.internalWrite()&&(row.Current_Generation__c!=old.Current_Generation__c
                    ||(row.Previous_Generation__c!=old.Previous_Generation__c&&!MetadataRefreshPreparation.internalWrite())||row.Active_Run__c!=old.Active_Run__c
                    ||row.Fence__c!=old.Fence__c||row.Reserved_KB__c!=old.Reserved_KB__c)) {
                    row.addError('Evidence ownership and publication are controlled by the evidence module.');
                }
                if(!MetadataEvidenceCapture.internalWrite()&&old.Active_Run__c!=null&&(row.Paused__c!=old.Paused__c
                    ||row.Enabled__c!=old.Enabled__c||row.Policy__c!=old.Policy__c||row.Policy_Version__c!=old.Policy_Version__c
                    ||row.Scope_Version__c!=old.Scope_Version__c||row.Storage_Reserve_KB__c!=old.Storage_Reserve_KB__c
                    ||row.Heartbeat_Timeout_Seconds__c!=old.Heartbeat_Timeout_Seconds__c||row.Queue_Timeout_Seconds__c!=old.Queue_Timeout_Seconds__c)) {
                    row.addError('Pause the active run through the evidence controls before changing its policy.');
                }
            } else if(row.Current_Generation__c!=null||row.Previous_Generation__c!=null||row.Active_Run__c!=null) {
                row.addError('New evidence controls must have no generation or active run.');
            }
            if(row.Current_Generation__c!=null) generationIds.add(row.Current_Generation__c);
            if(row.Previous_Generation__c!=null) generationIds.add(row.Previous_Generation__c);
        }
        Map<Id,Metadata_Evidence_Generation__c> generations=new Map<Id,Metadata_Evidence_Generation__c>(
            [SELECT Id,Org_Id__c,Status__c,Payload_Retired_At__c FROM Metadata_Evidence_Generation__c WHERE Id IN :generationIds]);
        for(Metadata_Evidence_Control__c row:rows) {
            for(Id id:new List<Id>{row.Current_Generation__c,row.Previous_Generation__c}) {
                if(id!=null&&(generations.get(id)==null||generations.get(id).Status__c!='Published'||generations.get(id).Payload_Retired_At__c!=null||generations.get(id).Org_Id__c!=row.Org_Id__c)) {
                    row.addError('Only a verified published generation in the same org can be selected.');
                }
            }
        }
    }

    public static void generation(List<Metadata_Evidence_Generation__c> rows,Map<Id,Metadata_Evidence_Generation__c> oldRows,Boolean deleting) {
        for(Metadata_Evidence_Generation__c row:rows) {
            Metadata_Evidence_Generation__c old=oldRows==null?null:oldRows.get(row.Id);
            if(!deleting&&old!=null&&MetadataEvidenceRetention.permitsRetirement(row.Id)) {
                Set<String> automatic=new Set<String>{'payload_retired_at__c','lastmodifieddate','lastmodifiedbyid','systemmodstamp'};
                for(String field:Schema.SObjectType.Metadata_Evidence_Generation__c.fields.getMap().keySet()) {
                    if(!automatic.contains(field.toLowerCase())&&row.get(field)!=old.get(field))
                        row.addError('Only payload retirement may change.');
                }
                if(old.Payload_Retired_At__c!=null||row.Payload_Retired_At__c==null) row.addError('Payload retirement is single use.');
                continue;
            }
            if(row.Payload_Retired_At__c!=(old==null?null:old.Payload_Retired_At__c)) row.addError('Payload retirement is controlled.');
            if(deleting||!MetadataEvidenceCapture.internalWrite()||row.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())
                ||(old!=null&&(old.Status__c=='Published'||old.Status__c=='Incomplete'))
                ||(old==null&&row.Status__c!='Staging')
                ||(old!=null&&(old.Org_Id__c!=row.Org_Id__c||old.Generation_Key__c!=row.Generation_Key__c||old.Run__c!=row.Run__c))) {
                row.addError('Evidence generations are immutable and controlled by the evidence module.');
            }
        }
    }

    public static void parts(List<Metadata_Evidence_Part__c> rows,Map<Id,Metadata_Evidence_Part__c> oldRows,Boolean deleting) {
        Set<Id> parentIds=new Set<Id>();
        for(Metadata_Evidence_Part__c row:rows) {
            parentIds.add(row.Generation__c);
            if(oldRows!=null) parentIds.add(oldRows.get(row.Id).Generation__c);
        }
        Map<Id,Metadata_Evidence_Generation__c> parents=new Map<Id,Metadata_Evidence_Generation__c>(
            [SELECT Id,Org_Id__c,Status__c FROM Metadata_Evidence_Generation__c WHERE Id IN :parentIds]);
        for(Metadata_Evidence_Part__c row:rows) {
            Metadata_Evidence_Generation__c parent=parents.get(row.Generation__c);
            Metadata_Evidence_Part__c old=oldRows==null?null:oldRows.get(row.Id);
            if(deleting&&MetadataEvidenceRetention.permitsDeletion(row.Id)&&parent!=null
                &&new Set<String>{'Published','Incomplete'}.contains(parent.Status__c)
                &&parent.Org_Id__c==UserInfo.getOrganizationId()&&row.Org_Id__c==parent.Org_Id__c) continue;
            if(deleting&&MetadataEvidenceFailedStaging.permitsDeletion(row.Id)&&parent!=null
                &&parent.Status__c=='Incomplete'&&parent.Org_Id__c==UserInfo.getOrganizationId()
                &&row.Org_Id__c==parent.Org_Id__c) continue;
            if(!MetadataEvidenceCapture.internalWrite()||parent==null||parent.Status__c!='Staging'
                ||parent.Org_Id__c!=row.Org_Id__c||row.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())
                ||(old!=null&&(old.Generation__c!=row.Generation__c||old.Part_Key__c!=row.Part_Key__c||old.Org_Id__c!=row.Org_Id__c))
                ||(deleting&&row.Part_Kind__c!='Work')) row.addError('Evidence content is immutable outside owned staging work.');
        }
    }

    public static void runs(List<Metadata_Evidence_Run__c> rows,Map<Id,Metadata_Evidence_Run__c> oldRows,Boolean deleting) {
        for(Metadata_Evidence_Run__c row:rows) {
            Metadata_Evidence_Run__c old=oldRows==null?null:oldRows.get(row.Id);
            if(deleting||!MetadataEvidenceCapture.internalWrite()||row.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())
                ||(old!=null&&(old.Status__c=='Incomplete'||old.Status__c=='Published'))
                ||(old!=null&&(old.Run_Key__c!=row.Run_Key__c||old.Org_Id__c!=row.Org_Id__c||old.Control__c!=row.Control__c))) {
                row.addError('Evidence runs are durable controlled history.');
            }
        }
    }

    public static void references(List<Metadata_Evidence_Reference__c> rows,Boolean inserting) {
        for(Metadata_Evidence_Reference__c row:rows) if(!inserting||!MetadataEvidenceCapture.internalWrite()
            ||row.Org_Id__c!=String.valueOf(UserInfo.getOrganizationId())) row.addError('Evidence references are protected.');
    }
}
