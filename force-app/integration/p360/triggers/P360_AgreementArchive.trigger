trigger P360_AgreementArchive on Agreement__c(after insert) {
    P360_AgreementArchiveHandler.afterInsert(Trigger.new);
}
