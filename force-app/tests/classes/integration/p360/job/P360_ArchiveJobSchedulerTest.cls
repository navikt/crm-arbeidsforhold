/**
 * Verifies scheduled claiming and dispatch of P360 archive jobs.
 *
 * @author Kenneth Sørensen
 * @since 2026-09
 * @group P360 Archive Job
 */
@IsTest
private class P360_ArchiveJobSchedulerTest {
    /**
     * These tests cover archiving after the P360 migration, so the migration is marked as completed.
     */
    @TestSetup
    static void markMigrationCompleted() {
        P360_TestDataFactory.setMigrationCompleted(true);
    }

    /**
     * A scheduled run should claim a pending job before dispatching the worker.
     *
     * @since 2026-09
     */
    @IsTest
    static void shouldClaimPendingJobsAndDispatchWorker() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Access_Request__c accessRequest = new Access_Request__c();
            insert accessRequest;
            Application__c application = new Application__c();
            insert application;
            P360_Archive_Job__c job = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
                accessRequest.Id,
                application.Id,
                'correlation-scheduled-archive'
            );

            System.Test.startTest();
            new P360_ArchiveJobScheduler().execute(null);
            P360_Archive_Job__c claimedJob = [
                SELECT Status__c, Attempt_Count__c, Lease_Expires_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :job.Id
                LIMIT 1
            ];
            System.Test.stopTest();

            System.Assert.areEqual('In Progress', claimedJob.Status__c);
            System.Assert.areEqual(1, claimedJob.Attempt_Count__c);
            System.Assert.isNotNull(claimedJob.Lease_Expires_Date__c);
        }
    }

    /**
     * Verifies that a disabled scheduler leaves pending jobs untouched.
     *
     * @since 2026-10
     */
    @IsTest
    static void shouldNotClaimPendingJobsWhenArchiveProcessingIsDisabled() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();
        Id jobId;

        System.runAs(processingUser) {
            Access_Request__c accessRequest = new Access_Request__c();
            insert accessRequest;
            Application__c application = new Application__c(Access_Request__c = accessRequest.Id);
            insert application;
            P360_Archive_Job__c job = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
                accessRequest.Id,
                application.Id,
                'correlation-scheduled-archive-disabled'
            );
            jobId = job.Id;
        }

        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        System.runAs(processingUser) {
            System.Test.startTest();
            new P360_ArchiveJobScheduler().execute(null);
            System.Test.stopTest();
        }

        P360_Archive_Job__c savedJob = [
            SELECT Status__c, Attempt_Count__c
            FROM P360_Archive_Job__c
            WHERE Id = :jobId
            LIMIT 1
        ];
        System.Assert.areEqual('Pending', savedJob.Status__c);
        System.Assert.areEqual(0, savedJob.Attempt_Count__c);
    }

    private static User createProcessingUser() {
        User currentUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        User processingUser;
        System.runAs(currentUser) {
            processingUser = P360_TestDataFactory.createMinimumAccessUser();
            AAREG_TestDataFactory.assignPermissionSet(processingUser.Id, 'AAREG_Arbeidsforhold_Saksbehandling');
            AAREG_TestDataFactory.assignPermissionSet(processingUser.Id, 'P360_Archive_Job_Processing');
        }
        return processingUser;
    }
}
