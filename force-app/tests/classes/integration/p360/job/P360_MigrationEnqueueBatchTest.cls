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
     * Configures a stable cutoff that includes the historical dates used by these tests.
     *
     * @since 2026-12
     */
    @TestSetup
    static void setMigrationCutoff() {
        P360_TestDataFactory.setMigrationCutoffDate(Date.today().addDays(1));
    }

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
        update as system new Agreement__c(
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
        Id skippedApplicationId = insertApplication(accessRequestId, 'Approved', Date.newInstance(2024, 4, 2));
        Id postCutoffApplicationId = insertApplication(accessRequestId, 'Approved', Date.today().addDays(1));
        Id agreementId = insertAgreement(accessRequestId, Date.newInstance(2024, 4, 3));
        P360_Archive_Job__c openLiveJob = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
            accessRequestId,
            applicationId,
            'live-application'
        );
        P360_Archive_Job__c skippedLiveJob = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
            accessRequestId,
            skippedApplicationId,
            'skipped-live-application'
        );
        update as system new P360_Archive_Job__c(
            Id = skippedLiveJob.Id,
            Status__c = 'Manual Review',
            Sequence_Key__c = '20240101|skipped'
        );
        P360_Archive_Job__c postCutoffLiveJob = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
            accessRequestId,
            postCutoffApplicationId,
            'post-cutoff-live-application'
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
        System.Assert.areEqual(4, jobsById.size(), 'Expected no duplicate jobs.');
        System.Assert.isTrue(jobsById.get(openLiveJob.Id).Is_Migration__c, 'Expected the open job to be adopted.');
        System.Assert.isNotNull(jobsById.get(openLiveJob.Id).Sequence_Key__c, 'Expected a sequence key.');
        System.Assert.isFalse(
            jobsById.get(skippedLiveJob.Id).Is_Migration__c,
            'A previously sequenced job that was skipped must not be re-adopted.'
        );
        System.Assert.areEqual(
            '20240101|skipped',
            jobsById.get(skippedLiveJob.Id).Sequence_Key__c,
            'A skipped job must keep its sequence key.'
        );
        System.Assert.isFalse(
            jobsById.get(postCutoffLiveJob.Id).Is_Migration__c,
            'A post-cutoff live job must not be adopted.'
        );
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

    /**
     * Users without create access cannot bypass the operator check through public batch callbacks.
     *
     * @since 2026-12
     */
    @IsTest
    static void minimumAccessUserCannotCallBatchCallbacks() {
        User minimumAccessUser;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        }

        System.runAs(minimumAccessUser) {
            P360_MigrationEnqueueBatch batch = new P360_MigrationEnqueueBatch();
            try {
                batch.start(null);
                System.Assert.fail('Expected the batch start callback to be refused.');
            } catch (P360_ContractException error) {
                System.Assert.isTrue(error.getMessage().contains('P360 archive jobs'));
            }
            try {
                batch.execute(null, new List<Access_Request__c>());
                System.Assert.fail('Expected the batch execute callback to be refused.');
            } catch (P360_ContractException error) {
                System.Assert.isTrue(error.getMessage().contains('P360 archive jobs'));
            }
        }
    }

    /**
     * A fixed cutoff is required before any migration batch can start.
     *
     * @since 2026-12
     */
    @IsTest
    static void migrationBatchRequiresACutoffDate() {
        P360_TestDataFactory.setMigrationCutoffDate(null);

        try {
            P360_MigrationEnqueueBatch.run();
            System.Assert.fail('Expected the migration batch to require a cutoff date.');
        } catch (P360_ContractException error) {
            System.Assert.isTrue(error.getMessage().contains('cutoff date'));
        }
    }

    /**
     * The same exclusive cutoff is applied to submitted applications and each historical event on reruns.
     *
     * @since 2026-12
     */
    @IsTest
    static void excludesEventsOnOrAfterTheFixedCutoffAcrossReruns() {
        Date cutoff = Date.newInstance(2024, 6, 1);
        P360_TestDataFactory.setMigrationCutoffDate(cutoff);
        Id accessRequestId = insertAccessRequest();
        Id historicalApplicationId = insertApplication(accessRequestId, 'Approved', cutoff.addDays(-1));
        Id postCutoffApplicationId = insertApplication(accessRequestId, 'Approved', cutoff);
        Id historicalDecisionId = insertDecision(historicalApplicationId, 'Completed', cutoff.addDays(-1));
        Id boundaryDecisionId = insertDecision(historicalApplicationId, 'Completed', cutoff);
        insertDecision(postCutoffApplicationId, 'Completed', cutoff.addDays(-1));
        Id agreementId = insertAgreement(accessRequestId, cutoff);
        update as system new Agreement__c(
            Id = agreementId,
            Status__c = 'Deactivated',
            AA_ConfirmedAgreementCancellationDate__c = cutoff.addDays(-1)
        );

        System.Test.startTest();
        P360_MigrationEnqueueBatch batch = new P360_MigrationEnqueueBatch();
        batch.execute(null, new List<Access_Request__c>{ new Access_Request__c(Id = accessRequestId) });
        batch.execute(null, new List<Access_Request__c>{ new Access_Request__c(Id = accessRequestId) });
        System.Test.stopTest();

        List<P360_Archive_Job__c> jobs = migrationJobsInSequence();
        System.Assert.areEqual(3, jobs.size(), 'Only events before the fixed cutoff should be queued.');
        System.Assert.areEqual(historicalApplicationId, jobs[0].Application__c);
        System.Assert.areEqual(historicalDecisionId, jobs[1].Application_Decision__c);
        System.Assert.areEqual('AgreementTermination', jobs[2].Archive_Event_Type__c);
        System.Assert.areEqual(agreementId, jobs[2].Agreement__c);
        Set<Id> queuedApplicationIds = new Set<Id>();
        Set<Id> queuedDecisionIds = new Set<Id>();
        for (P360_Archive_Job__c job : jobs) {
            if (job.Application__c != null) {
                queuedApplicationIds.add(job.Application__c);
            }
            if (job.Application_Decision__c != null) {
                queuedDecisionIds.add(job.Application_Decision__c);
            }
        }
        System.Assert.isFalse(
            queuedApplicationIds.contains(postCutoffApplicationId),
            'Applications on the cutoff date must not be queued.'
        );
        System.Assert.isFalse(
            queuedDecisionIds.contains(boundaryDecisionId),
            'Decision events on the cutoff date must not be queued.'
        );
    }

    private static List<P360_Archive_Job__c> migrationJobsInSequence() {
        return [
            SELECT
                Access_Request__c,
                Application__c,
                Application_Decision__c,
                Archive_Event_Type__c,
                Agreement__c,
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
        insert as system accessRequest;
        return accessRequest.Id;
    }

    private static Id insertApplication(Id accessRequestId, String status, Date submittedDate) {
        Application__c application = new Application__c(
            Access_Request__c = accessRequestId,
            Status__c = status,
            ApplicationSubmittedDate__c = submittedDate
        );
        insert as system application;
        return application.Id;
    }

    private static Id insertDecision(Id applicationId, String processStatus, Date decisionDate) {
        Application_Decision__c decision = new Application_Decision__c(
            Application__c = applicationId,
            Decision_date__c = decisionDate,
            Process_status__c = processStatus
        );
        insert as system decision;
        return decision.Id;
    }

    private static Id insertAgreement(Id accessRequestId, Date revisionDate) {
        Agreement__c agreement = new Agreement__c(
            Access_Request__c = accessRequestId,
            lastRevisionDate__c = revisionDate
        );
        insert as system agreement;
        return agreement.Id;
    }
}
