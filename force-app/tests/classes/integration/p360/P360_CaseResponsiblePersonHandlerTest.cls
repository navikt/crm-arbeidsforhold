/**
 * Verifies that a change of caseworker on an application queues an update of the P360 case's responsible person.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Archive Job
 */
@IsTest
private class P360_CaseResponsiblePersonHandlerTest {
    /**
     * Assigning a caseworker queues one update job. Unrelated edits queue nothing, and a second change while the job
     * is still waiting reuses it, because the job reads the current caseworker when it runs.
     *
     * @since 2026-12
     */
    @IsTest
    static void caseworkerChangesShareOneWaitingUpdateJob() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User caseworker = createCaseworker();
        Application__c application = applicationOwnedBy(caseworker);

        System.Test.startTest();
        System.runAs(caseworker) {
            update new Application__c(Id = application.Id, CasehandlerOwner__c = caseworker.Id);
            update new Application__c(Id = application.Id, MailingCity__c = 'Synthetic city');
            update new Application__c(Id = application.Id, CasehandlerOwner__c = null);
        }
        System.Test.stopTest();

        List<P360_Archive_Job__c> jobs = responsiblePersonJobs();
        System.Assert.areEqual(1, jobs.size(), 'A waiting update job must be reused.');
        System.Assert.areEqual(application.Id, jobs[0].Application__c);
        System.Assert.areEqual(application.Access_Request__c, jobs[0].Access_Request__c);
        System.Assert.areEqual('Pending', jobs[0].Status__c);
    }

    /**
     * A change after the previous update was sent to P360 queues a new job with its own idempotency key.
     *
     * @since 2026-12
     */
    @IsTest
    static void caseworkerChangeAfterCompletedUpdateQueuesNewJob() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User caseworker = createCaseworker();
        Application__c application = applicationOwnedBy(caseworker);
        System.runAs(caseworker) {
            update new Application__c(Id = application.Id, CasehandlerOwner__c = caseworker.Id);
        }
        update as system new P360_Archive_Job__c(Id = responsiblePersonJobs()[0].Id, Status__c = 'Succeeded');

        System.Test.startTest();
        System.runAs(caseworker) {
            update new Application__c(Id = application.Id, CasehandlerOwner__c = null);
        }
        System.Test.stopTest();

        List<P360_Archive_Job__c> jobs = responsiblePersonJobs();
        System.Assert.areEqual(2, jobs.size());
        System.Assert.areNotEqual(jobs[0].Idempotency_Key__c, jobs[1].Idempotency_Key__c);
        System.Assert.areEqual('Pending', jobs[1].Status__c);
    }

    /**
     * Nothing is queued while P360 archive processing is disabled.
     *
     * @since 2026-12
     */
    @IsTest
    static void caseworkerChangeIsNotQueuedWhileArchiveProcessingIsDisabled() {
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        User caseworker = createCaseworker();
        Application__c application = applicationOwnedBy(caseworker);

        System.Test.startTest();
        System.runAs(caseworker) {
            update new Application__c(Id = application.Id, CasehandlerOwner__c = caseworker.Id);
        }
        System.Test.stopTest();

        System.Assert.areEqual(0, responsiblePersonJobs().size());
    }

    private static List<P360_Archive_Job__c> responsiblePersonJobs() {
        return [
            SELECT Application__c, Access_Request__c, Status__c, Idempotency_Key__c
            FROM P360_Archive_Job__c
            WHERE Archive_Event_Type__c = 'CaseResponsiblePerson'
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    private static Application__c applicationOwnedBy(User caseworker) {
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c application = new Application__c(OwnerId = caseworker.Id, Access_Request__c = accessRequest.Id);
        insert as system application;
        return application;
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
