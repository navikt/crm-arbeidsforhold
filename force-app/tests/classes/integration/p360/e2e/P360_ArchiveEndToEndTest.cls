/**
 * End-to-end archive scenarios: an applicant submits an application, the archive worker runs as a
 * Queueable, and the real `P360_RpcClient` calls a fake P360 behind the Named Credential.
 *
 * Every layer except the network is real: submission, archive job queueing, claiming, request mapping,
 * SIF serialisation, HTTP transport, adapter classification, retry policy and case-number write-back.
 * Each test reads as Given (P360 behaves like this), When (an application is submitted and archived),
 * Then (what the case handler can see on the archive job and access request).
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Archive
 */
@IsTest
private class P360_ArchiveEndToEndTest {
    private static final String NAMED_CREDENTIAL = 'P360AaregIntegrationTest';
    private static final String FAKE_NATIONAL_ID = '01017012345';

    /**
     * When P360 answers normally, the application gets a P360 case, the document is filed in it,
     * and the case number is written back to the access request.
     *
     * @since 2026-12
     */
    @IsTest
    static void submittedApplicationIsFiledInNewP360Case() {
        // Given P360 answers every operation successfully
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        Id applicationId = givenSubmittedApplication(false);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then the job succeeds, P360 received CreateCase then CreateDocument, and the case number is saved
        ArchiveOutcome outcome = outcomeFor(applicationId);
        System.Assert.areEqual('Succeeded', outcome.job.Status__c, 'Job failed: ' + outcome.job.Last_Error_Message__c);
        System.Assert.areEqual(
            new List<String>{ 'CaseService/CreateCase', 'DocumentService/CreateDocument' },
            p360.operations()
        );
        System.Assert.areEqual(
            'callout:' + NAMED_CREDENTIAL + '/CaseService/CreateCase',
            p360.receivedRequests[0].getEndpoint()
        );
        System.Assert.areEqual(P360_FakeSifServer.CASE_NUMBER, p360.parameter(1).get('CaseNumber'));
        System.Assert.areEqual(P360_FakeSifServer.CASE_NUMBER, outcome.accessRequest.P360_Case_Number__c);
    }

    /**
     * When P360 is temporarily unavailable, the job waits for an automatic retry instead of needing a person.
     *
     * @since 2026-12
     */
    @IsTest
    static void unavailableP360SchedulesAutomaticRetry() {
        // Given P360 answers 503 Service Unavailable when creating a case
        P360_FakeSifServer p360 = P360_FakeSifServer.start().unavailableFor('CaseService/CreateCase');
        Id applicationId = givenSubmittedApplication(false);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then the job is Failed with a next attempt, and no document was sent
        ArchiveOutcome outcome = outcomeFor(applicationId);
        System.Assert.areEqual('Failed', outcome.job.Status__c);
        System.Assert.areEqual('P360_RetryableException', outcome.job.Last_Error_Code__c);
        System.Assert.isNotNull(outcome.job.Next_Attempt_Date__c, 'A retry must be scheduled.');
        System.Assert.areEqual(new List<String>{ 'CaseService/CreateCase' }, p360.operations());
        System.Assert.isNull(outcome.accessRequest.P360_Case_Number__c);
    }

    /**
     * When P360 rejects the request, a person must look at it, and P360's error text is not stored.
     *
     * @since 2026-12
     */
    @IsTest
    static void rejectedRequestGoesToManualReviewWithoutP360Detail() {
        // Given P360 rejects the case with an error that contains personal data
        P360_FakeSifServer.start().rejects('CaseService/CreateCase', 'Invalid contact ' + FAKE_NATIONAL_ID);
        Id applicationId = givenSubmittedApplication(false);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then the job needs manual review and the stored error does not repeat P360's text
        ArchiveOutcome outcome = outcomeFor(applicationId);
        System.Assert.areEqual('Manual Review', outcome.job.Status__c);
        System.Assert.isNull(outcome.job.Next_Attempt_Date__c);
        System.Assert.isFalse(String.valueOf(outcome.job.Last_Error_Message__c).contains(FAKE_NATIONAL_ID));
    }

    /**
     * When the credentials are rejected, retrying cannot help, so the job goes to manual review.
     *
     * @since 2026-12
     */
    @IsTest
    static void rejectedCredentialsGoToManualReview() {
        // Given P360 answers 401 Unauthorized
        P360_FakeSifServer.start().answer('CaseService/CreateCase', 401, '{"Message":"Authorization has been denied"}');
        Id applicationId = givenSubmittedApplication(false);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then the job needs manual review with an authentication error
        ArchiveOutcome outcome = outcomeFor(applicationId);
        System.Assert.areEqual('Manual Review', outcome.job.Status__c);
        System.Assert.areEqual('P360_AuthenticationException', outcome.job.Last_Error_Code__c);
    }

    /**
     * When P360 does not answer in time it may still have created the case, so the job is not retried
     * automatically; a person must check P360 first to avoid a duplicate case.
     *
     * @since 2026-12
     */
    @IsTest
    static void readTimeoutGoesToManualReviewToAvoidDuplicateCase() {
        // Given P360 times out while creating the case
        P360_FakeSifServer.start().timesOutOn('CaseService/CreateCase');
        Id applicationId = givenSubmittedApplication(false);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then the job needs manual review with a timeout error
        ArchiveOutcome outcome = outcomeFor(applicationId);
        System.Assert.areEqual('Manual Review', outcome.job.Status__c);
        System.Assert.areEqual('P360_TimeoutException', outcome.job.Last_Error_Code__c);
        System.Assert.isNull(outcome.job.Next_Attempt_Date__c);
    }

    /**
     * When the tenant is configured for flat bodies, P360 receives the parameter object without the SIF envelope.
     *
     * @since 2026-12
     */
    @IsTest
    static void flatBodyTenantReceivesParameterObjectOnly() {
        // Given the integration is configured to send flat bodies
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        Id applicationId = givenSubmittedApplication(true);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then the job succeeds and neither request has a parameter envelope
        System.Assert.areEqual('Succeeded', outcomeFor(applicationId).job.Status__c);
        for (Integer i = 0; i < p360.receivedRequests.size(); i++) {
            System.Assert.isFalse(p360.body(i).containsKey('parameter'), 'Request ' + i + ' must be flat.');
        }
        System.Assert.areEqual(P360_FakeSifServer.CASE_NUMBER, p360.body(1).get('CaseNumber'));
    }

    /**
     * Configures the real HTTP transport, submits one application as a community user and claims its job.
     * All DML happens here, before `System.Test.startTest()`, so the worker's callouts start in a clean transaction.
     */
    private static Id givenSubmittedApplication(Boolean sendFlatBody) {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        insert as system new P360_Integration_Setting__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Named_Credential_Name__c = NAMED_CREDENTIAL,
            Send_Flat_Body__c = sendFlatBody
        );
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        User applicant = createUserWithPermissionSets(new List<String>{ 'AAREG_CommunityPermission' });
        processingUser = createUserWithPermissionSets(
            new List<String>{
                'AAREG_Arbeidsforhold_Saksbehandling',
                'P360_Archive_Job_Processing',
                'P360_Code_Table_Access',
                'P360_RPC_Callout_Access'
            }
        );

        Id applicationId;
        System.runAs(applicant) {
            applicationId = AAREG_ApplicationController.processApplication(
                new Application__c(Account__c = account.Id, IsConfirmationEmailSent__c = true),
                new List<ApplicationBasisCode__c>(),
                new List<RelatedContact__c>(),
                EncodingUtil.base64Encode(Blob.valueOf('synthetic attachment')),
                'vedlegg.pdf'
            );
        }
        System.runAs(processingUser) {
            claimedJobIds = new Set<Id>(P360_ArchiveJobClaimService.claimNextBatch(10));
        }
        System.Assert.areEqual(1, claimedJobIds.size(), 'Submission must queue exactly one archive job.');
        return applicationId;
    }

    private static User processingUser;
    private static Set<Id> claimedJobIds;

    /** Runs the archive worker as the platform would: as an enqueued Queueable for the processing user. */
    private static void archiveQueuedJobs() {
        System.Test.startTest();
        System.runAs(processingUser) {
            System.enqueueJob(new P360_ArchiveJobWorker(claimedJobIds));
        }
        System.Test.stopTest();
    }

    private static ArchiveOutcome outcomeFor(Id applicationId) {
        ArchiveOutcome outcome = new ArchiveOutcome();
        outcome.job = [
            SELECT Status__c, Last_Error_Code__c, Last_Error_Message__c, Next_Attempt_Date__c, Access_Request__c
            FROM P360_Archive_Job__c
            WHERE Application__c = :applicationId AND Archive_Event_Type__c = 'ApplicationDocument'
            WITH SYSTEM_MODE
        ];
        outcome.accessRequest = [
            SELECT P360_Case_Number__c
            FROM Access_Request__c
            WHERE Id = :outcome.job.Access_Request__c
            WITH SYSTEM_MODE
        ];
        return outcome;
    }

    private static User createUserWithPermissionSets(List<String> permissionSetNames) {
        User userRecord;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            userRecord = P360_TestDataFactory.createMinimumAccessUser();
            for (String permissionSetName : permissionSetNames) {
                AAREG_TestDataFactory.assignPermissionSet(userRecord.Id, permissionSetName);
            }
        }
        return userRecord;
    }

    /** What the case handler can see after archiving. */
    private class ArchiveOutcome {
        P360_Archive_Job__c job;
        Access_Request__c accessRequest;
    }

    /** Reads as `P360_FakeSifServer.start()` so the P360 behaviour is the first line of each scenario. */
    private class P360_FakeSifServerFactory {
        P360_FakeSifServer start() {
            return P360_FakeSifServer.start();
        }
    }
}
