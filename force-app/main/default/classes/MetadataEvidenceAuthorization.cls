public with sharing class MetadataEvidenceAuthorization {
    public class AccessException extends Exception {}
    private static Id fieldCacheUser;
    private static Map<String,Map<String,String>> fieldIds=new Map<String,Map<String,String>>();

    public static void requireViewer() {
        if (!FeatureManagement.checkPermission('View_Metadata_Evidence') || !hasSetupVisibility()) {
            throw new AccessException('EVIDENCE_RESTRICTED');
        }
    }

    public static void requireSnapshotViewer() {
        requireViewer();
        List<PermissionSetAssignment> assignments = [
            SELECT Id
            FROM PermissionSetAssignment
            WHERE AssigneeId = :UserInfo.getUserId()
                AND PermissionSet.Name = 'AI_Metadata_Snapshot_Viewer'
            LIMIT 1
        ];
        if (assignments.isEmpty()) throw new AccessException('SNAPSHOT_VIEWER_REQUIRED');
    }

    public static void requireAdministrator() {
        if (!FeatureManagement.checkPermission('Metadata_Copilot_Administrator') || !hasSetupVisibility()) {
            throw new AccessException('EVIDENCE_ADMIN_REQUIRED');
        }
    }

    public static void requireMetadataAction() {
        requireViewer();
        if(MetadataEvidenceCapture.configured()) visibleControl();
    }

    public static Boolean canReadFields(Schema.DescribeSObjectResult objectType,List<String> names) {
        if(!objectType.isAccessible()) return false;
        Map<String,Schema.SObjectField> fields=objectType.fields.getMap();
        for(String name:names) if(!fields.containsKey(name)||!fields.get(name).getDescribe().isAccessible()) return false;
        return true;
    }

    public static Boolean canCreateFields(Schema.DescribeSObjectResult objectType,List<String> names) {
        if(!objectType.isCreateable()) return false;
        Map<String,Schema.SObjectField> fields=objectType.fields.getMap();
        for(String name:names) if(!fields.containsKey(name)||!fields.get(name).getDescribe().isCreateable()) return false;
        return true;
    }

    public static Boolean hasSetupVisibility() {
        List<UserPermissionAccess> effective = [SELECT PermissionsViewSetup FROM UserPermissionAccess LIMIT 2];
        return effective.size() == 1 && effective[0].PermissionsViewSetup;
    }
    public static Boolean canReadHistoricalUsage() {
        if(!hasSetupVisibility()||!Schema.sObjectType.Metadata_Usage__c.isAccessible()
            ||!Schema.sObjectType.Metadata_Item__c.isAccessible()) return false;
        Map<String,Schema.SObjectField> usage=Schema.sObjectType.Metadata_Usage__c.fields.getMap();
        for(String name:new List<String>{'Source_Key__c','Source_Type__c','Target_Key__c','Target_Type__c','Usage_Type__c','Match_Text__c','Context_Snippet__c','Source_Metadata__c'}) {
            if(!usage.get(name).getDescribe().isAccessible()) return false;
        }
        Map<String,Schema.SObjectField> items=Schema.sObjectType.Metadata_Item__c.fields.getMap();
        for(String name:new List<String>{'Metadata_Key__c','Api_Name__c','Metadata_Type__c','Last_Indexed_On__c'}) {
            if(!items.get(name).getDescribe().isAccessible()) return false;
        }
        return true;
    }

    public static Id visibleControl() {
        requireViewer();
        String orgId = UserInfo.getOrganizationId();
        List<Metadata_Evidence_Control__c> controls;
        try {
            controls = [SELECT Id FROM Metadata_Evidence_Control__c WHERE Org_Id__c=:orgId WITH USER_MODE];
        } catch (QueryException denied) {
            throw new AccessException('EVIDENCE_RESTRICTED');
        }
        if (controls.size() != 1) throw new AccessException('EVIDENCE_UNAVAILABLE');
        return controls[0].Id;
    }

    public static Boolean canInspect(MetadataEvidenceModel.Identity item) {
        if (item.orgId != String.valueOf(UserInfo.getOrganizationId())) return false;
        if (item.kind == 'Object' || item.kind == 'CustomField') {
            String objectName = item.kind == 'Object' ? item.qualifiedName : item.qualifiedName.substringBefore('.');
            Schema.SObjectType objectType = Schema.getGlobalDescribe().get(objectName);
            if (objectType == null || !objectType.getDescribe().isAccessible()) return false;
            if (item.kind == 'Object') return true;
            Schema.SObjectField field = objectType.getDescribe().fields.getMap().get(item.qualifiedName.substringAfter('.'));
            if(field==null||!field.getDescribe().isAccessible()||String.isBlank(item.sourceId)) return false;
            if(fieldCacheUser!=UserInfo.getUserId()) { fieldIds.clear(); fieldCacheUser=UserInfo.getUserId(); }
            if(!fieldIds.containsKey(objectName)) {
                Map<String,String> ids=new Map<String,String>();
                try {
                    List<FieldDefinition> definitions=[SELECT DurableId,QualifiedApiName FROM FieldDefinition
                        WHERE EntityDefinition.QualifiedApiName=:objectName WITH USER_MODE LIMIT 2001];
                    if(definitions.size()>2000) return false;
                    for(FieldDefinition definition:definitions) ids.put(definition.QualifiedApiName,definition.DurableId.substringAfterLast('.'));
                } catch(QueryException denied) { return false; }
                fieldIds.put(objectName,ids);
            }
            String currentId=fieldIds.get(objectName).get(item.qualifiedName.substringAfter('.'));
            return currentId!=null&&currentId.length()>=15&&item.sourceId.length()>=15
                &&currentId.substring(0,15).equals(item.sourceId.substring(0,15));
        }
        String objectName = item.kind == 'ApexClass' ? 'ApexClass' : 'FlowDefinitionView';
        Schema.SObjectType sourceType = Schema.getGlobalDescribe().get(objectName);
        return sourceType != null && sourceType.getDescribe().isAccessible();
    }
}
