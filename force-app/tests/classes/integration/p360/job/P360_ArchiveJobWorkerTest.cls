/**
 * Verifies that the archive job worker classifies P360 adapter outcomes into the correct job status.
 *
 * @author Kenneth Sørensen
 * @since 2026-09 R2
 * @group P360 Archive Job
 */
@IsTest
private class P360_ArchiveJobWorkerTest {
    static {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
    }

    private static String latestCaseworkerNavIdent;
    private static String simulatedP360ResponsiblePerson;
    private static Boolean simulatedP360ResponsiblePersonRemoved;

    /**
     * These tests cover archiving after the P360 migration, so the migration is marked as completed.
     */
    @TestSetup
    static void markMigrationCompleted() {
        P360_TestDataFactory.setMigrationCompleted(true);
        P360_TestDataFactory.setMigrationCutoffDate(Date.today().addDays(1));
    }

    /**
     * Verifies that the processing user can persist the timestamp required by the worker.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldAllowProcessingUserToRecordLastAttemptDate() {
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Schema.DescribeFieldResult lastAttempt = P360_Archive_Job__c.Last_Attempt_Date__c.getDescribe();
            System.Assert.isTrue(
                lastAttempt.isAccessible(),
                'The processing user must be able to read Last Attempt Date.'
            );
            System.Assert.isTrue(
                lastAttempt.isUpdateable(),
                'The processing user must be able to update Last Attempt Date.'
            );
        }
    }

    /**
     * Verifies that a non-retryable failure (the default HTTP transport has no Named Credential configured)
     * moves the job straight to Manual Review, without waiting for retries.
     *
     * @since 2026-09
     */
    @IsTest
    static void nonRetryableFailureMovesJobToManualReview() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id jobId = claimedJobId('correlation-worker-1');

            System.Test.startTest();
            DateTime beforeAttempt = DateTime.newInstance((System.now().getTime() / 1000) * 1000);
            new P360_ArchiveJobWorker(new Set<Id>{ jobId }).execute(null);
            DateTime afterAttempt = System.now();
            System.Test.stopTest();

            P360_Archive_Job__c job = [
                SELECT Status__c, Last_Error_Code__c, Last_Error_Message__c, Next_Attempt_Date__c, Last_Attempt_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                WITH SYSTEM_MODE
            ];
            System.Assert.areEqual(
                'Manual Review',
                job.Status__c,
                'Expected a non-retryable error to require manual review.'
            );
            System.Assert.areEqual(
                'P360_ConfigException',
                job.Last_Error_Code__c,
                'Expected the exception type name as the error code.'
            );
            System.Assert.isNotNull(job.Last_Error_Message__c, 'Expected the error message to be recorded.');
            System.Assert.isNull(job.Next_Attempt_Date__c, 'Manual review jobs are not automatically retried.');
            System.Assert.isNotNull(job.Last_Attempt_Date__c, 'Expected the failed attempt timestamp to be recorded.');
            System.Assert.isTrue(job.Last_Attempt_Date__c >= beforeAttempt && job.Last_Attempt_Date__c <= afterAttempt);
        }
    }

    /**
     * Verifies the runnable submission path: submitting an application queues one archive job, and the worker
     * sends the generated application document and the submitted attachment through the configured RPC client.
     *
     * @since 2026-11
     */
    @IsTest
    static void submittedApplicationIsArchivedThroughConfiguredRpcClient() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        upsert as system new P360_Integration_Setting__c(
            Id = P360_Integration_Setting__c.getOrgDefaults().Id,
            SetupOwnerId = UserInfo.getOrganizationId(),
            Rpc_Client_Class__c = 'P360_CapturingRpcClient',
            External_System__c = 'Scratch P360'
        );
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        String attachmentBase64 = EncodingUtil.base64Encode(Blob.valueOf('synthetic attachment'));

        User processingUser = createProcessingUser();
        User applicant = createUserWithPermissionSet('AAREG_CommunityPermission');

        System.Test.startTest();
        Id applicationId;
        System.runAs(applicant) {
            applicationId = AAREG_ApplicationController.processApplication(
                new Application__c(
                    Account__c = account.Id,
                    AccountName__c = account.Name,
                    OrganizationNumber__c = account.INT_OrganizationNumber__c,
                    IsConfirmationEmailSent__c = true
                ),
                new List<ApplicationBasisCode__c>(),
                new List<RelatedContact__c>(),
                attachmentBase64,
                'vedlegg.pdf'
            );
        }
        List<Id> claimedIds;
        System.runAs(processingUser) {
            claimedIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            new P360_ArchiveJobWorker(new Set<Id>(claimedIds)).execute(null);
        }
        System.Test.stopTest();

        P360_Archive_Job__c job = [
            SELECT Status__c, Last_Error_Message__c, Access_Request__c
            FROM P360_Archive_Job__c
            WHERE Application__c = :applicationId AND Archive_Event_Type__c = 'ApplicationDocument'
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, claimedIds.size(), 'Submission must queue exactly one archive job.');
        System.Assert.areEqual('Succeeded', job.Status__c, 'Archive job failed: ' + job.Last_Error_Message__c);
        System.Assert.areEqual(2, P360_CapturingRpcClient.requests.size(), 'Expected CreateCase then CreateDocument.');

        Map<String, Object> caseParameter = P360_CapturingRpcClient.parameter(0);
        System.Assert.areEqual(
            new Map<String, Object>{ 'Id' => 'ACCESS_REQUEST:' + job.Access_Request__c, 'Type' => 'Scratch P360' },
            caseParameter.get('ExternalId')
        );
        Map<String, Object> documentParameter = P360_CapturingRpcClient.parameter(1);
        System.Assert.areEqual(
            new Map<String, Object>{ 'Id' => 'APPLICATION_DOCUMENT:' + applicationId, 'Type' => 'Scratch P360' },
            documentParameter.get('ExternalId')
        );
        System.Assert.areEqual('26/00001', documentParameter.get('CaseNumber'));
        List<Object> files = (List<Object>) documentParameter.get('Files');
        System.Assert.areEqual(2, files.size(), 'Expected the application document and the attachment.');
        Map<String, Object> applicationDocument = (Map<String, Object>) files[0];
        System.Assert.areEqual('html', applicationDocument.get('Format'), 'P360 converts the HTML to PDF/A.');
        Application__c submitted = [SELECT Name FROM Application__c WHERE Id = :applicationId WITH SYSTEM_MODE];
        System.Assert.areEqual('Søknad ' + submitted.Name, applicationDocument.get('Title'));
        String html = EncodingUtil.base64Decode((String) applicationDocument.get('Base64Data')).toString();
        System.Assert.isTrue(html.startsWith('<!DOCTYPE html>'), 'The application must be a readable HTML document.');
        System.Assert.isTrue(
            html.contains('<th scope="row">Deres referanse</th><td>' + submitted.Name + '</td>'),
            'The document must identify the submitted application.'
        );
        Map<String, Object> attachment = (Map<String, Object>) files[1];
        System.Assert.areEqual('vedlegg.pdf', attachment.get('Title'));
        System.Assert.areEqual(attachmentBase64, attachment.get('Base64Data'));
    }

    /**
     * Verifies that an unsuccessful adapter response cannot mark an archive job Succeeded.
     *
     * @since 2026-10
     */
    @IsTest
    static void unsuccessfulAdapterResponseMovesJobToManualReview() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id jobId = claimedJobId('correlation-worker-unsuccessful-response');
            P360_ArchiveJobWorker worker = new P360_ArchiveJobWorker(new Set<Id>{ jobId });
            worker.adapter = new UnsuccessfulArchiveAdapter();

            System.Test.startTest();
            worker.execute(null);
            System.Test.stopTest();

            P360_Archive_Job__c job = [
                SELECT Status__c, Last_Error_Code__c, Last_Error_Message__c, Next_Attempt_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                LIMIT 1
            ];
            System.Assert.areEqual('Manual Review', job.Status__c);
            System.Assert.areEqual('P360_ContractException', job.Last_Error_Code__c);
            System.Assert.areEqual('P360 adapter did not confirm a successful archive.', job.Last_Error_Message__c);
            System.Assert.isNull(job.Next_Attempt_Date__c);
            System.Assert.isFalse(job.Last_Error_Message__c.contains('untrusted response detail'));
        }
    }

    /**
     * Verifies that an older responsible-person request completing last queues a final update for the current caseworker.
     *
     * @since 2026-12-12
     */
    @IsTest
    static void olderCaseworkerUpdateCompletingLastQueuesCurrentCaseworker() {
        verifyOutOfOrderResponsiblePersonUpdate('PREV123', 'CURR123');
    }

    /**
     * Verifies that a stale assignment completing after removal is reconciled to no responsible person.
     *
     * @since 2026-12-13
     */
    @IsTest
    static void olderAssignmentCompletingAfterRemovalReconcilesToUnassigned() {
        verifyOutOfOrderResponsiblePersonUpdate('PREV123', null);
    }

    /**
     * Verifies that a stale removal completing after assignment is reconciled to the current caseworker.
     *
     * @since 2026-12-13
     */
    @IsTest
    static void olderRemovalCompletingAfterAssignmentReconcilesToCurrentCaseworker() {
        verifyOutOfOrderResponsiblePersonUpdate(null, 'CURR123');
    }

    private static void verifyOutOfOrderResponsiblePersonUpdate(String previousNavIdent, String currentNavIdent) {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        latestCaseworkerNavIdent = currentNavIdent;
        simulatedP360ResponsiblePerson = null;
        simulatedP360ResponsiblePersonRemoved = false;
        User previousCaseworker = P360_TestDataFactory.createMinimumAccessUser();
        User currentCaseworker = P360_TestDataFactory.createMinimumAccessUser();
        update as system new List<User>{
            new User(Id = previousCaseworker.Id, CRM_NAV_Ident__c = previousNavIdent),
            new User(Id = currentCaseworker.Id, CRM_NAV_Ident__c = latestCaseworkerNavIdent)
        };
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = new Access_Request__c(P360_Case_Number__c = 'SYN-1376');
        insert as system accessRequest;
        Application__c application = new Application__c(
            OwnerId = processingUser.Id,
            Access_Request__c = accessRequest.Id
        );
        insert as system application;
        if (previousNavIdent != null) {
            update as system new Application__c(Id = application.Id, CasehandlerOwner__c = previousCaseworker.Id);
        } else {
            P360_ArchiveJobService.requestCaseResponsiblePersonUpdate(new List<Application__c>{ application });
        }
        Id latestCaseworkerId = currentNavIdent == null ? null : currentCaseworker.Id;

        System.runAs(processingUser) {
            P360_Archive_Job__c originalJob = [
                SELECT Id
                FROM P360_Archive_Job__c
                WHERE
                    Application__c = :application.Id
                    AND Archive_Event_Type__c = 'CaseResponsiblePerson'
                    AND Status__c = 'Pending'
                WITH SYSTEM_MODE
                LIMIT 1
            ];

            System.Test.startTest();
            System.Assert.areEqual(
                new List<Id>{ originalJob.Id },
                P360_ArchiveJobClaimService.claimNextBatch(10),
                'The original update should be the only job initially ready to run.'
            );

            P360_ArchiveJobWorker olderWorker = new P360_ArchiveJobWorker(new Set<Id>{ originalJob.Id });
            olderWorker.adapter = new OutOfOrderResponsiblePersonAdapter(
                application.Id,
                accessRequest.Id,
                latestCaseworkerId,
                true
            );
            olderWorker.execute(null);

            List<P360_Archive_Job__c> jobsAfterOlderCompletion = [
                SELECT Id, Status__c
                FROM P360_Archive_Job__c
                WHERE Application__c = :application.Id AND Archive_Event_Type__c = 'CaseResponsiblePerson'
                WITH SYSTEM_MODE
                ORDER BY CreatedDate ASC, Id ASC
            ];
            System.Assert.areEqual(
                3,
                jobsAfterOlderCompletion.size(),
                'A completed newer job must be followed by a fresh reconciliation job.'
            );
            System.Assert.areEqual('Succeeded', jobsAfterOlderCompletion[0].Status__c);
            System.Assert.areEqual('Succeeded', jobsAfterOlderCompletion[1].Status__c);
            System.Assert.areEqual('Pending', jobsAfterOlderCompletion[2].Status__c);
            System.Assert.areEqual(
                previousNavIdent,
                simulatedP360ResponsiblePerson,
                'The older external update must be the final one before reconciliation.'
            );
            System.Assert.areEqual(
                previousNavIdent == null,
                simulatedP360ResponsiblePersonRemoved,
                'The older removal flag must be the final one before reconciliation.'
            );

            List<Id> reconciliationJobIds = P360_ArchiveJobClaimService.claimNextBatch(10);
            System.Assert.areEqual(1, reconciliationJobIds.size());
            P360_ArchiveJobWorker reconciliationWorker = new P360_ArchiveJobWorker(new Set<Id>(reconciliationJobIds));
            reconciliationWorker.adapter = new OutOfOrderResponsiblePersonAdapter(
                application.Id,
                accessRequest.Id,
                latestCaseworkerId,
                false
            );
            reconciliationWorker.execute(null);
            List<P360_Archive_Job__c> finalJobs = [
                SELECT Id, Status__c
                FROM P360_Archive_Job__c
                WHERE Application__c = :application.Id AND Archive_Event_Type__c = 'CaseResponsiblePerson'
                WITH SYSTEM_MODE
            ];
            System.Assert.areEqual(3, finalJobs.size(), 'Reconciliation must not queue another update.');
            for (P360_Archive_Job__c finalJob : finalJobs) {
                System.Assert.areEqual('Succeeded', finalJob.Status__c, 'No unfinished update may remain.');
            }
            System.Test.stopTest();
        }

        System.Assert.areEqual(
            latestCaseworkerNavIdent,
            simulatedP360ResponsiblePerson,
            'P360 must end with the caseworker currently assigned to the application.'
        );
        System.Assert.areEqual(
            currentNavIdent == null,
            simulatedP360ResponsiblePersonRemoved,
            'P360 must remove the responsible person exactly when the application is unassigned.'
        );
    }

    /**
     * Verifies that a worker failure persists bounded technical log context without the exception message.
     *
     * @since 2026-10
     */
    @IsTest
    static void failurePersistsOnlyBoundedTechnicalLog() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();
        String correlationId = '0123456789abcdef0123456789abcdef';

        System.runAs(processingUser) {
            Id jobId = claimedJobId(correlationId);

            System.Test.startTest();
            new P360_ArchiveJobWorker(new Set<Id>{ jobId }).execute(null);
            System.Test.stopTest();
        }

        Application_Log__c savedLog = [
            SELECT Category__c, Log_Message__c, Pay_Load__c
            FROM Application_Log__c
            WHERE Category__c = 'P360'
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        Map<String, Object> payload = (Map<String, Object>) JSON.deserializeUntyped(savedLog.Pay_Load__c);

        System.Assert.areEqual('P360', payload.get('systemName'));
        System.Assert.areEqual('ApplicationDocument', payload.get('operationName'));
        System.Assert.areEqual('ManualReview', payload.get('status'));
        System.Assert.areEqual(correlationId, payload.get('correlationId'));
        System.Assert.areEqual(4, payload.size());
        System.Assert.isFalse(savedLog.Log_Message__c.contains('Named_Credential_Name__c'));
        System.Assert.isFalse(savedLog.Pay_Load__c.contains('Named_Credential_Name__c'));
    }

    /**
     * Verifies that a retryable failure log identifies the archive type and scheduled retry outcome.
     *
     * @since 2026-10
     */
    @IsTest
    static void retryableFailureLogsArchiveTypeAndRetryStatus() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();
        String correlationId = 'abcdef0123456789abcdef0123456789';

        System.runAs(processingUser) {
            Access_Request__c accessRequest = new Access_Request__c();
            insert as system accessRequest;
            Application__c application = new Application__c(
                Access_Request__c = accessRequest.Id,
                AccountName__c = 'Fylke',
                OrganizationNumber__c = '929882989'
            );
            insert as system application;
            ContentVersion attachment = new ContentVersion(
                Title = 'attachment',
                PathOnClient = 'attachment.pdf',
                VersionData = Blob.valueOf('attachment content')
            );
            insert as system attachment;

            P360_ArchiveJobService.getOrCreateApplicationAttachmentJob(
                accessRequest.Id,
                application.Id,
                attachment.Id,
                correlationId
            );
            Id jobId = P360_ArchiveJobClaimService.claimNextBatch(1)[0];
            P360_ArchiveJobWorker worker = new P360_ArchiveJobWorker(new Set<Id>{ jobId });
            worker.adapter = new P360_TestRetryableArchiveAdapter();

            System.Test.startTest();
            worker.execute(null);
            System.Test.stopTest();
        }

        Application_Log__c savedLog = [
            SELECT Pay_Load__c
            FROM Application_Log__c
            WHERE Category__c = 'P360'
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        Map<String, Object> payload = (Map<String, Object>) JSON.deserializeUntyped(savedLog.Pay_Load__c);

        System.Assert.areEqual('ApplicationAttachment', payload.get('operationName'));
        System.Assert.areEqual('RetryScheduled', payload.get('status'));
        System.Assert.areEqual(correlationId, payload.get('correlationId'));
        System.Assert.areEqual(4, payload.size());
    }

    /**
     * Verifies that a retryable adapter failure schedules the next attempt using the documented backoff.
     *
     * @since 2026-09
     */
    @IsTest
    static void retryableFailureSchedulesNextAttemptWithBackoff() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id jobId = claimedJobId('correlation-worker-2');

            P360_ArchiveJobWorker worker = new P360_ArchiveJobWorker(new Set<Id>{ jobId });
            worker.adapter = new P360_TestRetryableArchiveAdapter();

            System.Test.startTest();
            DateTime beforeAttempt = DateTime.newInstance((System.now().getTime() / 1000) * 1000);
            worker.execute(null);
            DateTime afterAttempt = System.now();
            System.Test.stopTest();

            P360_Archive_Job__c job = [
                SELECT Status__c, Next_Attempt_Date__c, Last_Error_Code__c, Last_Attempt_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                WITH SYSTEM_MODE
            ];
            System.Assert.areEqual('Failed', job.Status__c, 'Expected a retryable error to leave the job Failed.');
            System.Assert.isNotNull(job.Next_Attempt_Date__c, 'Expected the next attempt to be scheduled.');
            System.Assert.isTrue(
                job.Next_Attempt_Date__c > System.now(),
                'Expected the next attempt to be scheduled in the future.'
            );
            System.Assert.isNotNull(
                job.Last_Attempt_Date__c,
                'Expected the retryable attempt timestamp to be recorded.'
            );
            System.Assert.isTrue(job.Last_Attempt_Date__c >= beforeAttempt && job.Last_Attempt_Date__c <= afterAttempt);
        }
    }

    /**
     * Verifies that an oversized exception message is bounded to the archive job field length.
     *
     * @since 2026-10
     */
    @IsTest
    static void retryableFailureMessageIsBoundedToFieldLength() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();
        Integer maximumLength = P360_Archive_Job__c.Last_Error_Message__c.getDescribe().getLength();
        String failureMessage = 'x';
        while (failureMessage.length() <= maximumLength) {
            failureMessage += failureMessage;
        }
        failureMessage = failureMessage.substring(0, maximumLength + 1);

        System.runAs(processingUser) {
            Id jobId = claimedJobId('correlation-worker-long-error');
            P360_ArchiveJobWorker worker = new P360_ArchiveJobWorker(new Set<Id>{ jobId });
            worker.adapter = new P360_TestRetryableArchiveAdapter(failureMessage);

            System.Test.startTest();
            worker.execute(null);
            System.Test.stopTest();

            P360_Archive_Job__c job = [
                SELECT Status__c, Last_Error_Message__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                LIMIT 1
            ];
            System.Assert.areEqual('Failed', job.Status__c);
            System.Assert.areEqual(maximumLength, job.Last_Error_Message__c.length());
            System.Assert.areEqual(failureMessage.substring(0, maximumLength), job.Last_Error_Message__c);
        }
    }

    /**
     * Verifies that a retryable failure at the final attempt moves the job to Manual Review instead of retrying.
     *
     * @since 2026-09
     */
    @IsTest
    static void retryableFailureAtMaxAttemptsMovesToManualReview() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id jobId = claimedJobId('correlation-worker-3');
            update as system new P360_Archive_Job__c(Id = jobId, Attempt_Count__c = P360_ArchiveJobWorker.MAX_ATTEMPTS);

            P360_ArchiveJobWorker worker = new P360_ArchiveJobWorker(new Set<Id>{ jobId });
            worker.adapter = new P360_TestRetryableArchiveAdapter();

            System.Test.startTest();
            worker.execute(null);
            System.Test.stopTest();

            P360_Archive_Job__c job = [SELECT Status__c FROM P360_Archive_Job__c WHERE Id = :jobId];
            System.Assert.areEqual(
                'Manual Review',
                job.Status__c,
                'Expected the job to require manual review once attempts are exhausted.'
            );
        }
    }

    /**
     * Verifies that a successful adapter call marks the job Succeeded.
     *
     * @since 2026-09
     */
    @IsTest
    static void successfulArchiveMarksJobSucceeded() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id jobId = claimedJobId('correlation-worker-4');

            P360_ArchiveJobWorker worker = new P360_ArchiveJobWorker(new Set<Id>{ jobId });
            worker.adapter = new P360_StubArchiveAdapter();

            System.Test.startTest();
            DateTime beforeAttempt = DateTime.newInstance((System.now().getTime() / 1000) * 1000);
            worker.execute(null);
            DateTime afterAttempt = System.now();
            System.Test.stopTest();

            P360_Archive_Job__c job = [
                SELECT Status__c, Last_Attempt_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                WITH SYSTEM_MODE
            ];
            System.Assert.areEqual(
                'Succeeded',
                job.Status__c,
                'Expected a successful archive to mark the job Succeeded.'
            );
            System.Assert.isNotNull(
                job.Last_Attempt_Date__c,
                'Expected the successful attempt timestamp to be recorded.'
            );
            System.Assert.isTrue(job.Last_Attempt_Date__c >= beforeAttempt && job.Last_Attempt_Date__c <= afterAttempt);
        }
    }

    /**
     * Verifies that retry processing replaces the previous attempt timestamp, but claiming alone does not.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldRefreshLastAttemptDateOnlyWhenRetryIsProcessed() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Id jobId = claimedJobId('correlation-worker-retry-date');
            DateTime previousAttempt = System.now().addDays(-1);
            update as system new P360_Archive_Job__c(
                Id = jobId,
                Status__c = 'Failed',
                Last_Attempt_Date__c = previousAttempt,
                Next_Attempt_Date__c = System.now().addMinutes(-1)
            );

            System.Test.startTest();
            List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(1);
            System.Assert.areEqual(new List<Id>{ jobId }, claimedIds);
            P360_Archive_Job__c claimed = [
                SELECT Last_Attempt_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                WITH SYSTEM_MODE
            ];
            System.Assert.areEqual(previousAttempt, claimed.Last_Attempt_Date__c);

            P360_ArchiveJobWorker worker = new P360_ArchiveJobWorker(new Set<Id>{ jobId });
            worker.adapter = new P360_StubArchiveAdapter();
            DateTime beforeAttempt = DateTime.newInstance((System.now().getTime() / 1000) * 1000);
            worker.execute(null);
            DateTime afterAttempt = System.now();
            System.Test.stopTest();

            P360_Archive_Job__c retried = [
                SELECT Status__c, Attempt_Count__c, Last_Attempt_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                WITH SYSTEM_MODE
            ];
            System.Assert.areEqual('Succeeded', retried.Status__c);
            System.Assert.areEqual(2, retried.Attempt_Count__c);
            System.Assert.isNotNull(retried.Last_Attempt_Date__c);
            System.Assert.isTrue(
                retried.Last_Attempt_Date__c >= beforeAttempt && retried.Last_Attempt_Date__c <= afterAttempt,
                'Expected the retry to replace the previous attempt timestamp.'
            );
        }
    }

    /**
     * Verifies that disabling processing before a worker runs restores its claim without consuming an attempt.
     *
     * @since 2026-10
     */
    @IsTest
    static void shouldRestoreClaimedJobWhenArchiveProcessingIsDisabled() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();
        Id jobId;

        System.runAs(processingUser) {
            jobId = claimedJobId('correlation-worker-disabled');
        }

        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        System.runAs(processingUser) {
            P360_ArchiveJobWorker worker = new P360_ArchiveJobWorker(new Set<Id>{ jobId });
            worker.adapter = new P360_StubArchiveAdapter();

            System.Test.startTest();
            worker.execute(null);
            System.Test.stopTest();

            P360_Archive_Job__c job = [
                SELECT Status__c, Attempt_Count__c, Started_Date__c, Lease_Expires_Date__c, Last_Attempt_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                LIMIT 1
            ];
            System.Assert.areEqual('Pending', job.Status__c);
            System.Assert.areEqual(0, job.Attempt_Count__c);
            System.Assert.isNull(job.Started_Date__c);
            System.Assert.isNull(job.Lease_Expires_Date__c);
            System.Assert.isNull(job.Last_Attempt_Date__c, 'A cancelled claim must not record an archive attempt.');
        }
    }

    /**
     * Verifies that a disabled worker preserves a previous attempt timestamp without calling the adapter.
     *
     * @since 2026-11
     */
    @IsTest
    static void shouldPreserveLastAttemptDateWhenRetryIsCancelled() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();
        DateTime previousAttempt = System.now().addDays(-1);
        Id jobId;

        System.runAs(processingUser) {
            jobId = claimedJobId('correlation-worker-cancelled-retry');
            update as system new P360_Archive_Job__c(
                Id = jobId,
                Attempt_Count__c = 2,
                Last_Attempt_Date__c = previousAttempt
            );
        }

        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        System.runAs(processingUser) {
            P360_ArchiveJobWorker worker = new P360_ArchiveJobWorker(new Set<Id>{ jobId });
            worker.adapter = new P360_StubArchiveAdapter();

            System.Test.startTest();
            worker.execute(null);
            System.Test.stopTest();

            P360_Archive_Job__c restored = [
                SELECT Status__c, Attempt_Count__c, Last_Attempt_Date__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                WITH SYSTEM_MODE
            ];
            System.Assert.areEqual('Pending', restored.Status__c);
            System.Assert.areEqual(1, restored.Attempt_Count__c);
            System.Assert.areEqual(previousAttempt, restored.Last_Attempt_Date__c);
        }
    }

    /**
     * Verifies that application files over the inline limit are rejected from their stored size, before the
     * worker reads and Base64-encodes their content.
     *
     * @since 2026-11
     */
    @IsTest
    static void oversizedApplicationFilesMoveJobToManualReviewBeforeEncoding() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User processingUser = createProcessingUser();

        System.runAs(processingUser) {
            Access_Request__c accessRequest = new Access_Request__c();
            insert as system accessRequest;
            Application__c application = new Application__c(
                Access_Request__c = accessRequest.Id,
                AccountName__c = 'Fylke',
                OrganizationNumber__c = '929882989'
            );
            insert as system application;
            for (Integer i = 0; i < 4; i++) {
                insertAttachment(application.Id, 1500000);
            }
            Id snapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
            Id jobId = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
                    accessRequest.Id,
                    application.Id,
                    'correlation-worker-oversized'
                )
                .Id;
            update as system new P360_Archive_Job__c(
                Id = jobId,
                Submission_Snapshot_Id__c = String.valueOf(snapshotId)
            );
            System.Assert.isTrue(
                new Set<Id>(P360_ArchiveJobClaimService.claimNextBatch(10)).contains(jobId),
                'The application document job must be claimed.'
            );

            System.Test.startTest();
            new P360_ArchiveJobWorker(new Set<Id>{ jobId }).execute(null);
            System.Test.stopTest();

            P360_Archive_Job__c job = [
                SELECT Status__c, Last_Error_Code__c, Last_Error_Message__c
                FROM P360_Archive_Job__c
                WHERE Id = :jobId
                WITH SYSTEM_MODE
            ];
            System.Assert.areEqual('Manual Review', job.Status__c);
            System.Assert.areEqual('P360_ContractException', job.Last_Error_Code__c);
            System.Assert.areEqual('Application files exceed the inline P360 upload limit.', job.Last_Error_Message__c);
        }
    }

    /**
     * Verifies that an invalid letter configuration stops a letter built by the worker for manual review, without a
     * call to P360.
     *
     * @since 2026-12
     */
    @IsTest
    static void invalidLetterConfigurationMovesJobToManualReview() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        update as system new Access_Request__c(Id = accessRequest.Id, P360_Case_Number__c = '26/00042');
        Application_Decision__c decision = insertDecision(accessRequest.Id);
        AAREG_Letter_Element__mdt unknownToken = new AAREG_Letter_Element__mdt(
            DeveloperName = 'UnknownToken',
            Letter_Kind__c = 'DECISION',
            Element_Key__c = 'decision.fileTitle',
            Action__c = 'Override',
            Text__c = 'Vedtak {contact.socialSecurityNumber}',
            Is_Active__c = true
        );
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{ unknownToken };
        Id jobId = queueDecisionJob(accessRequest.Id, decision.Id);

        System.Test.startTest();
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        P360_Archive_Job__c job = [
            SELECT Status__c, Last_Error_Code__c, Last_Error_Message__c
            FROM P360_Archive_Job__c
            WHERE Id = :jobId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Manual Review', job.Status__c, 'A configuration error is not fixed by retrying.');
        System.Assert.areEqual('P360_ContractException', job.Last_Error_Code__c);
        System.Assert.isTrue(job.Last_Error_Message__c.contains('contact.socialSecurityNumber'));
        System.Assert.isTrue(P360_CapturingRpcClient.requests.isEmpty(), 'Nothing may be sent to P360.');
    }

    /**
     * Verifies that a migration regenerates even a snapshotted letter, adds the default note and includes saved PDFs.
     *
     * @since 2026-12
     */
    @IsTest
    static void migratedApplicationRegeneratesSnapshotAndIncludesSavedPdf() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989',
            ApplicationSubmittedDate__c = Date.newInstance(2024, 1, 1)
        );
        System.runAs(processingUser) {
            insert as system application;
        }
        insertAttachment(application.Id, 10);
        Id jobId = queueJob(processingUser, accessRequest.Id, application.Id, 'corr-migrated-application');
        insert as system new ContentVersion(
            Title = 'Saved application PDF',
            PathOnClient = 'saved-application.pdf',
            VersionData = Blob.valueOf('saved pdf'),
            FirstPublishLocationId = application.Id,
            LetterKind__c = 'APPLICATION'
        );
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'MigratedApplicationTitle',
                Letter_Kind__c = 'APPLICATION',
                Element_Key__c = 'application.fileTitle',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Migrert søknad',
                Variants__c = AAREG_LetterLayout.VARIANT_MIGRATION
            )
        };
        update as system new P360_Archive_Job__c(
            Id = jobId,
            Is_Migration__c = true,
            Sequence_Key__c = '20240101|' + accessRequest.Id + '|20240101|1|' + application.Id
        );

        System.Test.startTest();
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        System.Assert.areEqual(
            'Succeeded',
            [SELECT Status__c FROM P360_Archive_Job__c WHERE Id = :jobId WITH SYSTEM_MODE].Status__c
        );
        List<Object> files = (List<Object>) P360_CapturingRpcClient.parameter(1).get('Files');
        Map<String, Object> letter = (Map<String, Object>) files[0];
        System.Assert.areEqual('Migrert søknad', letter.get('Title'));
        String html = EncodingUtil.base64Decode((String) letter.get('Base64Data')).toString();
        System.Assert.isTrue(
            html.contains('Migrert frå Salesforce ' + P360_HtmlDocument.formatValue(Date.today().addDays(1))),
            'The default migration note must use the fixed cutoff date.'
        );
        System.Assert.areEqual(3, files.size(), 'The migration must include both current attachments and saved PDFs.');
        Set<String> attachmentTitles = new Set<String>();
        for (Integer index = 1; index < files.size(); index++) {
            attachmentTitles.add((String) ((Map<String, Object>) files[index]).get('Title'));
        }
        System.Assert.isTrue(attachmentTitles.contains('large attachment'));
        System.Assert.isTrue(attachmentTitles.contains('Saved application PDF'));
    }

    /**
     * A completed migrated decision without a decision date uses its creation date as the P360 document date.
     *
     * @since 2026-12
     */
    @IsTest
    static void migratedDecisionWithoutDecisionDateUsesCreatedDate() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        update as system new Access_Request__c(Id = accessRequest.Id, P360_Case_Number__c = '26/00042');
        Application_Decision__c decision = insertDecision(accessRequest.Id);
        update as system new Application_Decision__c(Id = decision.Id, Decision_date__c = null);
        Application_Decision__c savedDecision = [
            SELECT CreatedDate
            FROM Application_Decision__c
            WHERE Id = :decision.Id
            WITH SYSTEM_MODE
        ];
        Id jobId = queueDecisionJob(accessRequest.Id, decision.Id);
        update as system new P360_Archive_Job__c(
            Id = jobId,
            Is_Migration__c = true,
            Sequence_Key__c = '20240101|' +
                accessRequest.Id +
                '|' +
                String.valueOf(savedDecision.CreatedDate.date()).remove('-') +
                '|2|' +
                decision.Id
        );

        System.Test.startTest();
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        System.Assert.areEqual(
            String.valueOf(savedDecision.CreatedDate.date()),
            P360_CapturingRpcClient.parameter(0).get('DocumentDate'),
            'The outgoing document date must match the batch historical fallback.'
        );
    }

    /**
     * A migrated termination without a cancellation date uses LastModifiedDate; live letters keep today's fallback.
     *
     * @since 2026-12
     */
    @IsTest
    static void migratedTerminationWithoutCancellationDateUsesLastModifiedDate() {
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Agreement__c agreement = new Agreement__c(Access_Request__c = accessRequest.Id, Status__c = 'Deactivated');
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        insert as system agreement;
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        Agreement__c savedAgreement = [
            SELECT Id, LastModifiedDate
            FROM Agreement__c
            WHERE Id = :agreement.Id
            WITH SYSTEM_MODE
        ];

        AAREG_LetterDocuments.Letter migrationLetter = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION,
            agreement.Id,
            AAREG_LetterDocuments.archiveOptions(true)
        );
        AAREG_LetterDocuments.Letter liveLetter = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION,
            agreement.Id,
            AAREG_LetterDocuments.archiveOptions(false)
        );

        System.Assert.areEqual(savedAgreement.LastModifiedDate.date(), migrationLetter.documentDate);
        System.Assert.areEqual(Date.today(), liveLetter.documentDate);
    }

    /**
     * Verifies that the P360 case created for the first archived application is reused by the next application
     * on the same access request, so a resubmission does not create a second case.
     *
     * @since 2026-11
     */
    @IsTest
    static void createdCaseNumberIsReusedByNextApplicationOnSameAccessRequest() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        Application__c first = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989'
        );
        Application__c second = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989'
        );
        System.runAs(processingUser) {
            insert as system new List<Application__c>{ first, second };
        }

        System.Test.startTest();
        Id firstJobId = queueJob(processingUser, accessRequest.Id, first.Id, 'corr-1');
        archiveClaimedJob(processingUser, firstJobId);
        Id secondJobId = queueJob(processingUser, accessRequest.Id, second.Id, 'corr-2');
        archiveClaimedJob(processingUser, secondJobId);
        System.Test.stopTest();

        System.Assert.areEqual(
            '26/00001',
            [SELECT P360_Case_Number__c FROM Access_Request__c WHERE Id = :accessRequest.Id WITH SYSTEM_MODE]
            .P360_Case_Number__c
        );
        System.Assert.areEqual(
            new List<String>{ 'CreateCase', 'CreateDocument', 'CreateDocument' },
            capturedOperations(),
            'The second application must be archived in the existing case.'
        );
        System.Assert.areEqual('26/00001', P360_CapturingRpcClient.parameter(2).get('CaseNumber'));
    }

    /**
     * Verifies that a delayed archive job files the attachment versions captured at its submission, not versions
     * uploaded by a later resubmission, and that a removed submitted version sends the job to manual review.
     *
     * @since 2026-12
     */
    @IsTest
    static void delayedFirstSubmissionArchivesAttachmentVersionsFromItsSnapshot() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989'
        );
        ContentVersion submitted = new ContentVersion(
            Title = 'vedlegg',
            PathOnClient = 'vedlegg.pdf',
            VersionData = Blob.valueOf('first submission')
        );
        System.runAs(processingUser) {
            insert as system application;
            submitted.FirstPublishLocationId = application.Id;
            insert as system submitted;
        }
        Id jobId = queueJob(processingUser, accessRequest.Id, application.Id, 'corr-delayed');
        insert as system new ContentVersion(
            ContentDocumentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :submitted.Id]
            .ContentDocumentId,
            Title = 'vedlegg',
            PathOnClient = 'vedlegg.pdf',
            VersionData = Blob.valueOf('resubmission')
        );
        insertAttachment(application.Id, 10);

        System.Test.startTest();
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        System.Assert.areEqual(
            'Succeeded',
            [SELECT Status__c FROM P360_Archive_Job__c WHERE Id = :jobId WITH SYSTEM_MODE].Status__c
        );
        List<Object> files = (List<Object>) P360_CapturingRpcClient.parameter(1).get('Files');
        System.Assert.areEqual(2, files.size(), 'Only the letter and the attachment submitted with it are archived.');
        System.Assert.areEqual(
            EncodingUtil.base64Encode(Blob.valueOf('first submission')),
            ((Map<String, Object>) files[1]).get('Base64Data')
        );
    }

    /**
     * Verifies that a job whose submitted attachment version is no longer filed on the application goes to manual
     * review instead of archiving an incomplete submission.
     *
     * @since 2026-12
     */
    @IsTest
    static void missingSubmittedAttachmentVersionMovesJobToManualReview() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989'
        );
        System.runAs(processingUser) {
            insert as system application;
        }
        insertAttachment(application.Id, 10);
        Id jobId = queueJob(processingUser, accessRequest.Id, application.Id, 'corr-missing-attachment');
        ContentDocumentLink link = [
            SELECT ContentDocumentId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :application.Id
            WITH SYSTEM_MODE
        ];
        delete as system new ContentDocument(Id = link.ContentDocumentId);

        System.Test.startTest();
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        P360_Archive_Job__c job = [
            SELECT Status__c, Last_Error_Message__c
            FROM P360_Archive_Job__c
            WHERE Id = :jobId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Manual Review', job.Status__c);
        System.Assert.areEqual('Application submission attachments are unavailable.', job.Last_Error_Message__c);
    }

    /**
     * Verifies that a case created before CreateDocument fails is kept, so the retry adds the document to that
     * case instead of creating a duplicate case in P360.
     *
     * @since 2026-11
     */
    @IsTest
    static void retryAfterDocumentFailureReusesCaseCreatedInFailedAttempt() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989'
        );
        System.runAs(processingUser) {
            insert as system application;
        }
        P360_CapturingRpcClient.queuedResponses.add(
            P360_CapturingRpcClient.response(
                200,
                JSON.serialize(new Map<String, Object>{ 'Successful' => true, 'CaseNumber' => '26/00009' })
            )
        );
        P360_CapturingRpcClient.queuedResponses.add(P360_CapturingRpcClient.response(503, ''));

        System.Test.startTest();
        Id jobId = queueJob(processingUser, accessRequest.Id, application.Id, 'corr-retry');
        archiveClaimedJob(processingUser, jobId);
        System.Assert.areEqual(
            'Failed',
            [SELECT Status__c FROM P360_Archive_Job__c WHERE Id = :jobId WITH SYSTEM_MODE].Status__c
        );
        update as system new P360_Archive_Job__c(Id = jobId, Next_Attempt_Date__c = System.now().addMinutes(-1));
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        System.Assert.areEqual(
            'Succeeded',
            [SELECT Status__c FROM P360_Archive_Job__c WHERE Id = :jobId WITH SYSTEM_MODE].Status__c
        );
        System.Assert.areEqual(
            new List<String>{ 'CreateCase', 'CreateDocument', 'CreateDocument' },
            capturedOperations(),
            'The retry must not create a second case.'
        );
        System.Assert.areEqual('26/00009', P360_CapturingRpcClient.parameter(2).get('CaseNumber'));
    }

    /**
     * Verifies that two applications on the same access request archived in one batch share one P360 case.
     *
     * @since 2026-11
     */
    @IsTest
    static void applicationsOnSameAccessRequestInOneBatchShareOneCase() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        Application__c first = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989'
        );
        Application__c second = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989'
        );
        System.runAs(processingUser) {
            insert as system new List<Application__c>{ first, second };
        }

        System.Test.startTest();
        Set<Id> jobIds = new Set<Id>{
            queueJob(processingUser, accessRequest.Id, first.Id, 'corr-1'),
            queueJob(processingUser, accessRequest.Id, second.Id, 'corr-2')
        };
        System.runAs(processingUser) {
            System.Assert.isTrue(new Set<Id>(P360_ArchiveJobClaimService.claimNextBatch(10)).containsAll(jobIds));
            new P360_ArchiveJobWorker(jobIds).execute(null);
        }
        System.Test.stopTest();

        System.Assert.areEqual(
            new List<String>{ 'CreateCase', 'CreateDocument', 'CreateDocument' },
            capturedOperations(),
            'Both applications must be archived in one case.'
        );
        System.Assert.areEqual('26/00001', P360_CapturingRpcClient.parameter(2).get('CaseNumber'));
        System.Assert.areEqual(
            '26/00001',
            [SELECT P360_Case_Number__c FROM Access_Request__c WHERE Id = :accessRequest.Id WITH SYSTEM_MODE]
            .P360_Case_Number__c
        );
    }

    /**
     * Verifies that a decision is archived as a readable HTML letter in the access request's existing P360 case.
     *
     * @since 2026-11
     */
    @IsTest
    static void decisionIsArchivedAsHtmlLetterInExistingCase() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        update as system new Access_Request__c(Id = accessRequest.Id, P360_Case_Number__c = '26/00042');
        Application_Decision__c decision = insertDecision(accessRequest.Id);

        System.Test.startTest();
        Id jobId = queueDecisionJob(accessRequest.Id, decision.Id);
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        P360_Archive_Job__c job = [
            SELECT Status__c, Last_Error_Message__c
            FROM P360_Archive_Job__c
            WHERE Id = :jobId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Succeeded', job.Status__c, 'Archive job failed: ' + job.Last_Error_Message__c);
        System.Assert.areEqual(new List<String>{ 'CreateDocument' }, capturedOperations());
        Map<String, Object> documentParameter = P360_CapturingRpcClient.parameter(0);
        System.Assert.areEqual('26/00042', documentParameter.get('CaseNumber'));
        Application_Decision__c saved = [
            SELECT Name, Status__c
            FROM Application_Decision__c
            WHERE Id = :decision.Id
            WITH SYSTEM_MODE
        ];
        List<Object> files = (List<Object>) documentParameter.get('Files');
        System.Assert.areEqual(1, files.size());
        Map<String, Object> letter = (Map<String, Object>) files[0];
        System.Assert.areEqual('html', letter.get('Format'));
        System.Assert.areEqual('Vedtak ' + saved.Name, letter.get('Title'));
        String html = EncodingUtil.base64Decode((String) letter.get('Base64Data')).toString();
        System.Assert.isTrue(
            html.contains('Søknaden er ' + saved.Status__c.toLowerCase() + '.'),
            'The letter must state the outcome.'
        );
        System.Assert.isTrue(html.contains('Kontroll av førerkort'), 'The letter must list the granted purpose.');
    }

    /**
     * Verifies that a migrated decision is archived with the letter text configured for the MIGRATION variant, while
     * a live decision keeps the default text.
     *
     * @since 2026-12
     */
    @IsTest
    static void migratedDecisionUsesTheMigrationLetterText() {
        AAREG_Letter_Element__mdt migrationTitle = new AAREG_Letter_Element__mdt(
            DeveloperName = 'MigratedDecisionTitle',
            Letter_Kind__c = 'DECISION',
            Element_Key__c = 'decision.fileTitle',
            Action__c = 'Override',
            Is_Active__c = true,
            Text__c = 'Migrert vedtak {decision.name}',
            Variants__c = AAREG_LetterLayout.VARIANT_MIGRATION
        );
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{ migrationTitle };
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        update as system new Access_Request__c(Id = accessRequest.Id, P360_Case_Number__c = '26/00042');
        Application_Decision__c migratedDecision = insertDecision(accessRequest.Id);
        Application_Decision__c liveDecision = insertDecision(accessRequest.Id);
        Id migrationJobId = queueDecisionJob(accessRequest.Id, migratedDecision.Id);
        update as system new P360_Archive_Job__c(
            Id = migrationJobId,
            Is_Migration__c = true,
            Sequence_Key__c = '20240101|migrated'
        );
        Id liveJobId = P360_ArchiveJobService.getOrCreateDecisionDocumentJob(
                accessRequest.Id,
                liveDecision.Id,
                'corr-live-decision'
            )
            .Id;

        System.Test.startTest();
        System.runAs(processingUser) {
            System.Assert.areEqual(2, P360_ArchiveJobClaimService.claimNextBatch(10).size(), 'Expected both jobs.');
            new P360_ArchiveJobWorker(new Set<Id>{ liveJobId, migrationJobId }).execute(null);
        }
        System.Test.stopTest();

        Map<Id, Application_Decision__c> decisions = new Map<Id, Application_Decision__c>(
            [
                SELECT Name
                FROM Application_Decision__c
                WHERE Id IN :new List<Id>{ migratedDecision.Id, liveDecision.Id }
                WITH SYSTEM_MODE
            ]
        );
        System.Assert.areEqual(
            'Migrert vedtak ' + decisions.get(migratedDecision.Id).Name,
            letterTitle(0),
            'The migrated decision must use the MIGRATION text.'
        );
        System.Assert.areEqual(
            'Vedtak ' + decisions.get(liveDecision.Id).Name,
            letterTitle(1),
            'A live decision must keep the default text.'
        );
    }

    private static Object letterTitle(Integer requestIndex) {
        List<Object> files = (List<Object>) P360_CapturingRpcClient.parameter(requestIndex).get('Files');
        return ((Map<String, Object>) files[0]).get('Title');
    }

    /**
     * Verifies that a decision waits for the application's P360 case instead of creating a second case.
     *
     * @since 2026-11
     */
    @IsTest
    static void decisionWaitsForApplicationCase() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        Application_Decision__c decision = insertDecision(accessRequest.Id);

        System.Test.startTest();
        Id jobId = queueDecisionJob(accessRequest.Id, decision.Id);
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        P360_Archive_Job__c job = [
            SELECT Status__c, Next_Attempt_Date__c
            FROM P360_Archive_Job__c
            WHERE Id = :jobId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Failed', job.Status__c, 'The decision must be retried once the case exists.');
        System.Assert.isNotNull(job.Next_Attempt_Date__c);
        System.Assert.isTrue(P360_CapturingRpcClient.requests.isEmpty(), 'No P360 call may be made without a case.');
    }

    /**
     * Verifies that an agreement is archived as a readable HTML document in the access request's P360 case.
     *
     * @since 2026-11
     */
    @IsTest
    static void agreementIsArchivedAsHtmlDocumentInExistingCase() {
        User processingUser = createProcessingUser();
        Access_Request__c accessRequest = capturingAccessRequest(processingUser);
        update as system new Access_Request__c(Id = accessRequest.Id, P360_Case_Number__c = '26/00042');
        Application_Decision__c decision = insertDecision(accessRequest.Id);
        Application_Decision__c savedDecision = [
            SELECT Application__c
            FROM Application_Decision__c
            WHERE Id = :decision.Id
            WITH SYSTEM_MODE
        ];
        Agreement__c agreement = new Agreement__c(
            Application__c = savedDecision.Application__c,
            Access_Request__c = accessRequest.Id,
            Status__c = 'Active',
            APIAccess__c = true
        );
        insert as system agreement;
        Application_Decision_Details__c detail = [
            SELECT Id
            FROM Application_Decision_Details__c
            WHERE Application_Decision__c = :decision.Id
            WITH SYSTEM_MODE
        ];
        update as system new Application_Decision_Details__c(Id = detail.Id, Agreement__c = agreement.Id);

        System.Test.startTest();
        Id jobId = P360_ArchiveJobService.getOrCreateAgreementDocumentJob(accessRequest.Id, agreement.Id, 'corr-agr')
            .Id;
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        P360_Archive_Job__c job = [
            SELECT Status__c, Last_Error_Message__c
            FROM P360_Archive_Job__c
            WHERE Id = :jobId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Succeeded', job.Status__c, 'Archive job failed: ' + job.Last_Error_Message__c);
        System.Assert.areEqual(new List<String>{ 'CreateDocument' }, capturedOperations());
        Map<String, Object> documentParameter = P360_CapturingRpcClient.parameter(0);
        System.Assert.areEqual('26/00042', documentParameter.get('CaseNumber'));
        Agreement__c saved = [SELECT Name FROM Agreement__c WHERE Id = :agreement.Id WITH SYSTEM_MODE];
        Map<String, Object> file = (Map<String, Object>) ((List<Object>) documentParameter.get('Files'))[0];
        System.Assert.areEqual('html', file.get('Format'));
        System.Assert.areEqual('Avtale ' + saved.Name, file.get('Title'));
        String html = EncodingUtil.base64Decode((String) file.get('Base64Data')).toString();
        System.Assert.isTrue(html.contains('<li>Integrert oppslag (API)</li>'), 'Granted access must be listed.');
        System.Assert.isTrue(
            html.contains('Kontroll av førerkort'),
            'Purposes linked to the agreement must be listed.'
        );
    }

    /**
     * Verifies that a decision is never filed in the P360 case of another access request than its application's.
     *
     * @since 2026-11
     */
    @IsTest
    static void decisionIsNotFiledInAnotherApplicantsCase() {
        User processingUser = createProcessingUser();
        Access_Request__c decisionAccessRequest = capturingAccessRequest(processingUser);
        Access_Request__c otherAccessRequest = new Access_Request__c(P360_Case_Number__c = '26/00099');
        insert as system otherAccessRequest;
        Application_Decision__c decision = insertDecision(decisionAccessRequest.Id);

        System.Test.startTest();
        Id jobId = queueDecisionJob(otherAccessRequest.Id, decision.Id);
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        assertStoppedWithoutP360Call(jobId);
    }

    /**
     * Verifies that an agreement is never filed in the P360 case of another access request than its own.
     *
     * @since 2026-11
     */
    @IsTest
    static void agreementIsNotFiledInAnotherApplicantsCase() {
        User processingUser = createProcessingUser();
        Access_Request__c agreementAccessRequest = capturingAccessRequest(processingUser);
        Access_Request__c otherAccessRequest = new Access_Request__c(P360_Case_Number__c = '26/00099');
        insert as system otherAccessRequest;
        Agreement__c agreement = new Agreement__c(Access_Request__c = agreementAccessRequest.Id, Status__c = 'Active');
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        insert as system agreement;
        P360_TestDataFactory.setArchiveProcessingEnabled(true);

        System.Test.startTest();
        Id jobId = P360_ArchiveJobService.getOrCreateAgreementDocumentJob(
                otherAccessRequest.Id,
                agreement.Id,
                'corr-agr'
            )
            .Id;
        archiveClaimedJob(processingUser, jobId);
        System.Test.stopTest();

        assertStoppedWithoutP360Call(jobId);
    }

    private static void assertStoppedWithoutP360Call(Id jobId) {
        P360_Archive_Job__c job = [
            SELECT Status__c, Last_Error_Code__c
            FROM P360_Archive_Job__c
            WHERE Id = :jobId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('Manual Review', job.Status__c, 'A mismatched case must be reviewed by a person.');
        System.Assert.areEqual('P360_ContractException', job.Last_Error_Code__c);
        System.Assert.isTrue(
            P360_CapturingRpcClient.requests.isEmpty(),
            'No document may be sent to another applicant\'s case.'
        );
    }

    private static Application_Decision__c insertDecision(Id accessRequestId) {
        Application__c application = new Application__c(
            Access_Request__c = accessRequestId,
            ApplicationSubmittedDate__c = Date.newInstance(2026, 1, 5),
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989'
        );
        insert as system application;
        Application_Decision__c decision = new Application_Decision__c(
            Application__c = application.Id,
            Decision_date__c = Date.newInstance(2026, 2, 10)
        );
        insert as system decision;
        insert as system new Application_Decision_Details__c(
            Application_Decision__c = decision.Id,
            Approved__c = true,
            Purpose__c = 'Kontroll av førerkort',
            API_Access__c = true
        );
        return decision;
    }

    private static Id queueDecisionJob(Id accessRequestId, Id decisionId) {
        return P360_ArchiveJobService.getOrCreateDecisionDocumentJob(accessRequestId, decisionId, 'corr-decision').Id;
    }

    private static Access_Request__c capturingAccessRequest(User owner) {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        upsert as system new P360_Integration_Setting__c(
            Id = P360_Integration_Setting__c.getOrgDefaults().Id,
            SetupOwnerId = UserInfo.getOrganizationId(),
            Rpc_Client_Class__c = 'P360_CapturingRpcClient'
        );
        Access_Request__c accessRequest = new Access_Request__c();
        System.runAs(owner) {
            insert as system accessRequest;
        }
        return accessRequest;
    }

    private static Id queueJob(User processingUser, Id accessRequestId, Id applicationId, String correlationId) {
        Id jobId;
        Id snapshotId = AAREG_SubmissionSnapshotService.create(applicationId);
        System.runAs(processingUser) {
            jobId = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
                    accessRequestId,
                    applicationId,
                    correlationId
                )
                .Id;
            update as system new P360_Archive_Job__c(
                Id = jobId,
                Submission_Snapshot_Id__c = String.valueOf(snapshotId)
            );
        }
        return jobId;
    }

    private static Id queueMigrationJob(
        User processingUser,
        Id accessRequestId,
        Id applicationId,
        String correlationId
    ) {
        Id jobId;
        System.runAs(processingUser) {
            jobId = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
                    accessRequestId,
                    applicationId,
                    correlationId
                )
                .Id;
        }
        update as system new P360_Archive_Job__c(
            Id = jobId,
            Is_Migration__c = true,
            Sequence_Key__c = '20240101|' + correlationId
        );
        return jobId;
    }

    private static void archiveClaimedJob(User processingUser, Id jobId) {
        System.runAs(processingUser) {
            System.Assert.isTrue(new Set<Id>(P360_ArchiveJobClaimService.claimNextBatch(10)).contains(jobId));
            new P360_ArchiveJobWorker(new Set<Id>{ jobId }).execute(null);
        }
    }

    private static List<String> capturedOperations() {
        List<String> operations = new List<String>();
        for (P360_RpcRequest request : P360_CapturingRpcClient.requests) {
            operations.add(request.operationName);
        }
        return operations;
    }

    private static void insertAttachment(Id applicationId, Integer sizeInBytes) {
        insert as system new ContentVersion(
            Title = 'large attachment',
            PathOnClient = 'large.pdf',
            FirstPublishLocationId = applicationId,
            VersionData = Blob.valueOf('a'.repeat(sizeInBytes))
        );
    }

    private static Id claimedJobId(String correlationId) {
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountName__c = 'Fylke',
            OrganizationNumber__c = '929882989'
        );
        insert as system application;

        Id snapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
        P360_Archive_Job__c job = P360_ArchiveJobService.getOrCreateApplicationDocumentJob(
            accessRequest.Id,
            application.Id,
            correlationId
        );
        update as system new P360_Archive_Job__c(Id = job.Id, Submission_Snapshot_Id__c = String.valueOf(snapshotId));
        List<Id> claimedIds = P360_ArchiveJobClaimService.claimNextBatch(1);
        return claimedIds[0];
    }

    /**
     * Returns a controlled unsuccessful response containing detail the worker must not trust.
     */
    private class UnsuccessfulArchiveAdapter implements P360_IArchiveAdapter {
        public P360_ArchiveResponseDto archive(P360_ArchiveRequestDto request) {
            P360_ArchiveResponseDto response = new P360_ArchiveResponseDto();
            response.success = false;
            response.message = 'untrusted response detail';
            return response;
        }
    }

    private class OutOfOrderResponsiblePersonAdapter implements P360_IArchiveAdapter {
        private final Id applicationId;
        private final Id accessRequestId;
        private final Id currentCaseworkerId;
        private final Boolean simulateOverlap;

        OutOfOrderResponsiblePersonAdapter(
            Id applicationId,
            Id accessRequestId,
            Id currentCaseworkerId,
            Boolean simulateOverlap
        ) {
            this.applicationId = applicationId;
            this.accessRequestId = accessRequestId;
            this.currentCaseworkerId = currentCaseworkerId;
            this.simulateOverlap = simulateOverlap;
        }

        public P360_ArchiveResponseDto archive(P360_ArchiveRequestDto request) {
            if (simulateOverlap) {
                update as system new Application__c(Id = applicationId, CasehandlerOwner__c = currentCaseworkerId);
                P360_ArchiveJobService.requestCaseResponsiblePersonUpdate(
                    new List<Application__c>{
                        new Application__c(Id = applicationId, Access_Request__c = accessRequestId)
                    }
                );
                P360_Archive_Job__c newerJob = [
                    SELECT Id
                    FROM P360_Archive_Job__c
                    WHERE
                        Application__c = :applicationId
                        AND Archive_Event_Type__c = 'CaseResponsiblePerson'
                        AND Status__c = 'Pending'
                    WITH SYSTEM_MODE
                    ORDER BY CreatedDate DESC
                    LIMIT 1
                ];
                update as system new P360_Archive_Job__c(Id = newerJob.Id, Status__c = 'Succeeded');
                P360_ArchiveJobWorkerTest.simulatedP360ResponsiblePerson = P360_ArchiveJobWorkerTest.latestCaseworkerNavIdent;
                P360_ArchiveJobWorkerTest.simulatedP360ResponsiblePersonRemoved = currentCaseworkerId == null;
            }
            P360_ArchiveJobWorkerTest.simulatedP360ResponsiblePerson = request.updateCase.responsiblePersonIdNumber;
            P360_ArchiveJobWorkerTest.simulatedP360ResponsiblePersonRemoved =
                request.updateCase.removeResponsiblePerson == true;
            return P360_TestDataFactory.archiveResponse().build();
        }
    }

    private static User createUserWithPermissionSet(String permissionSetName) {
        User userRecord;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            userRecord = P360_TestDataFactory.createMinimumAccessUser();
            AAREG_TestDataFactory.assignPermissionSet(userRecord.Id, permissionSetName);
        }
        return userRecord;
    }

    private static User createProcessingUser() {
        User userRecord;
        User currentUser = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        System.runAs(currentUser) {
            userRecord = P360_TestDataFactory.createMinimumAccessUser();
            AAREG_TestDataFactory.assignPermissionSet(userRecord.Id, 'AAREG_Arbeidsforhold_Saksbehandling');
            AAREG_TestDataFactory.assignPermissionSet(userRecord.Id, 'P360_Archive_Job_Processing');
            AAREG_TestDataFactory.assignPermissionSet(userRecord.Id, 'P360_Code_Table_Access');
        }
        return userRecord;
    }
}
