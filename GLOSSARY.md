# Salesforce Metadata Insight

Language for describing Salesforce metadata, the evidence of its relationships, and the completeness of that evidence.

## Language

**Metadata Item**:
A distinct Salesforce metadata definition, such as an Object, Custom Field, Flow, or Apex class, identified within its Salesforce organization and relevant namespace.
_Avoid_: Component, asset

**Metadata Identity**:
The unambiguous identity of a Metadata Item, distinguishing its organization, kind, and qualified name from other Metadata Items.
_Avoid_: Display label, surrogate field

**Usage Evidence**:
An observation suggesting a relationship between two Metadata Items. Its kind distinguishes an observed structural relationship, a text match, or an inference.
_Avoid_: Proof of usage, dependency (when only a mention is known)

**Ambiguous Usage Evidence**:
Usage Evidence that points to more than one plausible Metadata Item and does not establish which one is the target.
_Avoid_: Confirmed relationship, first match

**Usage Relationship**:
A directed claim that a source Metadata Item refers to or depends on a target Metadata Item, supported by one or more distinct observations of Usage Evidence. The claim may be confirmed or provisional.
_Avoid_: Unqualified dependency

**Confirmed Relationship**:
A Usage Relationship supported by reliable structural evidence rather than only a text match or inference. Repetition of weak observations does not make the relationship confirmed.
_Avoid_: Any text match

**Evidence Confidence**:
The strength of a Usage Relationship's supporting evidence, determined by what the observations establish rather than how many weak matches were found.
_Avoid_: Match count as proof

**Evidence Coverage**:
The extent to which relevant Metadata Items and Usage Evidence have been examined for a particular metadata type and enquiry scope, distinguished as complete, incomplete, or not established.
_Avoid_: No matches (when coverage is unknown)

**Evidence Generation**:
A coherent collection of Metadata Items, Usage Evidence, and its Evidence Coverage for one organization during a particular metadata refresh, distinct from evidence gathered in another refresh.
_Avoid_: Mixed refresh results, live patchwork

**Current Evidence Generation**:
The latest complete Evidence Generation used to answer current metadata usage questions for an organization, distinct from historical generations retained for review.
_Avoid_: Partially refreshed evidence

**Unused Metadata Candidate**:
A Metadata Item for which no usage is observed within explicitly complete relevant Evidence Coverage; it is a subject for review, not a declaration that deletion is safe.
_Avoid_: Safe-to-delete metadata

**Grounded Brief**:
A bounded prompt brief that contains selected metadata evidence, its Evidence Generation context when available, and the limits on what that evidence establishes. It excludes source bodies and record values.
_Avoid_: Complete source export, proof of impact

**AI Insight**:
An advisory explanation produced from a bounded Grounded Brief or server-read evidence. It can help prioritize review, but it does not certify impact completeness, compliance, unused metadata, or deletion safety.
_Avoid_: Confirmed dependency, compliance certification
