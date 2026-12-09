public with sharing class DemoReleaseChecklistValidator {
    public static Boolean isReady(Boolean approvalsComplete, Boolean testsPassed, Boolean rollbackDocumented) {
        return approvalsComplete == true && testsPassed == true && rollbackDocumented == true;
    }
}
