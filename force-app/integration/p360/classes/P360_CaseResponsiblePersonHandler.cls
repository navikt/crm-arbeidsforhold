/**
 * Queues an update of the P360 case's responsible person when an application's caseworker changes.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Archive Job
 */
public with sharing class P360_CaseResponsiblePersonHandler {
    /**
     * Queues a responsible-person update for each application linked to an access request whose caseworker
     * (`CasehandlerOwner__c`) was set, changed or removed.
     *
     * @param applications Updated applications.
     * @param previousApplications Applications before the update, by id.
     * @since 2026-12
     */
    public static void afterUpdate(List<Application__c> applications, Map<Id, Application__c> previousApplications) {
        List<Application__c> changed = new List<Application__c>();
        for (Application__c application : applications) {
            Application__c previous = previousApplications.get(application.Id);
            if (
                application.Access_Request__c != null &&
                previous != null &&
                application.CasehandlerOwner__c != previous.CasehandlerOwner__c
            ) {
                changed.add(application);
            }
        }
        P360_ArchiveJobService.requestCaseResponsiblePersonUpdate(changed);
    }
}
