@IsTest
private class AiMetadataCopilotControllerTest {
    @TestSetup
    static void setupData() {
        User current=MetadataCopilotTestDataFactory.createEvidenceViewer();
        System.runAs(current) { MetadataCopilotTestDataFactory.createFullScenario(); }
    }

    private static final String PREVIEW_SNAPSHOT_CALLBACK = '707000000000001AAA';
    private static final String PREVIEW_SNAPSHOT_TOKEN = 'unit-preview-worker';

    private static Map<String,Object> previewSnapshotPolicy(String orgId, Boolean includeApprovedExceptions, Integer maxAgeSeconds) {
        Map<String,Object> policy = new Map<String,Object>{
            'format' => MetadataSnapshotCodec.VERSION,
            'maxSources' => 512,
            'rowBudget' => 96,
            'maxReadinessAgeSeconds' => maxAgeSeconds
        };
        if (includeApprovedExceptions) {
            policy.put('exceptionVersion', 'snapshot-owner-exceptions-v1');
            policy.put('exceptionOrgId', orgId);
            policy.put('ownerExceptions', previewOwnerExceptionPins());
        }
        return policy;
    }

    private static List<MetadataEvidenceCoverage.Pin> previewOwnerExceptionPins() {
        MetadataEvidenceCoverage.Pin goalPin = new MetadataEvidenceCoverage.Pin();
        goalPin.sourceId = '00N000000000001AAA';
        goalPin.fullName = 'Goal.OrigGoalId__c';
        goalPin.summaryDigest = MetadataSnapshotCodec.digest('approved Goal summary');
        goalPin.definitionDigest = MetadataSnapshotCodec.digest('approved Goal definition');
        MetadataEvidenceCoverage.Pin metricPin = new MetadataEvidenceCoverage.Pin();
        metricPin.sourceId = '00N000000000002AAA';
        metricPin.fullName = 'Metric.OrigMetricId__c';
        metricPin.summaryDigest = MetadataSnapshotCodec.digest('approved Metric summary');
        metricPin.definitionDigest = MetadataSnapshotCodec.digest('approved Metric definition');
        return new List<MetadataEvidenceCoverage.Pin>{goalPin, metricPin};
    }

    private static Map<String,Object> previewSnapshotSummary(String name, String sourceId) {
        return new Map<String,Object>{
            'Id' => sourceId,
            'Name' => name,
            'NamespacePrefix' => null,
            'Status' => 'Active',
            'LastModifiedDate' => '2026-11-08T00:00:00.000Z'
        };
    }

    private static Map<String,Object> previewSnapshotSummary() {
        return previewSnapshotSummary('SnapshotPreviewExample', '01p000000000001AAA');
    }

    private static Map<String,Object> previewSnapshotDefinition(String name, String sourceId, String body) {
        Map<String,Object> value = previewSnapshotSummary(name, sourceId);
        value.remove('Status');
        value.put('Body', body);
        return value;
    }

    private static Map<String,Object> previewSnapshotDefinition(String body) {
        return previewSnapshotDefinition('SnapshotPreviewExample', '01p000000000001AAA', body);
    }

    private static String insertVerifiedPreviewSnapshot(String label, String body) {
        return insertVerifiedPreviewSnapshot(label, new Map<String,String>{'SnapshotPreviewExample' => body}, false, 3600);
    }

    private static String insertVerifiedPreviewSnapshot(
        String label,
        Map<String,String> components,
        Boolean includeApprovedExceptions,
        Integer maxAgeSeconds
    ) {
        return insertVerifiedPreviewSnapshot(label, components, includeApprovedExceptions, maxAgeSeconds, new List<String>());
    }

    private static String insertVerifiedPreviewSnapshot(
        String label,
        Map<String,String> components,
        Boolean includeApprovedExceptions,
        Integer maxAgeSeconds,
        List<String> inaccessibleFieldNames
    ) {
        String orgId = UserInfo.getOrganizationId();
        List<MetadataEvidenceCoverage.Pin> exceptionPins = includeApprovedExceptions
            ? previewOwnerExceptionPins() : new List<MetadataEvidenceCoverage.Pin>();
        Map<String,Object> policy = previewSnapshotPolicy(orgId, includeApprovedExceptions, maxAgeSeconds);
        List<Metadata_Evidence_Control__c> evidenceControls = [
            SELECT Id FROM Metadata_Evidence_Control__c WHERE Org_Id__c = :orgId
        ];
        if (evidenceControls.isEmpty()) {
            insert new Metadata_Evidence_Control__c(
                Org_Id__c = orgId,
                Enabled__c = false,
                Paused__c = true,
                Storage_Reserve_KB__c = 1024,
                Reserved_KB__c = 0
            );
        }

        List<Metadata_Snapshot_Control__c> controls = [
            SELECT Id, Fence__c FROM Metadata_Snapshot_Control__c WHERE Org_Id__c = :orgId
        ];
        Metadata_Snapshot_Control__c control;
        if (controls.isEmpty()) {
            control = new Metadata_Snapshot_Control__c(
                Org_Id__c = orgId,
                Policy_Version__c = 'unit-preview-only',
                Policy__c = JSON.serialize(policy),
                Heartbeat_Timeout_Seconds__c = 600,
                Queue_Timeout_Seconds__c = 3600,
                Storage_Reserve_KB__c = 1024
            );
            insert control;
        } else {
            control = controls[0];
        }

        MetadataSnapshotLifecycle.State state = new MetadataSnapshotLifecycle.State();
        state.policyJson = JSON.serialize(policy);
        state.label = label;
        state.pins = exceptionPins;
        state.sourceCount = components.size() + exceptionPins.size() + inaccessibleFieldNames.size();
        state.included = components.size() + inaccessibleFieldNames.size();
        state.excluded = exceptionPins.size();
        state.counts = new Map<String,Integer>{
            'ApexClass' => components.size(), 'Flow' => 0,
            'CustomField' => exceptionPins.size() + inaccessibleFieldNames.size()
        };

        List<Object> inventoryEntries = new List<Object>();
        List<Object> itemEntries = new List<Object>();
        List<Object> revalidationEntries = new List<Object>();
        Map<String,String> inventoryDigests = new Map<String,String>();
        Map<String,String> definitionDigests = new Map<String,String>();
        List<String> componentNames = new List<String>(components.keySet());
        componentNames.sort();
        for (Integer index = 0; index < componentNames.size(); index++) {
            String sourceId = index == 0 ? '01p000000000001AAA' : '01p000000000002AAA';
            String componentName = componentNames[index];
            Map<String,Object> summary = previewSnapshotSummary(componentName, sourceId);
            Map<String,Object> definition = previewSnapshotDefinition(componentName, sourceId, components.get(componentName));
            MetadataEvidenceModel.Identity identity = MetadataEvidenceModel.normalize(orgId, 'ApexClass', summary, definition, null);
            identity.key = MetadataSnapshotCodec.identityKey(identity);
            Map<String,Object> item = new Map<String,Object>{
                'identity' => JSON.deserializeUntyped(JSON.serialize(identity)),
                'definitionDigest' => MetadataSnapshotCodec.digest(definition),
                'summaryDigest' => MetadataSnapshotCodec.digest(summary),
                'checksum' => MetadataSnapshotCodec.definitionHash('ApexClass', summary, definition),
                'excerpt' => MetadataSnapshotCodec.excerpt('ApexClass', definition)
            };
            item.put('entryDigest', MetadataSnapshotCodec.digest(item));
            inventoryEntries.add(new Map<String,Object>{'kind' => 'ApexClass', 'summary' => summary});
            itemEntries.add(item);
            revalidationEntries.add(new Map<String,Object>{'sourceId' => sourceId,
                'definitionDigest' => MetadataSnapshotCodec.digest(definition), 'summaryDigest' => MetadataSnapshotCodec.digest(summary)});
            inventoryDigests.put(sourceId, MetadataSnapshotCodec.digest(summary));
            definitionDigests.put(sourceId, MetadataSnapshotCodec.digest(definition));
        }
        for (Integer index = 0; index < inaccessibleFieldNames.size(); index++) {
            String fullName = inaccessibleFieldNames[index];
            String objectName = fullName.substringBefore('.');
            String sourceId = index == 0 ? '00N000000000101AAA' : '00N000000000102AAA';
            MetadataEvidenceModel.Identity owner = MetadataEvidenceModel.identity(orgId, 'Object', null, objectName, null);
            Map<String,Object> summary = new Map<String,Object>{
                'Id' => sourceId,
                'Name' => fullName.substringAfter('.'),
                'NamespacePrefix' => null,
                'TableEnumOrId' => objectName,
                'LastModifiedDate' => '2026-11-08T00:00:00.000Z'
            };
            Map<String,Object> definition = new Map<String,Object>{
                'FullName' => fullName,
                'Metadata' => new Map<String,Object>{'label' => 'Withheld preview fixture'}
            };
            MetadataEvidenceModel.Identity identity = MetadataEvidenceModel.normalize(
                orgId, 'CustomField', summary, definition, owner
            );
            identity.key = MetadataSnapshotCodec.identityKey(identity);
            Map<String,Object> item = new Map<String,Object>{
                'identity' => JSON.deserializeUntyped(JSON.serialize(identity)),
                'definitionDigest' => MetadataSnapshotCodec.digest(definition),
                'summaryDigest' => MetadataSnapshotCodec.digest(summary),
                'checksum' => MetadataSnapshotCodec.digest(definition),
                'excerpt' => ''
            };
            item.put('entryDigest', MetadataSnapshotCodec.digest(item));
            inventoryEntries.add(new Map<String,Object>{'kind' => 'CustomField', 'summary' => summary});
            itemEntries.add(item);
            revalidationEntries.add(new Map<String,Object>{
                'sourceId' => sourceId,
                'definitionDigest' => MetadataSnapshotCodec.digest(definition),
                'summaryDigest' => MetadataSnapshotCodec.digest(summary)
            });
            inventoryDigests.put(sourceId, MetadataSnapshotCodec.digest(summary));
            definitionDigests.put(sourceId, MetadataSnapshotCodec.digest(definition));
        }

        Map<String,Object> manifest = new Map<String,Object>{
            'format' => MetadataSnapshotCodec.VERSION,
            'policy' => state.policy(),
            'counts' => state.counts,
            'principal' => UserInfo.getUserId(),
            'orgId' => orgId,
            'sourceApiVersion' => MetadataToolingApiClient.sourceApiVersion(),
            'identityVersion' => 'snapshot-identity-v1',
            'checksumVersion' => 'snapshot-definition-sha256-v1',
            'canonicalizationVersion' => 'snapshot-json-v1',
            'excerptCharacters' => 512
        };
        Map<String,List<Object>> content = new Map<String,List<Object>>{
            'Inventory' => inventoryEntries,
            'Items' => itemEntries,
            'Revalidation' => revalidationEntries,
            'Manifest' => new List<Object>{manifest},
            'Coverage' => new List<Object>{new Map<String,Object>{
                'status' => exceptionPins.isEmpty() ? 'Complete' : 'Unknown',
                'excluded' => exceptionPins,
                'negativeClaimsAllowed' => false
            }}
        };

        Metadata_Snapshot_Run__c run = new Metadata_Snapshot_Run__c(
            Run_Key__c = EncodingUtil.convertToHex(Crypto.generateAesKey(256)),
            Org_Id__c = orgId,
            Control__c = control.Id,
            Status__c = 'Queued',
            Stage__c = 'PUBLISH',
            Job_Id__c = PREVIEW_SNAPSHOT_CALLBACK,
            Worker_Token__c = PREVIEW_SNAPSHOT_TOKEN,
            Fence__c = control.Fence__c == null ? 1 : control.Fence__c + 1,
            Requested_By__c = UserInfo.getUserId(),
            Principal_Id__c = UserInfo.getUserId(),
            Started_At__c = System.now(),
            Heartbeat_At__c = System.now(),
            Policy_Digest__c = MetadataSnapshotCodec.digest(state.policy()),
            Cleanup_State__c = 'NotNeeded'
        );
        List<Metadata_Snapshot_Part__c> parts = new List<Metadata_Snapshot_Part__c>();
        MetadataSnapshotLifecycle.writing = true;
        try {
            insert run;
            for (String kind : new List<String>{'Inventory', 'Items', 'Revalidation', 'Manifest', 'Coverage'}) {
                List<Object> entries = content.get(kind);
                List<String> payloads = MetadataSnapshotCodec.pack(entries, 59998);
                for (Integer sequence = 0; sequence < payloads.size(); sequence++) {
                    String payload = payloads[sequence];
                    parts.add(new Metadata_Snapshot_Part__c(
                        Run__c = run.Id,
                        Org_Id__c = orgId,
                        Part_Kind__c = kind,
                        Sequence__c = sequence,
                        Part_Key__c = MetadataSnapshotCodec.digest(
                            new List<Object>{MetadataSnapshotCodec.VERSION, orgId, 'Run', run.Run_Key__c, kind, sequence}
                        ),
                        Payload__c = payload,
                        Payload_Digest__c = MetadataEvidenceModel.digest(payload),
                        Entry_Count__c = entries.size(),
                        Payload_Characters__c = payload.length(),
                        Payload_Bytes__c = Blob.valueOf(payload).size(),
                        Format_Version__c = MetadataSnapshotCodec.VERSION
                    ));
                }
            }
            insert parts;
            state.rowsUsed = parts.size() + 1;
            run.Continuation__c = JSON.serialize(state);
            run.Inserted_Rows__c = state.rowsUsed;
            run.Source_Count__c = state.sourceCount;
            run.Status__c = 'Verifying';
            run.Part_Count__c = parts.size();
            run.Content_Root__c = MetadataSnapshotCodec.root(parts);
            run.Manifest_Digest__c = MetadataSnapshotCodec.digest(manifest);
            run.Inventory_Root__c = MetadataSnapshotCodec.digest(inventoryDigests);
            run.Definition_Root__c = MetadataSnapshotCodec.digest(definitionDigests);
            update run;
            control.Active_Run__c = run.Id;
            control.Fence__c = run.Fence__c;
            control.Enabled__c = true;
            control.Paused__c = false;
            control.Policy_Version__c = 'unit-preview-only';
            control.Policy__c = JSON.serialize(policy);
            control.Reserved_KB__c = (96 - state.rowsUsed) * 2;
            update control;
        } finally {
            MetadataSnapshotLifecycle.writing = false;
        }
        MetadataSnapshotLifecycle.execute(
            run.Id,
            'PUBLISH',
            PREVIEW_SNAPSHOT_CALLBACK.substring(0, 15),
            PREVIEW_SNAPSHOT_TOKEN,
            new Metadata_Snapshot_Part__c(Sequence__c = 0)
        );
        return [SELECT Snapshot_Key__c FROM Metadata_Snapshot__c WHERE Capture_Run__c = :run.Id].Snapshot_Key__c;
    }

    @IsTest
    static void analyzeImpactPreviewDoesNotSaveOrPinEvidence() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Integer assessmentsBefore = [SELECT COUNT() FROM Impact_Assessment__c];
            Integer referencesBefore = [SELECT COUNT() FROM Metadata_Evidence_Reference__c];
            Test.startTest();
            String payload = AiMetadataCopilotController.analyzeImpactPreview(
                'Account.CustomerPriority__c', 'FieldUsage', null, null, null
            );
            System.assertEquals(0, Limits.getDmlStatements());
            Test.stopTest();

            AiMetadataCopilotModels.ImpactAnalysisResponse response =
                (AiMetadataCopilotModels.ImpactAnalysisResponse)JSON.deserialize(
                    payload, AiMetadataCopilotModels.ImpactAnalysisResponse.class
                );
            System.assertNotEquals(null, response.summary);
            System.assertNotEquals(null, response.impactedComponents);
            System.assertEquals(null, response.assessmentId);
            System.assert(response.rollbackChecklist.contains('Keep a recent metadata snapshot before deployment.'));
            System.assertEquals(assessmentsBefore, [SELECT COUNT() FROM Impact_Assessment__c]);
            System.assertEquals(referencesBefore, [SELECT COUNT() FROM Metadata_Evidence_Reference__c]);
        }
    }

    @IsTest
    static void securityAuditPreviewIsReadOnlyAndStatesFieldPermissionLimits() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Integer runsBefore = [SELECT COUNT() FROM Security_Audit_Run__c];
            Integer findingsBefore = [SELECT COUNT() FROM Security_Finding__c];
            Test.startTest();
            String payload = AiMetadataCopilotController.runSecurityAuditPreview('Account.CustomerPriority__c');
            System.assertEquals(0, Limits.getDmlStatements());
            Test.stopTest();

            AiMetadataCopilotModels.SecurityAuditResponse response =
                (AiMetadataCopilotModels.SecurityAuditResponse)JSON.deserialize(
                    payload, AiMetadataCopilotModels.SecurityAuditResponse.class
                );
            System.assertNotEquals(null, response.summary);
            System.assertEquals(null, response.runKey);
            System.assert(response.explanation.contains('FieldPermissions alone do not prove effective access or compliance.'));
            System.assertEquals(runsBefore, [SELECT COUNT() FROM Security_Audit_Run__c]);
            System.assertEquals(findingsBefore, [SELECT COUNT() FROM Security_Finding__c]);
        }
    }

    @IsTest
    static void optimizationPreviewIsReadOnlyAndKeepsCoverageUnknown() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Test.setMock(HttpCalloutMock.class, new ToolingApiMock());
            Integer findingsBefore = [SELECT COUNT() FROM Optimization_Finding__c];
            Test.startTest();
            String payload = AiMetadataCopilotController.runOptimizationPreview();
            System.assertEquals(0, Limits.getDmlStatements());
            Test.stopTest();

            AiMetadataCopilotModels.OptimizationScanResponse response =
                (AiMetadataCopilotModels.OptimizationScanResponse)JSON.deserialize(
                    payload, AiMetadataCopilotModels.OptimizationScanResponse.class
                );
            System.assertNotEquals(null, response.summary);
            System.assert(!response.findings.isEmpty());
            System.assert(response.explanation.contains('Unused candidates are unavailable until relevant verified coverage exists.'));
            System.assertEquals(0, response.persistenceWarnings.size());
            System.assertEquals(findingsBefore, [SELECT COUNT() FROM Optimization_Finding__c]);
        }
    }

    @IsTest
    static void unauthorizedPreviewEndpointsRejectBeforeDml() {
        User unauthorized = new User(
            LastName = 'MetadataPreviewNoViewer',
            Alias = 'noview',
            Email = 'no-viewer@example.invalid',
            Username = EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@no-viewer.example.invalid',
            ProfileId = [SELECT ProfileId FROM User WHERE Id = :UserInfo.getUserId()].ProfileId,
            TimeZoneSidKey = 'Asia/Kolkata',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert unauthorized;

        System.runAs(unauthorized) {
            Integer rejected = 0;
            Test.startTest();
            try {
                AiMetadataCopilotController.analyzeImpactPreview('Account.CustomerPriority__c', 'FieldUsage', null, null, null);
            } catch (MetadataEvidenceAuthorization.AccessException expected) { rejected++; }
            try {
                AiMetadataCopilotController.runSecurityAuditPreview('Account.CustomerPriority__c');
            } catch (MetadataEvidenceAuthorization.AccessException expected) { rejected++; }
            try {
                AiMetadataCopilotController.runOptimizationPreview();
            } catch (MetadataEvidenceAuthorization.AccessException expected) { rejected++; }
            try {
                AiMetadataCopilotController.compareSnapshotsPreview('baseline', 'target');
            } catch (MetadataEvidenceAuthorization.AccessException expected) { rejected++; }
            System.assertEquals(0, Limits.getDmlStatements());
            Test.stopTest();
            System.assertEquals(4, rejected);
        }
    }

    @IsTest
    static void compareSnapshotsPreviewRequiresSnapshotViewerAssignment() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Boolean rejected = false;
            Test.startTest();
            try {
                AiMetadataCopilotController.compareSnapshotsPreview('baseline', 'target');
            } catch (MetadataEvidenceAuthorization.AccessException expected) {
                rejected = expected.getMessage() == 'SNAPSHOT_VIEWER_REQUIRED';
            }
            System.assertEquals(0, Limits.getDmlStatements());
            Test.stopTest();
            System.assert(rejected, 'Snapshot comparison requires the explicit Snapshot Viewer permission set.');
        }
    }

    @IsTest
    static void searchMetadataReturnsGroundedFieldUsage() {
        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadata(
                MetadataCopilotTestDataFactory.searchRequest(
                    'Where is Account.CustomerPriority__c used?'
                )
            );
        Test.stopTest();

        System.assertEquals('Account.CustomerPriority__c', response.normalizedQueryText);
        System.assertEquals('FieldUsage', response.normalizedQueryType);
        System.assert(response.matchedComponents.size() > 0, 'Expected at least one field usage match.');
        System.assertNotEquals(null, response.summary);
    }

    @IsTest
    static void searchResponseContainsUniqueUsageIds() {
        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadata(
                MetadataCopilotTestDataFactory.searchRequest(
                    'Where is Account.CustomerPriority__c used?'
                )
            );
        Test.stopTest();

        System.assert(response.matchedComponents.size() > 0, 'Expected at least one matched component.');
        Set<Id> usageIds = new Set<Id>();
        for (AiMetadataCopilotModels.MatchedComponent component : response.matchedComponents) {
            System.assertNotEquals(null, component.usageId, 'Every matched component must have a non-null usageId.');
            System.assert(!usageIds.contains(component.usageId), 'usageId must be unique across all matched components.');
            usageIds.add(component.usageId);
        }
    }

    @IsTest
    static void searchMetadataDirectReturnsGroundedFieldUsage() {
        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadataDirect(
                'Account.CustomerPriority__c',
                'FieldUsage'
            );
        Test.stopTest();

        System.assertEquals('Account.CustomerPriority__c', response.normalizedQueryText);
        System.assertEquals('FieldUsage', response.normalizedQueryType);
        System.assert(response.matchedComponents.size() > 0, 'Expected direct search to return field usage.');
    }

    @IsTest
    static void searchMetadataDirectTrimsVisibleFieldInput() {
        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadataDirect(
                '  Account.CustomerPriority__c  ',
                'FieldUsage'
            );
        Test.stopTest();

        System.assertEquals('Account.CustomerPriority__c', response.normalizedQueryText);
        System.assertEquals('FieldUsage', response.normalizedQueryType);
        System.assert(response.matchedComponents.size() > 0, 'Whitespace around UI input should not lose matches.');
    }

    @IsTest
    static void searchMetadataDirectBlankInputReturnsHelpfulState() {
        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadataDirect(
                '   ',
                'FieldUsage'
            );
        Test.stopTest();

        System.assertEquals(0, response.matchedComponents.size());
        System.assert(response.summary.contains('No search input provided'), 'Blank direct input should be explicit.');
        System.assertNotEquals(null, response.recommendations);
        System.assert(response.recommendations.size() > 0, 'Blank direct input should guide the user.');
    }

    @IsTest
    static void searchMetadataDirectFilteredReturnsOnlyRequestedSourceType() {
        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadataDirectFiltered(
                'Account.CustomerPriority__c',
                'FieldUsage',
                new List<String>{ 'ApexClass' },
                new List<String>{ 'UsesField' }
            );
        Test.stopTest();

        System.assert(response.matchedComponents.size() > 0, 'Expected filtered Apex usage results.');
        for (AiMetadataCopilotModels.MatchedComponent component : response.matchedComponents) {
            System.assertEquals('ApexClass', component.metadataType);
            System.assertEquals('UsesField', component.usageType);
        }
        System.assert(response.sourceTypeCounts.size() > 0, 'Expected source type facet counts.');
        System.assert(response.usageTypeCounts.size() > 0, 'Expected usage type facet counts.');
    }

    @IsTest
    static void searchMetadataDirectQualifiedInputIgnoresSameFieldOnOtherObject() {
        Metadata_Item__c apexItem = [
            SELECT Id, Metadata_Key__c
            FROM Metadata_Item__c
            WHERE Metadata_Type__c = 'ApexClass'
            LIMIT 1
        ];
        insertFieldUsage(
            apexItem,
            'Lead.CustomerPriority__c',
            'CustomField:Lead.CustomerPriority__c',
            'Lead',
            'CustomerPriority__c',
            'CustomerPriority__c'
        );
        insertFieldUsage(
            apexItem,
            'Case.CustomerPriority__c',
            'CustomField:Case.CustomerPriority__c',
            'Case',
            'CustomerPriority__c',
            'CustomerPriority__c'
        );

        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadataDirect(
                'Account.CustomerPriority__c',
                'FieldUsage'
            );
        Test.stopTest();

        System.assert(response.matchedComponents.size() > 0, 'Expected Account field usage matches.');
        for (AiMetadataCopilotModels.MatchedComponent component : response.matchedComponents) {
            System.assertEquals(
                'CustomField:Account.CustomerPriority__c',
                component.metadataKey,
                'Direct qualified searches must not broaden to Case.CustomerPriority__c.'
            );
        }
    }

    @IsTest
    static void qualifiedFieldSearchDoesNotReturnOtherObjectsWithSameFieldName() {
        Metadata_Item__c apexItem = [
            SELECT Id, Metadata_Key__c
            FROM Metadata_Item__c
            WHERE Metadata_Type__c = 'ApexClass'
            LIMIT 1
        ];
        Metadata_Item__c contactField = new Metadata_Item__c(
            Name = 'Contact.CustomerPriority__c',
            Metadata_Key__c = 'CustomField:Contact.CustomerPriority__c',
            Metadata_Type__c = 'CustomField',
            Api_Name__c = 'Contact.CustomerPriority__c',
            Developer_Name__c = 'CustomerPriority',
            Object_API_Name__c = 'Contact',
            Field_API_Name__c = 'CustomerPriority__c',
            Status__c = 'Active',
            Last_Indexed_On__c = System.now()
        );
        insert contactField;
        insert new Metadata_Usage__c(
            Usage_Key__c = apexItem.Metadata_Key__c + '->UsesField:Contact.CustomerPriority__c',
            Source_Metadata__c = apexItem.Id,
            Target_Metadata__c = contactField.Id,
            Source_Key__c = apexItem.Metadata_Key__c,
            Target_Key__c = contactField.Metadata_Key__c,
            Usage_Type__c = 'UsesField',
            Source_Type__c = 'ApexClass',
            Target_Type__c = 'CustomField',
            Match_Text__c = 'CustomerPriority__c',
            Context_Snippet__c = 'Matched token: CustomerPriority__c',
            Last_Analyzed_On__c = System.now()
        );

        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadata(
                MetadataCopilotTestDataFactory.searchRequest(
                    'Where is Account.CustomerPriority__c used?'
                )
            );
        Test.stopTest();

        System.assert(response.matchedComponents.size() > 0, 'Expected Account field usage matches.');
        for (AiMetadataCopilotModels.MatchedComponent component : response.matchedComponents) {
            System.assertEquals(
                'CustomField:Account.CustomerPriority__c',
                component.metadataKey,
                'Qualified field searches must stay scoped to the requested object.'
            );
        }
    }

    @IsTest
    static void emptySearchReturnsGracefulState() {
        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadata(
                MetadataCopilotTestDataFactory.searchRequest('Where is NonExistentField__c used?')
            );
        Test.stopTest();

        System.assertNotEquals(null, response);
        System.assertEquals(0, response.matchedComponents.size());
        System.assertNotEquals(null, response.summary);
        System.assertNotEquals(null, response.explanation);
        System.assert(!response.summary.contains('null'), 'Summary should never contain literal null string.');
    }

    @IsTest
    static void unparseablePromptReturnsHelpfulMessage() {
        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadata(
                MetadataCopilotTestDataFactory.searchRequest('...')
            );
        Test.stopTest();

        System.assertNotEquals(null, response);
        System.assertEquals(0, response.matchedComponents.size());
        System.assert(response.summary.contains('Could not identify'), 'Should return helpful guidance.');
        System.assertNotEquals(null, response.recommendations);
        System.assert(response.recommendations.size() > 0, 'Should have recommendations.');
    }

    @IsTest
    static void searchMetadataReturnsGroundedObjectUsage() {
        Test.startTest();
        AiMetadataCopilotModels.MetadataSearchResponse response =
            AiMetadataCopilotController.searchMetadata(
                MetadataCopilotTestDataFactory.searchRequest('Show all components related to Account')
            );
        Test.stopTest();

        System.assertEquals('ObjectUsage', response.normalizedQueryType);
        System.assertEquals('Account', response.normalizedQueryText);
        System.assert(response.matchedComponents.size() > 0, 'Expected at least one object usage match.');
    }

    @IsTest
    static void analyzeImpactReturnsAssessmentAndRecommendations() {
        MetadataRetentionService.storageMaximumMb=20; MetadataRetentionService.storageUsedMb=1;
        Test.startTest();
        AiMetadataCopilotModels.ImpactAnalysisResponse response =
            AiMetadataCopilotController.analyzeImpact(
                MetadataCopilotTestDataFactory.impactRequest(
                    'If I rename Account.CustomerPriority__c what breaks?'
                )
            );
        Test.stopTest();

        System.assertNotEquals(null, response.assessmentId);
        System.assert(response.impactedComponents.size() > 0, 'Expected impacted components.');
        System.assert(response.deploymentCautions.size() > 0, 'Expected deployment cautions.');
        System.assert(response.regressionTestAreas.size() > 0, 'Expected regression test areas.');
    }

    @IsTest
    static void analyzeImpactDirectReturnsImpactedComponents() {
        Test.startTest();
        AiMetadataCopilotModels.ImpactAnalysisResponse response =
            AiMetadataCopilotController.analyzeImpactDirect(
                'Account.CustomerPriority__c',
                'FieldUsage'
            );
        Test.stopTest();

        System.assert(response.impactedComponents.size() > 0, 'Expected direct impact to return impacted components.');
        System.assert(response.summary.contains('Account.CustomerPriority__c'));
    }

    @IsTest
    static void impactReturnsExpandableDependencyGraph() {
        Test.startTest();
        AiMetadataCopilotModels.ImpactAnalysisResponse response =
            AiMetadataCopilotController.analyzeImpactDirect(
                'Account.CustomerPriority__c',
                'FieldUsage'
            );
        Test.stopTest();

        System.assertNotEquals(null, response.dependencyGraph);
        System.assertEquals('CustomField:Account.CustomerPriority__c', response.dependencyGraph.rootKey);
        System.assert(response.dependencyGraph.nodes.size() > 1, 'Expected root and dependent nodes.');
        System.assert(response.dependencyGraph.edges.size() > 0, 'Expected dependency graph edges.');
        System.assert(response.dependencyGraph.directDependencyCount > 0, 'Expected direct dependency count.');
    }

    @IsTest
    static void dependencyGraphStopsAtConfiguredDepthAndDeduplicatesEdges() {
        Test.startTest();
        AiMetadataCopilotModels.DependencyGraphResponse graph =
            AiMetadataCopilotController.getDependencyGraph(
                'CustomField:Account.CustomerPriority__c',
                3,
                'Both',
                null,
                false
            );
        Test.stopTest();

        Set<String> edgeKeys = new Set<String>();
        for (AiMetadataCopilotModels.DependencyGraphNode node : graph.nodes) {
            System.assert(node.depth <= 3, 'Graph traversal must respect the maximum depth.');
        }
        for (AiMetadataCopilotModels.DependencyGraphEdge edge : graph.edges) {
            System.assert(!edgeKeys.contains(edge.key), 'Graph edges must be unique.');
            edgeKeys.add(edge.key);
        }
    }

    @IsTest
    static void analyzeImpactDirectTrimsVisibleFieldInput() {
        Test.startTest();
        AiMetadataCopilotModels.ImpactAnalysisResponse response =
            AiMetadataCopilotController.analyzeImpactDirect(
                '  Account.CustomerPriority__c  ',
                'FieldUsage'
            );
        Test.stopTest();

        System.assert(response.impactedComponents.size() > 0, 'Whitespace around impact input should not lose matches.');
        System.assert(response.summary.contains('Account.CustomerPriority__c'));
    }

    @IsTest
    static void analyzeImpactPreservesExistingAssessmentForSameQuery() {
        MetadataRetentionService.storageMaximumMb=20; MetadataRetentionService.storageUsedMb=1;
        insert new Impact_Assessment__c(
            Query_Text__c = 'Account.CustomerPriority__c',
            Query_Type__c = 'FieldUsage',
            Summary__c = 'Old summary',
            Impact_Level__c = 'Low',
            Match_Count__c = 0
        );

        Integer beforeCount = [SELECT COUNT() FROM Impact_Assessment__c];

        Test.startTest();
        AiMetadataCopilotModels.ImpactAnalysisResponse response =
            AiMetadataCopilotController.analyzeImpact(
                MetadataCopilotTestDataFactory.impactRequest(
                    'If I rename Account.CustomerPriority__c what breaks?'
                )
            );
        Test.stopTest();

        Integer afterCount = [SELECT COUNT() FROM Impact_Assessment__c];
        Impact_Assessment__c updatedAssessment = [
            SELECT Id, Summary__c, Match_Count__c
            FROM Impact_Assessment__c
            WHERE Id = :response.assessmentId
        ];

        System.assertEquals(beforeCount + 1, afterCount, 'Changed evidence must create a new assessment without rewriting history.');
        System.assertEquals(1, [SELECT COUNT() FROM Impact_Assessment__c WHERE Match_Count__c = 0]);
        System.assert(updatedAssessment.Match_Count__c > 0, 'Expected the new assessment to describe observed matches.');
        System.assert(updatedAssessment.Summary__c.contains('Account.CustomerPriority__c'));
    }

    @IsTest
    static void analyzeImpactWithUnparseablePromptReturnsEmptyGracefully() {
        Test.startTest();
        AiMetadataCopilotModels.ImpactAnalysisResponse response =
            AiMetadataCopilotController.analyzeImpact(
                MetadataCopilotTestDataFactory.impactRequest('?')
            );
        Test.stopTest();

        System.assertNotEquals(null, response);
        System.assertEquals(0, response.impactedComponents.size());
        System.assertNotEquals(null, response.summary);
    }

    @IsTest
    static void healthCheckReturnsStatus() {
        Test.startTest();
        MetadataHealthService.HealthStatus status = AiMetadataCopilotController.checkHealth();
        Test.stopTest();

        System.assertNotEquals(null, status);
        System.assert(status.indexedItemCount >= 0, 'indexedItemCount should be non-negative.');
        System.assert(status.usageRecordCount >= 0, 'usageRecordCount should be non-negative.');
        System.assertNotEquals(null, status.warnings);
        System.assertNotEquals(null, status.recommendations);
    }

    @IsTest
    static void indexerRejectsLegacyWritesForEveryLifecycleStatus() {
        MetadataExtractionService.ExtractedMetadataItem flowItem =
            new MetadataExtractionService.ExtractedMetadataItem();
        flowItem.metadataType = 'Flow';
        flowItem.metadataKey = 'Flow:Draft Flow Regression ' + System.now().getTime();
        flowItem.apiName = 'Draft Flow Regression';
        flowItem.developerName = flowItem.apiName;
        flowItem.sourceRecordId = '301000000000000AAA';
        flowItem.status = 'Draft';

        Test.startTest();
        MetadataIndexerService.IndexingResult result =
            new MetadataIndexerService().indexMetadataItems(
                new List<MetadataExtractionService.ExtractedMetadataItem>{flowItem}
            );
        Test.stopTest();

        System.assertEquals(0, result.successCount);
        System.assertEquals(1, result.skippedCount);
        System.assert(result.warningSummary.contains('read-only'));
        System.assertEquals(0, [SELECT COUNT() FROM Metadata_Item__c WHERE Metadata_Key__c = :flowItem.metadataKey]);
    }

    @IsTest
    static void indexerRejectsAllLegacyItemsIncludingMalformedInputs() {
        MetadataExtractionService.ExtractedMetadataItem blankKeyItem =
            new MetadataExtractionService.ExtractedMetadataItem();
        blankKeyItem.status = null;

        MetadataExtractionService.ExtractedMetadataItem fallbackNameItem =
            new MetadataExtractionService.ExtractedMetadataItem();
        fallbackNameItem.metadataType = 'Flow';
        fallbackNameItem.metadataKey = 'Flow:Indexer Fallback Name ' + System.now().getTime();
        fallbackNameItem.status = null;

        MetadataExtractionService.ExtractedMetadataItem activeItem =
            new MetadataExtractionService.ExtractedMetadataItem();
        activeItem.metadataType = 'Flow';
        activeItem.metadataKey = 'Flow:Indexer Active Status ' + System.now().getTime();
        activeItem.apiName = 'Indexer Active Status';
        activeItem.status = 'Active';

        Test.startTest();
        MetadataIndexerService.IndexingResult result =
            new MetadataIndexerService().indexMetadataItems(
                new List<MetadataExtractionService.ExtractedMetadataItem>{
                    null,
                    blankKeyItem,
                    fallbackNameItem,
                    activeItem
                }
            );
        MetadataIndexerService.IndexingResult emptyResult =
            new MetadataIndexerService().indexMetadataItems(
                new List<MetadataExtractionService.ExtractedMetadataItem>()
            );
        Test.stopTest();

        System.assertEquals(4, result.totalItems);
        System.assertEquals(0, result.successCount);
        System.assertEquals(4, result.errorCount);
        System.assertEquals(4, result.skippedCount);
        System.assertEquals(0, emptyResult.totalItems);
    }

    @IsTest
    static void indexerCannotStartCompetingLegacyCapture() {
        Test.setMock(HttpCalloutMock.class, new ToolingApiMock());

        Test.startTest();
        MetadataIndexerService.IndexingResult result =
            new MetadataIndexerService().indexAllSupportedMetadata();
        Test.stopTest();

        System.assertEquals(0, result.totalItems);
        System.assert(result.warningSummary.contains('read-only'));
        System.assertEquals(0, Limits.getCallouts());
        System.assertEquals(0, result.errorCount, 'Mock metadata should index without errors.');
    }

    @IsTest
    static void runSecurityAuditPersistsAuditRun() {
        MetadataRetentionService.storageMaximumMb=20; MetadataRetentionService.storageUsedMb=1;
        Test.startTest();
        AiMetadataCopilotModels.SecurityAuditResponse response =
            AiMetadataCopilotController.runSecurityAudit(
                MetadataCopilotTestDataFactory.securityRequest(
                    'Who can access Account.CustomerPriority__c?'
                )
            );
        Test.stopTest();

        System.assertNotEquals(null, response.runKey);
        System.assertNotEquals(null, response.summary);
        System.assertEquals(1, [
            SELECT COUNT()
            FROM Security_Audit_Run__c
            WHERE Run_Key__c = :response.runKey
        ]);
    }

    @IsTest
    static void runSecurityAuditDirectStaysOnRequestedField() {
        Test.startTest();
        AiMetadataCopilotModels.SecurityAuditResponse response =
            AiMetadataCopilotController.runSecurityAuditDirect('Account.CustomerPriority__c');
        Test.stopTest();

        System.assertNotEquals(null, response.runKey);
        for (AiMetadataCopilotModels.SecurityFindingRow finding : response.findings) {
            System.assertEquals('Account', finding.objectApiName);
            System.assertEquals('CustomerPriority__c', finding.fieldApiName);
        }
    }

    @IsTest
    static void sensitiveClassificationReturnsExactConfiguredFieldScope() {
        Test.startTest();
        List<SensitiveDataClassificationService.SensitiveTarget> targets =
            new SensitiveDataClassificationService().getSensitiveTargets('Account', 'CustomerPriority__c');
        Test.stopTest();

        System.assertEquals(1, targets.size(), 'Expected the configured Account.CustomerPriority__c rule.');
        System.assertEquals('Account', targets[0].objectApiName);
        System.assertEquals('CustomerPriority__c', targets[0].fieldApiName);
    }

    @IsTest
    static void sensitiveClassificationFallsBackToRequestedObjectOnly() {
        Test.startTest();
        List<SensitiveDataClassificationService.SensitiveTarget> targets =
            new SensitiveDataClassificationService().getSensitiveTargets('Account', 'Unconfigured_Field__c');
        Test.stopTest();

        System.assertEquals(1, targets.size(), 'Object-qualified fallback should stay on the requested object.');
        System.assertEquals('Account', targets[0].objectApiName);
        System.assertEquals('Unconfigured_Field__c', targets[0].fieldApiName);
    }

    @IsTest
    static void fieldOnlySecurityScopeFallsBackToIndexedOwner() {
        insert new Metadata_Item__c(
            Name = 'Case.Unconfigured_Field__c',
            Metadata_Key__c = 'CustomField:Case.Unconfigured_Field__c',
            Metadata_Type__c = 'CustomField',
            Api_Name__c = 'Case.Unconfigured_Field__c',
            Developer_Name__c = 'Unconfigured_Field',
            Object_API_Name__c = 'Case',
            Field_API_Name__c = 'Unconfigured_Field__c',
            Status__c = 'Active',
            Last_Indexed_On__c = System.now()
        );

        Test.startTest();
        List<SensitiveDataClassificationService.SensitiveTarget> targets =
            new SensitiveDataClassificationService().getSensitiveTargets(null, 'Unconfigured_Field__c');
        Test.stopTest();

        System.assertEquals(1, targets.size(), 'Field-only fallback should use the indexed owning object.');
        System.assertEquals('Case', targets[0].objectApiName);
        System.assertEquals('Unconfigured_Field__c', targets[0].fieldApiName);
    }

    @IsTest
    static void fieldOnlySecurityScopeDoesNotExpandToAllBaselineObjectsWhenUnresolved() {
        Test.startTest();
        List<SensitiveDataClassificationService.SensitiveTarget> targets =
            new SensitiveDataClassificationService().getSensitiveTargets(null, 'Unindexed_Test_Field__c');
        Test.stopTest();

        System.assertEquals(
            0,
            targets.size(),
            'Unresolved field-only security audits should not scan every Health Cloud baseline object.'
        );
    }

    @IsTest
    static void runSecurityAuditDirectTrimsQualifiedFieldInput() {
        Test.startTest();
        AiMetadataCopilotModels.SecurityAuditResponse response =
            AiMetadataCopilotController.runSecurityAuditDirect('  Account.CustomerPriority__c  ');
        Test.stopTest();

        System.assert(response.findings.size() > 0, 'Expected security findings for trimmed qualified input.');
        for (AiMetadataCopilotModels.SecurityFindingRow finding : response.findings) {
            System.assertEquals('Account', finding.objectApiName);
            System.assertEquals('CustomerPriority__c', finding.fieldApiName);
        }
    }

    @IsTest
    static void compareEnvironmentsReturnsDeploymentAssessment() {
        Test.startTest();
        AiMetadataCopilotModels.DeploymentCompareResponse response =
            AiMetadataCopilotController.compareEnvironments(
                MetadataCopilotTestDataFactory.deploymentRequest()
            );
        Test.stopTest();

        System.assertEquals(null,response.assessmentKey);
        System.assertEquals(null,response.readinessScore,'Environment labels alone cannot establish verified comparison inputs.');
        System.assertEquals(false,response.comparisonReady);
        System.assertEquals(false,response.assessmentSaved);
        System.assertEquals(0,response.findings.size());
    }

    @IsTest
    static void compareEnvironmentsHonorsExplicitSnapshotKeys() {
        List<Metadata_Snapshot__c> snapshots = [
            SELECT Snapshot_Key__c
            FROM Metadata_Snapshot__c
            WHERE Snapshot_Type__c = 'EnvironmentCompare'
            ORDER BY Completed_On__c ASC
            LIMIT 2
        ];
        AiMetadataCopilotModels.DeploymentCompareRequest request =
            MetadataCopilotTestDataFactory.deploymentRequest();
        request.sourceSnapshotKey = snapshots[0].Snapshot_Key__c;
        request.targetSnapshotKey = snapshots[1].Snapshot_Key__c;

        Test.startTest();
        AiMetadataCopilotModels.DeploymentCompareResponse response =
            AiMetadataCopilotController.compareEnvironments(request);
        Test.stopTest();

        System.assertEquals(request.sourceSnapshotKey, response.sourceSnapshotKey);
        System.assertEquals(request.targetSnapshotKey, response.targetSnapshotKey);
        System.assertEquals(false,response.comparisonReady,'Explicit keys cannot promote legacy snapshots to verified evidence.');
        System.assertEquals(null,response.readinessScore);
        System.assertEquals(false,response.assessmentSaved);
    }

    @IsTest
    static void compareSnapshotsPreviewCalculatesWithoutSavingAssessmentOrFindings() {
        User viewer = MetadataCopilotTestDataFactory.evidenceViewer();
        List<PermissionSetAssignment> setupAssignments = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(
                AssigneeId = viewer.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'AI_Metadata_Snapshot_Viewer'].Id
            ),
            new PermissionSetAssignment(
                AssigneeId = viewer.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'AI_Metadata_Copilot_Admin'].Id
            )
        };
        insert setupAssignments;
        String baselineKey;
        String targetKey;
        System.runAs(viewer) {
            baselineKey = insertVerifiedPreviewSnapshot('Preview baseline', 'class body one');
            targetKey = insertVerifiedPreviewSnapshot('Preview target', 'class body two');
        }
        delete setupAssignments[1];

        System.runAs(viewer) {
            Test.setMock(HttpCalloutMock.class, new PreviewSnapshotSourceMock('class body two'));
            Integer assessmentsBefore = [SELECT COUNT() FROM Deployment_Assessment__c];
            Integer findingsBefore = [SELECT COUNT() FROM Deployment_Finding__c];

            Test.startTest();
            String payload = AiMetadataCopilotController.compareSnapshotsPreview(baselineKey, targetKey);
            System.assertEquals(0, Limits.getDmlStatements());
            Test.stopTest();

            AiMetadataCopilotModels.DeploymentCompareResponse response =
                (AiMetadataCopilotModels.DeploymentCompareResponse)JSON.deserialize(
                    payload, AiMetadataCopilotModels.DeploymentCompareResponse.class
                );
            System.assertEquals(true, response.comparisonReady);
            System.assertEquals('Available', response.comparisonStatus);
            System.assertEquals('Assessed', response.readinessStatus);
            System.assertEquals(true, response.coverageComplete);
            System.assertEquals(1, response.changedCount);
            System.assertEquals(null, response.assessmentKey);
            System.assertEquals(false, response.assessmentSaved);
            System.assert(response.explanation.contains('Read-only preview; no assessment or findings were saved.'));
            System.assertEquals(assessmentsBefore, [SELECT COUNT() FROM Deployment_Assessment__c]);
            System.assertEquals(findingsBefore, [SELECT COUNT() FROM Deployment_Finding__c]);
        }
    }

    @IsTest
    static void compareSnapshotsPreviewReturnsObservedDiffWithApprovedUnknownCoverage() {
        User viewer = MetadataCopilotTestDataFactory.evidenceViewer();
        List<PermissionSetAssignment> setupAssignments = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(
                AssigneeId = viewer.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'AI_Metadata_Snapshot_Viewer'].Id
            ),
            new PermissionSetAssignment(
                AssigneeId = viewer.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'AI_Metadata_Copilot_Admin'].Id
            )
        };
        insert setupAssignments;
        String baselineKey;
        String targetKey;
        System.runAs(viewer) {
            baselineKey = insertVerifiedPreviewSnapshot('Demo baseline',
                new Map<String,String>{'DemoReleaseGate' => 'before'}, true, 3600);
            targetKey = insertVerifiedPreviewSnapshot('Demo release candidate',
                new Map<String,String>{'DemoReleaseGate' => 'after', 'DemoReleaseAudit' => 'new'}, true, 3600);
        }
        delete setupAssignments[1];

        System.runAs(viewer) {
            Test.startTest();
            String payload = AiMetadataCopilotController.compareSnapshotsPreview(baselineKey, targetKey);
            System.assertEquals(0, Limits.getDmlStatements());
            Test.stopTest();

            AiMetadataCopilotModels.DeploymentCompareResponse response =
                (AiMetadataCopilotModels.DeploymentCompareResponse)JSON.deserialize(
                    payload, AiMetadataCopilotModels.DeploymentCompareResponse.class
                );
            System.assertEquals(true, response.comparisonReady);
            System.assertEquals('Available', response.comparisonStatus);
            System.assertEquals('ReadinessBlocked', response.readinessStatus);
            System.assertEquals('Unknown', response.coverageStatus);
            System.assertEquals(false, response.coverageComplete);
            System.assert(response.blockerCodes.contains('SNAPSHOT_RESTRICTED_COVERAGE'));
            System.assertEquals(1, response.addedCount);
            System.assertEquals(0, response.removedCount);
            System.assertEquals(1, response.changedCount);
            System.assertEquals(2, response.findings.size());
            Map<String,AiMetadataCopilotModels.DeploymentFindingRow> findingsByName =
                new Map<String,AiMetadataCopilotModels.DeploymentFindingRow>();
            for (AiMetadataCopilotModels.DeploymentFindingRow finding : response.findings) {
                findingsByName.put(finding.componentName, finding);
            }
            System.assertEquals('ChangedMetadata', findingsByName.get('DemoReleaseGate').findingType);
            System.assertEquals('MissingInSource', findingsByName.get('DemoReleaseAudit').findingType);
            System.assert(response.rollbackChecklist.toString().contains('DemoReleaseGate'));
            System.assert(response.rollbackChecklist.toString().contains('DemoReleaseAudit'));
            System.assert(response.testChecklist.toString().contains('DemoReleaseGate'));
            System.assert(response.testChecklist.toString().contains('DemoReleaseAudit'));
            System.assert(response.explanation.contains('zero uncaptured or inaccessible changes'));
            System.assert(!response.explanation.contains('Some snapshot items were withheld by your metadata access permissions.'));
            System.assert(response.explanation.contains('Readiness remains blocked'));
            System.assertEquals(null, response.readinessScore);
            System.assertEquals(null, response.assessmentKey);
            System.assertEquals(false, response.assessmentSaved);
        }
    }

    @IsTest
    static void compareSnapshotsPreviewReturnsOnlyAccessibleDiffWhenItemsAreWithheld() {
        User viewer = MetadataCopilotTestDataFactory.evidenceViewer();
        List<PermissionSetAssignment> setupAssignments = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(
                AssigneeId = viewer.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'AI_Metadata_Snapshot_Viewer'].Id
            ),
            new PermissionSetAssignment(
                AssigneeId = viewer.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'AI_Metadata_Copilot_Admin'].Id
            )
        };
        insert setupAssignments;
        String baselineKey;
        String targetKey;
        System.runAs(viewer) {
            baselineKey = insertVerifiedPreviewSnapshot('Restricted baseline',
                new Map<String,String>{'DemoReleaseGate' => 'before'}, false, 3600,
                new List<String>{'NeverInstalledBase__c.PrivateField__c'});
            targetKey = insertVerifiedPreviewSnapshot('Restricted target',
                new Map<String,String>{'DemoReleaseGate' => 'after', 'DemoReleaseAudit' => 'new'}, false, 3600,
                new List<String>{'NeverInstalledTarget__c.SecretField__c'});
        }
        delete setupAssignments[1];

        System.runAs(viewer) {
            Test.startTest();
            String payload = AiMetadataCopilotController.compareSnapshotsPreview(baselineKey, targetKey);
            System.assertEquals(0, Limits.getDmlStatements());
            Test.stopTest();

            AiMetadataCopilotModels.DeploymentCompareResponse response =
                (AiMetadataCopilotModels.DeploymentCompareResponse)JSON.deserialize(
                    payload, AiMetadataCopilotModels.DeploymentCompareResponse.class
                );
            System.assertEquals(true, response.comparisonReady);
            System.assertEquals(false, response.coverageComplete);
            System.assertEquals('Unknown', response.coverageStatus);
            System.assertEquals('ReadinessBlocked', response.readinessStatus);
            System.assert(response.blockerCodes.contains('SNAPSHOT_RESTRICTED_COVERAGE'));
            System.assert(response.blockerCodes.contains('SNAPSHOT_ACCESS_RESTRICTED'));
            System.assertEquals(1, response.changedCount);
            System.assertEquals(1, response.addedCount);
            System.assertEquals(0, response.removedCount);
            System.assertEquals(2, response.findings.size());
            System.assert(response.rollbackChecklist.size() > 0);
            System.assert(response.testChecklist.size() > 0);
            Map<String,AiMetadataCopilotModels.DeploymentFindingRow> findingsByName =
                new Map<String,AiMetadataCopilotModels.DeploymentFindingRow>();
            for (AiMetadataCopilotModels.DeploymentFindingRow finding : response.findings) {
                findingsByName.put(finding.componentName, finding);
            }
            System.assertEquals('ChangedMetadata', findingsByName.get('DemoReleaseGate').findingType);
            System.assertEquals('MissingInSource', findingsByName.get('DemoReleaseAudit').findingType);
            System.assert(!payload.contains('NeverInstalledBase__c.PrivateField__c'));
            System.assert(!payload.contains('NeverInstalledTarget__c.SecretField__c'));
            System.assert(!response.explanation.contains('NeverInstalled'));
            System.assert(response.explanation.contains('Some snapshot items were withheld by your metadata access permissions.'));
            System.assert(response.explanation.contains('zero uncaptured or inaccessible changes'));
            System.assert(!response.explanation.contains('2 withheld'));
            System.assertEquals(false, response.assessmentSaved);
        }
    }

    @IsTest
    static void compareSnapshotsPreviewBlocksInvalidUnverifiedAndIncompatibleInputs() {
        User viewer = MetadataCopilotTestDataFactory.evidenceViewer();
        List<PermissionSetAssignment> setupAssignments = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(
                AssigneeId = viewer.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'AI_Metadata_Snapshot_Viewer'].Id
            ),
            new PermissionSetAssignment(
                AssigneeId = viewer.Id,
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'AI_Metadata_Copilot_Admin'].Id
            )
        };
        insert setupAssignments;
        String verifiedKey;
        String incompatibleKey;
        String legacyKey;
        System.runAs(viewer) {
            verifiedKey = insertVerifiedPreviewSnapshot('Verified baseline', 'unchanged');
            incompatibleKey = insertVerifiedPreviewSnapshot('Different policy',
                new Map<String,String>{'SnapshotPreviewExample' => 'different policy'}, false, 7200);
            legacyKey = [SELECT Snapshot_Key__c FROM Metadata_Snapshot__c WHERE Format_Version__c = null LIMIT 1].Snapshot_Key__c;
        }
        delete setupAssignments[1];

        System.runAs(viewer) {
            Test.startTest();
            List<AiMetadataCopilotModels.DeploymentCompareResponse> responses =
                new List<AiMetadataCopilotModels.DeploymentCompareResponse>();
            for (List<String> pair : new List<List<String>>{
                new List<String>{verifiedKey, verifiedKey},
                new List<String>{legacyKey, verifiedKey},
                new List<String>{verifiedKey, incompatibleKey}
            }) {
                responses.add((AiMetadataCopilotModels.DeploymentCompareResponse)JSON.deserialize(
                    AiMetadataCopilotController.compareSnapshotsPreview(pair[0], pair[1]),
                    AiMetadataCopilotModels.DeploymentCompareResponse.class
                ));
            }
            System.assertEquals(0, Limits.getDmlStatements());
            Test.stopTest();

            System.assert(responses[0].blockerCodes.contains('SNAPSHOT_SELECTION_REQUIRED'));
            System.assert(responses[1].blockerCodes.contains('SNAPSHOT_LEGACY_UNVERIFIED'));
            System.assert(responses[2].blockerCodes.contains('SNAPSHOT_SCOPE_INCOMPATIBLE'));
            for (AiMetadataCopilotModels.DeploymentCompareResponse response : responses) {
                System.assertEquals(false, response.comparisonReady);
                System.assertEquals(false, response.coverageComplete);
                System.assertEquals('ReadinessBlocked', response.readinessStatus);
                System.assertEquals(null, response.readinessScore);
                System.assertEquals(null, response.addedCount);
                System.assertEquals(null, response.removedCount);
                System.assertEquals(null, response.changedCount);
                System.assertEquals(0, response.findings.size());
                System.assertEquals(0, response.rollbackChecklist.size());
                System.assertEquals(0, response.testChecklist.size());
                System.assertEquals(false, response.assessmentSaved);
            }
        }
    }

    @IsTest
    static void deploymentWorkspaceListsCompletedSnapshots() {
        Test.startTest();
        AiMetadataCopilotModels.DeploymentWorkspaceState state =
            AiMetadataCopilotController.getDeploymentWorkspaceState();
        Test.stopTest();

        System.assertEquals(false,state.snapshotStorageReady);
        System.assertEquals(0,state.snapshots.size(),'Legacy Completed headers are preserved but not selectable as verified baselines.');
        System.assert([SELECT COUNT() FROM Metadata_Snapshot__c]>=2);
    }

    @IsTest
    static void deploymentWorkspaceCapturesSnapshotAndComparesItToBaseline() {
        Metadata_Snapshot__c baseline = [
            SELECT Snapshot_Key__c
            FROM Metadata_Snapshot__c
            WHERE Snapshot_Type__c = 'EnvironmentCompare'
            ORDER BY Completed_On__c ASC
            LIMIT 1
        ];
        Test.setMock(HttpCalloutMock.class, new ToolingApiMock());

        Test.startTest();
        Integer before=[SELECT COUNT() FROM Metadata_Snapshot__c]; Boolean denied=false;
        try { AiMetadataCopilotController.captureAndCompareDeployment(
                baseline.Snapshot_Key__c,
                'Current release candidate',
                'Current org'
            ); }
        catch(MetadataSnapshotCodec.SnapshotException expected) { denied=true; }
        catch(MetadataEvidenceAuthorization.AccessException expected) { denied=true; }
        Test.stopTest();
        System.assert(denied,'Unverified legacy baseline must be rejected before any capture is queued.');
        System.assertEquals(before,[SELECT COUNT() FROM Metadata_Snapshot__c]);
        System.assertEquals(0,[SELECT COUNT() FROM Metadata_Snapshot_Run__c]);
    }

    @IsTest
    static void naturalLanguageResolverMapsAFieldLabelFromCatalog() {
        Test.startTest();
        AiMetadataCopilotModels.NaturalLanguageInterpretation interpretation =
            new NaturalLanguageResolutionService().resolve(
                'Where is Customer Priority used?',
                'Search'
            );
        Test.stopTest();

        System.assertEquals('Account.CustomerPriority__c', interpretation.targetApiName);
        System.assertEquals('FieldUsage', interpretation.queryType);
        System.assertEquals(false, interpretation.isAmbiguous);
        System.assertEquals('CatalogFallback', interpretation.resolutionMethod);
    }

    @IsTest
    static void naturalLanguageInvocableActionReturnsGroundedTarget() {
        MetadataNaturalLanguageAction.Request request = new MetadataNaturalLanguageAction.Request();
        request.userPrompt = 'Where is Customer Priority used?';
        request.intent = 'Search';

        Test.startTest();
        List<MetadataNaturalLanguageAction.Response> responses =
            MetadataNaturalLanguageAction.resolve(
                new List<MetadataNaturalLanguageAction.Request>{ request }
            );
        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals('Account.CustomerPriority__c', responses[0].targetApiName);
        System.assertEquals('FieldUsage', responses[0].queryType);
    }

    @IsTest
    static void generateDocumentationUsesIndexedMetadata() {
        MetadataRetentionService.storageMaximumMb=20; MetadataRetentionService.storageUsedMb=1;
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Metadata_Item__c item = [
                SELECT Metadata_Key__c
                FROM Metadata_Item__c
                WHERE Metadata_Type__c = 'ApexClass'
                LIMIT 1
            ];

            Test.startTest();
            AiMetadataCopilotModels.DocumentationResponse response =
                AiMetadataCopilotController.generateDocumentation(
                    MetadataCopilotTestDataFactory.documentationRequest(item.Metadata_Key__c)
                );
            Test.stopTest();

            System.assertNotEquals(null, response.requestId);
            System.assert(response.technicalSummary.contains('ApexClass'));
            System.assertNotEquals(null, response.businessSummary);
        }
    }

    @IsTest
    static void runOptimizationScanReturnsGroundedFindings() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            Test.setMock(HttpCalloutMock.class, new ToolingApiMock());

            Test.startTest();
            AiMetadataCopilotModels.OptimizationScanResponse response =
                AiMetadataCopilotController.runOptimizationScan(
                    MetadataCopilotTestDataFactory.optimizationRequest()
                );
            Test.stopTest();

            System.assert(response.findings.size() > 0, 'Expected optimization findings.');
            System.assertNotEquals(null, response.summary);
        }
    }

    @IsTest
    static void refreshMetadataIndexUsesToolingMock() {
        Test.setMock(HttpCalloutMock.class, new ToolingApiMock());

        Test.startTest();
        AiMetadataCopilotModels.RefreshResponse response =
            AiMetadataCopilotController.refreshMetadataIndex();
        Test.stopTest();

        System.assertEquals('Incomplete', response.status);
        System.assertEquals(null, response.snapshotKey);
        System.assertEquals(0, response.indexedItems, 'Legacy history must not be refreshed in place.');
        System.assert(response.usageRelationships >= 0, 'Expected usage relationship count.');
    }

    private static void insertFieldUsage(
        Metadata_Item__c sourceItem,
        String fieldName,
        String fieldKey,
        String objectApiName,
        String fieldApiName,
        String matchText
    ) {
        Metadata_Item__c fieldItem = new Metadata_Item__c(
            Name = fieldName,
            Metadata_Key__c = fieldKey,
            Metadata_Type__c = 'CustomField',
            Api_Name__c = fieldName,
            Developer_Name__c = fieldApiName.removeEnd('__c'),
            Object_API_Name__c = objectApiName,
            Field_API_Name__c = fieldApiName,
            Status__c = 'Active',
            Last_Indexed_On__c = System.now()
        );
        insert fieldItem;

        insert new Metadata_Usage__c(
            Usage_Key__c = sourceItem.Metadata_Key__c + '->UsesField:' + fieldName,
            Source_Metadata__c = sourceItem.Id,
            Target_Metadata__c = fieldItem.Id,
            Source_Key__c = sourceItem.Metadata_Key__c,
            Target_Key__c = fieldItem.Metadata_Key__c,
            Usage_Type__c = 'UsesField',
            Source_Type__c = 'ApexClass',
            Target_Type__c = 'CustomField',
            Match_Text__c = matchText,
            Context_Snippet__c = 'Matched token: ' + matchText,
            Last_Analyzed_On__c = System.now()
        );
    }

    private class ToolingApiMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            response.setHeader('Content-Type', 'application/json');
            response.setBody(buildBody(request.getEndpoint()));
            return response;
        }

        private String buildBody(String endpoint) {
            String decodedEndpoint = EncodingUtil.urlDecode(endpoint, 'UTF-8');
            if(decodedEndpoint.contains('FROM Organization')) return JSON.serialize(new Map<String,Object>{
                'totalSize'=>1,'done'=>true,'records'=>new List<Object>{new Map<String,Object>{'Id'=>UserInfo.getOrganizationId()}}});
            if (decodedEndpoint.contains('FROM ApexClass')) {
                return JSON.serialize(new Map<String, Object>{
                    'totalSize' => 1,
                    'done' => true,
                    'records' => new List<Object>{
                        new Map<String, Object>{
                            'Id' => '01p000000000001AAA',
                            'Name' => 'CustomerPriorityDemoMock',
                            'NamespacePrefix' => null,
                            'Status' => 'Active',
                            'Body' => 'public class CustomerPriorityDemoMock { String idValue = \'001000000000001AAA\'; void m(){ System.debug(Account.CustomerPriority__c); } }'
                        }
                    }
                });
            }

            if (decodedEndpoint.contains('FROM Flow')) {
                return JSON.serialize(new Map<String, Object>{
                    'totalSize' => 2,
                    'done' => true,
                    'records' => new List<Object>{
                        new Map<String, Object>{
                            'Id' => '301000000000001AAA',
                            'MasterLabel' => 'Account Care Flow One',
                            'Status' => 'Active'
                        },
                        new Map<String, Object>{
                            'Id' => '301000000000002AAA',
                            'MasterLabel' => 'Account Care Flow Two',
                            'Status' => 'Active'
                        }
                    }
                });
            }

            return JSON.serialize(new Map<String, Object>{
                'totalSize' => 2,
                'done' => true,
                'records' => new List<Object>{
                    new Map<String, Object>{
                        'Id' => '00N000000000001AAA',
                        'DeveloperName' => 'CustomerPriority',
                        'NamespacePrefix' => null,
                        'TableEnumOrId' => 'Account'
                    },
                    new Map<String, Object>{
                        'Id' => '00N000000000002AAA',
                        'DeveloperName' => 'UnusedMockField',
                        'NamespacePrefix' => null,
                        'TableEnumOrId' => 'Account'
                    }
                }
            });
        }
    }

    private class PreviewSnapshotSourceMock implements HttpCalloutMock {
        private String targetBody;
        PreviewSnapshotSourceMock(String targetBody) { this.targetBody = targetBody; }

        public HttpResponse respond(HttpRequest request) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            response.setHeader('Content-Type', 'application/json');
            String endpoint = EncodingUtil.urlDecode(request.getEndpoint(), 'UTF-8');
            if (endpoint.endsWith('/userinfo')) {
                response.setBody(JSON.serialize(new Map<String,Object>{
                    'user_id' => UserInfo.getUserId(),
                    'organization_id' => UserInfo.getOrganizationId()
                }));
                return response;
            }
            if (endpoint.contains('/describe')) {
                String kind = endpoint.substringBefore('/describe').substringAfterLast('/');
                response.setBody(JSON.serialize(new Map<String,Object>{'name' => kind, 'queryable' => true}));
                return response;
            }

            List<Object> records = new List<Object>();
            if (endpoint.contains('FROM Organization')) {
                records.add(new Map<String,Object>{'Id' => UserInfo.getOrganizationId()});
            } else if (endpoint.contains('FROM UserPermissionAccess')) {
                records.add(new Map<String,Object>{'PermissionsViewSetup' => true});
            } else if (endpoint.contains('FROM ApexClass')) {
                records.add(endpoint.toLowerCase().contains(' where id')
                    ? previewSnapshotDefinition(targetBody)
                    : previewSnapshotSummary());
            }
            response.setBody(JSON.serialize(new Map<String,Object>{'done' => true, 'totalSize' => records.size(), 'records' => records}));
            return response;
        }
    }
}
