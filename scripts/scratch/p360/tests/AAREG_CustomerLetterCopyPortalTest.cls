/**
 * Verifies that a Customer Community Plus applicant stores and downloads the copy of each submission, and cannot reach
 * the internal submission snapshot. Requires the
 * scratch org's portal network, so the class lives in the scratch bundle and is not part of CI validation.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Scratch Contract
 * @see AAREG_CustomerLetterCopyService
 */
@IsTest
private class AAREG_CustomerLetterCopyPortalTest {
    @IsTest
    static void applicantInThePortalStoresAndDownloadsTheCopyOfEachSubmission() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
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

    /**
     * The applicant who submits creates the internal submission snapshot but cannot read or delete it, while the
     * archive worker can still read it.
     *
     * @since 2026-12
     */
    @IsTest
    static void applicantCannotReadOrDeleteTheSubmissionSnapshot() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        User applicant = givenCommunityPlusApplicant();
        Account organization = AAREG_TestDataFactory.getAccountCounty();
        insert as system organization;
        Application__c application = AAREG_ContactModelTestDataFactory.createSubmittedApplication(
            applicant,
            organization,
            'snapshot@example.com'
        );
        Id snapshotId;
        Boolean readDenied = false;
        Boolean deleteDenied = false;

        System.runAs(applicant) {
            System.Test.startTest();
            snapshotId = AAREG_SubmissionSnapshotService.createForSubmission(application.Id);
            try {
                Integer readable = [
                    SELECT COUNT()
                    FROM Application_Submission_Snapshot__c
                    WHERE Id = :snapshotId
                    WITH USER_MODE
                ];
                readDenied = readable == 0;
            } catch (System.SecurityException denied) {
                readDenied = true;
            }
            try {
                deleteDenied = !Database.delete(
                        new Application_Submission_Snapshot__c(Id = snapshotId),
                        false,
                        AccessLevel.USER_MODE
                    )
                    .isSuccess();
            } catch (System.SecurityException denied) {
                deleteDenied = true;
            }
            System.Test.stopTest();
        }

        System.Assert.isNotNull(snapshotId, 'The applicant submission stores a snapshot.');
        System.Assert.isTrue(readDenied, 'The applicant cannot read the snapshot.');
        System.Assert.isTrue(deleteDenied, 'The applicant cannot delete the snapshot.');
        System.Assert.areEqual(
            1,
            [SELECT COUNT() FROM Application_Submission_Snapshot__c WHERE Id = :snapshotId WITH SYSTEM_MODE]
        );
        System.Assert.isNotNull(
            AAREG_SubmissionSnapshotService.read(application.Id, snapshotId).archiveHtml,
            'The archive worker still reads the snapshot.'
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

    private static ContentVersion copy(Id copyId) {
        return [
            SELECT Title, FileExtension, LetterKind__c, ContentDocumentId, IsLatest
            FROM ContentVersion
            WHERE Id = :copyId
            WITH SYSTEM_MODE
        ];
    }
}
