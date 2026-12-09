public with sharing class DemoReleaseAudit {
    public static Boolean requiresAdditionalReview(Integer affectedRecords) {
        return affectedRecords != null && affectedRecords >= 25;
    }
}
