public with sharing class DeploymentRiskAssessmentService {
    public AiMetadataCopilotModels.DeploymentCompareResponse assess(AiMetadataCopilotModels.DeploymentCompareRequest request) {
        return assess(request, true);
    }

    public AiMetadataCopilotModels.DeploymentCompareResponse assessPreview(AiMetadataCopilotModels.DeploymentCompareRequest request) {
        return assess(request, false);
    }

    private AiMetadataCopilotModels.DeploymentCompareResponse assess(
        AiMetadataCopilotModels.DeploymentCompareRequest request,
        Boolean persistAssessment
    ) {
        if (persistAssessment) MetadataEvidenceAuthorization.requireViewer();
        else MetadataEvidenceAuthorization.requireSnapshotViewer();
        AiMetadataCopilotModels.DeploymentCompareResponse response=new AiMetadataCopilotModels.DeploymentCompareResponse();
        response.contractVersion=MetadataSnapshotCodec.VERSION; response.comparisonReady=false; response.assessmentSaved=false;
        response.coverageComplete=false;
        response.comparisonStatus='Blocked'; response.readinessStatus='ReadinessBlocked'; response.coverageStatus='Unknown';
        response.findings=new List<AiMetadataCopilotModels.DeploymentFindingRow>(); response.blockerCodes=new List<String>();
        response.rollbackChecklist=new List<String>(); response.testChecklist=new List<String>(); response.evaluatedAt=System.now();
        response.summary='Select two distinct verified compatible snapshots. Operational readiness is blocked.';
        if(request==null||String.isBlank(request.sourceSnapshotKey)||String.isBlank(request.targetSnapshotKey)
            ||request.sourceSnapshotKey==request.targetSnapshotKey) {
            response.blockerCodes.add('SNAPSHOT_SELECTION_REQUIRED'); return response;
        }
        response.sourceSnapshotKey=request.sourceSnapshotKey; response.targetSnapshotKey=request.targetSnapshotKey;
        MetadataSnapshotReader.View source; MetadataSnapshotReader.View target;
        try { source=MetadataSnapshotReader.read(request.sourceSnapshotKey); target=MetadataSnapshotReader.read(request.targetSnapshotKey); }
        catch(MetadataSnapshotCodec.SnapshotException rejected) {
            response.blockerCodes.add(MetadataSnapshotCodec.failureCode(rejected.getMessage()));
            response.summary='Snapshot comparison is blocked. Verify access, format compatibility and resource availability before retrying.';
            return response;
        }
        catch(MetadataEvidenceAuthorization.AccessException denied) {
            response.blockerCodes.add('SNAPSHOT_INPUT_RESTRICTED'); return response;
        }
        if(source.policyDigest!=target.policyDigest) { response.blockerCodes.add('SNAPSHOT_SCOPE_INCOMPATIBLE'); return response; }
        Boolean accessRestricted=source.restricted||target.restricted;
        if(accessRestricted&&persistAssessment) {
            response.comparisonStatus='Restricted'; response.coverageStatus='Restricted';
            response.summary='Restricted coverage. A complete comparison and readiness score are unavailable.';
            response.blockerCodes.add('SNAPSHOT_RESTRICTED_COVERAGE'); return response;
        }
        if(!persistAssessment&&((!source.coverageComplete&&!source.approvedPartialCoverage)
            ||(!target.coverageComplete&&!target.approvedPartialCoverage))) {
            response.coverageStatus='Restricted';
            response.summary='Coverage is not complete or covered by an approved exclusion policy. No comparison was returned.';
            response.blockerCodes.add('SNAPSHOT_RESTRICTED_COVERAGE'); return response;
        }
        response.findings=persistAssessment
            ? MetadataCompareService.compareVersions(source.versions,target.versions)
            : MetadataCompareService.compareVersionsForPreview(source.versions,target.versions);
        response.comparisonReady=true; response.comparisonStatus='Available';
        response.coverageComplete=source.coverageComplete&&target.coverageComplete&&!accessRestricted;
        response.coverageStatus=response.coverageComplete?'Complete':'Unknown';
        response.addedCount=0; response.removedCount=0; response.changedCount=0;
        for(AiMetadataCopilotModels.DeploymentFindingRow finding:response.findings) {
            if(finding.findingType=='MissingInSource') response.addedCount++;
            else if(finding.findingType=='MissingInTarget') response.removedCount++;
            else response.changedCount++;
        }
        if(response.coverageComplete) {
            String blocked=MetadataSnapshotReader.readiness(target);
            if(blocked!=null) response.blockerCodes.add(blocked);
            else {
                response.readinessStatus='Assessed';
                AiResponseFormatter formatter=new AiResponseFormatter();
                response.readinessScore=Math.max(0,100-formatter.toScore(response.findings.size(),15,90));
                response.severity=formatter.severityFromScore(100-response.readinessScore);
            }
        }
        if(!response.coverageComplete&&persistAssessment) {
            response.blockerCodes.add('SNAPSHOT_UNKNOWN_COVERAGE');
            response.summary=String.valueOf(response.findings.size())+' changes within the verified declared scope.';
            response.explanation='Comparison uses full-definition SHA-256 checksums. It does not establish deployment or deletion safety. Explicit exclusions leave Unknown coverage; readiness is blocked.';
        } else if(response.coverageComplete) {
            response.summary=String.valueOf(response.findings.size())+' changes within the verified declared scope.';
            response.explanation='Comparison uses full-definition SHA-256 checksums. It does not establish deployment or deletion safety.';
        } else {
            response.blockerCodes.add('SNAPSHOT_RESTRICTED_COVERAGE');
            response.summary=String.valueOf(response.findings.size())+' observed changes. Coverage remains Partial/Unknown.';
            if(accessRestricted&&!persistAssessment) {
                response.blockerCodes.add('SNAPSHOT_ACCESS_RESTRICTED');
                response.explanation='Only accessible snapshot items were compared. Some snapshot items were withheld by your metadata access permissions. Partial coverage means observed counts do not prove zero uncaptured or inaccessible changes or deployment safety. Readiness remains blocked.';
            } else {
                response.explanation='Approved exclusions or unsupported metadata leave coverage Unknown. Observed counts do not prove zero uncaptured or inaccessible changes or deployment safety. Readiness remains blocked.';
            }
        }
        response.rollbackChecklist=new RollbackChecklistService().buildChecklist(response.findings);
        response.testChecklist=new RegressionTestRecommendationService().buildChecklistFromFindings(response.findings);
        if (persistAssessment) MetadataSnapshotReader.persist(response,source,target);
        else response.explanation += ' Read-only preview; no assessment or findings were saved.';
        return response;
    }
}
