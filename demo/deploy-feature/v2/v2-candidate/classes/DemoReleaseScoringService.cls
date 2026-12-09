public with sharing class DemoReleaseScoringService {
    public static Integer riskMultiplier() {
        return 5;
    }

    public static Integer scoreRisk(Integer rawRisk) {
        return rawRisk == null ? 0 : rawRisk * riskMultiplier();
    }
}
