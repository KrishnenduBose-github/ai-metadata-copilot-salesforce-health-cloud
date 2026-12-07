public with sharing class MetadataCompareService {
    public List<AiMetadataCopilotModels.DeploymentFindingRow> compareSnapshots(
        String sourceSnapshotKey,
        String targetSnapshotKey
    ) {
        MetadataSnapshotReader.View source=MetadataSnapshotReader.read(sourceSnapshotKey);
        MetadataSnapshotReader.View target=MetadataSnapshotReader.read(targetSnapshotKey);
        MetadataSnapshotCodec.require(!source.restricted&&!target.restricted&&source.policyDigest==target.policyDigest,'SNAPSHOT_SCOPE_INCOMPATIBLE');
        return compareVersions(source.versions,target.versions);
    }
    public static List<AiMetadataCopilotModels.DeploymentFindingRow> compareVersions(
        List<Metadata_Component_Version__c> sourceVersions,List<Metadata_Component_Version__c> targetVersions) {
        return compareVersions(sourceVersions,targetVersions,false);
    }

    public static List<AiMetadataCopilotModels.DeploymentFindingRow> compareVersionsForPreview(
        List<Metadata_Component_Version__c> sourceVersions,List<Metadata_Component_Version__c> targetVersions) {
        return compareVersions(sourceVersions,targetVersions,true);
    }

    private static List<AiMetadataCopilotModels.DeploymentFindingRow> compareVersions(
        List<Metadata_Component_Version__c> sourceVersions,List<Metadata_Component_Version__c> targetVersions,Boolean includeComponentNames) {
        Map<String, Metadata_Component_Version__c> sourceByKey =
            buildVersionMap(sourceVersions);
        Map<String, Metadata_Component_Version__c> targetByKey =
            buildVersionMap(targetVersions);

        Set<String> allKeys = new Set<String>();
        allKeys.addAll(sourceByKey.keySet());
        allKeys.addAll(targetByKey.keySet());

        List<AiMetadataCopilotModels.DeploymentFindingRow> findings =
            new List<AiMetadataCopilotModels.DeploymentFindingRow>();

        for (String metadataKey : allKeys) {
            Metadata_Component_Version__c sourceVersion = sourceByKey.get(metadataKey);
            Metadata_Component_Version__c targetVersion = targetByKey.get(metadataKey);

            if (sourceVersion == null) {
                findings.add(buildFinding('MissingInSource', 'Medium', metadataKey, includeComponentNames ? targetVersion.Api_Name__c : null,
                    'Metadata exists only in target snapshot.'));
            } else if (targetVersion == null) {
                findings.add(buildFinding('MissingInTarget', 'High', metadataKey, includeComponentNames ? sourceVersion.Api_Name__c : null,
                    'Metadata exists only in source snapshot.'));
            } else if (sourceVersion.Checksum__c != targetVersion.Checksum__c) {
                findings.add(buildFinding('ChangedMetadata', 'Medium', metadataKey, includeComponentNames ? targetVersion.Api_Name__c : null,
                    'Metadata checksum changed between snapshots.'));
            }
        }

        return findings;
    }

    private static Map<String, Metadata_Component_Version__c> buildVersionMap(
        List<Metadata_Component_Version__c> versions
    ) {
        Map<String, Metadata_Component_Version__c> results =
            new Map<String, Metadata_Component_Version__c>();
        for (Metadata_Component_Version__c versionRecord : versions) {
            MetadataSnapshotCodec.require(!String.isBlank(versionRecord.Metadata_Key__c)&&!results.containsKey(versionRecord.Metadata_Key__c),'SNAPSHOT_DUPLICATE_IDENTITY');
            results.put(versionRecord.Metadata_Key__c, versionRecord);
        }
        return results;
    }

    private static AiMetadataCopilotModels.DeploymentFindingRow buildFinding(
        String findingType,
        String severity,
        String metadataKey,
        String componentName,
        String summary
    ) {
        AiMetadataCopilotModels.DeploymentFindingRow finding =
            new AiMetadataCopilotModels.DeploymentFindingRow();
        finding.findingType = findingType;
        finding.severity = severity;
        finding.metadataKey = metadataKey;
        finding.componentName = componentName;
        finding.summary = summary;
        finding.recommendation = 'Review dependencies and confirm the target org has the required metadata.';
        return finding;
    }
}
