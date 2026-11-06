public class MetadataEvidenceCoverage {
    public class CoverageException extends Exception {}
    public static final String POLICY_VERSION='owner-exceptions-v1';
    public class Pin {
        public String sourceId;
        public String fullName;
        public String summaryDigest;
        public String definitionDigest;
    }
    public static List<Pin> policy(Map<String,Object> policy,String orgId) {
        if(!policy.containsKey('ownerExceptions')) return new List<Pin>();
        if((String)policy.get('exceptionOrgId')!=orgId||(String)policy.get('exceptionVersion')!=POLICY_VERSION)
            throw new CoverageException('EVIDENCE_EXCEPTION_POLICY_INVALID');
        List<Pin> pins=(List<Pin>)JSON.deserialize(JSON.serialize(policy.get('ownerExceptions')),List<Pin>.class);
        validate(pins);
        return pins;
    }
    public static void validate(List<Pin> pins) {
        if(pins==null||pins.size()!=2) throw new CoverageException('EVIDENCE_EXCEPTION_POLICY_INVALID');
        Set<String> names=new Set<String>(); Set<String> ids=new Set<String>();
        for(Pin pin:pins) {
            if(pin==null||!new Set<String>{'Goal.OrigGoalId__c','Metric.OrigMetricId__c'}.contains(pin.fullName)
                ||pin.sourceId==null||!Pattern.matches('00N[A-Za-z0-9]{12}([A-Za-z0-9]{3})?',pin.sourceId)
                ||pin.summaryDigest==null||!Pattern.matches('[a-f0-9]{64}',pin.summaryDigest)
                ||pin.definitionDigest==null||!Pattern.matches('[a-f0-9]{64}',pin.definitionDigest)
                ||!names.add(pin.fullName)||!ids.add(pin.sourceId)) throw new CoverageException('EVIDENCE_EXCEPTION_POLICY_INVALID');
        }
    }
    public static Pin match(List<Pin> pins,String kind,Map<String,Object> summary,Map<String,Object> definition) {
        if(pins==null||pins.isEmpty()) return null;
        validate(pins);
        if(kind!='CustomField') return null;
        String summaryHash=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(summary));
        String definitionHash=MetadataEvidenceModel.digest(MetadataEvidenceModel.canonicalJson(definition));
        String fullName=(String)definition.get('FullName');
        for(Pin pin:pins) {
            if(pin.sourceId==(String)summary.get('Id')||pin.fullName==fullName) {
                if(pin.sourceId!=(String)summary.get('Id')||pin.fullName!=fullName||pin.summaryDigest!=summaryHash
                    ||pin.definitionDigest!=definitionHash||pin.fullName.substringBefore('.')!=(String)summary.get('TableEnumOrId')
                    ||(String)summary.get('NamespacePrefix')!=null) throw new CoverageException('EVIDENCE_EXCEPTION_SOURCE_CHANGED');
                return pin;
            }
        }
        return null;
    }
    public static String note() {
        return ' Goal.OrigGoalId__c and Metric.OrigMetricId__c are explicitly excluded by approved policy; their coverage is Unknown.';
    }
}
