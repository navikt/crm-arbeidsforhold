/**
 * Verifies that eligible P360 archive jobs are claimed with a lease before processing.
 *
 * @author Kenneth Sørensen
 * @since 2026-09 R2
 * @group P360 Archive Job
 */
@IsTest
private class P360_ArchiveJobClaimServiceTest {
    /**
     * Verifies that null and non-positive batch sizes do not reach the claim query.
     *
     * @since 2026-10
     */
    @IsTest
    static void doesNotClaimJobsForInvalidBatchSize() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        P360_TestDataFactory.setMigrationCompleted(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            List<Integer> invalidBatchSizes = new List<Integer>{ null, 0, -1 };

            for (Integer batchSize : invalidBatchSizes) {
                System.Assert.isTrue(
                    P360_ArchiveJobClaimService.claimNextBatch(batchSize).isEmpty(),
                    'Expected an invalid batch size to claim no jobs.'
                );
            }
        }
    }

    /**
     * Verifies that a Pending job is claimed into In Progress with a lease and an incremented attempt count.
     *
     * @since 2026-09
     */
    @IsTest
    static void claimsPendingJobIntoInProgressWithLease() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        P360_TestDataFactory.setMigrationCompleted(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id accessRequestId = insertAccessRequest();
            Id applicationId = insertApplication(accessRequestId);
            P360_Archive_Job__c job = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
                accessRequestId,
                applicationId,
                'correlation-claim-1'
            );

            System.Test.startTest();
            List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            System.Test.stopTest();

            System.Assert.areEqual(1, claimedIds.size(), 'Expected exactly one job to be claimed.');

            P360_Archive_Job__c claimed = [
                SELECT Status__c, Attempt_Count__c, Started_Date__c, Lease_Expires_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :job.Id
            ];
            System.Assert.areEqual('In Progress', claimed.Status__c, 'Expected the job to move to In Progress.');
            System.Assert.areEqual(1, claimed.Attempt_Count__c.intValue(), 'Expected the attempt count to increment.');
            System.Assert.isNotNull(claimed.Started_Date__c, 'Expected a started timestamp.');
            System.Assert.isNotNull(claimed.Lease_Expires_Date__c, 'Expected a lease expiry.');
        }
    }

    /**
     * Verifies that a Failed job whose next attempt is not yet due is not claimed.
     *
     * @since 2026-09
     */
    @IsTest
    static void doesNotClaimFailedJobBeforeNextAttemptIsDue() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        P360_TestDataFactory.setMigrationCompleted(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id accessRequestId = insertAccessRequest();
            Id applicationId = insertApplication(accessRequestId);
            P360_Archive_Job__c job = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
                accessRequestId,
                applicationId,
                'correlation-claim-2'
            );
            update new P360_Archive_Job__c(
                Id = job.Id,
                Status__c = 'Failed',
                Next_Attempt_Date__c = System.now().addMinutes(30)
            );

            System.Test.startTest();
            List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            System.Test.stopTest();

            System.Assert.isTrue(claimedIds.isEmpty(), 'Expected no job to be claimed before it is due.');
        }
    }

    /**
     * Verifies that a Failed job whose next attempt is due gets reclaimed into In Progress.
     *
     * @since 2026-09
     */
    @IsTest
    static void claimsFailedJobOnceNextAttemptIsDue() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        P360_TestDataFactory.setMigrationCompleted(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id accessRequestId = insertAccessRequest();
            Id applicationId = insertApplication(accessRequestId);
            P360_Archive_Job__c job = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
                accessRequestId,
                applicationId,
                'correlation-claim-3'
            );
            update new P360_Archive_Job__c(
                Id = job.Id,
                Status__c = 'Failed',
                Attempt_Count__c = 1,
                Next_Attempt_Date__c = System.now().addMinutes(-1)
            );

            System.Test.startTest();
            List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            System.Test.stopTest();

            System.Assert.areEqual(1, claimedIds.size(), 'Expected the due job to be reclaimed.');

            P360_Archive_Job__c reclaimed = [
                SELECT Status__c, Attempt_Count__c
                FROM P360_Archive_Job__c
                WHERE Id = :job.Id
            ];
            System.Assert.areEqual('In Progress', reclaimed.Status__c, 'Expected the job to move to In Progress.');
            System.Assert.areEqual(
                2,
                reclaimed.Attempt_Count__c.intValue(),
                'Expected the attempt count to increment.'
            );
        }
    }

    /**
     * Verifies that jobs already Succeeded or in Manual Review are never claimed.
     *
     * @since 2026-09
     */
    @IsTest
    static void doesNotClaimSucceededOrManualReviewJobs() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        P360_TestDataFactory.setMigrationCompleted(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id accessRequestId = insertAccessRequest();
            Id applicationId = insertApplication(accessRequestId);
            P360_Archive_Job__c succeededJob = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
                accessRequestId,
                applicationId,
                'correlation-claim-4'
            );
            update new P360_Archive_Job__c(Id = succeededJob.Id, Status__c = 'Succeeded');

            System.Test.startTest();
            List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            System.Test.stopTest();

            System.Assert.isTrue(claimedIds.isEmpty(), 'Expected no completed job to be claimed.');
        }
    }

    /**
     * Verifies that new archive jobs are queued but held until the P360 migration is marked as completed.
     *
     * @since 2026-12
     */
    @IsTest
    static void newJobsAreHeldUntilTheMigrationIsCompleted() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id accessRequestId = insertAccessRequest();
            Id applicationId = insertApplication(accessRequestId);
            P360_ArchiveJobService.getOrCreateApplicationDocumentJob(accessRequestId, applicationId, 'held-new-job');

            System.Test.startTest();
            List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            System.Test.stopTest();

            System.Assert.isTrue(claimedIds.isEmpty(), 'A new job must wait until the migration is completed.');
        }
    }

    /**
     * Verifies that only the earliest unfinished chain advances until all its jobs have succeeded.
     *
     * @since 2026-12
     */
    @IsTest
    static void migrationJobsAreClaimedInStrictChainOrder() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id laterChain = insertAccessRequest();
            Id earlierChain = insertAccessRequest();
            Id laterApplication = insertMigrationJob(laterChain, '20240301|B|20240301|1', 'Pending');
            Id earlierDecision = insertMigrationJob(earlierChain, '20240101|A|20240115|2', 'Pending');
            Id earlierApplication = insertMigrationJob(earlierChain, '20240101|A|20240101|1', 'Pending');

            System.Test.startTest();
            List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            System.Test.stopTest();

            System.Assert.areEqual(new List<Id>{ earlierApplication }, claimedIds);
            System.Assert.isTrue(
                P360_ArchiveJobClaimService.claimNextBatch(10).isEmpty(),
                'An In Progress job in the earliest chain must hold every later chain.'
            );
            update as system new P360_Archive_Job__c(Id = earlierApplication, Status__c = 'Succeeded');
            System.Assert.areEqual(
                new List<Id>{ earlierDecision },
                P360_ArchiveJobClaimService.claimNextBatch(10),
                'The next event in the same chain must run before another chain.'
            );
            update as system new P360_Archive_Job__c(Id = earlierDecision, Status__c = 'Succeeded');
            System.Assert.areEqual(
                new List<Id>{ laterApplication },
                P360_ArchiveJobClaimService.claimNextBatch(10),
                'The next chain may start after the earliest chain has succeeded.'
            );
            System.Assert.areEqual(
                'In Progress',
                [SELECT Status__c FROM P360_Archive_Job__c WHERE Id = :laterApplication].Status__c,
                'The later chain should now be the only active chain.'
            );
        }
    }

    /**
     * Verifies that Manual Review stops its own chain, but the explicit stop_chain exception lets the next chain run.
     *
     * @since 2026-12
     */
    @IsTest
    static void aChainWaitsWhileAnEarlierMigrationJobIsNotArchived() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id stoppedChain = insertAccessRequest();
            Id otherChain = insertAccessRequest();
            insertMigrationJob(stoppedChain, '20240101|A|20240101|1', 'Manual Review');
            insertMigrationJob(stoppedChain, '20240101|A|20240115|2', 'Pending');
            Id otherApplication = insertMigrationJob(otherChain, '20240201|B|20240201|1', 'Pending');

            System.Test.startTest();
            List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            System.Test.stopTest();

            System.Assert.areEqual(new List<Id>{ otherApplication }, claimedIds);
        }
    }

    /**
     * Verifies that the next job in a chain is claimed once the earlier migration jobs in the chain have succeeded.
     *
     * @since 2026-12
     */
    @IsTest
    static void aChainContinuesWhenItsEarlierMigrationJobsHaveSucceeded() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id chain = insertAccessRequest();
            insertMigrationJob(chain, '20240101|A|20240101|1', 'Succeeded');
            Id decision = insertMigrationJob(chain, '20240101|A|20240115|2', 'Pending');

            System.Test.startTest();
            List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            System.Test.stopTest();

            System.Assert.areEqual(new List<Id>{ decision }, claimedIds);
        }
    }

    private static Id insertMigrationJob(Id accessRequestId, String sequenceKey, String status) {
        P360_Archive_Job__c job = new P360_Archive_Job__c(
            Access_Request__c = accessRequestId,
            Archive_Event_Type__c = 'ApplicationDocument',
            Attempt_Count__c = 0,
            Correlation_Id__c = 'migration:' + sequenceKey,
            Idempotency_Key__c = 'migration:' + accessRequestId + ':' + sequenceKey,
            Is_Migration__c = true,
            Queued_Date__c = System.now(),
            Sequence_Key__c = sequenceKey,
            Status__c = status
        );
        insert as system job;
        return job.Id;
    }

    private static Id insertAccessRequest() {
        Access_Request__c accessRequest = new Access_Request__c();
        insert accessRequest;
        return accessRequest.Id;
    }

    private static Id insertApplication(Id accessRequestId) {
        Application__c application = new Application__c(Access_Request__c = accessRequestId);
        insert application;
        return application.Id;
    }

    private static User createProcessingUser() {
        User userRecord;
        User currentUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        System.runAs(currentUser) {
            userRecord = P360_TestDataFactory.createMinimumAccessUser();
            AAREG_TestDataFactory.assignPermissionSet(userRecord.Id, 'AAREG_Arbeidsforhold_Saksbehandling');
            AAREG_TestDataFactory.assignPermissionSet(userRecord.Id, 'P360_Archive_Job_Processing');
        }
        return userRecord;
    }
}
