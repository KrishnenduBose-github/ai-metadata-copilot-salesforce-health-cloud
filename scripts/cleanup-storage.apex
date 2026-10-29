// Read-only storage inventory. Cleanup requires an approved, reference-aware policy.
System.debug(LoggingLevel.WARN, 'Deletion is disabled. Legacy metadata and protected history are preserved.');
System.debug('Project record count: ' + MetadataRetentionService.countGeneratedRecords());
System.debug('Optional writes have storage headroom: ' + MetadataRetentionService.optionalWritesAllowed());
