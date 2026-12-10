/**
 * Behaviour tests for the Access Request record page overview.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 */
@IsTest
private with sharing class AAREG_RequestOverviewControllerTest {
    private static final String CASE_HANDLER_PERMISSION_SET = 'AAREG_Arbeidsforhold_Saksbehandling';

    private static void setOverviewFlag(Boolean enabled) {
        List<Feature_Flag__mdt> flags = new List<Feature_Flag__mdt>();
        if (enabled != null) {
            flags.add(
                new Feature_Flag__mdt(
                    MasterLabel = AAREG_RequestOverviewGate.ACCESS_REQUEST_OVERVIEW,
                    DeveloperName = AAREG_RequestOverviewGate.ACCESS_REQUEST_OVERVIEW,
                    Is_Enabled__c = enabled
                )
            );
        }
        CustomMetadataDAO.customMetadataRecordsMap.put(FeatureToggleBase.METADATA_QUERY, flags);
        AAREG_RequestOverviewGate.resetFeatureToggle();
    }

    private static Access_Request__c insertAccessRequest() {
        Account organisation = AAREG_TestDataFactory.getAccount();
        insert as system organisation;
        Access_Request__c accessRequest = new Access_Request__c(Account__c = organisation.Id);
        insert as system accessRequest;
        return accessRequest;
    }

    private static User createRestrictedOverviewUser() {
        User user;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            user = P360_TestDataFactory.createMinimumAccessUser();
        }
        PermissionSet overviewPermissions = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = :CASE_HANDLER_PERMISSION_SET
            LIMIT 1
        ];
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system new PermissionSetAssignment(
                AssigneeId = user.Id,
                PermissionSetId = overviewPermissions.Id
            );
        }
        return user;
    }

    private static Access_Request__c insertOverviewRecords(Id ownerId) {
        Account organisation = AAREG_TestDataFactory.getAccount();
        organisation.OwnerId = ownerId;
        insert as system organisation;
        Access_Request__c accessRequest = new Access_Request__c(
            Account__c = organisation.Id,
            OwnerId = ownerId,
            P360_Case_Number__c = 'synthetic-case-number'
        );
        insert as system accessRequest;
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            AccountId__c = String.valueOf(organisation.Id),
            OwnerId = ownerId
        );
        insert as system application;
        insert as system new Application_Decision__c(Application__c = application.Id);
        insert as system new Agreement__c(
            Access_Request__c = accessRequest.Id,
            OwnerId = ownerId,
            Status__c = 'Active'
        );
        return accessRequest;
    }

    /**
     * Verifies that the newest application and its related decision and agreement are summarised.
     * @since 2026-12
     */
    @IsTest
    static void caseHandlerSeesLatestApplicationDecisionAndAgreement() {
        setOverviewFlag(true);
        User caseHandler = P360_TestDataFactory.grantPermissionSetToRunningUser(CASE_HANDLER_PERMISSION_SET);
        Access_Request__c accessRequest = insertAccessRequest();
        Application__c olderApplication = new Application__c(
            Access_Request__c = accessRequest.Id,
            Account__c = accessRequest.Account__c,
            AccountId__c = String.valueOf(accessRequest.Account__c)
        );
        insert as system olderApplication;
        System.Test.setCreatedDate(olderApplication.Id, System.now().addDays(-1));
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            Account__c = accessRequest.Account__c,
            AccountId__c = String.valueOf(accessRequest.Account__c),
            Status__c = 'Approved',
            ApplicationSubmittedDate__c = Date.newInstance(2026, 11, 2),
            ApplicationDeadlineForReply__c = Date.newInstance(2026, 11, 20),
            CasehandlerOwner__c = UserInfo.getUserId()
        );
        insert as system application;
        Application_Decision__c decision = new Application_Decision__c(
            Application__c = application.Id,
            Decision_date__c = Date.newInstance(2026, 11, 25)
        );
        insert as system decision;
        Agreement__c agreement = new Agreement__c(
            Application__c = application.Id,
            Status__c = 'Active',
            APIAccess__c = true,
            OnlineAccess__c = true,
            isRevision__c = true,
            RevisionStartDate__c = Date.newInstance(2026, 12, 1)
        );
        insert as system agreement;

        Access_Request__c storedRequest = [
            SELECT Account__c
            FROM Access_Request__c
            WHERE Id = :accessRequest.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual(accessRequest.Account__c, storedRequest.Account__c, 'The organisation link is retained');

        AAREG_RequestOverview overview;
        System.runAs(caseHandler) {
            System.Test.startTest();
            overview = AAREG_RequestOverviewController.getOverview(accessRequest.Id);
            System.Test.stopTest();
        }

        Account organisation = [
            SELECT Name, INT_OrganizationNumber__c
            FROM Account
            WHERE Id = :accessRequest.Account__c
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual(organisation.Name, overview.organizationName, 'Organisation name is shown');
        System.Assert.areEqual(
            organisation.INT_OrganizationNumber__c,
            overview.organizationNumber,
            'Organisation number is shown'
        );
        System.Assert.isNotNull(overview.caseHandlerName, 'Case handler of the latest application is shown');
        System.Assert.areEqual(application.Id, overview.application.id, 'Latest application is summarised');
        System.Assert.isNotNull(overview.application.status, 'Application status label is shown');
        System.Assert.areEqual(
            Date.newInstance(2026, 11, 2),
            overview.application.submittedDate,
            'Submitted date is shown'
        );
        System.Assert.areEqual(Date.newInstance(2026, 11, 20), overview.application.deadline, 'Deadline is shown');
        System.Assert.areEqual(decision.Id, overview.decision.id, 'The decision is summarised');
        System.Assert.areEqual(
            Date.newInstance(2026, 11, 25),
            overview.decision.decisionDate,
            'Latest decision date is shown'
        );
        System.Assert.areEqual(false, overview.decision.releasedToP360, 'Decision not yet released to P360');
        System.Assert.areEqual(agreement.Id, overview.agreement.id, 'The agreement is summarised');
        System.Assert.isTrue(overview.agreement.apiAccess, 'API access is shown');
        System.Assert.isTrue(overview.agreement.onlineAccess, 'Online access is shown');
        System.Assert.isTrue(overview.agreement.inRevision, 'Revision state is shown');
        System.Assert.areEqual(
            Date.newInstance(2026, 12, 1),
            overview.agreement.revisionStartDate,
            'Revision start date is shown'
        );
    }

    /**
     * Verifies that missing related records produce empty cards, not a denial.
     * @since 2026-12
     */
    @IsTest
    static void accessRequestWithoutAgreementReturnsEmptyAgreementCard() {
        setOverviewFlag(true);
        User caseHandler = P360_TestDataFactory.grantPermissionSetToRunningUser(CASE_HANDLER_PERMISSION_SET);
        Access_Request__c accessRequest = insertAccessRequest();

        AAREG_RequestOverview overview;
        System.runAs(caseHandler) {
            overview = AAREG_RequestOverviewController.getOverview(accessRequest.Id);
        }

        System.Assert.isNull(overview.application, 'No application gives an empty application card');
        System.Assert.isNull(overview.decision, 'No decision gives an empty decision card');
        System.Assert.isNull(overview.agreement, 'No agreement gives an empty agreement card');
        System.Assert.isFalse(overview.agreementHidden, 'An empty agreement card is not an access problem');
    }

    /**
     * Verifies that direct requests cannot bypass a disabled flag.
     * @since 2026-12
     */
    @IsTest
    static void overviewIsClosedWhenFlagIsOff() {
        setOverviewFlag(false);
        User caseHandler = P360_TestDataFactory.grantPermissionSetToRunningUser(CASE_HANDLER_PERMISSION_SET);
        Access_Request__c accessRequest = insertAccessRequest();

        Boolean closed = false;
        System.runAs(caseHandler) {
            System.Assert.isFalse(
                AAREG_RequestOverviewController.getAvailability().get('enabled'),
                'Flag off means off'
            );
            try {
                AAREG_RequestOverviewController.getOverview(accessRequest.Id);
            } catch (AuraHandledException error) {
                closed = true;
            }
        }

        System.Assert.isTrue(closed, 'The server refuses the overview while the flag is off');
    }

    /**
     * Verifies that a missing flag fails closed for a case handler.
     * @since 2026-12
     */
    @IsTest
    static void missingFlagMeansOff() {
        setOverviewFlag(null);
        User caseHandler = P360_TestDataFactory.grantPermissionSetToRunningUser(CASE_HANDLER_PERMISSION_SET);

        System.runAs(caseHandler) {
            System.Assert.isFalse(
                AAREG_RequestOverviewController.getAvailability().get('enabled'),
                'A missing flag fails closed'
            );
        }
    }

    /**
     * Verifies that a user without the overview permission gets no data even when the flag is on.
     * @since 2026-12
     */
    @IsTest
    static void userWithoutOverviewPermissionGetsNoOverview() {
        setOverviewFlag(true);
        User minimumAccessUser;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        }
        Access_Request__c accessRequest = insertAccessRequest();

        Boolean refused = false;
        System.runAs(minimumAccessUser) {
            System.Assert.isFalse(
                AAREG_RequestOverviewController.getAvailability().get('enabled'),
                'The permission is required'
            );
            try {
                AAREG_RequestOverviewController.getOverview(accessRequest.Id);
            } catch (AuraHandledException error) {
                refused = true;
            }
        }

        System.Assert.isTrue(refused, 'An enabled flag does not bypass the permission');
    }

    /**
     * Verifies that an unreadable agreement is hidden while other cards remain available.
     * @since 2026-12-08
     */
    @IsTest
    static void unreadableAgreementIsHiddenWithoutHidingOtherCards() {
        setOverviewFlag(true);
        User restrictedUser = createRestrictedOverviewUser();
        Access_Request__c accessRequest = insertOverviewRecords(restrictedUser.Id);
        AAREG_RequestOverview overview;

        System.runAs(restrictedUser) {
            System.Assert.isTrue(
                AAREG_RequestOverviewController.getAvailability().get('enabled'),
                'The overview flag and capability are enabled for this restricted user'
            );
            System.Assert.isTrue(
                FeatureManagement.checkPermission('AAREG_Access_Request_Overview'),
                'The restricted user has the overview capability'
            );
            System.Assert.isTrue(
                Agreement__c.Access_Request__c.getDescribe().isAccessible(),
                'The capability permission set grants this lookup'
            );
            // Isolate the hidden-card branch because the capability permission set grants this lookup.
            AAREG_RequestOverviewController.unreadablePathsForTest.add('Agreement__c.Access_Request__c');
            System.Test.startTest();
            overview = AAREG_RequestOverviewController.getOverview(accessRequest.Id);
            System.Test.stopTest();
        }

        System.Assert.isTrue(overview.agreementHidden, 'Unreadable agreements are marked hidden');
        System.Assert.isNull(overview.agreement, 'An unreadable agreement is not returned');
        System.Assert.isNotNull(overview.application, 'The application card still loads');
        System.Assert.isNotNull(overview.decision, 'The decision card still loads');
    }

    /**
     * Verifies that an unreadable field is omitted while readable cards still load.
     * @since 2026-12-08
     */
    @IsTest
    static void unreadableHeaderFieldReturnsNullWithoutBlockingOtherCards() {
        setOverviewFlag(true);
        User restrictedUser = createRestrictedOverviewUser();
        Access_Request__c accessRequest = insertOverviewRecords(restrictedUser.Id);
        AAREG_RequestOverview overview;

        System.runAs(restrictedUser) {
            System.Assert.isTrue(
                AAREG_RequestOverviewController.getAvailability().get('enabled'),
                'The overview flag and capability are enabled for this restricted user'
            );
            System.Assert.isFalse(
                Access_Request__c.P360_Case_Number__c.getDescribe().isAccessible(),
                'The restricted user cannot read the P360 case number'
            );
            System.Test.startTest();
            overview = AAREG_RequestOverviewController.getOverview(accessRequest.Id);
            System.Test.stopTest();
        }

        Account organisation = [
            SELECT Name
            FROM Account
            WHERE Id = :accessRequest.Account__c
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual(
            organisation.Name,
            overview.organizationName,
            'The case handler can see the organisation'
        );
        System.Assert.isNull(overview.p360CaseNumber, 'Unreadable header fields return null');
        System.Assert.isNotNull(overview.application, 'The application card still loads');
        System.Assert.isNotNull(overview.decision, 'The decision card still loads');
        System.Assert.isNotNull(overview.agreement, 'The agreement card still loads');
    }

    /**
     * Verifies that the case-handler capability does not accept another object as the request.
     * @since 2026-12
     */
    @IsTest
    static void unrelatedRecordIdDoesNotRevealOverview() {
        setOverviewFlag(true);
        User caseHandler = P360_TestDataFactory.grantPermissionSetToRunningUser(CASE_HANDLER_PERMISSION_SET);

        System.runAs(caseHandler) {
            try {
                AAREG_RequestOverviewController.getOverview(caseHandler.Id);
                System.Assert.fail('Expected an Access Request access error.');
            } catch (AuraHandledException error) {
                System.Assert.areEqual(System.Label.AAREG_RequestOverview_NoAccess, error.getMessage());
            }
        }
    }
}
