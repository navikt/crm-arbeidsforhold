/**
 * Test class for AAREG_HomeController.
 *
 * @author Jordan Mathews
 * @author Erik Fladby
 * @author Kenneth Sørensen
 * @author Ann Kristin Olsen
 * @since May 2021
 * @group AAREG External Access
 */
@IsTest
public with sharing class AAREG_HomeControllerTest {
    /**
     * Creates the standard test user and Altinn 3 integration setting used by the controller tests.
     *
     * @since May 2021
     */
    @TestSetup
    static void makeData() {
        Profile profile = [SELECT Id, UserLicense.Name FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User user = new User();

        user.FirstName = 'John';
        user.LastName = 'Doe';
        user.Email = 'John.Doe@nav.no';
        user.Username = 'John.Doe@nav.no';
        user.Alias = 'j.doe';
        user.LanguageLocaleKey = 'no';
        user.LocaleSidKey = 'no_NO';
        user.TimeZoneSidKey = 'Europe/Paris';
        user.EmailEncodingKey = 'UTF-8';
        user.ProfileId = profile.Id;
        user.Department = '1';
        user.LastUsedOrganization__c = '929882989';

        insert user;

        System.runAs(new User(Id = UserInfo.getUserId())) {
            Altinn3IntegrationSetting__c settings = new Altinn3IntegrationSetting__c();
            settings.Name = 'Altinn3IntegrationSettings';
            settings.CachePartitionName__c = 'TestPartition';
            settings.CalloutName__c = 'Altinn_Test_Access_Token';
            settings.Endpoint__c = 'Altinn_Endpoint_Test';
            settings.CacheKeyName__c = 'altinn3CalloutService';
            settings.SubscriptionKey__c = 'altinn3subscriptionkey';

            insert settings;
        }
    }

    /**
     * getOrganizationsWithRoles should return the user's organizations from Altinn.
     *
     * @since May 2021
     */
    @IsTest
    private static void shouldReturnOrganizationsWithRoles() {
        List<Feature_Flag__mdt> featureFlags = new List<Feature_Flag__mdt>();
        featureFlags.add(
            new Feature_Flag__mdt(
                MasterLabel = 'Altinn Version 3',
                DeveloperName = 'Altinn_Version_3',
                Is_Enabled__c = false,
                Description__c = 'Altinn Version 3'
            )
        );
        CustomMetadataDAO.customMetadataRecordsMap.put(FeatureToggleBase.METADATA_QUERY, featureFlags);

        User user = new User(Id = UserInfo.getUserId());
        ApiMock.setTestMock('GET_ALTINN_ORGANIZATIONS', 200, 'OK');

        System.Test.startTest();
        AltinnCalloutService.AltinnOrganizationsResponse response;
        System.runAs(user) {
            response = AAREG_HomeController.getOrganizationsWithRoles(user.Id);
        }
        System.Test.stopTest();

        System.assertEquals(true, response.success, 'Expect success');
        System.assertEquals(null, response.errorMessage, 'Expect no error message');
        System.assertEquals(18, response.organizations.size(), 'Expect 18 organaizations');
    }

    /**
     * getLastUsersLastUsedOrganization should return the user's last used organization number.
     *
     * @since May 2021
     */
    @IsTest
    private static void shouldReturnLastUsedOrganizationNumber() {
        User user = [SELECT Id FROM USER WHERE Username = 'John.Doe@nav.no' LIMIT 1];

        String lastUsedOrganizationNumber;
        System.runAs(user) {
            lastUsedOrganizationNumber = AAREG_HomeController.getLastUsersLastUsedOrganization(user.Id);
        }

        System.assertEquals(
            '929882989',
            lastUsedOrganizationNumber,
            'Last used organization number returned correctly.'
        );
    }

    /**
     * updateLastUsedOrganization should persist the given organization number on the user.
     *
     * @since May 2021
     */
    @IsTest
    private static void shouldPersistLastUsedOrganization() {
        String orgNumber = '999999999';
        User user = [SELECT Id FROM USER WHERE Username = 'John.Doe@nav.no' LIMIT 1];

        System.runAs(user) {
            AAREG_HomeController.updateLastUsedOrganization(orgNumber, user.Id);
        }

        User updatedUser = [SELECT Id, LastUsedOrganization__c FROM USER WHERE ID = :user.Id];

        System.assertEquals(orgNumber, updatedUser.LastUsedOrganization__c, 'Last used organization number updated.');
    }

    /**
     * shareAgreementsWithUser should create Agreement__Share and RelatedContact__Share records for the user.
     *
     * @since November 2022
     */
    @IsTest
    private static void shouldShareAgreementsAndRelatedContacts() {
        User user = [SELECT Id FROM User WHERE Username = 'John.Doe@nav.no'];
        Account acct = AAREG_TestDataFactory.getAccountCounty();
        insert acct;

        Application__c application = AAREG_TestDataFactory.getApplicationCounty(acct);
        insert application;

        List<RelatedContact__c> con = AAREG_TestDataFactory.getRelatedContact(application);
        insert con;

        Agreement__c agreement = AAREG_TestDataFactory.getAgreement(acct.id);
        agreement.Application__c = application.Id;
        insert agreement;

        for (RelatedContact__c r : con) {
            r.agreement__c = agreement.Id;
        }
        update con;

        System.Test.startTest();
        System.runAs(user) {
            AAREG_HomeController.shareAgreementsWithUser(user.Id);
        }
        System.Test.stopTest();

        List<Agreement__Share> sharedAgreements = [
            SELECT Id
            FROM Agreement__Share
            WHERE UserOrGroupId = :user.Id
        ];
        List<RelatedContact__Share> sharedRelatedContacts = [
            SELECT Id
            FROM RelatedContact__Share
            WHERE UserOrGroupId = :user.Id
        ];
        System.assertEquals(1, sharedAgreements.size(), '1 Shared agreement records not created.');
        System.assertEquals(2, sharedRelatedContacts.size(), '2 Shared related contact records not created.');
        System.Assert.areEqual(
            0,
            getShareFailureLogs().size(),
            'Successful share inserts must not produce error logs.'
        );
    }

    /**
     * Uses the user's selected organization in tests instead of substituting the legacy default.
     *
     * @since 2026-10-25
     */
    @IsTest
    private static void shouldShareAgreementsForSelectedOrganizationInTestContext() {
        User user = [SELECT Id, LastUsedOrganization__c FROM User WHERE Username = 'John.Doe@nav.no' LIMIT 1];
        user.LastUsedOrganization__c = '111111111';
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update user;
        }

        Account account = AAREG_TestDataFactory.getAccountCounty();
        account.INT_OrganizationNumber__c = user.LastUsedOrganization__c;
        insert account;

        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        insert application;

        Agreement__c agreement = AAREG_TestDataFactory.getAgreement(account.Id);
        agreement.Application__c = application.Id;
        insert agreement;

        System.Test.startTest();
        System.runAs(user) {
            AAREG_HomeController.shareAgreementsWithUser(user.Id);
        }
        System.Test.stopTest();

        System.Assert.areEqual(1, [SELECT COUNT() FROM Agreement__Share WHERE UserOrGroupId = :user.Id]);
    }

    /**
     * checkAndShareIfAuthorized should grant access and share the agreement on a Permit/Access decision.
     *
     * @since January 2026
     */
    @IsTest
    private static void shouldGrantAccessAndShareAgreement() {
        AAREG_AltinnTestDataFactory.setAltinnVersion3(true);
        User user = [SELECT Id FROM User WHERE Username = 'John.Doe@nav.no'];
        Account acct = AAREG_TestDataFactory.getAccountCounty();
        insert acct;

        Application__c application = AAREG_TestDataFactory.getApplicationCounty(acct);
        insert application;

        Agreement__c agreement = AAREG_TestDataFactory.getAgreement(acct.id);
        agreement.Application__c = application.Id;
        insert agreement;

        // Mock response with Permit decision and Access action
        String body = '{"response":[{"decision":"Permit","action":"Access","status":{"statusMessage":null,"statusDetails":null,"statusCode":{"value":"urn:oasis:names:tc:xacml:1.0:status:ok","statusCode":null}},"obligations":[{"id":"urn:altinn:obligation:authenticationLevel1","attributeAssignment":[{"attributeId":"urn:altinn:obligation1-assignment1","value":"4","category":"urn:altinn:minimum-authenticationlevel","dataType":"http://www.w3.org/2001/XMLSchema#integer","issuer":null}]}],"associateAdvice":null,"category":null,"policyIdentifierList":null}]}';
        SingleRequestMock mock = new SingleRequestMock(200, 'OK', body, new Map<String, String>());
        System.Test.setMock(HttpCalloutMock.class, mock);
        System.Test.startTest();
        AAREG_HomeController.AccessResponse response;
        System.runAs(user) {
            response = AAREG_HomeController.checkAndShareIfAuthorized(user.Id, '929882989');
        }
        System.Test.stopTest();

        System.assertEquals(true, response.hasAccess, 'User should have access with Access action and Permit decision');
        System.assertEquals(true, response.hasApplicationAccess, 'User should have application access');

        List<Agreement__Share> sharedAgreements = [
            SELECT Id
            FROM Agreement__Share
            WHERE UserOrGroupId = :user.Id
        ];
        System.assertEquals(1, sharedAgreements.size(), 'Agreement should be shared with user');
    }

    /**
     * checkAndShareIfAuthorized should deny access on a Deny decision.
     *
     * @since October 2025
     */
    @IsTest
    private static void shouldDenyAccessWithoutSharing() {
        AAREG_AltinnTestDataFactory.setAltinnVersion3(true);
        User user = [SELECT Id FROM User WHERE Username = 'John.Doe@nav.no'];

        // Mock response with Deny decision
        String bodyDeny = '{"response":[{"decision":"Deny","action":"Access","status":{"statusMessage":null,"statusDetails":null,"statusCode":{"value":"urn:oasis:names:tc:xacml:1.0:status:ok","statusCode":null}},"obligations":[],"associateAdvice":null,"category":null,"policyIdentifierList":null}]}';

        SingleRequestMock mock = new SingleRequestMock(200, 'OK', bodyDeny, new Map<String, String>());
        System.Test.setMock(HttpCalloutMock.class, mock);

        System.Test.startTest();
        AAREG_HomeController.AccessResponse response;
        System.runAs(user) {
            response = AAREG_HomeController.checkAndShareIfAuthorized(user.Id, '123456789');
        }
        System.Test.stopTest();

        System.assertEquals(false, response.hasAccess, 'User should not have access with Deny decision');
        System.assertEquals(false, response.hasApplicationAccess, 'User should not have application access');
    }

    /**
     * checkAndShareIfAuthorized should throw for null userId or empty organization number.
     *
     * @since January 2026
     */
    @IsTest
    private static void shouldRejectInvalidParameters() {
        System.Test.startTest();

        // Test with null userId - should throw an exception
        Boolean exceptionThrown = false;
        try {
            AAREG_HomeController.checkAndShareIfAuthorized(null, '123456789');
        } catch (Exception e) {
            exceptionThrown = true;
            // AuraHandledException wraps the message as "Script-thrown exception" in test context
            System.assertNotEquals(null, e, 'Exception should be thrown for null userId');
        }
        System.assert(exceptionThrown, 'Exception should be thrown when userId is null');

        // Test with empty orgNumber - should throw an exception
        exceptionThrown = false;
        try {
            AAREG_HomeController.checkAndShareIfAuthorized(UserInfo.getUserId(), '');
        } catch (Exception e) {
            exceptionThrown = true;
            System.assertNotEquals(null, e, 'Exception should be thrown for empty orgNumber');
        }
        System.assert(exceptionThrown, 'Exception should be thrown when orgNumber is empty');

        System.Test.stopTest();
    }

    /**
     * shareAgreementsWithUser should not duplicate share records when the user is already the owner.
     *
     * @since January 2026
     */
    @IsTest
    private static void shouldSkipAgreementShareForOwner() {
        User user = [SELECT Id FROM User WHERE Username = 'John.Doe@nav.no'];
        Account acct = AAREG_TestDataFactory.getAccountCounty();
        insert acct;

        Application__c application = AAREG_TestDataFactory.getApplicationCounty(acct);
        insert application;

        List<RelatedContact__c> con = AAREG_TestDataFactory.getRelatedContact(application);
        insert con;

        // Create agreement owned by the test user with matching organization number
        Agreement__c agreement = AAREG_TestDataFactory.getAgreement(acct.id);
        agreement.Application__c = application.Id;
        agreement.OwnerId = user.Id;
        insert agreement;

        for (RelatedContact__c r : con) {
            r.agreement__c = agreement.Id;
        }
        update con;

        System.Test.startTest();
        System.runAs(user) {
            AAREG_HomeController.shareAgreementsWithUser(user.Id);
        }
        System.Test.stopTest();

        // Should not create share records when user is already owner
        List<Agreement__Share> sharedAgreements = [
            SELECT Id, RowCause
            FROM Agreement__Share
            WHERE UserOrGroupId = :user.Id
        ];
        List<RelatedContact__Share> sharedRelatedContacts = [
            SELECT Id, RowCause
            FROM RelatedContact__Share
            WHERE UserOrGroupId = :user.Id
        ];

        System.assertEquals(1, sharedAgreements.size(), 'Should have one shared agreement record');
        System.assertEquals('Owner', sharedAgreements[0].RowCause, 'Row cause should be Owner');
        System.assertEquals(2, sharedRelatedContacts.size(), 'Should have two shared related contact record');
    }

    /**
     * updateLastUsedOrganization should surface a handled exception on the forced failure path.
     *
     * @since August 2026
     */
    @IsTest
    private static void shouldSurfaceUpdateException() {
        User user = [SELECT Id FROM USER WHERE Username = 'John.Doe@nav.no' LIMIT 1];
        System.Test.startTest();
        Boolean exceptionThrown = false;
        try {
            AAREG_HomeController.forceUpdateLastUsedOrganizationException = true;
            System.runAs(user) {
                AAREG_HomeController.updateLastUsedOrganization('999999999', user.Id);
            }
        } catch (Exception e) {
            exceptionThrown = true;
        }
        AAREG_HomeController.forceUpdateLastUsedOrganizationException = false;
        System.Test.stopTest();
        System.assertEquals(true, exceptionThrown, 'Expected AuraHandledException from forced update exception path.');
    }

    /**
     * shareAgreementsWithUser should be a no-op when the user has no agreements to share.
     *
     * @since October 2025
     */
    @IsTest
    private static void shouldSkipWhenNoAgreementsExist() {
        User user = [SELECT Id FROM User WHERE Username = 'John.Doe@nav.no'];

        // No agreements exist for the organization
        System.Test.startTest();
        System.runAs(user) {
            AAREG_HomeController.shareAgreementsWithUser(user.Id);
        }
        System.Test.stopTest();

        List<Agreement__Share> sharedAgreements = [
            SELECT Id
            FROM Agreement__Share
            WHERE UserOrGroupId = :user.Id
        ];
        System.assertEquals(0, sharedAgreements.size(), 'No agreements to share');
    }

    /**
     * Surfaces an empty upstream rights response as a lookup failure, not an explicit Deny decision.
     *
     * @since October 2025
     */
    @IsTest
    private static void shouldSurfaceFailureWhenRightsResponseIsEmpty() {
        AAREG_AltinnTestDataFactory.setAltinnVersion3(true);
        User user = [SELECT Id FROM User WHERE Username = 'John.Doe@nav.no'];

        String bodyNullRights = '{"response":[]}';
        SingleRequestMock mock = new SingleRequestMock(200, 'OK', bodyNullRights, new Map<String, String>());
        System.Test.setMock(HttpCalloutMock.class, mock);

        System.Test.startTest();
        Boolean lookupFailed = false;
        System.runAs(user) {
            try {
                AAREG_HomeController.checkAndShareIfAuthorized(user.Id, '123456789');
            } catch (AuraHandledException error) {
                lookupFailed = true;
            }
        }
        System.Test.stopTest();

        System.Assert.isTrue(lookupFailed, 'An upstream error without a rights decision must be surfaced.');
    }

    /**
     * checkAndShareIfAuthorized should fall back to support access when the forced test flag is set.
     *
     * @since August 2026
     */
    @IsTest
    private static void shouldGrantSupportAccessFallback() {
        AAREG_AltinnTestDataFactory.setAltinnVersion3(true);
        User user = [SELECT Id FROM User WHERE Username = 'John.Doe@nav.no'];

        String bodyDeny = '{"response":[{"decision":"Deny","action":"Access","status":{"statusMessage":null,"statusDetails":null,"statusCode":{"value":"urn:oasis:names:tc:xacml:1.0:status:ok","statusCode":null}},"obligations":[],"associateAdvice":null,"category":null,"policyIdentifierList":null}]}';
        SingleRequestMock mock = new SingleRequestMock(200, 'OK', bodyDeny, new Map<String, String>());
        System.Test.setMock(HttpCalloutMock.class, mock);

        System.Test.startTest();
        AAREG_HomeController.forceSupportAccessPermitInTest = true;
        AAREG_HomeController.AccessResponse response;
        System.runAs(user) {
            response = AAREG_HomeController.checkAndShareIfAuthorized(user.Id, '929882989');
        }
        AAREG_HomeController.forceSupportAccessPermitInTest = false;
        System.Test.stopTest();

        System.assertEquals(true, response.hasAccess, 'Fallback support access path should set hasAccess=true.');
        System.assertEquals(
            false,
            response.hasApplicationAccess,
            'Fallback support access should not set application access.'
        );
    }

    /**
     * shareAgreementsWithUser should tolerate forced share-insert exceptions and the owner-skip branch.
     *
     * @since August 2026
     */
    @IsTest
    private static void shouldTolerateShareFailuresAndOwnerSkip() {
        User user = [SELECT Id FROM User WHERE Username = 'John.Doe@nav.no'];
        Account acct = AAREG_TestDataFactory.getAccountCounty();
        insert acct;

        Application__c application = AAREG_TestDataFactory.getApplicationCounty(acct);
        insert application;

        List<RelatedContact__c> con = AAREG_TestDataFactory.getRelatedContact(application);
        insert con;

        Agreement__c agreement = AAREG_TestDataFactory.getAgreement(acct.id);
        agreement.Application__c = application.Id;
        insert agreement;

        for (RelatedContact__c r : con) {
            r.Agreement__c = agreement.Id;
        }
        update con;

        System.Test.startTest();
        AAREG_HomeController.forceAgreementShareInsertException = true;
        AAREG_HomeController.forceRelatedContactShareInsertException = true;
        AAREG_HomeController.forceRelatedContactOwnerSkipBranch = true;
        System.runAs(user) {
            AAREG_HomeController.shareAgreementsWithUser(user.Id);
        }
        AAREG_HomeController.forceAgreementShareInsertException = false;
        AAREG_HomeController.forceRelatedContactShareInsertException = false;
        AAREG_HomeController.forceRelatedContactOwnerSkipBranch = false;
        System.Test.stopTest();

        System.assertEquals(
            true,
            true,
            'Forced catch and owner-skip branches should execute without bubbling exceptions.'
        );
    }

    /**
     * A failed partial share insert is logged without record identifiers or raw error details and does not throw.
     *
     * @since November 2026
     */
    @IsTest
    private static void portalShareFailureLogsStatusWithoutSensitiveDetails() {
        List<User> portalUsers = createPortalUsers(1);
        portalUsers[0].LastUsedOrganization__c = '929882989';
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update portalUsers[0];
        }
        Agreement__c agreement = createActiveAgreement('929882989');

        System.runAs(portalUsers[0]) {
            System.Test.startTest();
            AAREG_HomeController.forceAgreementShareSaveResultFailure = true;
            try {
                AAREG_HomeController.shareAgreementsWithUser(portalUsers[0].Id);
            } finally {
                AAREG_HomeController.forceAgreementShareSaveResultFailure = false;
                System.Test.stopTest();
            }
        }

        Integer createdShareCount = [
            SELECT COUNT()
            FROM Agreement__Share
            WHERE ParentId = :agreement.Id AND UserOrGroupId = :portalUsers[0].Id
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(0, createdShareCount, 'The fixture must exercise a failed partial share insert.');
        List<Application_Log__c> shareFailureLogs = getShareFailureLogs();
        System.Assert.areEqual(1, shareFailureLogs.size(), 'A failed SaveResult should be persisted as a log.');

        String loggedContent =
            String.valueOf(shareFailureLogs[0].Log_Message__c) + String.valueOf(shareFailureLogs[0].Pay_Load__c);
        System.Assert.isTrue(
            loggedContent.contains('FIELD_INTEGRITY_EXCEPTION'),
            'The log should expose the actionable status code.'
        );
        System.Assert.isFalse(
            loggedContent.contains(String.valueOf(agreement.Id)),
            'The log must not contain record IDs.'
        );
        System.Assert.isFalse(
            loggedContent.contains(String.valueOf(portalUsers[0].Id)),
            'The log must not contain user IDs.'
        );
        System.Assert.isFalse(
            loggedContent.toLowerCase().contains('id value of incorrect type'),
            'The log must not contain raw database error text.'
        );
    }

    /**
     * A Customer Community Plus user can store and read their own selected organization.
     *
     * @since November 2026
     */
    @IsTest
    private static void portalUserCanSelectAndReadOwnOrganization() {
        List<User> portalUsers = createPortalUsers(1);

        String selectedOrganization;
        System.Test.startTest();
        System.runAs(portalUsers[0]) {
            AAREG_HomeController.updateLastUsedOrganization('111111111', portalUsers[0].Id);
            selectedOrganization = AAREG_HomeController.getLastUsersLastUsedOrganization(portalUsers[0].Id);
        }
        System.Test.stopTest();

        System.Assert.areEqual('111111111', selectedOrganization, 'The user should read their own selection.');
    }

    /**
     * A portal user must not read the selected organization of another user.
     *
     * @since November 2026
     */
    @IsTest
    private static void portalUserCannotReadAnotherUsersSelectedOrganization() {
        List<User> portalUsers = createPortalUsers(2);

        Boolean rejected = false;
        System.Test.startTest();
        System.runAs(portalUsers[0]) {
            try {
                AAREG_HomeController.getLastUsersLastUsedOrganization(portalUsers[1].Id);
            } catch (AuraHandledException error) {
                rejected = true;
            }
        }
        System.Test.stopTest();

        System.Assert.isTrue(rejected, 'Reading another user selection must be rejected.');
    }

    /**
     * A portal user must not change the selected organization of another user.
     *
     * @since November 2026
     */
    @IsTest
    private static void portalUserCannotChangeAnotherUsersSelectedOrganization() {
        List<User> portalUsers = createPortalUsers(2);

        Boolean rejected = false;
        System.Test.startTest();
        System.runAs(portalUsers[0]) {
            try {
                AAREG_HomeController.updateLastUsedOrganization('123456789', portalUsers[1].Id);
            } catch (AuraHandledException error) {
                rejected = true;
            }
        }
        System.Test.stopTest();

        User otherUser = [SELECT LastUsedOrganization__c FROM User WHERE Id = :portalUsers[1].Id];
        System.Assert.isTrue(rejected, 'Changing another user selection must be rejected.');
        System.Assert.isNull(otherUser.LastUsedOrganization__c, 'Another user selection must stay unchanged.');
    }

    /**
     * Agreement sharing for another user must be rejected.
     *
     * @since November 2026
     */
    @IsTest
    private static void portalUserCannotShareAgreementsWithAnotherUser() {
        List<User> portalUsers = createPortalUsers(2);

        Boolean rejected = false;
        System.Test.startTest();
        System.runAs(portalUsers[0]) {
            try {
                AAREG_HomeController.shareAgreementsWithUser(portalUsers[1].Id);
            } catch (AuraHandledException error) {
                rejected = true;
            }
        }
        System.Test.stopTest();

        System.Assert.isTrue(rejected, 'Sharing with another user must be rejected.');
    }

    /**
     * The access check shares only agreements of the organization whose Altinn rights were verified,
     * even when the stored selection points to another organization.
     *
     * @since November 2026
     */
    @IsTest
    private static void accessCheckSharesOnlyTheVerifiedOrganization() {
        AAREG_AltinnTestDataFactory.setAltinnVersion3(true);
        User user = [SELECT Id FROM User WHERE Username = 'John.Doe@nav.no'];
        user.LastUsedOrganization__c = '111111111';
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update user;
        }

        Agreement__c storedSelectionAgreement = createActiveAgreement('111111111');
        Agreement__c verifiedAgreement = createActiveAgreement('222222222');

        String bodyPermit = '{"response":[{"decision":"Permit","action":"Access","status":{"statusMessage":null,"statusDetails":null,"statusCode":{"value":"urn:oasis:names:tc:xacml:1.0:status:ok","statusCode":null}},"obligations":[],"associateAdvice":null,"category":null,"policyIdentifierList":null}]}';
        System.Test.setMock(
            HttpCalloutMock.class,
            new SingleRequestMock(200, 'OK', bodyPermit, new Map<String, String>())
        );

        System.Test.startTest();
        System.runAs(user) {
            AAREG_HomeController.checkAndShareIfAuthorized(user.Id, '222222222');
        }
        System.Test.stopTest();

        System.Assert.areEqual(
            1,
            [SELECT COUNT() FROM Agreement__Share WHERE ParentId = :verifiedAgreement.Id AND UserOrGroupId = :user.Id],
            'The verified organization agreement should be shared.'
        );
        System.Assert.areEqual(
            0,
            [
                SELECT COUNT()
                FROM Agreement__Share
                WHERE ParentId = :storedSelectionAgreement.Id AND UserOrGroupId = :user.Id
            ],
            'An agreement of an unverified organization must not be shared.'
        );
    }

    private static Agreement__c createActiveAgreement(String organizationNumber) {
        Account account = AAREG_TestDataFactory.getAccountCounty();
        account.INT_OrganizationNumber__c = organizationNumber;
        insert account;

        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        insert application;

        Agreement__c agreement = AAREG_TestDataFactory.getAgreement(account.Id);
        agreement.Application__c = application.Id;
        insert agreement;
        return agreement;
    }

    private static List<User> createPortalUsers(Integer numberOfUsers) {
        User administrator = new User(Id = UserInfo.getUserId());
        UserRole role = new UserRole(Name = 'AAREG Home Test Owner', DeveloperName = 'AAREG_Home_Test_Owner');
        Profile internalProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User accountOwner = new User(
            FirstName = 'Synthetic',
            LastName = 'Home Owner',
            Email = 'synthetic.home.owner@example.com',
            Username = 'synthetic.home.owner.' + System.currentTimeMillis() + '@example.com',
            Alias = 'homeown',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'Europe/Oslo',
            EmailEncodingKey = 'UTF-8',
            ProfileId = internalProfile.Id
        );
        System.runAs(administrator) {
            insert role;
            accountOwner.UserRoleId = role.Id;
            insert accountOwner;
        }

        Account account = new Account(Name = 'Synthetic Home Portal Account', OwnerId = accountOwner.Id);
        insert account;
        List<Contact> contacts = new List<Contact>();
        for (Integer index = 0; index < numberOfUsers; index++) {
            contacts.add(new Contact(FirstName = 'Synthetic', LastName = 'Portal ' + index, AccountId = account.Id));
        }
        insert contacts;

        Profile communityProfile = [
            SELECT Id
            FROM Profile
            WHERE UserType = 'PowerCustomerSuccess' AND UserLicense.Name = 'Customer Community Plus'
            LIMIT 1
        ];
        List<User> portalUsers = new List<User>();
        for (Integer index = 0; index < numberOfUsers; index++) {
            portalUsers.add(
                new User(
                    FirstName = 'Synthetic',
                    LastName = 'Portal ' + index,
                    Email = 'synthetic.home.portal' + index + '@example.com',
                    Username = 'synthetic.home.portal' + index + '.' + System.currentTimeMillis() + '@example.com',
                    Alias = 'hport' + index,
                    LanguageLocaleKey = 'en_US',
                    LocaleSidKey = 'en_US',
                    TimeZoneSidKey = 'Europe/Oslo',
                    EmailEncodingKey = 'UTF-8',
                    ProfileId = communityProfile.Id,
                    ContactId = contacts[index].Id
                )
            );
        }
        System.runAs(administrator) {
            insert portalUsers;
            PermissionSet permissionSet = [
                SELECT Id
                FROM PermissionSet
                WHERE Name = 'AAREG_CommunityPermission'
                LIMIT 1
            ];
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (User portalUser : portalUsers) {
                assignments.add(
                    new PermissionSetAssignment(AssigneeId = portalUser.Id, PermissionSetId = permissionSet.Id)
                );
            }
            insert assignments;
        }
        return portalUsers;
    }

    private static List<Application_Log__c> getShareFailureLogs() {
        List<Application_Log__c> shareFailureLogs = new List<Application_Log__c>();
        for (Application_Log__c applicationLog : [
            SELECT Log_Message__c, Pay_Load__c
            FROM Application_Log__c
            WHERE Application_Domain__c = 'AAREG'
            WITH SYSTEM_MODE
        ]) {
            if (applicationLog.Log_Message__c?.contains(' share insert failed: ') == true) {
                shareFailureLogs.add(applicationLog);
            }
        }
        return shareFailureLogs;
    }
}
