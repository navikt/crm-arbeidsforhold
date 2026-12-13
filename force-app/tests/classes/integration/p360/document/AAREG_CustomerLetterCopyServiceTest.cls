/**
 * Verifies that customers get PDF copies of their application, agreement and termination letters, stored as files on
 * the records they can already see.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 */
@IsTest
private class AAREG_CustomerLetterCopyServiceTest {
    private static final String APPLICATION_KIND = AAREG_LetterDocuments.Kind.APPLICATION.name();
    private static final String TERMINATION_KIND = AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION.name();

    static {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
    }

    @IsTest
    static void applicationCopyIsSharedWithTheCustomerOnTheApplicationAndAccessRequest() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();

        System.Test.startTest();
        Id copyId = AAREG_CustomerLetterCopyService.saveCopy(AAREG_LetterDocuments.Kind.APPLICATION, application.Id);
        System.Test.stopTest();

        ContentVersion copy = copy(copyId);
        System.Assert.areEqual(APPLICATION_KIND, copy.LetterKind__c);
        System.Assert.areEqual('Søknad ' + application.Name, copy.Title);
        System.Assert.areEqual('pdf', copy.FileExtension);
        Map<Id, ContentDocumentLink> links = linksByRecord(copy.ContentDocumentId);
        System.Assert.isTrue(links.containsKey(application.Id), 'The copy is filed on the application.');
        System.Assert.isTrue(links.containsKey(application.Access_Request__c), 'The copy is filed on the case.');
        for (ContentDocumentLink link : links.values()) {
            if (link.LinkedEntityId.getSObjectType() != User.SObjectType) {
                System.Assert.areEqual('AllUsers', link.Visibility, 'Portal users must be able to see the copy.');
                System.Assert.areEqual('V', link.ShareType);
            }
        }
    }

    @IsTest
    static void resubmittedApplicationGetsANewVersionOfTheSameCopy() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        Id firstCopyId = AAREG_CustomerLetterCopyService.saveCopy(
            AAREG_LetterDocuments.Kind.APPLICATION,
            application.Id
        );

        System.Test.startTest();
        Id secondCopyId = AAREG_CustomerLetterCopyService.saveCopy(
            AAREG_LetterDocuments.Kind.APPLICATION,
            application.Id
        );
        System.Test.stopTest();

        ContentVersion first = copy(firstCopyId);
        ContentVersion second = copy(secondCopyId);
        System.Assert.areEqual(first.ContentDocumentId, second.ContentDocumentId, 'The customer keeps one file.');
        System.Assert.isTrue(second.IsLatest, 'The new submission is the current version.');
        System.Assert.areEqual(
            2,
            [SELECT COUNT() FROM ContentVersion WHERE ContentDocumentId = :first.ContentDocumentId WITH SYSTEM_MODE]
        );
    }

    @IsTest
    static void terminationCopyIsFiledOnTheAgreementApplicationAndAccessRequest() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        Agreement__c agreement = new Agreement__c(
            Application__c = application.Id,
            Access_Request__c = application.Access_Request__c,
            Status__c = 'Deactivated',
            AA_ConfirmedAgreementCancellationDate__c = Date.newInstance(2026, 3, 1)
        );
        insert as system agreement;

        System.Test.startTest();
        Id copyId = AAREG_CustomerLetterCopyService.saveCopy(
            AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION,
            agreement.Id
        );
        System.Test.stopTest();

        ContentVersion copy = copy(copyId);
        System.Assert.areEqual(TERMINATION_KIND, copy.LetterKind__c);
        Map<Id, ContentDocumentLink> links = linksByRecord(copy.ContentDocumentId);
        System.Assert.isTrue(links.containsKey(agreement.Id));
        System.Assert.isTrue(links.containsKey(application.Id));
        System.Assert.isTrue(links.containsKey(application.Access_Request__c));
    }

    @IsTest
    static void userWithoutAccessToTheRecordGetsNoCopy() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        Application__c application = givenApplication();
        Id copyId;

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            copyId = AAREG_CustomerLetterCopyService.saveCopy(AAREG_LetterDocuments.Kind.APPLICATION, application.Id);
            System.Test.stopTest();
        }

        System.Assert.isNull(copyId);
        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM ContentVersion WHERE LetterKind__c = :APPLICATION_KIND WITH SYSTEM_MODE]
        );
    }

    @IsTest
    static void downloadUrlsPointOnlyToTheCopyOfTheRequestedKind() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        ContentVersion upload = new ContentVersion(
            Title = 'Søknad vedlegg',
            PathOnClient = 'vedlegg.pdf',
            VersionData = Blob.valueOf('vedlegg'),
            FirstPublishLocationId = application.Id
        );
        insert as system upload;
        Id copyId = AAREG_CustomerLetterCopyService.saveCopy(AAREG_LetterDocuments.Kind.APPLICATION, application.Id);

        System.Test.startTest();
        Map<Id, String> urls = AAREG_CustomerLetterCopyService.downloadUrls(
            AAREG_LetterDocuments.Kind.APPLICATION,
            new Set<Id>{ application.Id }
        );
        System.Test.stopTest();

        System.Assert.areEqual(
            '/sfc/servlet.shepherd/document/download/' + copy(copyId).ContentDocumentId + '?operationContext=S1',
            urls.get(application.Id)
        );
        System.Assert.isTrue(
            AAREG_CustomerLetterCopyService.downloadUrls(
                    AAREG_LetterDocuments.Kind.AGREEMENT,
                    new Set<Id>{ application.Id }
                )
                .isEmpty(),
            'Uploaded attachments and other letter kinds are not offered as the copy.'
        );
    }

    @IsTest
    static void queuedCopiesAreStoredAsynchronously() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();

        System.Test.startTest();
        Boolean queued = AAREG_CustomerLetterCopyJob.enqueue(
            AAREG_LetterDocuments.Kind.APPLICATION,
            new Set<Id>{ application.Id }
        );
        System.Test.stopTest();

        System.Assert.isTrue(queued);
        System.Assert.areEqual(
            1,
            [SELECT COUNT() FROM ContentVersion WHERE LetterKind__c = :APPLICATION_KIND WITH SYSTEM_MODE]
        );
    }

    /**
     * A delayed copy job for an earlier submission does not replace the copy of a later resubmission.
     *
     * @since 2026-12
     */
    @IsTest
    static void copyFromSupersededSubmissionSnapshotDoesNotReplaceNewerCopy() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        Id earlierSnapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
        System.Test.setCreatedDate(earlierSnapshotId, Datetime.now().addMinutes(-5));
        Id laterSnapshotId = AAREG_SubmissionSnapshotService.create(application.Id);

        System.Test.startTest();
        AAREG_CustomerLetterCopyJob.enqueueApplicationSubmission(application.Id, laterSnapshotId);
        AAREG_CustomerLetterCopyJob.enqueueApplicationSubmission(application.Id, earlierSnapshotId);
        System.Test.stopTest();

        System.Assert.areEqual(
            1,
            [SELECT COUNT() FROM ContentVersion WHERE LetterKind__c = :APPLICATION_KIND WITH SYSTEM_MODE],
            'Only the copy of the latest submission is stored.'
        );
    }

    /**
     * An earlier fallback job cannot store a customer copy once a newer submission has a snapshot.
     *
     * @since 2026-12
     */
    @IsTest
    static void earlierFallbackCannotReplaceNewerSnapshotCopy() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'SnapshotTitle',
                Letter_Kind__c = 'APPLICATION',
                Channel__c = AAREG_LetterLayout.CHANNEL_CUSTOMER,
                Element_Key__c = 'application.fileTitle',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Snapshot {application.name}'
            )
        };
        Id snapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
        AAREG_LetterLayout.configuredElements.clear();

        System.Test.startTest();
        AAREG_CustomerLetterCopyJob.requestApplicationSubmissionCopy(application.Id, null);
        AAREG_CustomerLetterCopyJob.requestApplicationSubmissionCopy(application.Id, snapshotId);
        System.Test.stopTest();

        List<ContentVersion> copies = [
            SELECT Title
            FROM ContentVersion
            WHERE LetterKind__c = :APPLICATION_KIND
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, copies.size(), 'An older live-data fallback may not store a copy.');
        System.Assert.areEqual('Snapshot ' + application.Name, copies[0].Title);
    }

    /**
     * A delayed snapshot copy cannot replace a newer copy rendered from live application data.
     *
     * @since 2026-12
     */
    @IsTest
    static void delayedSnapshotCannotReplaceNewerFallbackCopy() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'EarlierCustomerCopyTitle',
                Letter_Kind__c = 'APPLICATION',
                Channel__c = AAREG_LetterLayout.CHANNEL_CUSTOMER,
                Element_Key__c = 'application.fileTitle',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Earlier snapshot {application.name}'
            )
        };
        Id earlierSnapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
        AAREG_LetterLayout.configuredElements[0].Text__c = 'Fallback copy {application.name}';

        System.Test.startTest();
        AAREG_CustomerLetterCopyJob.enqueueApplicationSubmission(application.Id, earlierSnapshotId);
        AAREG_CustomerLetterCopyJob.requestApplicationSubmissionCopy(application.Id, null);
        System.Test.stopTest();

        List<ContentVersion> copies = [
            SELECT Title
            FROM ContentVersion
            WHERE LetterKind__c = :APPLICATION_KIND
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, copies.size(), 'The current submission stores exactly one customer copy.');
        System.Assert.areEqual('Fallback copy ' + application.Name, copies[0].Title);
    }

    /**
     * A queued snapshot copy is superseded by a later snapshot even if their copy keys match.
     *
     * @since 2026-12
     */
    @IsTest
    static void queuedSnapshotCopyChecksForANewerSnapshotAfterKeyMatch() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        Id earlierSnapshotId = AAREG_SubmissionSnapshotService.create(application.Id);

        System.Test.startTest();
        AAREG_CustomerLetterCopyJob.requestApplicationSubmissionCopy(application.Id, earlierSnapshotId);
        AAREG_SubmissionSnapshotService.create(application.Id);
        System.Test.stopTest();

        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM ContentVersion WHERE LetterKind__c = :APPLICATION_KIND WITH SYSTEM_MODE],
            'A matching key does not make an older snapshot current.'
        );
    }

    /**
     * A skipped newer copy request still prevents its predecessor from storing a stale copy.
     *
     * @since 2026-12
     */
    @IsTest
    static void skippedNewerCopyRequestSupersedesQueuedSnapshotCopy() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        Id earlierSnapshotId = AAREG_SubmissionSnapshotService.create(application.Id);
        Id laterSnapshotId = AAREG_SubmissionSnapshotService.create(application.Id);

        System.Test.startTest();
        AAREG_CustomerLetterCopyJob.requestApplicationSubmissionCopy(application.Id, earlierSnapshotId);
        AAREG_CustomerLetterCopyJob.simulateQueueableLimit = true;
        AAREG_CustomerLetterCopyJob.requestApplicationSubmissionCopy(application.Id, laterSnapshotId);
        AAREG_CustomerLetterCopyJob.simulateQueueableLimit = false;
        System.Test.stopTest();

        System.Assert.areEqual(
            0,
            [SELECT COUNT() FROM ContentVersion WHERE LetterKind__c = :APPLICATION_KIND WITH SYSTEM_MODE],
            'A skipped newer copy request still invalidates the queued older snapshot.'
        );
    }

    /**
     * Uses the customer-channel title when storing a copy from a submission snapshot.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void snapshotCustomerCopyUsesCustomerChannelTitle() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'ArchiveFileTitle',
                Letter_Kind__c = 'APPLICATION',
                Channel__c = AAREG_LetterLayout.CHANNEL_P360,
                Element_Key__c = 'application.fileTitle',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Arkiv {application.name}'
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'CustomerFileTitle',
                Letter_Kind__c = 'APPLICATION',
                Channel__c = AAREG_LetterLayout.CHANNEL_CUSTOMER,
                Element_Key__c = 'application.fileTitle',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Kundekopi {application.name}'
            )
        };
        Application__c application = givenApplication();
        Id snapshotId = AAREG_SubmissionSnapshotService.create(application.Id);

        AAREG_SubmissionSnapshotService.Snapshot snapshot = AAREG_SubmissionSnapshotService.read(
            application.Id,
            snapshotId
        );
        Id copyId = AAREG_CustomerLetterCopyService.store(
            AAREG_CustomerLetterCopyService.renderApplicationSubmissionSnapshot(application.Id, snapshotId)
        );

        System.Assert.areEqual('Arkiv ' + application.Name, snapshot.letterTitle);
        System.Assert.areEqual('Kundekopi ' + application.Name, snapshot.customerLetterTitle);
        System.Assert.areEqual('Kundekopi ' + application.Name, copy(copyId).Title);
    }

    /**
     * Stores six new files in one job without exhausting the active savepoint limit.
     * @since 2026-12
     */
    @IsTest
    static void oneJobStoresSixNewCopies() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Set<Id> applicationIds = new Set<Id>();
        for (Integer index = 0; index < 6; index++) {
            applicationIds.add(givenApplication().Id);
        }

        System.Test.startTest();
        AAREG_CustomerLetterCopyJob.enqueue(AAREG_LetterDocuments.Kind.APPLICATION, applicationIds);
        System.Test.stopTest();

        System.Assert.areEqual(
            6,
            [SELECT COUNT() FROM ContentVersion WHERE LetterKind__c = :APPLICATION_KIND WITH SYSTEM_MODE]
        );
    }

    @IsTest
    static void oneJobStoresAtMostOneBatchAndCompletesWithMoreCopiesLeft() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c first = givenApplication();
        Application__c second = givenApplication();
        AAREG_CustomerLetterCopyJob.copiesPerJob = 1;

        System.Test.startTest();
        AAREG_CustomerLetterCopyJob.enqueue(AAREG_LetterDocuments.Kind.APPLICATION, new Set<Id>{ first.Id, second.Id });
        System.Test.stopTest();

        System.Assert.areEqual(
            1,
            [SELECT COUNT() FROM ContentVersion WHERE LetterKind__c = :APPLICATION_KIND WITH SYSTEM_MODE],
            'One job stores at most one batch of copies.'
        );
        System.Assert.areEqual(
            'Completed',
            [
                SELECT Status
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'AAREG_CustomerLetterCopyJob'
                WITH SYSTEM_MODE
                LIMIT 1
            ]
            .Status,
            'Handing the remaining copies to a new job never fails the current job.'
        );
    }

    @IsTest
    static void whileCustomerCopiesAreOffNoCopyIsQueuedAndNoDownloadIsOffered() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        AAREG_CustomerLetterCopyService.saveCopy(AAREG_LetterDocuments.Kind.APPLICATION, application.Id);
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(false);

        System.Test.startTest();
        Boolean queued = AAREG_CustomerLetterCopyJob.enqueue(
            AAREG_LetterDocuments.Kind.APPLICATION,
            new Set<Id>{ application.Id }
        );
        Map<Id, String> urls = AAREG_CustomerLetterCopyService.downloadUrls(
            AAREG_LetterDocuments.Kind.APPLICATION,
            new Set<Id>{ application.Id }
        );
        System.Test.stopTest();

        System.Assert.isFalse(queued, 'No copy is queued while the switch is off.');
        System.Assert.isTrue(urls.isEmpty(), 'The portal offers no copy while the switch is off.');
        System.Assert.areEqual(
            1,
            [SELECT COUNT() FROM ContentVersion WHERE LetterKind__c = :APPLICATION_KIND WITH SYSTEM_MODE],
            'Only the copy stored before the switch was turned off exists.'
        );
    }

    @IsTest
    static void nothingIsQueuedWithoutRecords() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        System.Test.startTest();
        Boolean queued = AAREG_CustomerLetterCopyJob.enqueue(AAREG_LetterDocuments.Kind.APPLICATION, new Set<Id>());
        System.Test.stopTest();

        System.Assert.isFalse(queued);
    }

    @IsTest
    static void newAndEndedAgreementsGetCustomerCopies() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application__c application = givenApplication();
        Agreement__c agreement = new Agreement__c(
            Application__c = application.Id,
            Access_Request__c = application.Access_Request__c,
            Status__c = 'Active'
        );
        insert as system agreement;
        System.Test.startTest();
        agreement.Status__c = 'Deactivated';
        agreement.AA_ConfirmedAgreementCancellationDate__c = Date.newInstance(2026, 3, 1);
        update as system agreement;
        System.Test.stopTest();

        Set<String> kinds = new Set<String>();
        for (ContentVersion copy : [
            SELECT LetterKind__c
            FROM ContentVersion
            WHERE LetterKind__c != NULL
            WITH SYSTEM_MODE
        ]) {
            kinds.add(copy.LetterKind__c);
        }
        System.Assert.isTrue(kinds.contains(TERMINATION_KIND), 'Ending an agreement stores the termination letter.');
    }

    private static Application__c givenApplication() {
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        application.AccountName__c = account.Name;
        application.Access_Request__c = accessRequest.Id;
        insert as system application;
        return [
            SELECT Id, Name, Access_Request__c, AccountName__c
            FROM Application__c
            WHERE Id = :application.Id
            WITH SYSTEM_MODE
        ];
    }

    private static ContentVersion copy(Id copyId) {
        return [
            SELECT Title, FileExtension, LetterKind__c, ContentDocumentId, IsLatest
            FROM ContentVersion
            WHERE Id = :copyId
            WITH SYSTEM_MODE
        ];
    }

    private static Map<Id, ContentDocumentLink> linksByRecord(Id documentId) {
        Map<Id, ContentDocumentLink> links = new Map<Id, ContentDocumentLink>();
        for (ContentDocumentLink link : [
            SELECT LinkedEntityId, ShareType, Visibility
            FROM ContentDocumentLink
            WHERE ContentDocumentId = :documentId
            WITH SYSTEM_MODE
        ]) {
            links.put(link.LinkedEntityId, link);
        }
        return links;
    }
}
