@IsTest
private class MetadataStorageSafetyTest {
    @TestSetup
    static void viewerPermission() { MetadataCopilotTestDataFactory.createEvidenceViewer(); }
    private static void allowStorage() {
        MetadataRetentionService.storageMaximumMb = 5;
        MetadataRetentionService.storageUsedMb = 1;
    }

    @IsTest
    static void capacityReservesHeadroomAndAccumulatesWrites() {
        allowStorage();
        System.assertEquals(true, MetadataRetentionService.canStoreRecords(1536));
        System.assertEquals(false, MetadataRetentionService.canStoreRecords(1537));
        System.assertEquals(true, MetadataRetentionService.reserveRecords(1536));
        System.assertEquals(false, MetadataRetentionService.optionalWritesAllowed());
        System.assertEquals(true, MetadataRetentionService.storagePressureLikely());
        System.assertEquals(false, MetadataRetentionService.reserveRecords(1));
    }

    @IsTest
    static void exhaustedAndInvalidCapacityFailClosed() {
        MetadataRetentionService.storageMaximumMb = 5;
        MetadataRetentionService.storageUsedMb = 4;
        System.assertEquals(false, MetadataRetentionService.optionalWritesAllowed());
        MetadataRetentionService.storageMaximumMb = 0;
        System.assertEquals(false, MetadataRetentionService.canStoreRecords(0));
        try {
            MetadataRetentionService.canStoreRecords(-1);
            System.assert(false, 'Negative capacity requests must be rejected.');
        } catch (IllegalArgumentException expected) {
            System.assert(expected.getMessage().contains('nonnegative'));
        }
    }
    @IsTest
    static void diagnosticsReuseSnapshotCountOnlyUntilDataChanges() {
        MetadataRetentionService.countGeneratedRecords();
        Integer queries=Limits.getQueries();
        System.assertEquals(0,MetadataRetentionService.generatedSnapshotCount());
        System.assertEquals(queries,Limits.getQueries(),'A diagnostic must not issue a duplicate count query.');
        insert new Metadata_Snapshot__c(Snapshot_Key__c='historical-test-only',Snapshot_Type__c='EnvironmentCompare',Status__c='Completed');
        queries=Limits.getQueries();
        System.assertEquals(1,MetadataRetentionService.generatedSnapshotCount(),'A write must invalidate the diagnostic count.');
        System.assertEquals(queries+1,Limits.getQueries());
    }

    @IsTest
    static void measuredCapacityAndInventoryAreReadableWithoutCallouts() {
        MetadataCopilotTestDataFactory.createFullScenario();
        System.assert(MetadataRetentionService.countGeneratedRecords() > 0);
        // Exercise the real platform limit reader as well as the injected capacity cases.
        MetadataRetentionService.optionalWritesAllowed();
        System.assertEquals(0, Limits.getCallouts());
    }

    @IsTest
    static void malformedAndLegacySnapshotsCannotAppearCompleted() {
        allowStorage();
        MetadataSnapshotService snapshots = new MetadataSnapshotService();
        List<MetadataExtractionService.ExtractedMetadataItem> items =
            MetadataCopilotTestDataFactory.createExtractedItems();
        items.add(items[0]);
        System.assertEquals(false, snapshots.saveSnapshot('EnvironmentCompare', 'Duplicate', null, items).saved);
        System.assertEquals(false, snapshots.saveSnapshot('EnvironmentCompare', 'Missing', null, null).saved);
        System.assertEquals(false, snapshots.saveSnapshot('MetadataRefresh', 'Legacy', null, items).saved);
        System.assertEquals(0, [SELECT COUNT() FROM Metadata_Snapshot__c]);
        System.assertEquals(0, [SELECT COUNT() FROM Metadata_Component_Version__c]);
    }

    @IsTest
    static void componentWriteFailureRollsBackSnapshotHeader() {
        allowStorage();
        List<MetadataExtractionService.ExtractedMetadataItem> items =
            MetadataCopilotTestDataFactory.createExtractedItems();
        items[0].apiName = ''.leftPad(256, 'x');
        MetadataSnapshotService.SnapshotResult rejected=new MetadataSnapshotService().saveSnapshot('EnvironmentCompare', 'Invalid version', null, items);
        System.assertEquals(false,rejected.saved,'Unverified supplied rows must never enter the verified capture path.');
        System.assertEquals(null,rejected.runId);
        System.assertEquals(0, [SELECT COUNT() FROM Metadata_Snapshot__c]);
        System.assertEquals(0, [SELECT COUNT() FROM Metadata_Component_Version__c]);
    }

    @IsTest
    static void healthDescribesMissingHistoryAndCapacityTruthfully() {
        MetadataRetentionService.storageMaximumMb = 5;
        MetadataRetentionService.storageUsedMb = 4;
        MetadataHealthService.HealthStatus health = MetadataHealthService.check();
        System.assertEquals(false, health.isHealthy);
        System.assertEquals(true, health.optionalWritesDisabled);
        System.assertEquals('Unknown', health.lastSuccessfulRefreshStatus);
        System.assertEquals(0, health.indexedItemCount);
    }

    @IsTest
    static void restrictedUserCannotPersistHistory() {
        allowStorage();
        User viewer = new User(
            Alias = 'strgtest', Email = 'storage@example.test',
            EmailEncodingKey = 'UTF-8', LastName = 'Storage test',
            LanguageLocaleKey = 'en_US', LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'Asia/Kolkata',
            Username = 'storage.' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)) + '@example.test',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id
        );
        insert viewer;
        System.runAs(viewer) {
            MetadataSnapshotService.SnapshotResult snapshot = new MetadataSnapshotService().saveSnapshot(
                'EnvironmentCompare', 'Denied', null, MetadataCopilotTestDataFactory.createExtractedItems());
            System.assertEquals(false, snapshot.saved);
            System.assert(snapshot.messages[0].contains('access'));
            MetadataImpactAnalysisService.ImpactSummaryResult impact = new MetadataImpactAnalysisService().analyzeFieldUsage(
                new List<MetadataSearchService.SearchResultRow>(), 'Account.Industry');
            System.assertEquals(null, impact.assessmentId);
            Boolean denied=false;
            try { new MetadataDocumentationService().generate(
                MetadataCopilotTestDataFactory.documentationRequest('ApexClass:NotVisible')); }
            catch(MetadataEvidenceAuthorization.AccessException expected) { denied=true; }
            System.assert(denied,'An unauthorized documentation request must be rejected before reading history.');
        }
    }

    @IsTest
    static void impactKeepsSeverityAndDirectEntrypointsCompatible() {
        allowStorage();
        MetadataImpactAnalysisService impact = new MetadataImpactAnalysisService();
        System.assertEquals(0, impact.analyzeFieldUsage('Account.Industry').matchCount);
        System.assertEquals(0, impact.analyzeObjectUsage('Account').matchCount);
        List<MetadataSearchService.SearchResultRow> rows = new List<MetadataSearchService.SearchResultRow>();
        for (Integer index = 0; index < 10; index++) {
            MetadataSearchService.SearchResultRow row = new MetadataSearchService.SearchResultRow();
            row.sourceMetadataType = 'ApexClass';
            row.sourceMetadataName = 'Example' + index;
            row.matchText = 'Account.Industry';
            rows.add(row);
        }
        System.assertEquals('High', impact.analyzeObjectUsage(rows, 'Account').impactLevel);
        while (rows.size() > 4) {
            rows.remove(rows.size() - 1);
        }
        System.assertEquals('Medium', impact.analyzeFieldUsage(rows, 'Account.Industry').impactLevel);
    }

    @IsTest
    static void emptySnapshotAndBlankGraphAreExplicit() {
        allowStorage();
        MetadataSnapshotService.SnapshotResult snapshot = new MetadataSnapshotService().saveSnapshot(
            'EnvironmentCompare', 'Empty declared list', null,
            new List<MetadataExtractionService.ExtractedMetadataItem>());
        System.assertEquals(false, snapshot.saved,'An empty caller-supplied list is not verified empty Tooling coverage.');
        System.assertEquals(0, snapshot.componentCount);
        AiMetadataCopilotModels.DependencyGraphResponse graph =
            new DependencyGraphService().build('', 1, 'Both', null, false);
        System.assertEquals(false, graph.complete);
        System.assertEquals(0, graph.edges.size());
        System.assert(graph.warnings.size() > 0);
    }

    @IsTest
    static void directLegacyWritersCannotBypassPause() {
        List<MetadataExtractionService.ExtractedMetadataItem> items =
            MetadataCopilotTestDataFactory.createExtractedItems();
        Test.startTest();
        MetadataIndexerService indexer = new MetadataIndexerService(new MetadataExtractionService());
        MetadataIndexerService.IndexingResult indexResult = indexer.indexMetadataItems(items);
        MetadataUsageAnalyzerService analyzer = new MetadataUsageAnalyzerService(new MetadataExtractionService());
        MetadataUsageAnalyzerService.AnalysisResult usageResult = analyzer.analyzeAndStoreUsage(items);
        indexer.indexAllSupportedMetadata();
        analyzer.analyzeAndStoreUsage();
        Test.stopTest();
        System.assertEquals(0, indexResult.successCount);
        System.assertEquals(items.size(), indexResult.skippedCount);
        System.assertEquals(0, usageResult.successCount);
        System.assertEquals(items.size(), usageResult.skippedSourceCount);
        System.assertEquals(0, [SELECT COUNT() FROM Metadata_Item__c]);
        System.assertEquals(0, [SELECT COUNT() FROM Metadata_Usage__c]);
        System.assertEquals(0, Limits.getCallouts());
    }

    @IsTest
    static void identicalDocumentationReusesSavedResult() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            allowStorage();
            MetadataCopilotTestDataFactory.createFullScenario();
            Metadata_Item__c item = [SELECT Metadata_Key__c FROM Metadata_Item__c LIMIT 1];
            Test.startTest();
            AiMetadataCopilotModels.DocumentationResponse first = AiMetadataCopilotController.generateDocumentation(
                MetadataCopilotTestDataFactory.documentationRequest(item.Metadata_Key__c));
            Integer savedCount = [SELECT COUNT() FROM Documentation_Request__c];
            AiMetadataCopilotModels.DocumentationResponse second = AiMetadataCopilotController.generateDocumentation(
                MetadataCopilotTestDataFactory.documentationRequest(item.Metadata_Key__c));
            Test.stopTest();
            System.assertNotEquals(null, first.requestId);
            System.assertEquals(first.requestId, second.requestId);
            System.assertEquals(savedCount, [SELECT COUNT() FROM Documentation_Request__c]);
        }
    }

    @IsTest
    static void lowStorageStillReturnsUnsavedDocumentation() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            MetadataRetentionService.storageMaximumMb = 5;
            MetadataRetentionService.storageUsedMb = 4;
            MetadataCopilotTestDataFactory.createFullScenario();
            Metadata_Item__c item = [SELECT Metadata_Key__c FROM Metadata_Item__c LIMIT 1];
            Integer savedCount = [SELECT COUNT() FROM Documentation_Request__c];
            AiMetadataCopilotModels.DocumentationResponse response = AiMetadataCopilotController.generateDocumentation(
                MetadataCopilotTestDataFactory.documentationRequest(item.Metadata_Key__c));
            System.assertEquals(null, response.requestId);
            System.assertNotEquals(null, response.technicalSummary);
            System.assert(response.explanation.contains('not saved'));
            System.assertEquals(savedCount, [SELECT COUNT() FROM Documentation_Request__c]);
        }
    }

    @IsTest
    static void impactNeverRecyclesAnUnrelatedSavedAssessment() {
        allowStorage();
        Impact_Assessment__c original = new Impact_Assessment__c(
            Query_Text__c = 'Contact.Email', Query_Type__c = 'FieldUsage',
            Summary__c = 'Saved historical assessment', Impact_Level__c = 'Low', Match_Count__c = 0
        );
        insert original;
        MetadataImpactAnalysisService impact = new MetadataImpactAnalysisService();
        MetadataImpactAnalysisService.ImpactSummaryResult first = impact.analyzeFieldUsage(
            new List<MetadataSearchService.SearchResultRow>(), 'Account.Industry');
        MetadataImpactAnalysisService.ImpactSummaryResult second = impact.analyzeFieldUsage(
            new List<MetadataSearchService.SearchResultRow>(), 'Account.Industry');
        System.assertNotEquals(original.Id, first.assessmentId);
        System.assertEquals(first.assessmentId, second.assessmentId);
        original = [SELECT Summary__c, Query_Text__c FROM Impact_Assessment__c WHERE Id = :original.Id];
        System.assertEquals('Saved historical assessment', original.Summary__c);
        System.assertEquals('Contact.Email', original.Query_Text__c);
    }

    @IsTest
    static void lowStorageDoesNotOverwriteImpactHistoryOrCaptureSnapshot() {
        MetadataRetentionService.storageMaximumMb = 5;
        MetadataRetentionService.storageUsedMb = 4;
        MetadataCopilotTestDataFactory.createFullScenario();
        Integer snapshotCount = [SELECT COUNT() FROM Metadata_Snapshot__c];
        MetadataImpactAnalysisService.ImpactSummaryResult impact = new MetadataImpactAnalysisService().analyzeFieldUsage(
            new List<MetadataSearchService.SearchResultRow>(), 'Account.Industry');
        MetadataSnapshotService.SnapshotResult snapshot = new MetadataSnapshotService().saveSnapshot(
            'EnvironmentCompare', 'Capacity test', null, MetadataCopilotTestDataFactory.createExtractedItems());
        System.assertEquals(null, impact.assessmentId);
        System.assertEquals(false, snapshot.saved);
        System.assertEquals(snapshotCount, [SELECT COUNT() FROM Metadata_Snapshot__c]);
        System.assertEquals(0, [SELECT COUNT() FROM Impact_Assessment__c]);
    }

    @IsTest
    static void repeatedOptimizationDoesNotDuplicateSavedFindings() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            allowStorage();
            Test.setMock(HttpCalloutMock.class, new ExtractionMock());
            Test.startTest();
            AiMetadataCopilotModels.OptimizationScanResponse first =
                AiMetadataCopilotController.runOptimizationScan(MetadataCopilotTestDataFactory.optimizationRequest());
            Integer savedCount = [SELECT COUNT() FROM Optimization_Finding__c];
            System.enqueueJob(new RepeatOptimization(savedCount));
            Test.stopTest();
            System.assert(first.findings.size() > 0);
            System.assert(savedCount > 0);
            System.assertEquals(savedCount, [SELECT COUNT() FROM Optimization_Finding__c]);
            System.assert(first.explanation.contains('Unused candidates are unavailable'));
        }
    }

    @IsTest
    static void lowStorageReturnsOptimizationWithExplicitPersistenceWarning() {
        System.runAs(MetadataCopilotTestDataFactory.evidenceViewer()) {
            MetadataRetentionService.storageMaximumMb = 5;
            MetadataRetentionService.storageUsedMb = 4;
            Test.setMock(HttpCalloutMock.class, new ExtractionMock());
            Test.startTest();
            AiMetadataCopilotModels.OptimizationScanResponse response =
                AiMetadataCopilotController.runOptimizationScan(MetadataCopilotTestDataFactory.optimizationRequest());
            Test.stopTest();
            System.assert(response.findings.size() > 0);
            System.assert(response.persistenceWarnings.size() > 0);
            System.assertEquals(0, [SELECT COUNT() FROM Optimization_Finding__c]);
            System.assertEquals(0, new UnusedMetadataScanner().scan().size());
        }

    }

    private class ExtractionMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            List<Object> records = new List<Object>();
            String endpoint=EncodingUtil.urlDecode(request.getEndpoint(),'UTF-8');
            if(endpoint.contains('FROM Organization')) records.add(new Map<String,Object>{'Id'=>UserInfo.getOrganizationId()});
            else if (endpoint.contains('FROM ApexClass')) {
                records.add(new Map<String, Object>{
                    'Id' => '01p000000000001AAA', 'Name' => 'StorageExample',
                    'NamespacePrefix' => null, 'Status' => 'Active',
                    'Body' => 'public class StorageExample { String value = \'001000000000001AAA\'; }'
                });
            }
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            response.setBody(JSON.serialize(new Map<String, Object>{
                'totalSize' => records.size(), 'done' => true, 'records' => records
            }));
            return response;
        }
    }

    private class RepeatOptimization implements Queueable, Database.AllowsCallouts {
        private Integer savedCount;
        RepeatOptimization(Integer savedCount) {
            this.savedCount = savedCount;
        }
        public void execute(QueueableContext context) {
            AiMetadataCopilotModels.OptimizationScanResponse response =
                AiMetadataCopilotController.runOptimizationScan(MetadataCopilotTestDataFactory.optimizationRequest());
            System.assertEquals(0, response.persistenceWarnings.size());
            System.assertEquals(savedCount, [SELECT COUNT() FROM Optimization_Finding__c]);
        }
    }

    @IsTest
    static void refreshCannotRewriteLegacyHistory() {
        MetadataCopilotTestDataFactory.createFullScenario();
        Integer itemCount = [SELECT COUNT() FROM Metadata_Item__c];
        Integer usageCount = [SELECT COUNT() FROM Metadata_Usage__c];
        Test.startTest();
        AiMetadataCopilotModels.RefreshResponse response =
            AiMetadataCopilotController.refreshMetadataIndex();
        Test.stopTest();
        System.assertEquals('Incomplete', response.status);
        System.assertEquals(0, response.indexedItems);
        System.assertEquals(false, response.snapshotSaved);
        System.assertEquals(itemCount, [SELECT COUNT() FROM Metadata_Item__c]);
        System.assertEquals(usageCount, [SELECT COUNT() FROM Metadata_Usage__c]);
    }

    @IsTest
    static void cleanupPreservesLegacyRowsAndProtectedHistory() {
        MetadataCopilotTestDataFactory.createFullScenario();
        insert new Metadata_Item__c(
            Name = 'Unresolved historical field',
            Metadata_Key__c = 'CustomField:01I000000000001',
            Metadata_Type__c = 'CustomField',
            Status__c = 'Active'
        );
        Integer itemCount = [SELECT COUNT() FROM Metadata_Item__c];
        Integer usageCount = [SELECT COUNT() FROM Metadata_Usage__c];
        Integer snapshotCount = [SELECT COUNT() FROM Metadata_Snapshot__c];
        Integer assessmentCount = [SELECT COUNT() FROM Deployment_Assessment__c];

        Test.startTest();
        MetadataRetentionService.RetentionResult result =
            new MetadataRetentionService().cleanupBeforeRefresh();
        Test.stopTest();

        System.assertEquals(false, result.cleanupApplied);
        System.assertEquals(0, result.deletedRecords);
        System.assertEquals(itemCount, [SELECT COUNT() FROM Metadata_Item__c]);
        System.assertEquals(usageCount, [SELECT COUNT() FROM Metadata_Usage__c]);
        System.assertEquals(snapshotCount, [SELECT COUNT() FROM Metadata_Snapshot__c]);
        System.assertEquals(assessmentCount, [SELECT COUNT() FROM Deployment_Assessment__c]);
    }
}
