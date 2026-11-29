Integer backfilledSummaries = P360_ScratchRpcClient.describeExisting();
System.Assert.areEqual(0, Limits.getCallouts(), 'Scratch backfill must not make external calls.');
System.debug(LoggingLevel.INFO, 'P360_BACKFILL_RESULT=' + JSON.serialize(new Map<String, Object>{
    'simulationOnly' => true,
    'backfilledSummaries' => backfilledSummaries,
    'callouts' => Limits.getCallouts()
}));
