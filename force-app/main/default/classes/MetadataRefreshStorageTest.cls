@IsTest
private class MetadataRefreshStorageTest {
    @IsTest static void packingHonorsCharacterAndReceiptBounds() {
        System.assertEquals(2,MetadataRefreshPlan.pages(new List<Integer>{30000,30000},8));
        System.assertEquals(2,MetadataRefreshPlan.pages(new List<Integer>{1,1,1,1,1,1,1,1,1},8));
        try { MetadataRefreshPlan.pages(new List<Integer>{59999},8); System.assert(false); }
        catch(MetadataRefreshPlan.PlanException expected) { System.assertEquals('PLANNER_ENTRY_SIZE',expected.getMessage()); }
    }
    @IsTest static void emptyCatalogHasStableBudget() {
        Map<String,Object> report=emptyReport(); MetadataRefreshPlan planner=new MetadataRefreshPlan(); planner.append(report);
        Map<String,Object> plan=planner.finish();
        System.assertEquals(27,plan.get('admittedRows')); System.assertEquals(25,plan.get('verifiedPartAllowance'));
        System.assertEquals(6232,plan.get('stateCharacters')); System.assertEquals(true,plan.get('fitsCandidateBudget'));
        System.assertEquals(MetadataEvidenceModel.digest('[]'),plan.get('definitionRoot'));
    }
    @IsTest static void plannerRejectsChangedWindowAndNoProgress() {
        Map<String,Object> report=emptyReport(); report.put('sourceCount',1);
        try { new MetadataRefreshPlan().append(report); System.assert(false); }
        catch(MetadataRefreshPlan.PlanException expected) { System.assertEquals('PLANNER_NO_PROGRESS',expected.getMessage()); }
        MetadataRefreshPlan planner=new MetadataRefreshPlan(); planner.append(emptyReport()); report=emptyReport(); report.put('catalogRoot','d'.repeat(64));
        try { planner.append(report); System.assert(false); }
        catch(MetadataRefreshPlan.PlanException expected) { System.assertEquals('PLANNER_SOURCE_CHANGED',expected.getMessage()); }
    }
    @IsTest static void preparationStatesAreExplicit() {
        System.assertEquals(false,MetadataRefreshPreparation.active(null));
        MetadataRefreshPreparation.State state=new MetadataRefreshPreparation.State();
        for(String stage:new List<String>{'Cleanup','Planning','WaitingForStorage'}) { state.stage=stage; System.assert(MetadataRefreshPreparation.active(state)); }
        for(String stage:new List<String>{'Capture','Completed','Failed','Cancelled'}) { state.stage=stage; System.assert(!MetadataRefreshPreparation.active(state)); }
    }
    @IsTest static void nativeAggregationMatchesJavascriptAcrossReceiptGroupsAndPageBoundaries() {
        Map<String,Object> fixture=(Map<String,Object>)JSON.deserializeUntyped([SELECT Body FROM StaticResource WHERE Name='ManagedRefreshPlannerFixture'].Body.toString());
        Map<String,Object> report=(Map<String,Object>)fixture.get('report');
        List<Object> metrics=(List<Object>)report.get('metrics');
        MetadataRefreshPlan planner=new MetadataRefreshPlan();
        List<Object> first=new List<Object>(); for(Integer index=0;index<11;index++) first.add(metrics[index]); report.put('metrics',first); planner.append(report);
        List<Object> second=new List<Object>(); for(Integer index=11;index<17;index++) second.add(metrics[index]); report.put('metrics',second); planner.append(report);
        Map<String,Object> actual=planner.finish(),expected=(Map<String,Object>)fixture.get('expected');
        for(String name:new List<String>{'rows','admittedRows','estimatedKB','verifiedPartAllowance','stateCharacters','definitionRoot','fitsCandidateBudget'})
            System.assertEquals(MetadataEvidenceModel.canonicalJson(expected.get(name)),MetadataEvidenceModel.canonicalJson(actual.get(name)),name);
    }
    @IsTest static void callbackOwnershipAcceptsBothSalesforceIdForms() {
        System.assert(MetadataRefreshPreparation.sameJob('707000000000001','707000000000001AAA'));
        System.assert(MetadataRefreshPreparation.sameJob('707000000000001AAA','707000000000001'));
        System.assert(!MetadataRefreshPreparation.sameJob('707000000000001','707000000000002AAA'));
    }
    @IsTest static void scheduledReadingNeverPrecedesItsMeasurementTimestamp() {
        for(String value:new List<String>{'2026-11-19T12:43:18.892Z','2026-12-31T23:59:59.999Z','2026-11-19T12:43:18.000Z'}) {
            Datetime target=(Datetime)JSON.deserialize(JSON.serialize(value),Datetime.class);
            List<String> parts=MetadataRefreshPreparation.cronAt(target).split(' ');
            Datetime scheduled=Datetime.newInstance(Integer.valueOf(parts[6]),Integer.valueOf(parts[4]),Integer.valueOf(parts[3]),Integer.valueOf(parts[2]),Integer.valueOf(parts[1]),Integer.valueOf(parts[0]));
            System.assert(scheduled>=target,'Cron precision must not trigger a reading before its eligible timestamp.');
            System.assert(scheduled<=target.addSeconds(1));
        }
    }
    private static Map<String,Object> emptyReport() {
        return new Map<String,Object>{'model'=>'packed-staging-proposal-v1','dml'=>0,'identityVersion'=>'evidence-v2',
            'sourceCount'=>0,'counts'=>new Map<String,Integer>{'ApexClass'=>0,'Flow'=>0,'CustomField'=>0},'expectedExceptions'=>0,
            'inventoryRoot'=>'a'.repeat(64),'catalogRoot'=>'b'.repeat(64),'policyDigest'=>'c'.repeat(64),'controlPolicyDigest'=>'e'.repeat(64),
            'owners'=>new List<Object>(),'metrics'=>new List<Object>()};
    }
}
