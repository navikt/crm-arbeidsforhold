/**
 * Verifies that the P360 migration batch queues archive jobs for existing applications, decisions and agreements
 * in the order the applications were submitted.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Archive Job
 */
@IsTest
private class P360_MigrationEnqueueBatchTest {
    /**
     * Every submitted application, finished decision, agreement and termination gets one Pending migration job,
     * and the sequence keys order the chains by first submission and the events within each chain by date.
     *
     * @since 2026-12
     */
    @IsTest
    static void queuesMigrationJobsInSubmissionOrder() {
        Id laterChainId = insertAccessRequest();
        Id laterApplicationId = insertApplication(laterChainId, 'Approved', Date.newInstance(2024, 1, 10));
        Id decisionId = insertDecision(laterApplicationId, 'Completed', Date.newInstance(2024, 2, 1));
        Id agreementId = insertAgreement(laterChainId, Date.newInstance(2024, 2, 5));
        update new Agreement__c(
            Id = agreementId,
            Status__c = 'Deactivated',
            AA_ConfirmedAgreementCancellationDate__c = Date.newInstance(2024, 6, 1)
        );
        Id earlierChainId = insertAccessRequest();
        Id earlierApplicationId = insertApplication(earlierChainId, 'Declined', Date.newInstance(2024, 1, 5));

        System.Test.startTest();
        P360_MigrationEnqueueBatch.run();
        System.Test.stopTest();

        List<P360_Archive_Job__c> jobs = migrationJobsInSequence();
        List<String> expectedEvents = new List<String>{
            'ApplicationDocument:' + earlierApplicationId,
            'ApplicationDocument:' + laterApplicationId,
            'DecisionDocument:' + decisionId,
            'AgreementDocument:' + agreementId,
            'AgreementTermination:' + agreementId
        };
        System.Assert.areEqual(expectedEvents.size(), jobs.size(), 'Expected one migration job per event.');
        for (Integer index = 0; index < jobs.size(); index++) {
            P360_Archive_Job__c job = jobs[index];
            System.Assert.areEqual(expectedEvents[index], job.Correlation_Id__c, 'Unexpected order at ' + index);
            System.Assert.isTrue(job.Is_Migration__c, 'Expected a migration job.');
            System.Assert.areEqual('Pending', job.Status__c, 'Expected a Pending job.');
            System.Assert.areEqual(0, job.Attempt_Count__c, 'Expected no attempts.');
        }
        System.Assert.areEqual(earlierChainId, jobs[0].Access_Request__c, 'Expected the earliest chain first.');
        System.Assert.areEqual(
            P360_IdempotencyKey.forApplicationDocumentSubmission(laterApplicationId, 1),
            jobs[1].Idempotency_Key__c,
            'Expected the live first-submission key so live and migration jobs cannot duplicate.'
        );
    }

    /**
     * Drafts, applications without a submission date and decisions still in progress are not migrated.
     *
     * @since 2026-12
     */
    @IsTest
    static void skipsDraftsAndUnfinishedDecisions() {
        Id accessRequestId = insertAccessRequest();
        insertApplication(accessRequestId, 'Draft', null);
        Id submittedApplicationId = insertApplication(accessRequestId, 'In Progress', Date.newInstance(2024, 3, 1));
        insertDecision(submittedApplicationId, 'In progress', Date.newInstance(2024, 3, 2));

        System.Test.startTest();
        P360_MigrationEnqueueBatch.run();
        System.Test.stopTest();

        List<P360_Archive_Job__c> jobs = migrationJobsInSequence();
        System.Assert.areEqual(1, jobs.size(), 'Expected only the submitted application to be migrated.');
        System.Assert.areEqual(submittedApplicationId, jobs[0].Application__c, 'Unexpected migrated record.');
    }

    /**
     * Running the batch again queues no duplicates, and an open live job joins the migration sequence while a
     * finished live job is left as it is.
     *
     * @since 2026-12
     */
    @IsTest
    static void rerunAndLiveJobsDoNotCreateDuplicates() {
        Id accessRequestId = insertAccessRequest();
        Id applicationId = insertApplication(accessRequestId, 'Approved', Date.newInstance(2024, 4, 1));
        Id agreementId = insertAgreement(accessRequestId, Date.newInstance(2024, 4, 3));
        P360_Archive_Job__c openLiveJob = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
            accessRequestId,
            applicationId,
            'live-application'
        );
        P360_Archive_Job__c finishedLiveJob = P360_ArchiveJobService.getOrCreateAgreementDocumentJob(
            accessRequestId,
            agreementId,
            'live-agreement'
        );
        update as system new P360_Archive_Job__c(Id = finishedLiveJob.Id, Status__c = 'Succeeded');

        System.Test.startTest();
        new P360_MigrationEnqueueBatch().execute(null, [SELECT Id FROM Access_Request__c]);
        new P360_MigrationEnqueueBatch().execute(null, [SELECT Id FROM Access_Request__c]);
        System.Test.stopTest();

        Map<Id, P360_Archive_Job__c> jobsById = new Map<Id, P360_Archive_Job__c>(
            [SELECT Id, Is_Migration__c, Sequence_Key__c, Status__c FROM P360_Archive_Job__c WITH SYSTEM_MODE]
        );
        System.Assert.areEqual(2, jobsById.size(), 'Expected no duplicate jobs.');
        System.Assert.isTrue(jobsById.get(openLiveJob.Id).Is_Migration__c, 'Expected the open job to be adopted.');
        System.Assert.isNotNull(jobsById.get(openLiveJob.Id).Sequence_Key__c, 'Expected a sequence key.');
        System.Assert.isFalse(
            jobsById.get(finishedLiveJob.Id).Is_Migration__c,
            'Expected the finished job to stay untouched.'
        );
    }

    /**
     * A user without access to archive jobs cannot queue migration jobs, so the backfill stays an operator task.
     *
     * @since 2026-12
     */
    @IsTest
    static void minimumAccessUserCannotQueueMigrationJobs() {
        Id accessRequestId = insertAccessRequest();
        insertApplication(accessRequestId, 'Approved', Date.newInstance(2024, 5, 1));
        User minimumAccessUser;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        }

        System.runAs(minimumAccessUser) {
            try {
                P360_MigrationEnqueueBatch.run();
                System.Assert.fail('Expected the migration batch to be refused.');
            } catch (P360_ContractException error) {
                System.Assert.isTrue(
                    error.getMessage().contains('P360 archive jobs'),
                    'Unexpected message: ' + error.getMessage()
                );
            }
        }
        System.Assert.areEqual(0, [SELECT COUNT() FROM P360_Archive_Job__c], 'Expected no jobs.');
    }

    private static List<P360_Archive_Job__c> migrationJobsInSequence() {
        return [
            SELECT
                Access_Request__c,
                Application__c,
                Attempt_Count__c,
                Correlation_Id__c,
                Idempotency_Key__c,
                Is_Migration__c,
                Sequence_Key__c,
                Status__c
            FROM P360_Archive_Job__c
            WHERE Is_Migration__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY Sequence_Key__c
        ];
    }

    private static Id insertAccessRequest() {
        Access_Request__c accessRequest = new Access_Request__c();
        insert accessRequest;
        return accessRequest.Id;
    }

    private static Id insertApplication(Id accessRequestId, String status, Date submittedDate) {
        Application__c application = new Application__c(
            Access_Request__c = accessRequestId,
            Status__c = status,
            ApplicationSubmittedDate__c = submittedDate
        );
        insert application;
        return application.Id;
    }

    private static Id insertDecision(Id applicationId, String processStatus, Date decisionDate) {
        Application_Decision__c decision = new Application_Decision__c(
            Application__c = applicationId,
            Decision_date__c = decisionDate,
            Process_status__c = processStatus
        );
        insert decision;
        return decision.Id;
    }

    private static Id insertAgreement(Id accessRequestId, Date revisionDate) {
        Agreement__c agreement = new Agreement__c(
            Access_Request__c = accessRequestId,
            lastRevisionDate__c = revisionDate
        );
        insert agreement;
        return agreement.Id;
    }
}
