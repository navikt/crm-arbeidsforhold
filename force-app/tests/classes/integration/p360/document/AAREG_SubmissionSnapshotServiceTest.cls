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
     * Keeps the submitted letter content, metadata and attachment versions after the application and its files change.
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
        ContentVersion submittedFile = attachFile(application.Id, 'Submitted attachment');

        Id snapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
        update as system new Application__c(
            Id = application.Id,
            MailingAddress__c = 'Updated Street 20',
            ApplicationSubmittedDate__c = Date.newInstance(2026, 12, 5)
        );
        insert as system new ContentVersion(
            ContentDocumentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :submittedFile.Id]
            .ContentDocumentId,
            Title = 'Changed attachment',
            PathOnClient = 'changed.pdf',
            VersionData = Blob.valueOf('changed')
        );

        AAREG_SubmissionSnapshotService.Snapshot snapshot = AAREG_SubmissionSnapshotService.read(
            application.Id,
            snapshotId
        );
        Application_Submission_Snapshot__c record = [
            SELECT Application__c
            FROM Application_Submission_Snapshot__c
            WHERE Id = :snapshotId
            WITH SYSTEM_MODE
        ];

        System.Assert.areEqual(application.Id, record.Application__c);
        System.Assert.isTrue(snapshot.archiveHtml.contains('Submitted Street 10'));
        System.Assert.isFalse(snapshot.archiveHtml.contains('Updated Street 20'));
        System.Assert.isTrue(snapshot.customerHtml.contains('Submitted Street 10'));
        System.Assert.areEqual(Date.newInstance(2026, 12, 4), snapshot.documentDate);
        System.Assert.areEqual(new List<Id>{ submittedFile.Id }, snapshot.attachmentVersionIds);
        System.Assert.areEqual(
            1,
            [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :application.Id WITH SYSTEM_MODE],
            'The snapshot must not add a file to the application.'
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
        Id snapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.Test.startTest();
        System.runAs(minimumAccessUser) {
            System.Assert.isFalse(AAREG_LetterPdfController.canRead(application.Id));
            AAREG_SubmissionSnapshotService.Snapshot snapshot = AAREG_SubmissionSnapshotService.read(
                application.Id,
                snapshotId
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
        Application__c application = createApplication();
        Application_Submission_Snapshot__c malformed = new Application_Submission_Snapshot__c(
            Application__c = application.Id,
            Content__c = '{'
        );
        insert as system malformed;

        try {
            AAREG_SubmissionSnapshotService.read(application.Id, malformed.Id);
            System.Assert.fail('Malformed snapshot content must not escape the service contract.');
        } catch (P360_ContractException error) {
            System.Assert.isTrue(error.getMessage().contains('snapshot is invalid'));
        }
    }

    /**
     * Reads snapshots created before case and archive titles were stored separately.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void legacySnapshotDerivesTitlesAndCustomerCopyTitle() {
        Application__c application = createApplication();
        String applicationName = [
            SELECT Name
            FROM Application__c
            WHERE Id = :application.Id
            WITH SYSTEM_MODE
        ]
        .Name;
        String letterTitle = 'Endringssøknad ' + applicationName;
        Application_Submission_Snapshot__c legacy = new Application_Submission_Snapshot__c(
            Application__c = application.Id,
            Content__c = JSON.serialize(
                new Map<String, Object>{
                    'archiveHtml' => '<html>archive</html>',
                    'customerHtml' => '<html>customer</html>',
                    'documentDate' => Date.newInstance(2026, 12, 4),
                    'letterTitle' => letterTitle,
                    'attachmentVersionIds' => new List<Id>()
                }
            )
        );
        insert as system legacy;

        AAREG_SubmissionSnapshotService.Snapshot snapshot = AAREG_SubmissionSnapshotService.read(
            application.Id,
            legacy.Id
        );

        System.Assert.isTrue(snapshot.changeApplication);
        System.Assert.areEqual('Søknad om tilgang til Aa-registeret ' + applicationName, snapshot.caseTitle);
        System.Assert.areEqual('Endringssøknad om tilgang til Aa-registeret ' + applicationName, snapshot.archiveTitle);
        System.Assert.areEqual(letterTitle, snapshot.customerLetterTitle);
    }

    /**
     * Rejects a snapshot that does not record which attachment versions were submitted.
     *
     * @since 2026-12
     */
    @IsTest
    static void snapshotWithoutAttachmentVersionsIsInvalid() {
        Application__c application = createApplication();
        AAREG_SubmissionSnapshotService.Snapshot snapshot = AAREG_SubmissionSnapshotService.read(
            application.Id,
            AAREG_SubmissionSnapshotService.create(application.Id)
        );
        snapshot.attachmentVersionIds = null;
        Application_Submission_Snapshot__c incomplete = new Application_Submission_Snapshot__c(
            Application__c = application.Id,
            Content__c = JSON.serialize(snapshot)
        );
        insert as system incomplete;

        try {
            AAREG_SubmissionSnapshotService.read(application.Id, incomplete.Id);
            System.Assert.fail('A snapshot without attachment versions cannot be archived.');
        } catch (P360_ContractException error) {
            System.Assert.isTrue(error.getMessage().contains('snapshot is invalid'));
        }
    }

    /**
     * Rejects a snapshot requested for another application.
     *
     * @since 2026-12
     */
    @IsTest
    static void snapshotOfAnotherApplicationIsUnavailable() {
        Application__c application = createApplication();
        Application__c otherApplication = createApplication();
        Id snapshotId = AAREG_SubmissionSnapshotService.create(application.Id);

        try {
            AAREG_SubmissionSnapshotService.read(otherApplication.Id, snapshotId);
            System.Assert.fail('A snapshot must only be read through its own application.');
        } catch (P360_ContractException error) {
            System.Assert.isTrue(error.getMessage().contains('snapshot is unavailable'));
        }
    }

    /**
     * Lets the submission succeed without a snapshot when only customer copies need it and it cannot be created.
     *
     * @since 2026-12
     */
    @IsTest
    static void copyOnlySnapshotFailureIsRolledBackWithoutBlockingSubmission() {
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = createApplication();
        AAREG_SubmissionSnapshotService.simulatedCreateFailure = new DmlException('Simulated snapshot failure');

        Id snapshotId = AAREG_SubmissionSnapshotService.createForSubmission(application.Id);

        System.Assert.isNull(snapshotId);
        System.Assert.areEqual(0, [SELECT COUNT() FROM Application_Submission_Snapshot__c WITH SYSTEM_MODE]);
    }

    /**
     * Blocks the submission when P360 archiving is enabled and its snapshot cannot be created, so no archive work is
     * silently lost.
     *
     * @since 2026-12
     */
    @IsTest
    static void archiveSnapshotFailureBlocksSubmission() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = createApplication();
        AAREG_SubmissionSnapshotService.simulatedCreateFailure = new DmlException('Simulated snapshot failure');

        try {
            AAREG_SubmissionSnapshotService.createForSubmission(application.Id);
            System.Assert.fail('The submission must fail when its archive snapshot cannot be stored.');
        } catch (DmlException error) {
            System.Assert.areEqual('Simulated snapshot failure', error.getMessage());
        }
    }

    /**
     * Blocks submission on invalid letter configuration when only customer copies are enabled.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void invalidLetterConfigurationBlocksCustomerOnlySubmission() {
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'InvalidApplicationTitle',
                Letter_Kind__c = 'APPLICATION',
                Element_Key__c = 'application.fileTitl',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Søknad'
            )
        };
        Application__c application = createApplication();

        try {
            AAREG_SubmissionSnapshotService.createForSubmission(application.Id);
            System.Assert.fail('Invalid letter configuration must block the submission.');
        } catch (P360_ContractException error) {
            System.Assert.isTrue(error.getMessage().contains('application.fileTitl'));
        }
        System.Assert.areEqual(0, [SELECT COUNT() FROM Application_Submission_Snapshot__c WITH SYSTEM_MODE]);
    }

    /**
     * Blocks a first submission when its configured file title depends on a case number not yet assigned by P360.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void blankResolvedTitleBlocksFirstSubmission() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(false);
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'ApplicationTitleNeedsCaseNumber',
                Letter_Kind__c = 'APPLICATION',
                Element_Key__c = 'application.fileTitle',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = '{caseNumber}'
            )
        };
        Application__c application = createApplication();

        try {
            AAREG_SubmissionSnapshotService.createForSubmission(application.Id);
            System.Assert.fail('A blank file title must block the first submission.');
        } catch (P360_ContractException error) {
            System.Assert.isTrue(error.getMessage().contains('Letter configuration is invalid'));
        }

        System.Assert.areEqual(0, [SELECT COUNT() FROM Application_Submission_Snapshot__c WITH SYSTEM_MODE]);
    }

    /**
     * Blocks a first submission when its configured P360 case or archive title resolves blank.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void blankResolvedCaseOrArchiveTitleBlocksFirstSubmission() {
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(false);
        Application__c application = createApplication();

        for (String titleKey : new List<String>{ 'application.caseTitle', 'application.archiveTitle' }) {
            AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
                new AAREG_Letter_Element__mdt(
                    DeveloperName = 'ApplicationTitleNeedsCaseNumber',
                    Letter_Kind__c = 'APPLICATION',
                    Element_Key__c = titleKey,
                    Action__c = 'Override',
                    Is_Active__c = true,
                    Text__c = '{caseNumber}'
                )
            };

            try {
                AAREG_SubmissionSnapshotService.createForSubmission(application.Id);
                System.Assert.fail('A blank ' + titleKey + ' must block the first submission.');
            } catch (P360_ContractException error) {
                System.Assert.isTrue(error.getMessage().contains('Letter configuration is invalid'));
            }

            System.Assert.areEqual(
                0,
                [SELECT COUNT() FROM Application_Submission_Snapshot__c WITH SYSTEM_MODE],
                'A snapshot must not be stored for blank ' + titleKey + '.'
            );
        }
    }

    /**
     * Reports an earlier submission snapshot as superseded once the application is submitted again.
     *
     * @since 2026-12
     */
    @IsTest
    static void earlierSnapshotIsSupersededByResubmission() {
        Application__c application = createApplication();
        Id firstSnapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
        System.Test.setCreatedDate(firstSnapshotId, Datetime.now().addMinutes(-5));
        Id secondSnapshotId = AAREG_SubmissionSnapshotService.create(application.Id);

        System.Assert.isTrue(AAREG_SubmissionSnapshotService.isSuperseded(application.Id, firstSnapshotId));
        System.Assert.isFalse(AAREG_SubmissionSnapshotService.isSuperseded(application.Id, secondSnapshotId));
    }

    /**
     * Freezes the resubmission layout before the submission's archive job exists, and the customer channel in the
     * customer copy only.
     *
     * @since 2026-12
     */
    @IsTest
    static void resubmissionSnapshotUsesResubmissionAndCustomerLayouts() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'ResubmittedTitle',
                Letter_Kind__c = 'APPLICATION',
                Element_Key__c = 'application.fileTitle',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Oppdatert søknad',
                Variants__c = AAREG_LetterLayout.VARIANT_RESUBMISSION
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'CustomerIntro',
                Letter_Kind__c = 'APPLICATION',
                Element_Key__c = 'CustomerIntro',
                Action__c = 'Paragraph',
                Is_Active__c = true,
                Text__c = 'Kopi til søker',
                Channel__c = AAREG_LetterLayout.CHANNEL_CUSTOMER,
                Sort_Order__c = 1
            )
        };
        Application__c application = createApplication();

        AAREG_SubmissionSnapshotService.Snapshot first = AAREG_SubmissionSnapshotService.read(
            application.Id,
            AAREG_SubmissionSnapshotService.create(application.Id)
        );
        AAREG_SubmissionSnapshotService.Snapshot resubmission = AAREG_SubmissionSnapshotService.read(
            application.Id,
            AAREG_SubmissionSnapshotService.create(application.Id)
        );

        System.Assert.areNotEqual('Oppdatert søknad', first.letterTitle, 'The first submission is not resubmitted.');
        System.Assert.areEqual('Oppdatert søknad', resubmission.letterTitle);
        System.Assert.isFalse(String.isBlank(resubmission.caseTitle));
        System.Assert.isFalse(String.isBlank(resubmission.archiveTitle));
        System.Assert.isTrue(resubmission.customerHtml.contains('Kopi til søker'));
        System.Assert.isFalse(resubmission.archiveHtml.contains('Kopi til søker'), 'The archive has no copy text.');
    }

    /**
     * Rejects a submission snapshot when the letter configuration is invalid, naming the configuration error.
     *
     * @since 2026-12
     */
    @IsTest
    static void invalidLetterConfigurationProducesContractException() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'UnknownToken',
                Letter_Kind__c = 'APPLICATION',
                Element_Key__c = 'application.fileTitle',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Søknad {contact.socialSecurityNumber}'
            )
        };
        Application__c application = createApplication();

        try {
            AAREG_SubmissionSnapshotService.create(application.Id);
            System.Assert.fail('An invalid letter configuration must not produce a snapshot.');
        } catch (P360_ContractException error) {
            System.Assert.isTrue(error.getMessage().contains('contact.socialSecurityNumber'));
        }
        System.Assert.areEqual(0, [SELECT COUNT() FROM Application_Submission_Snapshot__c WITH SYSTEM_MODE]);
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

        Id snapshotId = AAREG_SubmissionSnapshotService.createForSubmission(application.Id);

        System.Assert.isNull(snapshotId);
        System.Assert.areEqual(0, [SELECT COUNT() FROM Application_Submission_Snapshot__c WITH SYSTEM_MODE]);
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

    private static ContentVersion attachFile(Id applicationId, String title) {
        ContentVersion version = new ContentVersion(
            Title = title,
            PathOnClient = 'attachment.pdf',
            VersionData = Blob.valueOf(title),
            FirstPublishLocationId = applicationId
        );
        insert as system version;
        return version;
    }
}
