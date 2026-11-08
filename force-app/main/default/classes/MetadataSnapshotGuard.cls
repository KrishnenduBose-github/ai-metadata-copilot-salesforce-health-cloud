public without sharing class MetadataSnapshotGuard {
    public static void controls(List<Metadata_Snapshot_Control__c> rows,Map<Id,Metadata_Snapshot_Control__c> oldRows,Boolean deleting) {
        if(!MetadataSnapshotLifecycle.internalWrite()) MetadataEvidenceAuthorization.requireAdministrator();
        Boolean invalid=false;
        for(Metadata_Snapshot_Control__c row:rows) {
            Metadata_Snapshot_Control__c old=oldRows==null?null:oldRows.get(row.Id);
            Boolean valid=!deleting && row.Org_Id__c==UserInfo.getOrganizationId();
            if(old==null) valid=valid && row.Active_Run__c==null && row.Current_Snapshot__c==null && row.Previous_Snapshot__c==null
                && row.Enabled__c==false && row.Paused__c==true && (row.Reserved_KB__c==null||row.Reserved_KB__c==0);
            else if(!MetadataSnapshotLifecycle.internalWrite()) valid=valid && row.Org_Id__c==old.Org_Id__c && row.Active_Run__c==old.Active_Run__c
                && row.Current_Snapshot__c==old.Current_Snapshot__c && row.Previous_Snapshot__c==old.Previous_Snapshot__c
                && row.Fence__c==old.Fence__c && row.Reserved_KB__c==old.Reserved_KB__c && old.Active_Run__c==null;
            if(!valid) { row.addError('Snapshot controls are org-scoped and lifecycle-owned.'); invalid=true; }
        }
        if(oldRows==null&&!deleting&&!invalid&&!MetadataRetentionService.reserveRecords(rows.size()))
            for(Metadata_Snapshot_Control__c row:rows) row.addError('Insufficient safe capacity for snapshot configuration.');
    }
    public static void runs(List<Metadata_Snapshot_Run__c> rows,Map<Id,Metadata_Snapshot_Run__c> oldRows,Boolean deleting) {
        for(Metadata_Snapshot_Run__c row:rows) {
            Metadata_Snapshot_Run__c old=oldRows==null?null:oldRows.get(row.Id);
            if(old!=null && old.Status__c=='Incomplete' && MetadataSnapshotLifecycle.cleanupWrite()) {
                Map<String,Object> before=new Map<String,Object>(old.getPopulatedFieldsAsMap());
                Map<String,Object> after=new Map<String,Object>(row.getPopulatedFieldsAsMap());
                before.remove('Cleanup_State__c'); after.remove('Cleanup_State__c');
                if(MetadataSnapshotCodec.digest(before)!=MetadataSnapshotCodec.digest(after)||deleting) row.addError('Only cleanup progress may change on an incomplete run.');
                continue;
            }
            Boolean valid=!deleting && MetadataSnapshotLifecycle.internalWrite() && row.Org_Id__c==UserInfo.getOrganizationId()
                && row.Control__c!=null && !String.isBlank(row.Run_Key__c);
            if(old!=null) valid=valid && old.Status__c!='Completed' && old.Status__c!='Incomplete' && row.Org_Id__c==old.Org_Id__c
                && row.Run_Key__c==old.Run_Key__c && row.Control__c==old.Control__c && row.Fence__c==old.Fence__c && row.Worker_Token__c==old.Worker_Token__c
                && (old.Principal_Id__c==null||row.Principal_Id__c==old.Principal_Id__c);
            else valid=valid && row.Status__c=='Queued';
            if(!valid) row.addError('Snapshot run history is immutable outside its owned lifecycle.');
        }
    }
    public static void parts(List<Metadata_Snapshot_Part__c> rows,Map<Id,Metadata_Snapshot_Part__c> oldRows,Boolean deleting) {
        Set<Id> runIds=new Set<Id>(); Set<Id> assessmentIds=new Set<Id>();
        for(Metadata_Snapshot_Part__c row:rows) { if(row.Run__c!=null) runIds.add(row.Run__c); if(row.Assessment__c!=null) assessmentIds.add(row.Assessment__c); }
        Map<Id,Metadata_Snapshot_Run__c> runs=new Map<Id,Metadata_Snapshot_Run__c>([SELECT Org_Id__c,Status__c,Stage__c FROM Metadata_Snapshot_Run__c WHERE Id IN :runIds]);
        Map<Id,Deployment_Assessment__c> assessments=new Map<Id,Deployment_Assessment__c>([SELECT Org_Id__c,Format_Version__c FROM Deployment_Assessment__c WHERE Id IN :assessmentIds]);
        for(Metadata_Snapshot_Part__c row:rows) {
            Metadata_Snapshot_Part__c old=oldRows==null?null:oldRows.get(row.Id);
            if(deleting&&MetadataSnapshotLifecycle.cleanupWrite()) {
                Metadata_Snapshot_Run__c parent=runs.get(row.Run__c);
                if(parent==null||parent.Status__c!='Incomplete'||parent.Org_Id__c!=UserInfo.getOrganizationId()
                    ||row.Snapshot__c!=null||row.Assessment__c!=null) row.addError('Published or referenced snapshot data cannot be cleaned.');
                continue;
            }
            Boolean valid=!deleting && row.Org_Id__c==UserInfo.getOrganizationId() && row.Format_Version__c==MetadataSnapshotCodec.VERSION;
            if(row.Assessment__c!=null) valid=valid && MetadataSnapshotReader.internalWrite() && old==null && row.Run__c==null && row.Snapshot__c==null
                && row.Part_Kind__c=='Findings' && assessments.containsKey(row.Assessment__c) && assessments.get(row.Assessment__c).Org_Id__c==row.Org_Id__c;
            else {
                Metadata_Snapshot_Run__c run=runs.get(row.Run__c);
                valid=valid && MetadataSnapshotLifecycle.internalWrite() && run!=null && run.Org_Id__c==row.Org_Id__c
                    && run.Status__c!='Completed' && run.Status__c!='Incomplete' && row.Part_Kind__c!='Findings';
                if(old!=null) {
                    valid=valid && old.Snapshot__c==null && row.Run__c==old.Run__c && row.Org_Id__c==old.Org_Id__c
                        && row.Part_Key__c==old.Part_Key__c && row.Part_Kind__c==old.Part_Kind__c && row.Sequence__c==old.Sequence__c;
                    if(run!=null && run.Stage__c=='PUBLISH') valid=valid && row.Snapshot__c!=null && row.Payload__c==old.Payload__c
                        && row.Payload_Digest__c==old.Payload_Digest__c && row.Entry_Count__c==old.Entry_Count__c
                        && row.Payload_Characters__c==old.Payload_Characters__c && row.Payload_Bytes__c==old.Payload_Bytes__c;
                    else valid=valid && row.Snapshot__c==null && (run==null||run.Stage__c!='VERIFY');
                } else valid=valid && row.Snapshot__c==null;
            }
            if(!valid) row.addError('Snapshot content is immutable and scoped to its owned parent.');
        }
    }
    public static void headers(List<Metadata_Snapshot__c> rows) {
        for(Metadata_Snapshot__c row:rows) if(row.Format_Version__c!=null && (!MetadataSnapshotLifecycle.internalWrite()
            || row.Format_Version__c!=MetadataSnapshotCodec.VERSION || row.Org_Id__c!=UserInfo.getOrganizationId()
            || row.Status__c!='Completed' || row.Capture_Run__c==null || row.Verified_At__c==null)) row.addError('Only verified lifecycle publication may create compact snapshots.');
    }
    public static void assessments(List<Deployment_Assessment__c> rows) {
        for(Deployment_Assessment__c row:rows) if(row.Format_Version__c!=null && (!MetadataSnapshotReader.internalWrite()
            || row.Org_Id__c!=UserInfo.getOrganizationId() || row.Source_Snapshot__c==null || row.Target_Snapshot__c==null)) row.addError('Saved comparison inputs are protected.');
    }
}
