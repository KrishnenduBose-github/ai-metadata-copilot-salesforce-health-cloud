public with sharing class RollbackChecklistService {
    public List<String> buildChecklist(List<AiMetadataCopilotModels.DeploymentFindingRow> findings) {
        List<String> checklist = new List<String>{
            'Keep a recent metadata snapshot before deployment.',
            'Prepare a backout deployment package for changed components.',
            'Confirm release owner and admin escalation contacts.'
        };

        if (findings != null && !findings.isEmpty()) {
            checklist.add('Review missing target metadata and component deltas before release approval.');
            for (AiMetadataCopilotModels.DeploymentFindingRow finding : findings) {
                String component = String.isBlank(finding.componentName) ? finding.metadataKey : finding.componentName;
                if (!String.isBlank(component)) checklist.add('Include ' + component + ' in the backout deployment package.');
            }
        }

        return checklist;
    }
}
