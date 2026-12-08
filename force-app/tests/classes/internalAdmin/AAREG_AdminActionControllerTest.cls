/**
 * Tests for the Lightning controller of the operative actions in Arbeidsforhold Admin.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 * @see AAREG_AdminActionController
 */
@IsTest
private class AAREG_AdminActionControllerTest {
    @TestSetup
    static void setup() {
        insert as system AAREG_TestDataFactory.getAccount();
    }

    @IsTest
    static void noActionIsOfferedWhileTheFlagIsOff() {
        setOperativeActionsEnabled(false);
        User operator = createAdminUser(true);
        Application__c application = insertApplication(operator.Id);
        AAREG_AdminActionController.ActionContext context;
        AAREG_AdminActionController.ApplicationActions actions;

        System.Test.startTest();
        System.runAs(operator) {
            context = AAREG_AdminActionController.getActionContext();
            actions = AAREG_AdminActionController.getApplicationActions(application.Id);
        }
        System.Test.stopTest();

        System.Assert.isFalse(context.enabled);
        System.Assert.isFalse(context.canRetryJobs || context.canReleaseDecisions);
        System.Assert.isFalse(context.canChangeCaseHandler || context.canEndRevision);
        System.Assert.isTrue(actions.decisions.isEmpty());
    }

    @IsTest
    static void viewerSeesNoActions() {
        setOperativeActionsEnabled(true);
        User viewer = createAdminUser(false);
        AAREG_AdminActionController.ActionContext context;
        List<AAREG_AdminActionController.Option> handlers;

        System.Test.startTest();
        System.runAs(viewer) {
            context = AAREG_AdminActionController.getActionContext();
            handlers = AAREG_AdminActionController.getCaseHandlers();
        }
        System.Test.stopTest();

        System.Assert.isTrue(context.enabled);
        System.Assert.isFalse(context.canRetryJobs || context.canReleaseDecisions);
        System.Assert.isFalse(context.canChangeCaseHandler || context.canEndRevision);
        System.Assert.isTrue(handlers.isEmpty());
    }

    @IsTest
    static void operatorSeesTheTargetsOnAnApplication() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        Application__c application = insertApplication(operator.Id);
        Application_Decision__c decision = new Application_Decision__c(
            Application__c = application.Id,
            Decision_date__c = Date.today()
        );
        insert as system decision;
        Agreement__c agreement = AAREG_TestDataFactory.getAgreement([SELECT Id FROM Account LIMIT 1].Id);
        agreement.Application__c = application.Id;
        agreement.Status__c = 'Under review';
        agreement.isRevision__c = true;
        agreement.OwnerId = operator.Id;
        insert as system agreement;
        AAREG_AdminActionController.ApplicationActions actions;

        System.Test.startTest();
        System.runAs(operator) {
            actions = AAREG_AdminActionController.getApplicationActions(application.Id);
        }
        System.Test.stopTest();

        System.Assert.isTrue(actions.context.canRetryJobs && actions.context.canReleaseDecisions);
        System.Assert.isTrue(actions.context.canChangeCaseHandler && actions.context.canEndRevision);
        System.Assert.areEqual(1, actions.decisions.size());
        System.Assert.areEqual(decision.Id, actions.decisions[0].id);
        System.Assert.isFalse(actions.decisions[0].released);
        System.Assert.areEqual(1, actions.agreementsUnderRevision.size());
        System.Assert.areEqual(agreement.Id, actions.agreementsUnderRevision[0].id);
        System.Assert.isNotNull(actions.agreementsUnderRevision[0].lastModified);
    }

    /**
     * Keeps the oldest unreleased decision selectable when newer released decisions exceed the target limit.
     *
     * @since 2026-12-08
     */
    @IsTest
    static void olderUnreleasedDecisionIsNotHiddenByNewerReleasedDecisions() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        Application__c application = insertApplication(operator.Id);
        Application_Decision__c unreleased = new Application_Decision__c(
            Application__c = application.Id,
            Decision_date__c = Date.today()
        );
        insert as system unreleased;
        System.Test.setCreatedDate(unreleased.Id, Datetime.newInstance(2020, 1, 1, 0, 0, 0));

        List<Application_Decision__c> released = new List<Application_Decision__c>();
        for (Integer index = 0; index < 50; index++) {
            released.add(
                new Application_Decision__c(
                    Application__c = application.Id,
                    Decision_date__c = Date.today(),
                    Ready_For_P360_Archive__c = true
                )
            );
        }
        insert as system released;

        AAREG_AdminActionController.ApplicationActions actions;
        System.Test.startTest();
        System.runAs(operator) {
            actions = AAREG_AdminActionController.getApplicationActions(application.Id);
        }
        System.Test.stopTest();

        System.Assert.areEqual(50, actions.decisions.size(), 'The target list remains capped');
        System.Assert.areEqual(unreleased.Id, actions.decisions[0].id, 'The unreleased target comes first');
        System.Assert.isFalse(actions.decisions[0].released, 'The available decision remains actionable');
    }

    @IsTest
    static void rejectedRequestsReturnTheServiceCode() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        String message;

        System.Test.startTest();
        System.runAs(operator) {
            try {
                AAREG_AdminActionController.releaseDecisions(
                    new List<Id>(),
                    AAREG_AdminActionService.REASON_OPERATIONAL_FOLLOW_UP
                );
            } catch (AuraHandledException error) {
                message = error.getMessage();
            }
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_NO_RECORDS, message);
    }

    @IsTest
    static void operatorGetsCaseHandlersAndServiceCodesForSingleRecordActions() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        Application__c application = insertApplication(operator.Id);
        List<AAREG_AdminActionController.Option> handlers;
        List<String> messages = new List<String>();

        System.Test.startTest();
        System.runAs(operator) {
            handlers = AAREG_AdminActionController.getCaseHandlers();
            try {
                AAREG_AdminActionController.changeCaseHandler(application.Id, operator.Id, ' ');
            } catch (AuraHandledException error) {
                messages.add(error.getMessage());
            }
            try {
                AAREG_AdminActionController.endAgreementRevision(
                    application.Id,
                    'Terminated',
                    System.now(),
                    AAREG_AdminActionService.REASON_OPERATIONAL_FOLLOW_UP
                );
            } catch (AuraHandledException error) {
                messages.add(error.getMessage());
            }
        }
        System.Test.stopTest();

        System.Assert.isNotNull(handlers);
        System.Assert.areEqual(
            new List<String>{
                AAREG_AdminActionService.CODE_JUSTIFICATION_REQUIRED,
                AAREG_AdminActionService.CODE_OUTCOME_NOT_SUPPORTED
            },
            messages
        );
    }

    @IsTest
    static void operatorRetriesAJobThroughTheController() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        Access_Request__c accessRequest = new Access_Request__c(OwnerId = operator.Id);
        insert as system accessRequest;
        P360_Archive_Job__c job = new P360_Archive_Job__c(
            Access_Request__c = accessRequest.Id,
            Idempotency_Key__c = 'admin-controller-' + accessRequest.Id,
            Status__c = 'Failed',
            Archive_Event_Type__c = 'ApplicationDocument',
            Attempt_Count__c = 1,
            Correlation_Id__c = 'admin-controller-test'
        );
        insert as system job;
        List<AAREG_AdminActionService.ActionResult> results;

        System.Test.startTest();
        System.runAs(operator) {
            results = AAREG_AdminActionController.retryP360Jobs(
                new List<Id>{ job.Id },
                AAREG_AdminActionService.REASON_OPERATIONAL_FOLLOW_UP
            );
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, results[0].outcome);
    }

    private static void setOperativeActionsEnabled(Boolean enabled) {
        CustomMetadataDAO.customMetadataRecordsMap.put(
            FeatureToggleBase.METADATA_QUERY,
            new List<Feature_Flag__mdt>{
                new Feature_Flag__mdt(
                    MasterLabel = AAREG_AdminOperativeActionsGate.OPERATIVE_ACTIONS,
                    DeveloperName = AAREG_AdminOperativeActionsGate.OPERATIVE_ACTIONS,
                    Description__c = 'Test fixture.',
                    Is_Enabled__c = enabled
                )
            }
        );
        AAREG_AdminOperativeActionsGate.resetFeatureToggle();
    }

    private static User createAdminUser(Boolean withOperations) {
        User user;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            user = P360_TestDataFactory.createMinimumAccessUser();
            List<String> names = new List<String>{ 'AAREG_Admin_Viewer' };
            if (withOperations) {
                names.add('AAREG_Admin_Operations');
            }
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet permissionSet : [SELECT Id FROM PermissionSet WHERE Name IN :names WITH SYSTEM_MODE]) {
                assignments.add(new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = permissionSet.Id));
            }
            insert as system assignments;
        }
        return user;
    }

    private static Application__c insertApplication(Id ownerId) {
        Access_Request__c accessRequest = new Access_Request__c(OwnerId = ownerId);
        insert as system accessRequest;
        Application__c application = new Application__c(Access_Request__c = accessRequest.Id, OwnerId = ownerId);
        insert as system application;
        return application;
    }
}
