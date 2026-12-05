trigger P360_ApplicationCaseResponsiblePerson on Application__c(after update) {
    P360_CaseResponsiblePersonHandler.afterUpdate(Trigger.new, Trigger.oldMap);
}
