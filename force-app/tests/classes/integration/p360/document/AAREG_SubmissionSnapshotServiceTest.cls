/**
 * Verifies immutable, internal snapshots of submitted application letters.
 *
 * @author Team Arbeidsforhold
 * @since 2026-12
 * @group P360 Document
 */
@IsTest
private class AAREG_SubmissionSnapshotServiceTest {
    /**
     * Keeps the submitted letter content and metadata after its source application changes.
     *
     * @since 2026-12
     */
    @IsTest
    static void snapshotIsImmutableAndInternalToApplication() {
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        application.MailingAddress__c = 'Submitted Street 10';
        application.ApplicationSubmittedDate__c = Date.newInstance(2026, 12, 4);
        insert as system application;

        Id snapshotVersionId = AAREG_SubmissionSnapshotService.create(application.Id);
        update as system new Application__c(
            Id = application.Id,
            MailingAddress__c = 'Updated Street 20',
            ApplicationSubmittedDate__c = Date.newInstance(2026, 12, 5)
        );

        AAREG_SubmissionSnapshotService.Snapshot snapshot = AAREG_SubmissionSnapshotService.read(
            application.Id,
            snapshotVersionId
        );
        ContentVersion savedVersion = [
            SELECT ApplicationSubmissionSnapshot__c, ContentDocumentId
            FROM ContentVersion
            WHERE Id = :snapshotVersionId
            WITH SYSTEM_MODE
        ];
        ContentDocumentLink applicationLink = [
            SELECT Visibility, ShareType
            FROM ContentDocumentLink
            WHERE ContentDocumentId = :savedVersion.ContentDocumentId AND LinkedEntityId = :application.Id
            WITH SYSTEM_MODE
        ];

        System.Assert.isTrue(snapshot.archiveHtml.contains('Submitted Street 10'));
        System.Assert.isFalse(snapshot.archiveHtml.contains('Updated Street 20'));
        System.Assert.isTrue(snapshot.customerHtml.contains('Submitted Street 10'));
        System.Assert.areEqual(Date.newInstance(2026, 12, 4), snapshot.documentDate);
        System.Assert.isTrue(savedVersion.ApplicationSubmissionSnapshot__c);
        System.Assert.areEqual('InternalUsers', applicationLink.Visibility);
        System.Assert.areEqual('V', applicationLink.ShareType);
        System.Assert.isTrue(
            new AAREG_LetterSourceReader().currentAttachments(application.Id).isEmpty(),
            'The internal snapshot is not a customer-uploaded attachment for P360.'
        );
    }

    /**
     * Lets the archive worker read a snapshot without granting it access to the application record.
     *
     * @since 2026-12
     */
    @IsTest
    static void archiveWorkerCanReadSnapshotWithoutApplicationAccess() {
        Application__c application = createApplication();
        Id snapshotVersionId = AAREG_SubmissionSnapshotService.create(application.Id);
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.Test.startTest();
        System.runAs(minimumAccessUser) {
            System.Assert.isFalse(AAREG_LetterPdfController.canRead(application.Id));
            AAREG_SubmissionSnapshotService.Snapshot snapshot = AAREG_SubmissionSnapshotService.read(
                application.Id,
                snapshotVersionId
            );
            System.Assert.isFalse(String.isBlank(snapshot.archiveHtml));
        }
        System.Test.stopTest();
    }

    /**
     * Rejects a malformed snapshot through the service contract.
     *
     * @since 2026-12
     */
    @IsTest
    static void malformedSnapshotProducesContractException() {
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        insert as system application;

        ContentVersion version = new ContentVersion(
            Title = 'Malformed submission snapshot',
            PathOnClient = 'ApplicationSubmissionSnapshot.json',
            VersionData = Blob.valueOf('{'),
            ApplicationSubmissionSnapshot__c = true
        );
        insert as system version;
        ContentVersion savedVersion = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :version.Id
            WITH SYSTEM_MODE
        ];
        insert as system new ContentDocumentLink(
            ContentDocumentId = savedVersion.ContentDocumentId,
            LinkedEntityId = application.Id,
            ShareType = 'V',
            Visibility = 'InternalUsers'
        );

        try {
            AAREG_SubmissionSnapshotService.read(application.Id, version.Id);
            System.Assert.fail('Malformed snapshot content must not escape the service contract.');
        } catch (P360_ContractException error) {
            System.Assert.isTrue(error.getMessage().contains('snapshot is invalid'));
        }
    }

    /**
     * Does not store a snapshot while both asynchronous consumers are switched off.
     *
     * @since 2026-12
     */
    @IsTest
    static void snapshotIsNotCreatedWhenBothConsumersAreDisabled() {
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(false);
        Application__c application = createApplication();

        Id snapshotVersionId = AAREG_SubmissionSnapshotService.createForSubmission(application.Id);

        System.Assert.isNull(snapshotVersionId);
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM ContentVersion WHERE ApplicationSubmissionSnapshot__c = TRUE WITH SYSTEM_MODE]
        );
    }

    /**
     * Stores a snapshot when either P360 archiving or customer copies are enabled.
     *
     * @since 2026-12
     */
    @IsTest
    static void snapshotIsCreatedWhenEitherConsumerIsEnabled() {
        Application__c archiveApplication = createApplication();
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(false);

        Id archiveSnapshotId = AAREG_SubmissionSnapshotService.createForSubmission(archiveApplication.Id);

        System.Assert.isNotNull(archiveSnapshotId, 'P360 archiving needs an immutable letter snapshot.');

        Application__c customerCopyApplication = createApplication();
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);

        Id customerCopySnapshotId = AAREG_SubmissionSnapshotService.createForSubmission(customerCopyApplication.Id);

        System.Assert.isNotNull(customerCopySnapshotId, 'Customer copies need an immutable letter snapshot.');
    }

    private static Application__c createApplication() {
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        insert as system application;
        return application;
    }
}
