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

    @IsTest
    static void applicationCopyIsSharedWithTheCustomerOnTheApplicationAndAccessRequest() {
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

    @IsTest
    static void nothingIsQueuedWithoutRecords() {
        System.Test.startTest();
        Boolean queued = AAREG_CustomerLetterCopyJob.enqueue(AAREG_LetterDocuments.Kind.APPLICATION, new Set<Id>());
        System.Test.stopTest();

        System.Assert.isFalse(queued);
    }

    @IsTest
    static void newAndEndedAgreementsGetCustomerCopies() {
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

    @IsTest
    static void applicantInThePortalStoresAndDownloadsTheCopyOfEachSubmission() {
        User applicant = givenCommunityPlusApplicant();
        Account organization = AAREG_TestDataFactory.getAccountCounty();
        insert as system organization;
        Application__c application = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            applicant,
            organization,
            'kopi@example.com'
        );
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        update as system new Application__c(Id = application.Id, Access_Request__c = accessRequest.Id);
        Id firstCopyId;
        Id resubmittedCopyId;
        Map<Id, String> urls;

        System.runAs(applicant) {
            System.Test.startTest();
            firstCopyId = AAREG_CustomerLetterCopyService.saveCopy(
                AAREG_LetterDocuments.Kind.APPLICATION,
                application.Id
            );
            resubmittedCopyId = AAREG_CustomerLetterCopyService.saveCopy(
                AAREG_LetterDocuments.Kind.APPLICATION,
                application.Id
            );
            urls = AAREG_CustomerLetterCopyService.downloadUrls(
                AAREG_LetterDocuments.Kind.APPLICATION,
                new Set<Id>{ application.Id }
            );
            System.Test.stopTest();
        }

        System.Assert.isNotNull(firstCopyId, 'The applicant stores a copy of the submission.');
        System.Assert.isNotNull(resubmittedCopyId, 'The applicant stores a copy of the resubmission.');
        System.Assert.areEqual(
            '/sfc/servlet.shepherd/document/download/' +
                copy(resubmittedCopyId).ContentDocumentId +
                '?operationContext=S1',
            urls.get(application.Id),
            'The applicant downloads the copy of the latest submission.'
        );
    }

    private static User givenCommunityPlusApplicant() {
        User administrator = new User(Id = UserInfo.getUserId());
        String unique = EncodingUtil.convertToHex(Crypto.generateAesKey(128)).substring(0, 8);
        UserRole role = new UserRole(Name = 'Kopi ' + unique, DeveloperName = 'Kopi_' + unique);
        User accountOwner = new User(
            FirstName = 'Kopi',
            LastName = 'Eigar',
            Email = 'kopi.eigar.' + unique + '@example.com',
            Username = 'kopi.eigar.' + unique + '@example.com',
            Alias = 'ke' + unique.left(6),
            LanguageLocaleKey = 'no',
            LocaleSidKey = 'no_NO',
            TimeZoneSidKey = 'Europe/Oslo',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' WITH SYSTEM_MODE LIMIT 1]
            .Id
        );
        System.runAs(administrator) {
            insert as system role;
            accountOwner.UserRoleId = role.Id;
            insert as system accountOwner;
        }
        Account account = new Account(Name = 'Kopi Portal ' + unique, OwnerId = accountOwner.Id);
        insert as system account;
        Contact contact = new Contact(FirstName = 'Kari', LastName = 'Kopisen', AccountId = account.Id);
        insert as system contact;
        User applicant = new User(
            FirstName = 'Kari',
            LastName = 'Kopisen',
            Email = 'kopi.portal.' + unique + '@example.com',
            Username = 'kopi.portal.' + unique + '@example.com',
            Alias = 'kp' + unique.left(6),
            LanguageLocaleKey = 'no',
            LocaleSidKey = 'no_NO',
            TimeZoneSidKey = 'Europe/Oslo',
            EmailEncodingKey = 'UTF-8',
            ProfileId = [
                SELECT Id
                FROM Profile
                WHERE UserType = 'PowerCustomerSuccess' AND UserLicense.Name = 'Customer Community Plus'
                WITH SYSTEM_MODE
                LIMIT 1
            ]
            .Id,
            ContactId = contact.Id
        );
        System.runAs(administrator) {
            insert as system applicant;
            insert as system new PermissionSetAssignment(
                AssigneeId = applicant.Id,
                PermissionSetId = [
                    SELECT Id
                    FROM PermissionSet
                    WHERE Name = 'AAREG_CommunityPermission'
                    WITH SYSTEM_MODE
                    LIMIT 1
                ]
                .Id
            );
        }
        return applicant;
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
