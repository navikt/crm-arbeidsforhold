/**
 * Verifies that new agreements are queued for P360 archiving.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Archive Job
 */
@IsTest
private class P360_AgreementArchiveHandlerTest {
    /**
     * Verifies that each agreement a caseworker creates for an access request gets one pending archive job,
     * even though caseworkers have no access to archive jobs.
     *
     * @since 2026-11
     */
    @IsTest
    static void createdAgreementsAreQueuedForArchiving() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User caseworker = createCaseworker();
        List<Access_Request__c> accessRequests = new List<Access_Request__c>{
            new Access_Request__c(),
            new Access_Request__c()
        };
        insert as system accessRequests;
        List<Agreement__c> agreements = new List<Agreement__c>{
            new Agreement__c(Access_Request__c = accessRequests[0].Id, Status__c = 'Active'),
            new Agreement__c(Access_Request__c = accessRequests[1].Id, Status__c = 'Active'),
            new Agreement__c(Status__c = 'Active')
        };

        System.Test.startTest();
        System.runAs(caseworker) {
            insert agreements;
        }
        System.Test.stopTest();

        Map<Id, P360_Archive_Job__c> jobsByAgreement = new Map<Id, P360_Archive_Job__c>();
        for (P360_Archive_Job__c job : [
            SELECT Agreement__c, Access_Request__c, Archive_Event_Type__c, Status__c
            FROM P360_Archive_Job__c
            WITH SYSTEM_MODE
        ]) {
            jobsByAgreement.put(job.Agreement__c, job);
        }
        System.Assert.areEqual(2, jobsByAgreement.size(), 'Only agreements with an access request can be archived.');
        for (Integer index = 0; index < 2; index++) {
            P360_Archive_Job__c job = jobsByAgreement.get(agreements[index].Id);
            System.Assert.isNotNull(job, 'Each agreement must be queued.');
            System.Assert.areEqual(accessRequests[index].Id, job.Access_Request__c);
            System.Assert.areEqual('AgreementDocument', job.Archive_Event_Type__c);
            System.Assert.areEqual('Pending', job.Status__c);
        }
    }

    /**
     * Verifies that agreements are created without archive jobs while P360 archive processing is disabled.
     *
     * @since 2026-11
     */
    @IsTest
    static void agreementsAreNotQueuedWhileArchiveProcessingIsDisabled() {
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        User caseworker = createCaseworker();
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;

        System.Test.startTest();
        System.runAs(caseworker) {
            insert new Agreement__c(Access_Request__c = accessRequest.Id, Status__c = 'Active');
        }
        System.Test.stopTest();

        System.Assert.areEqual(0, [SELECT COUNT() FROM P360_Archive_Job__c WITH SYSTEM_MODE]);
    }

    /**
     * Verifies that ending an agreement queues one termination archive job, and that other changes do not.
     *
     * @since 2026-12
     */
    @IsTest
    static void endedAgreementIsQueuedForTerminationArchiving() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User caseworker = createCaseworker();
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Agreement__c agreement = new Agreement__c(Access_Request__c = accessRequest.Id, Status__c = 'Active');

        System.Test.startTest();
        System.runAs(caseworker) {
            insert agreement;
            update new Agreement__c(Id = agreement.Id, APIAccess__c = true);
            update new Agreement__c(Id = agreement.Id, Status__c = 'Deactivated');
        }
        System.Test.stopTest();

        List<P360_Archive_Job__c> jobs = [
            SELECT Agreement__c, Access_Request__c, Status__c
            FROM P360_Archive_Job__c
            WHERE Archive_Event_Type__c = 'AgreementTermination'
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, jobs.size(), 'Only the change to Deactivated may queue a termination job.');
        System.Assert.areEqual(agreement.Id, jobs[0].Agreement__c);
        System.Assert.areEqual(accessRequest.Id, jobs[0].Access_Request__c);
        System.Assert.areEqual('Pending', jobs[0].Status__c);
    }

    private static User createCaseworker() {
        User currentUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        User caseworker;
        System.runAs(currentUser) {
            caseworker = P360_TestDataFactory.createMinimumAccessUser();
            AAREG_TestDataFactory.assignPermissionSet(caseworker.Id, 'AAREG_Arbeidsforhold_Saksbehandling');
        }
        return caseworker;
    }
}
