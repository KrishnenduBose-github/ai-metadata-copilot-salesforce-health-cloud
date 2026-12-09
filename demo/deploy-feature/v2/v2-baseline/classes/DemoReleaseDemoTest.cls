@IsTest
public with sharing class DemoReleaseDemoTest {
    @IsTest
    static void coversBaselineReleaseComponents() {
        System.assertEquals(10, DemoReleaseGate.minimumApprovalCount());
        System.assertEquals(2, DemoReleaseScoringService.riskMultiplier());
        System.assertEquals('V1_LEGACY', DemoReleaseLegacyAdapter.legacyCode());
        System.assertEquals('ReleaseOps', DemoReleaseNotificationHelper.channelName());
    }
}
