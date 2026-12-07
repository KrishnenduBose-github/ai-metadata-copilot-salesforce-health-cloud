public without sharing class MetadataSnapshotReader {
    private static Boolean writing=false;
    public static Boolean internalWrite() { return writing; }
    public class View {
        public Metadata_Snapshot__c header;
        public List<Metadata_Component_Version__c> versions=new List<Metadata_Component_Version__c>();
        public Boolean restricted=false;
        public Boolean coverageComplete=false;
        public Boolean approvedPartialCoverage=false;
        public String policyDigest;
    }
    public static void requireOrg() {
        MetadataEvidenceAuthorization.requireViewer(); MetadataEvidenceAuthorization.visibleControl();
        MetadataSnapshotCodec.require(MetadataEvidenceAuthorization.canReadFields(Schema.sObjectType.Metadata_Snapshot_Control__c,
            new List<String>{'Org_Id__c'}),'SNAPSHOT_RESTRICTED');
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot_Control__c> controls=[SELECT Id FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId WITH USER_MODE];
        MetadataSnapshotCodec.require(controls.size()==1,'SNAPSHOT_RESTRICTED');
    }
    public static View read(String key) {
        requireOrg();
        MetadataSnapshotCodec.require(!String.isBlank(key),'SNAPSHOT_SELECTION_REQUIRED');
        MetadataSnapshotCodec.require(MetadataEvidenceAuthorization.canReadFields(Schema.sObjectType.Metadata_Snapshot__c,
            new List<String>{'Snapshot_Key__c','Source_Org_Label__c','Status__c','Completed_On__c'}),'SNAPSHOT_RESTRICTED');
        List<Metadata_Snapshot__c> visible=[SELECT Id,Snapshot_Key__c,Source_Org_Label__c,Status__c,Completed_On__c
            FROM Metadata_Snapshot__c WHERE Snapshot_Key__c=:key WITH USER_MODE LIMIT 1];
        MetadataSnapshotCodec.require(visible.size()==1,'SNAPSHOT_UNAVAILABLE');
        Id snapshotId=visible[0].Id;
        List<Metadata_Snapshot__c> headers=[SELECT Id,Snapshot_Key__c,Source_Org_Label__c,Status__c,Completed_On__c,Verified_At__c,Org_Id__c,
            Capture_Run__c,Format_Version__c,Coverage_Status__c,Manifest_Digest__c,Content_Root__c,Part_Count__c,Included_Count__c,Principal_Id__c,
            Capture_Run__r.Policy_Digest__c,Capture_Run__r.Status__c,Capture_Run__r.Snapshot__c,Capture_Run__r.Continuation__c
            FROM Metadata_Snapshot__c WHERE Id=:snapshotId];
        View view=new View(); view.header=headers[0];
        MetadataSnapshotCodec.require(view.header.Org_Id__c==UserInfo.getOrganizationId() && view.header.Status__c=='Completed'
            && view.header.Format_Version__c==MetadataSnapshotCodec.VERSION && view.header.Verified_At__c!=null
            && view.header.Capture_Run__r.Status__c=='Completed' && view.header.Capture_Run__r.Snapshot__c==view.header.Id,'SNAPSHOT_LEGACY_UNVERIFIED');
        List<Metadata_Snapshot_Part__c> parts=[SELECT Part_Key__c,Payload_Digest__c,Part_Kind__c,Payload_Characters__c FROM Metadata_Snapshot_Part__c WHERE Snapshot__c=:snapshotId AND Run__c=:view.header.Capture_Run__c];
        MetadataSnapshotCodec.require(parts.size()==view.header.Part_Count__c && MetadataSnapshotCodec.root(parts)==view.header.Content_Root__c,'SNAPSHOT_PART_CORRUPT');
        List<Object> manifests=MetadataSnapshotLifecycle.entries(view.header.Capture_Run__c,'Manifest');
        MetadataSnapshotCodec.require(manifests.size()==1&&MetadataSnapshotCodec.digest(manifests[0])==view.header.Manifest_Digest__c,'SNAPSHOT_MANIFEST_MISMATCH');
        Map<String,Object> manifest=(Map<String,Object>)manifests[0];
        view.policyDigest=MetadataSnapshotCodec.digest(new List<Object>{view.header.Capture_Run__r.Policy_Digest__c,
            manifest.get('sourceApiVersion'),manifest.get('identityVersion'),manifest.get('checksumVersion'),manifest.get('canonicalizationVersion')});
        List<Object> coverageEntries=MetadataSnapshotLifecycle.entries(view.header.Capture_Run__c,'Coverage');
        MetadataSnapshotCodec.require(coverageEntries.size()==1,'SNAPSHOT_MANIFEST_MISMATCH');
        Map<String,Object> coverage=(Map<String,Object>)coverageEntries[0];
        String coverageStatus=(String)coverage.get('status');
        MetadataSnapshotCodec.require(coverageStatus==view.header.Coverage_Status__c&&coverage.get('negativeClaimsAllowed')==false,
            'SNAPSHOT_MANIFEST_MISMATCH');
        Object excludedValue=coverage.get('excluded');
        MetadataSnapshotCodec.require(excludedValue instanceof List<Object>,'SNAPSHOT_MANIFEST_MISMATCH');
        List<Object> excluded=(List<Object>)excludedValue;
        MetadataSnapshotCodec.require(manifest.get('policy') instanceof Map<String,Object>,'SNAPSHOT_MANIFEST_MISMATCH');
        Map<String,Object> policy=(Map<String,Object>)manifest.get('policy');
        List<MetadataEvidenceCoverage.Pin> approvedPins=new List<MetadataEvidenceCoverage.Pin>();
        if(policy.containsKey('ownerExceptions')) {
            MetadataSnapshotCodec.require(policy.get('exceptionVersion')=='snapshot-owner-exceptions-v1'
                && policy.get('exceptionOrgId')==String.valueOf(UserInfo.getOrganizationId()),'SNAPSHOT_EXCEPTION_POLICY_INVALID');
            try {
                approvedPins=(List<MetadataEvidenceCoverage.Pin>)JSON.deserialize(JSON.serialize(policy.get('ownerExceptions')),
                    List<MetadataEvidenceCoverage.Pin>.class);
                MetadataEvidenceCoverage.validate(approvedPins);
            } catch(System.JSONException malformed) {
                throw new MetadataSnapshotCodec.SnapshotException('SNAPSHOT_EXCEPTION_POLICY_INVALID');
            } catch(MetadataEvidenceCoverage.CoverageException invalid) {
                throw new MetadataSnapshotCodec.SnapshotException('SNAPSHOT_EXCEPTION_POLICY_INVALID');
            }
        }
        MetadataSnapshotCodec.require(MetadataSnapshotCodec.digest(excluded)==MetadataSnapshotCodec.digest(approvedPins),
            'SNAPSHOT_MANIFEST_MISMATCH');
        Boolean hasUnsupportedTypes=false;
        if(coverage.containsKey('unsupportedTypes')) {
            Object unsupportedValue=coverage.get('unsupportedTypes');
            MetadataSnapshotCodec.require(unsupportedValue instanceof List<Object>,'SNAPSHOT_MANIFEST_MISMATCH');
            Set<String> unsupportedTypes=new Set<String>();
            for(Object rawType:(List<Object>)unsupportedValue) {
                MetadataSnapshotCodec.require(rawType instanceof String&&Pattern.matches('[A-Za-z][A-Za-z0-9_]{0,79}',(String)rawType)
                    && unsupportedTypes.add((String)rawType),'SNAPSHOT_MANIFEST_MISMATCH');
            }
            hasUnsupportedTypes=!unsupportedTypes.isEmpty();
        }
        if(coverageStatus=='Complete') {
            MetadataSnapshotCodec.require(approvedPins.isEmpty()&&!hasUnsupportedTypes,'SNAPSHOT_MANIFEST_MISMATCH');
            view.coverageComplete=true;
        } else if(coverageStatus=='Unknown') {
            MetadataSnapshotCodec.require(!approvedPins.isEmpty()||hasUnsupportedTypes,'SNAPSHOT_COVERAGE_UNSUPPORTED');
            view.approvedPartialCoverage=true;
        } else {
            throw new MetadataSnapshotCodec.SnapshotException('SNAPSHOT_COVERAGE_UNSUPPORTED');
        }
        Decimal characters=0;
        for(Metadata_Snapshot_Part__c part:parts) if(part.Part_Kind__c=='Items') characters+=part.Payload_Characters__c;
        MetadataSnapshotCodec.require(characters*4+500000<Limits.getLimitHeapSize()-Limits.getHeapSize(),'SNAPSHOT_READ_BUDGET');
        Set<String> keys=new Set<String>();
        for(Metadata_Snapshot_Part__c part:[SELECT Payload__c,Payload_Digest__c,Payload_Characters__c,Payload_Bytes__c,Entry_Count__c,Format_Version__c
            FROM Metadata_Snapshot_Part__c WHERE Snapshot__c=:snapshotId AND Part_Kind__c='Items' ORDER BY Sequence__c]) {
          for(Object raw:MetadataSnapshotCodec.unpack(part)) {
            Map<String,Object> item=(Map<String,Object>)raw; String expected=(String)item.remove('entryDigest');
            MetadataSnapshotCodec.require(expected==MetadataSnapshotCodec.digest(item),'SNAPSHOT_ENTRY_CORRUPT');
            MetadataEvidenceModel.Identity identity=(MetadataEvidenceModel.Identity)JSON.deserialize(JSON.serialize(item.get('identity')),MetadataEvidenceModel.Identity.class);
            MetadataSnapshotCodec.require(identity.orgId==UserInfo.getOrganizationId() && keys.add(identity.key)
                && identity.key==MetadataSnapshotCodec.identityKey(identity),'SNAPSHOT_IDENTITY_MISMATCH');
            if(!MetadataEvidenceAuthorization.canInspect(identity)) { view.restricted=true; continue; }
            view.versions.add(new Metadata_Component_Version__c(Snapshot_Key__c=key,Metadata_Key__c=identity.key,
                Metadata_Type__c=identity.kind,Api_Name__c=identity.qualifiedName,Checksum__c=(String)item.get('checksum'),
                Definition_Snippet__c=(String)item.get('excerpt')));
          }
        }
        MetadataSnapshotCodec.require(keys.size()==view.header.Included_Count__c,'SNAPSHOT_INVENTORY_MISMATCH');
        return view;
    }
    public static AiMetadataCopilotModels.SnapshotSummary summary(Id snapshotId) {
        requireOrg();
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot__c> rows=[SELECT Snapshot_Key__c,Source_Org_Label__c,Completed_On__c,Status__c FROM Metadata_Snapshot__c
            WHERE Id=:snapshotId AND Org_Id__c=:orgId AND Format_Version__c='snapshot-packed-v1' WITH USER_MODE];
        MetadataSnapshotCodec.require(rows.size()==1,'SNAPSHOT_UNAVAILABLE');
        return safeSummary(rows[0]);
    }
    public static AiMetadataCopilotModels.SnapshotSummary safeSummary(Metadata_Snapshot__c header) {
        AiMetadataCopilotModels.SnapshotSummary result=new AiMetadataCopilotModels.SnapshotSummary();
        result.snapshotKey=header.Snapshot_Key__c; result.label=header.Source_Org_Label__c;
        result.status='Completed'; result.verified=true; result.legacyUnverified=false;
        // History lists do not prove visibility of every packed item; never leak internal counts.
        result.componentCount=null; result.capturedOn=header.Completed_On__c;
        result.coverageStatus='NotAssessed';
        result.readinessStatus='NotAssessed'; return result;
    }
    public static String readiness(View target) {
        if(target.restricted) return 'SNAPSHOT_RESTRICTED_COVERAGE';
        if(target.header.Coverage_Status__c!='Complete') return 'SNAPSHOT_UNKNOWN_COVERAGE';
        MetadataSnapshotLifecycle.State state=(MetadataSnapshotLifecycle.State)JSON.deserialize(target.header.Capture_Run__r.Continuation__c,MetadataSnapshotLifecycle.State.class);
        Object configured=state.policy().get('maxReadinessAgeSeconds');
        if(!(configured instanceof Integer) || (Integer)configured<1 || (Integer)configured>86400) return 'SNAPSHOT_FRESHNESS_POLICY_REQUIRED';
        if(target.header.Verified_At__c.addSeconds((Integer)configured)<System.now()) return 'SNAPSHOT_READINESS_EXPIRED';
        String orgId=UserInfo.getOrganizationId();
        List<Metadata_Snapshot_Control__c> controls=[SELECT Current_Snapshot__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c=:orgId];
        if(controls[0].Current_Snapshot__c!=target.header.Id) return 'SNAPSHOT_TARGET_SUPERSEDED';
        Map<String,String> expected=new Map<String,String>();
        for(Object raw:MetadataSnapshotLifecycle.entries(target.header.Capture_Run__c,'Inventory')) {
            Map<String,Object> summary=(Map<String,Object>)((Map<String,Object>)raw).get('summary');
            expected.put((String)summary.get('Id'),MetadataSnapshotCodec.digest(summary));
        }
        Set<String> seen=new Set<String>(); MetadataEvidenceSource source=new MetadataEvidenceSource(target.header.Principal_Id__c);
        source.verifyMetadataAccess();
        for(String kind:new List<String>{'ApexClass','Flow','CustomField'}) {
            MetadataEvidenceSource.Cursor cursor; Integer pages=0;
            do {
                MetadataEvidenceSource.SourcePage page=source.readPage(kind,cursor);
                MetadataSnapshotCodec.require(++pages<=9,'SNAPSHOT_SOURCE_BOUND');
                for(Object raw:page.records) {
                    Map<String,Object> summary=(Map<String,Object>)raw; String id=(String)summary.get('Id');
                    if(!seen.add(id)||expected.get(id)!=MetadataSnapshotCodec.digest(summary)) return 'SNAPSHOT_SOURCE_CHANGED';
                }
                cursor=page.next;
            } while(cursor!=null);
        }
        return seen==expected.keySet()?null:'SNAPSHOT_SOURCE_CHANGED';
    }
    public static void persist(AiMetadataCopilotModels.DeploymentCompareResponse response,View source,View target) {
        response.assessmentSaved=false;
        if(!MetadataEvidenceAuthorization.canCreateFields(Schema.sObjectType.Deployment_Assessment__c,
            new List<String>{'Assessment_Key__c','Source_Environment__c','Target_Environment__c','Summary__c','Readiness_Score__c','Severity__c'})) {
            response.blockerCodes.add('ASSESSMENT_PERSISTENCE_RESTRICTED'); return;
        }
        List<Object> entries=new List<Object>();
        for(AiMetadataCopilotModels.DeploymentFindingRow row:response.findings) entries.add(new Map<String,Object>{
            'findingType'=>row.findingType,'severity'=>row.severity,'metadataKey'=>row.metadataKey,'summary'=>row.summary,
            'recommendation'=>row.recommendation
        });
        List<String> payloads=MetadataSnapshotCodec.pack(entries,4096);
        MetadataSnapshotCodec.require(entries.size()<=1024,'SNAPSHOT_FINDING_BOUND');
        Savepoint before=Database.setSavepoint(); Boolean prior=writing;
        try {
            if(!MetadataRetentionService.reserveRecords(payloads.size()+1)) { response.blockerCodes.add('ASSESSMENT_STORAGE_BLOCKED'); return; }
            writing=true; String key=MetadataSnapshotCodec.digest(new List<Object>{source.header.Id,target.header.Id,System.now(),Crypto.getRandomLong()});
            Deployment_Assessment__c record=new Deployment_Assessment__c(Assessment_Key__c=key,Org_Id__c=UserInfo.getOrganizationId(),
                Source_Environment__c=source.header.Source_Org_Label__c,Target_Environment__c=target.header.Source_Org_Label__c,
                Summary__c=response.summary,Readiness_Score__c=response.readinessScore,Severity__c=response.severity,
                Source_Snapshot__c=source.header.Id,Target_Snapshot__c=target.header.Id,Format_Version__c=MetadataSnapshotCodec.VERSION,
                Rule_Version__c=MetadataSnapshotCodec.VERSION,Readiness_Status__c=response.readinessStatus,Evaluated_At__c=System.now(),
                Finding_Count__c=entries.size(),Part_Count__c=payloads.size(),Findings_Root__c=MetadataSnapshotCodec.digest(payloads),
                Blocker_Code__c=response.blockerCodes.isEmpty()?null:response.blockerCodes[0]);
            insert record; List<Metadata_Snapshot_Part__c> parts=new List<Metadata_Snapshot_Part__c>();
            for(Integer i=0;i<payloads.size();i++) {
                String payload=payloads[i];
                parts.add(new Metadata_Snapshot_Part__c(Part_Key__c=MetadataSnapshotCodec.digest(new List<Object>{MetadataSnapshotCodec.VERSION,UserInfo.getOrganizationId(),'Assessment',key,'Findings',i}),
                    Org_Id__c=UserInfo.getOrganizationId(),Assessment__c=record.Id,Part_Kind__c='Findings',Sequence__c=i,Payload__c=payload,
                    Payload_Digest__c=MetadataEvidenceModel.digest(payload),Entry_Count__c=((List<Object>)JSON.deserializeUntyped(payload)).size(),
                    Payload_Characters__c=payload.length(),Payload_Bytes__c=Blob.valueOf(payload).size(),Format_Version__c=MetadataSnapshotCodec.VERSION));
            }
            if(!parts.isEmpty()) insert parts;
            response.assessmentSaved=true; response.assessmentKey=key;
        } catch(DmlException failure) {
            Database.rollback(before); response.assessmentKey=null; response.blockerCodes.add('ASSESSMENT_SAVE_FAILED');
        } finally { writing=prior; }
    }
}
