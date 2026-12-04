public with sharing class MetadataDocumentationService {
    public AiMetadataCopilotModels.DocumentationResponse generate(
        AiMetadataCopilotModels.DocumentationRequest request
    ) {
        MetadataEvidenceAuthorization.requireMetadataAction();
        if(MetadataEvidenceCapture.configured()) return generateVerified(request);
        if(!MetadataEvidenceAuthorization.canReadFields(Schema.sObjectType.Metadata_Item__c,
            new List<String>{'Name','Metadata_Key__c','Metadata_Type__c','Api_Name__c','Developer_Name__c',
                'Object_API_Name__c','Field_API_Name__c','Status__c'})) {
            throw new MetadataEvidenceAuthorization.AccessException('EVIDENCE_RESTRICTED');
        }
        List<Metadata_Item__c> items = [
            SELECT Id, Name, Metadata_Key__c, Metadata_Type__c, Api_Name__c, Developer_Name__c,
                   Object_API_Name__c, Field_API_Name__c, Status__c
            FROM Metadata_Item__c
            WHERE Metadata_Key__c = :request.metadataKey
            WITH USER_MODE
            LIMIT 1
        ];

        Metadata_Item__c item = items.isEmpty() ? null : items[0];
        String technicalSummary = item == null
            ? 'No indexed metadata item was found for ' + request.metadataKey + '.'
            : buildTechnicalSummary(item);
        String businessSummary = item == null
            ? 'No business summary could be generated because the metadata item was not found.'
            : buildBusinessSummary(item);

        Id requestId = persistRequest(request, technicalSummary, businessSummary);

        AiMetadataCopilotModels.DocumentationResponse response =
            new AiMetadataCopilotModels.DocumentationResponse();
        response.requestId = requestId;
        response.summary = 'Generated grounded documentation for ' + request.metadataKey + '.';
        response.technicalSummary = technicalSummary;
        response.businessSummary = businessSummary;
        response.explanation = 'Documentation uses legacy, unverified metadata history.';
        if (requestId == null) {
            response.explanation += ' The result was not saved because storage or create access is unavailable.';
        }
        return response;
    }

    private static AiMetadataCopilotModels.DocumentationResponse generateVerified(AiMetadataCopilotModels.DocumentationRequest request) {
        MetadataSnapshotCodec.require(request!=null&&!String.isBlank(request.metadataKey),'EVIDENCE_TARGET_REQUIRED');
        String expectedKind=request.metadataKey.contains(':')?request.metadataKey.substringBefore(':'):null;
        MetadataSnapshotCodec.require(expectedKind==null||new Set<String>{'Object','CustomField','ApexClass','Flow'}.contains(expectedKind),'EVIDENCE_TARGET_KIND');
        MetadataEvidenceReader.Context scope=MetadataEvidenceReader.context();
        List<MetadataEvidenceModel.Identity> matches=new List<MetadataEvidenceModel.Identity>();
        String alias=request.metadataKey.contains(':')?request.metadataKey.substringAfter(':'):request.metadataKey;
        for(MetadataEvidenceModel.Identity identity:scope.catalog.values()) {
            Boolean matchesAlias=identity.qualifiedName.equalsIgnoreCase(alias)
                ||(identity.kind=='Flow'&&(identity.qualifiedName+'@'+identity.flowVersion).equalsIgnoreCase(alias));
            if(identity.key==request.metadataKey||((expectedKind==null||identity.kind==expectedKind)&&matchesAlias)) {
                if(!MetadataEvidenceAuthorization.canInspect(identity)) throw new MetadataEvidenceAuthorization.AccessException('EVIDENCE_RESTRICTED');
                matches.add(identity);
            }
        }
        MetadataSnapshotCodec.require(matches.size()==1,'EVIDENCE_TARGET_UNRESOLVED_OR_AMBIGUOUS');
        MetadataEvidenceModel.Identity identity=matches[0];
        String technical=identity.kind+' '+identity.qualifiedName+' is present in the verified metadata catalog.';
        String business='Business purpose requires owner review. Relationship coverage remains Unknown; this does not establish unused or deletion-safe metadata.';
        Savepoint before=Database.setSavepoint();
        Id requestId;
        try {
            requestId=persistRequest(request,technical,business);
            if(requestId!=null) MetadataEvidenceCapture.retain(scope.generation.Id,'Documentation',requestId);
        } catch(Exception failure) { Database.rollback(before); throw failure; }
        AiMetadataCopilotModels.DocumentationResponse response=new AiMetadataCopilotModels.DocumentationResponse();
        response.requestId=requestId; response.summary='Generated catalog-grounded documentation for '+identity.qualifiedName+'.';
        response.technicalSummary=technical; response.businessSummary=business;
        response.explanation='Documentation uses the verified catalog captured at '+scope.generation.Verified_At__c+'. Relevant relationship coverage remains Unknown.';
        if(requestId==null) response.explanation+=' The result was not saved because storage, refresh preparation or create access is unavailable.';
        return response;
    }

    private static String buildTechnicalSummary(Metadata_Item__c item) {
        return item.Metadata_Type__c + ' ' + item.Api_Name__c + ' is currently indexed with status ' + item.Status__c + '.';
    }

    private static String buildBusinessSummary(Metadata_Item__c item) {
        if (item.Metadata_Type__c == 'Flow') {
            return 'This flow participates in business automation for ' + item.Api_Name__c + '.';
        }

        if (item.Metadata_Type__c == 'CustomField') {
            return 'This field supports business data capture on ' + item.Object_API_Name__c + '.';
        }

        return 'This component supports internal Salesforce platform behavior and should be reviewed before change.';
    }

    private static Id persistRequest(
        AiMetadataCopilotModels.DocumentationRequest request,
        String technicalSummary,
        String businessSummary
    ) {
        String fingerprint = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(
            JSON.serialize(new List<String>{request.requestType, request.metadataKey, technicalSummary, businessSummary})
        )));
        String requestKey = 'Documentation:v1:' + fingerprint;
        if (MetadataEvidenceAuthorization.canReadFields(Schema.sObjectType.Documentation_Request__c,new List<String>{'Request_Key__c'})) {
            List<Documentation_Request__c> existing = [
                SELECT Id FROM Documentation_Request__c WHERE Request_Key__c = :requestKey WITH USER_MODE LIMIT 1
            ];
            if (!existing.isEmpty()) {
                return existing[0].Id;
            }
        }
        if (!MetadataEvidenceAuthorization.canCreateFields(Schema.sObjectType.Documentation_Request__c,
                new List<String>{'Request_Key__c','Request_Type__c','Metadata_Key__c','Technical_Summary__c','Business_Summary__c','Status__c'})
            || !MetadataRetentionService.reserveRecords(1)) {
            return null;
        }
        Documentation_Request__c record = new Documentation_Request__c(
            Request_Key__c = requestKey,
            Request_Type__c = request.requestType,
            Metadata_Key__c = request.metadataKey,
            Technical_Summary__c = technicalSummary,
            Business_Summary__c = businessSummary,
            Status__c = 'Completed'
        );
        insert as user record;
        return record.Id;
    }
}
