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
    /**
     * These tests cover archiving after the P360 migration, so the migration is marked as completed.
     */
    @TestSetup
    static void markMigrationCompleted() {
        P360_TestDataFactory.setMigrationCompleted(true);
    }

    private static final String NAMED_CREDENTIAL = 'P360AaregIntegrationTest';
    private static final String FAKE_NATIONAL_ID = '01017012345';
    private static final String CASEWORKER_NAV_IDENT = 'X999001';

    static {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
    }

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
     * The archive worker uses the application letter captured at submission, not later record values.
     *
     * @since 2026-12
     */
    @IsTest
    static void applicationArchiveUsesSubmittedSnapshotAfterSourceChanges() {
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        configureP360Transport(false);
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        Id applicationId = submitAsApplicant(
            new Application__c(
                Account__c = account.Id,
                AccountName__c = account.Name,
                MailingAddress__c = 'Submitted Street 10',
                OrganizationNumber__c = account.INT_OrganizationNumber__c,
                IsConfirmationEmailSent__c = true
            ),
            'submission.pdf'
        );
        update as system new Application__c(Id = applicationId, MailingAddress__c = 'Updated Street 20');
        claimQueuedJobs(1);
        archiveQueuedJobs();

        Map<String, Object> document = p360.parameter(1);
        Map<String, Object> generatedFile = (Map<String, Object>) ((List<Object>) document.get('Files'))[0];
        String html = EncodingUtil.base64Decode(String.valueOf(generatedFile.get('Base64Data'))).toString();
        System.Assert.isTrue(html.contains('Submitted Street 10'));
        System.Assert.isFalse(html.contains('Updated Street 20'));
        System.Assert.areEqual('Succeeded', outcomeFor(applicationId).job.Status__c);
    }

    /**
     * The rest of the case after the first filing: the applicant is asked for more information and resubmits with a
     * new attachment, the caseworker releases the decision, creates the agreement and later ends it. Each step is filed
     * as its own
     * readable HTML document in the application's existing P360 case, and P360 is never asked for a second case.
     *
     * @since 2026-12
     */
    @IsTest
    static void resubmissionDecisionAgreementAndTerminationAreFiledInTheApplicationsP360Case() {
        // Given the first submission, with one attachment, is already filed in a P360 case
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        Id applicationId = givenApplicationFiledInP360Case();
        // And the caseworker asked for more information, and the applicant resubmitted with a new attachment
        applicantResubmitsAfterRequestForMoreInformation(applicationId, 'tilleggsinformasjon.pdf');
        // And the caseworker took the case, released the decision and created the agreement
        caseworkerTakesCase(applicationId);
        caseworkerReleasesDecision(applicationId);
        Id agreementId = caseworkerCreatesAgreement(applicationId);
        // And the agreement was later ended
        caseworkerEndsAgreement(agreementId);
        claimQueuedJobs(5);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then every job succeeds, the caseworker becomes responsible for the case, and P360 received four
        // documents and no new case
        for (P360_Archive_Job__c job : claimedJobs()) {
            System.Assert.areEqual(
                'Succeeded',
                job.Status__c,
                job.Archive_Event_Type__c + ' failed: ' + job.Last_Error_Message__c
            );
        }
        List<String> operations = p360.operations();
        operations.sort();
        System.Assert.areEqual(
            new List<String>{
                'CaseService/UpdateCase',
                'DocumentService/CreateDocument',
                'DocumentService/CreateDocument',
                'DocumentService/CreateDocument',
                'DocumentService/CreateDocument'
            },
            operations,
            'The resubmission, decision, agreement and its termination must be filed in the existing case.'
        );

        // And each document is filed in the application's case with the right direction
        Map<String, Map<String, Object>> documents = documentsByKind(p360);
        System.Assert.areEqual(new Set<String>{ 'Søknad', 'Vedtak', 'Avtale', 'Avslutning' }, documents.keySet());
        assertFiledInCase(documents.get('Søknad'), 'Dokument inn');
        assertFiledInCase(documents.get('Vedtak'), 'Dokument ut');
        assertFiledInCase(documents.get('Avtale'), 'Dokument ut');
        assertFiledInCase(documents.get('Avslutning'), 'Dokument ut');

        // And the resubmission is a complete new document set: the application and both attachments
        List<Object> applicationFiles = (List<Object>) documents.get('Søknad').get('Files');
        System.Assert.areEqual(3, applicationFiles.size(), 'Application document, first and new attachment.');
        for (Integer i = 1; i < applicationFiles.size(); i++) {
            System.Assert.areEqual('pdf', ((Map<String, Object>) applicationFiles[i]).get('Format'));
        }

        // And the applicant and the caseworker both see the application as in progress
        Application__c application = [
            SELECT Status__c, Casehandler_Status__c
            FROM Application__c
            WHERE Id = :applicationId
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual('In Progress', application.Status__c);
        System.Assert.areEqual('In Progress', application.Casehandler_Status__c);
    }

    /**
     * When a caseworker is assigned to an application whose case is in P360, the caseworker becomes the case's
     * responsible person ("Ansvarlig person"), identified by NAV ident. No document is filed.
     *
     * @since 2026-12
     */
    @IsTest
    static void assignedCaseworkerBecomesResponsiblePersonOnTheP360Case() {
        // Given the application is filed in a P360 case
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        Id applicationId = givenApplicationFiledInP360Case();
        // And a caseworker is assigned to it
        caseworkerIsAssigned(applicationId, caseworker().Id);
        claimQueuedJobs(1);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then P360 is asked to make the caseworker responsible for the existing case
        System.Assert.areEqual(
            'Succeeded',
            claimedJobs()[0].Status__c,
            'Job failed: ' + claimedJobs()[0].Last_Error_Message__c
        );
        System.Assert.areEqual(new List<String>{ 'CaseService/UpdateCase' }, p360.operations());
        System.Assert.areEqual(
            new Map<String, Object>{
                'CaseNumber' => P360_FakeSifServer.CASE_NUMBER,
                'ResponsiblePersonIdNumber' => CASEWORKER_NAV_IDENT
            },
            p360.parameter(0)
        );
    }

    /**
     * When the caseworker is removed from the application, the case's responsible person is removed in P360.
     *
     * @since 2026-12
     */
    @IsTest
    static void removedCaseworkerIsRemovedAsResponsiblePerson() {
        // Given the application is filed in a P360 case, and its caseworker is already responsible for the case
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        Id applicationId = givenApplicationFiledInP360Case();
        caseworkerIsAssigned(applicationId, caseworker().Id);
        update as system new P360_Archive_Job__c(
            Id = [
                SELECT Id
                FROM P360_Archive_Job__c
                WHERE Archive_Event_Type__c = 'CaseResponsiblePerson'
                WITH SYSTEM_MODE
            ]
            .Id,
            Status__c = 'Succeeded'
        );
        // And the caseworker is then removed
        caseworkerIsAssigned(applicationId, null);
        claimQueuedJobs(1);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then P360 is asked to remove the responsible person
        System.Assert.areEqual(
            'Succeeded',
            claimedJobs()[0].Status__c,
            'Job failed: ' + claimedJobs()[0].Last_Error_Message__c
        );
        System.Assert.areEqual(
            new Map<String, Object>{
                'CaseNumber' => P360_FakeSifServer.CASE_NUMBER,
                'RemoveResponsiblePerson' => true
            },
            p360.parameter(0)
        );
    }

    /**
     * A caseworker who is not a P360 user is skipped: the case update is sent again without the responsible person,
     * the job succeeds instead of waiting for manual review, and the P360 response text is never stored.
     *
     * @since 2026-12
     */
    @IsTest
    static void caseworkerUnknownInP360IsSkipped() {
        // Given P360 does not know the caseworker
        P360_FakeSifServer p360 = P360_FakeSifServer.start()
            .rejectsResponsiblePerson(
                'CaseService/UpdateCase',
                'Problem setting responsible person. No contact found with ExternalId: ' + CASEWORKER_NAV_IDENT
            );
        Id applicationId = givenApplicationFiledInP360Case();
        caseworkerIsAssigned(applicationId, caseworker().Id);
        claimQueuedJobs(1);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then the case is updated again without the responsible person, and the job succeeds
        P360_Archive_Job__c job = claimedJobs()[0];
        System.Assert.areEqual('Succeeded', job.Status__c);
        System.Assert.isNull(job.Last_Error_Message__c);
        System.Assert.areEqual(
            new List<String>{ 'CaseService/UpdateCase', 'CaseService/UpdateCase' },
            p360.operations()
        );
        System.Assert.areEqual(CASEWORKER_NAV_IDENT, p360.parameter(0).get('ResponsiblePersonIdNumber'));
        System.Assert.isFalse(p360.parameter(1).containsKey('ResponsiblePersonIdNumber'));
    }

    /**
     * An application that already has a caseworker when its case is created gets the caseworker as responsible
     * person on the new case.
     *
     * @since 2026-12
     */
    @IsTest
    static void newCaseGetsTheAssignedCaseworkerAsResponsiblePerson() {
        // Given a submitted application that has not been filed yet, and the caseworker who already took it
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        configureP360Transport(false);
        Id applicationId = submitNewApplication();
        update as system new Application__c(Id = applicationId, CasehandlerOwner__c = caseworker().Id);
        claimQueuedJobs(2);

        // When the archive worker runs
        archiveQueuedJobs();

        // Then the new case names the caseworker as responsible person
        Integer createCase = p360.operations().indexOf('CaseService/CreateCase');
        System.Assert.areNotEqual(-1, createCase, 'Expected a new case.');
        System.Assert.areEqual(CASEWORKER_NAV_IDENT, p360.parameter(createCase).get('ResponsiblePersonIdNumber'));
    }

    /**
     * A decision released before the application has reached P360 must not create its own case. It waits for an
     * automatic retry, and the application creates the case in the meantime.
     *
     * @since 2026-12
     */
    @IsTest
    static void decisionReleasedBeforeApplicationIsFiledWaitsForTheCase() {
        // Given a submitted application that has not been filed, and a decision that is already released
        P360_FakeSifServer p360 = P360_FakeSifServer.start();
        configureP360Transport(false);
        Id applicationId = submitNewApplication();
        caseworkerTakesCase(applicationId);
        caseworkerReleasesDecision(applicationId);
        claimQueuedJobs(2);

        // When the archive worker runs both jobs in the same batch
        archiveQueuedJobs();

        // Then the application creates the case, and the decision waits for a retry without calling P360
        Map<String, P360_Archive_Job__c> jobs = new Map<String, P360_Archive_Job__c>();
        for (P360_Archive_Job__c job : claimedJobs()) {
            jobs.put(job.Archive_Event_Type__c, job);
        }
        System.Assert.areEqual('Succeeded', jobs.get('ApplicationDocument').Status__c);
        P360_Archive_Job__c decisionJob = jobs.get('DecisionDocument');
        System.Assert.areEqual('Failed', decisionJob.Status__c);
        System.Assert.areEqual('P360_RetryableException', decisionJob.Last_Error_Code__c);
        System.Assert.isNotNull(decisionJob.Next_Attempt_Date__c, 'The decision must be retried automatically.');
        System.Assert.areEqual(
            new List<String>{ 'CaseService/CreateCase', 'DocumentService/CreateDocument' },
            p360.operations()
        );
        System.Assert.areEqual(
            P360_FakeSifServer.CASE_NUMBER,
            outcomeFor(applicationId).accessRequest.P360_Case_Number__c
        );
    }

    /**
     * Configures the real HTTP transport, submits one application as a community user and claims its job.
     * All DML happens here, before `System.Test.startTest()`, so the worker's callouts start in a clean transaction.
     */
    private static Id givenSubmittedApplication(Boolean sendFlatBody) {
        configureP360Transport(sendFlatBody);
        Id applicationId = submitNewApplication();
        claimQueuedJobs(1);
        return applicationId;
    }

    /**
     * Submits an application and records the outcome of its first filing, which
     * `submittedApplicationIsFiledInNewP360Case` covers: the job succeeded and the case number is saved.
     */
    private static Id givenApplicationFiledInP360Case() {
        configureP360Transport(false);
        Id applicationId = submitNewApplication();
        P360_Archive_Job__c firstJob = [
            SELECT Id, Access_Request__c
            FROM P360_Archive_Job__c
            WHERE Application__c = :applicationId
            WITH SYSTEM_MODE
        ];
        update as system new P360_Archive_Job__c(Id = firstJob.Id, Status__c = 'Succeeded');
        update as system new Access_Request__c(
            Id = firstJob.Access_Request__c,
            P360_Case_Number__c = P360_FakeSifServer.CASE_NUMBER
        );
        return applicationId;
    }

    private static void configureP360Transport(Boolean sendFlatBody) {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        upsert as system new P360_Integration_Setting__c(
            Id = P360_Integration_Setting__c.getOrgDefaults().Id,
            SetupOwnerId = UserInfo.getOrganizationId(),
            Named_Credential_Name__c = NAMED_CREDENTIAL,
            Send_Flat_Body__c = sendFlatBody
        );
        applicant = createUserWithPermissionSets(new List<String>{ 'AAREG_CommunityPermission' });
        processingUser = createUserWithPermissionSets(
            new List<String>{
                'AAREG_Arbeidsforhold_Saksbehandling',
                'P360_Archive_Job_Processing',
                'P360_Code_Table_Access',
                'P360_RPC_Callout_Access'
            }
        );
    }

    private static Id submitNewApplication() {
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        return submitAsApplicant(
            new Application__c(
                Account__c = account.Id,
                AccountName__c = account.Name,
                OrganizationNumber__c = account.INT_OrganizationNumber__c,
                IsConfirmationEmailSent__c = true
            ),
            'vedlegg.pdf'
        );
    }

    /** The caseworker handling the case asks for more information, and is notified when the applicant answers. */
    private static void applicantResubmitsAfterRequestForMoreInformation(Id applicationId, String newAttachment) {
        update as system new Application__c(
            Id = applicationId,
            Status__c = ADDITIONAL_INFORMATION,
            CasehandlerOwner__c = caseworker().Id
        );
        submitAsApplicant(new Application__c(Id = applicationId, Status__c = ADDITIONAL_INFORMATION), newAttachment);
    }

    private static Id submitAsApplicant(Application__c application, String attachmentName) {
        Id applicationId;
        System.runAs(applicant) {
            applicationId = AAREG_ApplicationController.processApplication(
                application,
                new List<ApplicationBasisCode__c>(),
                new List<RelatedContact__c>(),
                EncodingUtil.base64Encode(Blob.valueOf('synthetic attachment ' + attachmentName)),
                attachmentName
            );
        }
        return applicationId;
    }

    private static void caseworkerIsAssigned(Id applicationId, Id caseworkerId) {
        update as system new Application__c(Id = applicationId, CasehandlerOwner__c = caseworkerId);
    }

    /** Applications are private, so the caseworker owns the case before deciding on it. */
    private static void caseworkerTakesCase(Id applicationId) {
        update as system new Application__c(Id = applicationId, OwnerId = caseworker().Id);
    }

    private static User caseworker() {
        if (caseworker == null) {
            caseworker = createUserWithPermissionSets(
                new List<String>{
                    'AAREG_Arbeidsforhold_Saksbehandling',
                    'P360_Archive_Release',
                    'P360_Archive_Job_Processing'
                }
            );
            update as system new User(Id = caseworker.Id, CRM_NAV_Ident__c = CASEWORKER_NAV_IDENT);
        }
        return caseworker;
    }

    private static void caseworkerReleasesDecision(Id applicationId) {
        System.runAs(caseworker) {
            Application_Decision__c decision = new Application_Decision__c(
                Application__c = applicationId,
                Decision_date__c = System.today(),
                Decision_description__c = 'Tilgang er innvilget.'
            );
            insert decision;
            update new Application_Decision__c(Id = decision.Id, Ready_For_P360_Archive__c = true);
        }
    }

    private static Id caseworkerCreatesAgreement(Id applicationId) {
        Id accessRequestId = [SELECT Access_Request__c FROM Application__c WHERE Id = :applicationId WITH SYSTEM_MODE]
        .Access_Request__c;
        Agreement__c agreement = new Agreement__c(
            Application__c = applicationId,
            Access_Request__c = accessRequestId,
            Status__c = 'Active'
        );
        System.runAs(caseworker) {
            insert agreement;
        }
        return agreement.Id;
    }

    private static void caseworkerEndsAgreement(Id agreementId) {
        System.runAs(caseworker) {
            update new Agreement__c(
                Id = agreementId,
                Status__c = 'Deactivated',
                AA_ConfirmedAgreementCancellationDate__c = System.today()
            );
        }
    }

    private static void claimQueuedJobs(Integer expectedJobs) {
        System.runAs(processingUser) {
            claimedJobIds = new Set<Id>(P360_ArchiveJobClaimService.claimNextBatch(10));
        }
        System.Assert.areEqual(expectedJobs, claimedJobIds.size(), 'Unexpected number of queued archive jobs.');
    }

    private static List<P360_Archive_Job__c> claimedJobs() {
        return [
            SELECT Archive_Event_Type__c, Status__c, Last_Error_Code__c, Last_Error_Message__c, Next_Attempt_Date__c
            FROM P360_Archive_Job__c
            WHERE Id IN :claimedJobIds
            WITH SYSTEM_MODE
        ];
    }

    /** Groups the CreateDocument parameters by the first word of their title: Søknad, Vedtak, Avtale or Avslutning. */
    private static Map<String, Map<String, Object>> documentsByKind(P360_FakeSifServer p360) {
        Map<String, Map<String, Object>> documents = new Map<String, Map<String, Object>>();
        List<String> operations = p360.operations();
        for (Integer i = 0; i < p360.receivedRequests.size(); i++) {
            if (operations[i] != 'DocumentService/CreateDocument') {
                continue;
            }
            Map<String, Object> document = p360.parameter(i);
            documents.put(String.valueOf(document.get('Title')).substringBefore(' '), document);
        }
        return documents;
    }

    /**
     * Asserts that the document is filed in the application's case and that its first file is a complete,
     * readable HTML document, which P360 keeps as the production format (P) and converts to its archive format.
     */
    private static void assertFiledInCase(Map<String, Object> document, String expectedCategory) {
        String kind = String.valueOf(document.get('Title'));
        System.Assert.areEqual(P360_FakeSifServer.CASE_NUMBER, document.get('CaseNumber'), kind);
        System.Assert.areEqual(expectedCategory, document.get('Category'), kind);
        List<Object> contacts = (List<Object>) document.get('UnregisteredContacts');
        System.Assert.areEqual(1, contacts?.size(), kind + ' must name the applicant as its external party.');
        Map<String, Object> applicantContact = (Map<String, Object>) contacts[0];
        System.Assert.areEqual(
            expectedCategory == 'Dokument inn' ? 'Avsender' : 'Mottaker',
            applicantContact.get('Role'),
            kind
        );
        System.Assert.isNotNull(applicantContact.get('ContactName'), kind + ' must name the organisation.');
        System.Assert.isNotNull(applicantContact.get('ReferenceNumber'), kind + ' must carry the organisation number.');
        Map<String, Object> generatedFile = (Map<String, Object>) ((List<Object>) document.get('Files'))[0];
        System.Assert.areEqual('html', generatedFile.get('Format'), kind);
        System.Assert.areEqual('P', generatedFile.get('VersionFormat'), kind);
        String html = EncodingUtil.base64Decode(String.valueOf(generatedFile.get('Base64Data'))).toString();
        System.Assert.isTrue(html.startsWith('<!DOCTYPE html>'), kind + ' must be a complete HTML document.');
        System.Assert.isTrue(html.contains('<meta charset="utf-8">'), kind + ' must declare UTF-8.');
        System.Assert.isTrue(html.contains('arbeidstakerregisteret'), kind + ' must name the register.');
        System.Assert.isTrue(html.endsWith('</html>'), kind + ' must be closed.');
    }

    private static final String ADDITIONAL_INFORMATION = 'Additional Information Required';
    private static User applicant;
    private static User caseworker;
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
