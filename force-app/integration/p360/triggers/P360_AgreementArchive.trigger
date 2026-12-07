trigger P360_AgreementArchive on Agreement__c(after insert, after update) {
    if (Trigger.isInsert) {
        P360_AgreementArchiveHandler.afterInsert(Trigger.new);
    } else {
        P360_AgreementArchiveHandler.afterUpdate(Trigger.new, Trigger.oldMap);
    }
}
