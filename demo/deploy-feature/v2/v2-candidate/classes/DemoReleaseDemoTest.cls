@IsTest
public with sharing class DemoReleaseDemoTest {
    @IsTest
    static void coversCandidateReleaseComponents() {
        System.assertEquals(25, DemoReleaseGate.minimumApprovalCount());
        System.assertEquals(5, DemoReleaseScoringService.riskMultiplier());
        System.assertEquals(15, DemoReleaseScoringService.scoreRisk(3));
        System.assertEquals(0, DemoReleaseScoringService.scoreRisk(null));
        System.assertEquals(true, DemoReleaseAudit.requiresAdditionalReview(25));
        System.assertEquals(false, DemoReleaseAudit.requiresAdditionalReview(24));
        System.assertEquals(true, DemoReleaseChecklistValidator.isReady(true, true, true));
        System.assertEquals(false, DemoReleaseChecklistValidator.isReady(true, false, true));
        System.assertEquals('ReleaseOps', DemoReleaseNotificationHelper.channelName());
    }
}
