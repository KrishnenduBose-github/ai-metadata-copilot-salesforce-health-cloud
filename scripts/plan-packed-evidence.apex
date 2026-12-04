// Read-only planner template. The runner supplies a bounded source window.
Integer requestedOffset=0;
Integer requestedLimit=16;
MetadataEvidenceAuthorization.requireAdministrator();
Id visibleControl=MetadataEvidenceAuthorization.visibleControl();
Metadata_Evidence_Control__c control=[SELECT Paused__c,Active_Run__c FROM Metadata_Evidence_Control__c WHERE Id=:visibleControl];
System.assert(control.Paused__c&&control.Active_Run__c==null,'PLANNER_REQUIRES_IDLE_PAUSE');
System.debug(LoggingLevel.ERROR,'PACKED_PLAN:'+JSON.serialize(MetadataRefreshPlannerSource.collect(requestedOffset,requestedLimit)));
