/**
 * Verifies the customer PDF page, which shows the same letters that are archived in P360.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 */
@IsTest
private class AAREG_LetterPdfControllerTest {
    private static final String DECISION_TITLE = 'Vedtak om tilgang til Arbeidsgiver- og arbeidstakerregisteret';
    private static final String ARCHIVE_NOTE = 'for oversendelse til arkivet';
    private static final String TERMINATION_TITLE = 'Avslutning av avtale om tilgang til Arbeidsgiver- og arbeidstakerregisteret';

    static {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
    }

    @IsTest
    static void decisionPageShowsTheArchivedLetterWithALinkedLogo() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        Application_Decision__c decision = new Application_Decision__c(
            Application__c = application.Id,
            Process_status__c = 'Completed',
            Decision_date__c = Date.newInstance(2026, 2, 10),
            Decision_description__c = 'Tilgang er innvilget.'
        );
        insert as system decision;

        System.Test.startTest();
        String html = openPage(AAREG_LetterDocuments.Kind.DECISION, decision.Id);
        System.Test.stopTest();

        System.Assert.isTrue(html.contains('<h1>' + DECISION_TITLE + '</h1>'), 'The page shows the decision letter.');
        System.Assert.isTrue(html.contains('<th scope="row">Dato</th><td>10.02.2026</td>'));
        System.Assert.isTrue(
            html.contains('<img class="logo" alt="Nav" src="/resource/'),
            'The PDF renderer cannot show embedded images, so the page links the logo resource.'
        );
        System.Assert.isFalse(html.contains('data:image'), 'The page does not embed the logo.');
    }

    /**
     * Verifies that a customer-only decision title override does not change the P360 letter.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void customerDecisionTitleOverrideIsScopedToCustomerCopy() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'CustomerDecisionTitle',
                Letter_Kind__c = 'DECISION',
                Channel__c = AAREG_LetterLayout.CHANNEL_CUSTOMER,
                Element_Key__c = 'decision.title',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Kundetilpasset vedtakstittel'
            )
        };
        Application__c application = givenApplication();
        Application_Decision__c decision = new Application_Decision__c(
            Application__c = application.Id,
            Process_status__c = 'Completed',
            Decision_date__c = Date.newInstance(2026, 2, 10),
            Decision_description__c = 'Tilgang er innvilget.'
        );
        insert as system decision;

        String customerHtml = openPage(AAREG_LetterDocuments.Kind.DECISION, decision.Id);
        String p360Html = AAREG_LetterDocuments.build(AAREG_LetterDocuments.Kind.DECISION, decision.Id)
            .document.render();

        System.Assert.isTrue(customerHtml.contains('<h1>Kundetilpasset vedtakstittel</h1>'));
        System.Assert.isTrue(p360Html.contains('<h1>' + DECISION_TITLE + '</h1>'));
    }

    /**
     * Allows a caseworker to prepare a decision letter before completing the decision.
     * @since 2026-12
     */
    @IsTest
    static void caseworkerCanPrepareAnUnfinishedDecisionLetter() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        User caseworker = P360_TestDataFactory.createMinimumAccessUser();
        AAREG_TestDataFactory.assignPermissionSet(caseworker.Id, 'AAREG_Arbeidsforhold_Saksbehandling');
        System.runAs(caseworker) {
            Application_Decision__c decision = new Application_Decision__c(Application__c = givenApplication().Id);
            insert as system decision;

            String html = openPage(AAREG_LetterDocuments.Kind.DECISION, decision.Id);
            System.Assert.isTrue(html.contains('<h1>' + DECISION_TITLE + '</h1>'));
        }
    }

    /**
     * Hides unfinished decisions even from a record owner without caseworker rights.
     * @since 2026-12
     */
    @IsTest
    static void unfinishedDecisionIsHiddenFromAReaderWithoutCaseworkerRights() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        AAREG_TestDataFactory.assignPermissionSet(minimumAccessUser.Id, 'AAREG_Admin_Viewer');
        System.runAs(minimumAccessUser) {
            Application_Decision__c decision = new Application_Decision__c(Application__c = givenApplication().Id);
            insert as system decision;

            System.Assert.isTrue(AAREG_LetterPdfController.canRead(decision.Id), 'The reader can see the record.');
            String html = openPage(AAREG_LetterDocuments.Kind.DECISION, decision.Id);
            System.Assert.isTrue(html.contains(AAREG_LetterPdfController.UNAVAILABLE_MESSAGE));

            decision.Process_status__c = 'Completed';
            update as system decision;
            html = openPage(AAREG_LetterDocuments.Kind.DECISION, decision.Id);
            System.Assert.isTrue(html.contains('<h1>' + DECISION_TITLE + '</h1>'));
        }
    }

    /**
     * Hides the termination letter while the agreement is active.
     * @since 2026-12
     */
    @IsTest
    static void activeAgreementHasNoTerminationLetter() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Agreement__c agreement = new Agreement__c(Application__c = givenApplication().Id, Status__c = 'Active');
        insert as system agreement;

        String html = openPage(AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION, agreement.Id);
        System.Assert.isTrue(html.contains(AAREG_LetterPdfController.UNAVAILABLE_MESSAGE));
        System.Assert.isNull(
            AAREG_CustomerLetterCopyService.saveCopy(AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION, agreement.Id),
            'No termination file is stored for an active agreement.'
        );
    }

    @IsTest
    static void terminatedAgreementPageShowsTheTerminationLetter() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        Agreement__c agreement = new Agreement__c(
            Application__c = application.Id,
            Status__c = 'Deactivated',
            AA_ConfirmedAgreementCancellationDate__c = Date.newInstance(2026, 3, 1)
        );
        insert as system agreement;

        System.Test.startTest();
        String html = openPage(AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION, agreement.Id);
        System.Test.stopTest();

        System.Assert.isTrue(html.contains('<h1>' + TERMINATION_TITLE + '</h1>'));
        System.Assert.isTrue(html.contains('<th scope="row">Dato</th><td>01.03.2026</td>'));
    }

    @IsTest
    static void customerLettersLeaveOutTheArchiveNoteThatP360Keeps() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        Agreement__c agreement = new Agreement__c(
            Application__c = application.Id,
            Status__c = 'Deactivated',
            AA_ConfirmedAgreementCancellationDate__c = Date.newInstance(2026, 3, 1)
        );
        insert as system agreement;

        System.Test.startTest();
        String applicationPage = openPage(AAREG_LetterDocuments.Kind.APPLICATION, application.Id);
        String terminationPage = openPage(AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION, agreement.Id);
        String archivedApplication = AAREG_LetterDocuments.build(AAREG_LetterDocuments.Kind.APPLICATION, application.Id)
            .document.render();
        String archivedTermination = AAREG_LetterDocuments.build(
                AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION,
                agreement.Id
            )
            .document.render();
        System.Test.stopTest();

        System.Assert.isFalse(applicationPage.contains(ARCHIVE_NOTE), 'The customer application has no archive note.');
        System.Assert.isFalse(terminationPage.contains(ARCHIVE_NOTE), 'The customer termination has no archive note.');
        System.Assert.isTrue(archivedApplication.contains(ARCHIVE_NOTE), 'P360 keeps the note on the application.');
        System.Assert.isTrue(archivedTermination.contains(ARCHIVE_NOTE), 'P360 keeps the note on the termination.');
    }

    /**
     * The customer PDF page renders the captured application content after its source record changes.
     *
     * @since 2026-12
     */
    @IsTest
    static void applicationSnapshotPageShowsSubmittedContentAfterSourceChanges() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        application.MailingAddress__c = 'Submitted Street 10';
        application.ApplicationSubmittedDate__c = Date.newInstance(2026, 12, 4);
        update as system application;
        Id snapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
        update as system new Application__c(
            Id = application.Id,
            MailingAddress__c = 'Updated Street 20',
            ApplicationSubmittedDate__c = Date.newInstance(2026, 12, 5)
        );

        System.Test.startTest();
        String html = openPage(AAREG_LetterDocuments.Kind.APPLICATION, application.Id, snapshotId);
        System.Test.stopTest();

        System.Assert.isTrue(html.contains('Submitted Street 10'));
        System.Assert.isFalse(html.contains('Updated Street 20'));
        System.Assert.isFalse(html.contains(ARCHIVE_NOTE));
        System.Assert.areEqual(
            String.valueOf(snapshotId),
            AAREG_LetterPdfController.page(AAREG_LetterDocuments.Kind.APPLICATION, application.Id, snapshotId)
                .getParameters()
                .get('snapshotId')
        );
    }

    @IsTest
    static void userWithoutAccessToTheRecordSeesOnlyANeutralMessage() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        Application__c application = givenApplication();

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            String html = openPage(AAREG_LetterDocuments.Kind.APPLICATION, application.Id);
            System.Test.stopTest();

            System.Assert.isTrue(html.contains('<h1>' + AAREG_LetterPdfController.UNAVAILABLE_MESSAGE + '</h1>'));
            System.Assert.isFalse(html.contains(application.AccountName__c), 'No record data is shown.');
        }
    }

    /**
     * Keeps the internal snapshot unavailable through the PDF page to users without application access.
     *
     * @since 2026-12
     */
    @IsTest
    static void userWithoutAccessToTheRecordCannotRenderSnapshot() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        Application__c application = givenApplication();
        Id snapshotId = AAREG_SubmissionSnapshotService.create(application.Id);

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            String html = openPage(AAREG_LetterDocuments.Kind.APPLICATION, application.Id, snapshotId);
            System.Test.stopTest();

            System.Assert.isTrue(html.contains('<h1>' + AAREG_LetterPdfController.UNAVAILABLE_MESSAGE + '</h1>'));
            System.Assert.isFalse(html.contains(application.AccountName__c), 'No record data is shown.');
        }
    }

    @IsTest
    static void recordOfAnotherKindShowsOnlyANeutralMessage() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();

        System.Test.startTest();
        String html = openPage(AAREG_LetterDocuments.Kind.DECISION, application.Id);
        System.Test.stopTest();

        System.Assert.isTrue(html.contains('<h1>' + AAREG_LetterPdfController.UNAVAILABLE_MESSAGE + '</h1>'));
    }

    @IsTest
    static void unknownLetterTypeShowsOnlyANeutralMessage() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        PageReference letterPage = Page.AAREG_LetterPDF;
        letterPage.getParameters().put('type', 'unknown');
        letterPage.getParameters().put('id', application.Id);
        System.Test.setCurrentPage(letterPage);

        System.Test.startTest();
        String html = new AAREG_LetterPdfController().html;
        System.Test.stopTest();

        System.Assert.isTrue(html.contains('<h1>' + AAREG_LetterPdfController.UNAVAILABLE_MESSAGE + '</h1>'));
    }

    @IsTest
    static void whileCustomerCopiesAreOffThePageShowsOnlyANeutralMessage() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(false);
        Application__c application = givenApplication();

        System.Test.startTest();
        String html = openPage(AAREG_LetterDocuments.Kind.APPLICATION, application.Id);
        System.Test.stopTest();

        System.Assert.isTrue(html.contains('<h1>' + AAREG_LetterPdfController.UNAVAILABLE_MESSAGE + '</h1>'));
    }

    private static Application__c givenApplication() {
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        application.AccountName__c = account.Name;
        insert as system application;
        return application;
    }

    private static String openPage(AAREG_LetterDocuments.Kind letterKind, Id recordId) {
        System.Test.setCurrentPage(AAREG_LetterPdfController.page(letterKind, recordId));
        return new AAREG_LetterPdfController().html;
    }

    private static String openPage(AAREG_LetterDocuments.Kind letterKind, Id recordId, Id snapshotId) {
        System.Test.setCurrentPage(AAREG_LetterPdfController.page(letterKind, recordId, snapshotId));
        return new AAREG_LetterPdfController().html;
    }
}
