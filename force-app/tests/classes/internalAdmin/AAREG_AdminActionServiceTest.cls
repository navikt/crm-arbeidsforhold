/**
 * Tests for the operative actions in Arbeidsforhold Admin and their audit trail.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 * @see AAREG_AdminActionService
 */
@IsTest
private class AAREG_AdminActionServiceTest {
    private static final String JUSTIFICATION = AAREG_AdminActionService.REASON_OPERATIONAL_FOLLOW_UP;

    @TestSetup
    static void setup() {
        insert as system AAREG_TestDataFactory.getAccount();
    }

    @IsTest
    static void actionsAreRejectedWithoutAuditWhenTheFlagIsOff() {
        setOperativeActionsEnabled(false);
        User operator = createAdminUser(true);
        String code;

        System.Test.startTest();
        System.runAs(operator) {
            P360_Archive_Job__c job = insertJob('Failed');
            try {
                AAREG_AdminActionService.retryP360Jobs(new List<Id>{ job.Id }, JUSTIFICATION);
            } catch (AAREG_AdminActionService.ActionException error) {
                code = error.code;
            }
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_FEATURE_OFF, code);
        System.Assert.areEqual(0, countAudits(), 'Nothing is audited while the actions are off');
    }

    @IsTest
    static void actionsRequireAJustification() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        String code;

        System.Test.startTest();
        System.runAs(operator) {
            P360_Archive_Job__c job = insertJob('Failed');
            try {
                AAREG_AdminActionService.retryP360Jobs(new List<Id>{ job.Id }, '   ');
            } catch (AAREG_AdminActionService.ActionException error) {
                code = error.code;
            }
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_JUSTIFICATION_REQUIRED, code);
        System.Assert.areEqual(0, countAudits());
    }

    /**
     * Rejects arbitrary free text before it can change a target or enter the audit trail.
     *
     * @since 2026-12
     */
    @IsTest
    static void arbitraryFreeTextIsRejectedAndNotStored() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        P360_Archive_Job__c job = insertJobAsSystem('Failed', operator.Id);
        String code;

        System.Test.startTest();
        System.runAs(operator) {
            try {
                AAREG_AdminActionService.retryP360Jobs(new List<Id>{ job.Id }, 'Requested by the case handling team');
            } catch (AAREG_AdminActionService.ActionException error) {
                code = error.code;
            }
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_JUSTIFICATION_NOT_ALLOWED, code);
        System.Assert.areEqual('Failed', reloadJob(job.Id).Status__c, 'An unsupported reason cannot change the job');
        System.Assert.areEqual(0, countAudits(), 'Unsupported free text is not stored');
    }

    @IsTest
    static void bulkActionsAreLimitedTo200Records() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        List<Id> jobIds = new List<Id>();
        String fakeIdPrefix = P360_Archive_Job__c.SObjectType.getDescribe().getKeyPrefix();
        for (Integer index = 0; index <= AAREG_AdminActionService.MAX_RECORDS; index++) {
            jobIds.add(Id.valueOf(fakeIdPrefix + String.valueOf(index).leftPad(12, '0')));
        }
        String code;

        System.Test.startTest();
        System.runAs(operator) {
            try {
                AAREG_AdminActionService.retryP360Jobs(jobIds, JUSTIFICATION);
            } catch (AAREG_AdminActionService.ActionException error) {
                code = error.code;
            }
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_TOO_MANY_RECORDS, code);
        System.Assert.areEqual(0, countAudits());
    }

    @IsTest
    static void viewerWithoutTheCustomPermissionGetsOneDeniedAuditPerRequest() {
        setOperativeActionsEnabled(true);
        User viewer = createAdminUser(false);
        List<AAREG_AdminActionService.ActionResult> results;
        List<Id> jobIds = new List<Id>();
        for (Integer index = 0; index < 3; index++) {
            jobIds.add(insertJobAsSystem('Failed', viewer.Id).Id);
        }

        System.Test.startTest();
        System.runAs(viewer) {
            results = AAREG_AdminActionService.retryP360Jobs(jobIds, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(3, results.size());
        for (AAREG_AdminActionService.ActionResult result : results) {
            System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_DENIED, result.outcome);
            System.Assert.areEqual(AAREG_AdminActionService.CODE_NO_PERMISSION, result.code);
        }
        System.Assert.areEqual('Failed', reloadJob(jobIds[0]).Status__c, 'A denied retry leaves the job unchanged');
        AAREG_Admin_Action__c audit = singleAudit();
        System.Assert.areEqual(AAREG_AdminActionService.ACTION_RETRY_JOB, audit.Action__c);
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_DENIED, audit.Outcome__c);
        System.Assert.areEqual(AAREG_AdminActionService.CODE_NO_PERMISSION, audit.Reason__c);
        System.Assert.isNull(audit.Target_Record_Id__c, 'A denied request is audited once, not per target');
        System.Assert.areEqual('3 targets', audit.Detail__c);
        System.Assert.areEqual(viewer.Id, audit.CreatedById, 'The actor is the running user');
    }

    @IsTest
    static void deniedRequestsDoNotReadTheTargets() {
        setOperativeActionsEnabled(true);
        User viewer = createAdminUser(false);
        Id missingJobId = Id.valueOf(P360_Archive_Job__c.SObjectType.getDescribe().getKeyPrefix() + '000000000001');
        List<AAREG_AdminActionService.ActionResult> results;

        System.Test.startTest();
        System.runAs(viewer) {
            results = AAREG_AdminActionService.retryP360Jobs(new List<Id>{ missingJobId }, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(
            AAREG_AdminActionService.CODE_NO_PERMISSION,
            results[0].code,
            'The permission is checked before the target is looked up'
        );
    }

    @IsTest
    static void operatorCannotEditTheTargetsDirectlyButTheActionSucceeds() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        P360_Archive_Job__c job = insertJobAsSystem('Failed', operator.Id);
        Application_Decision__c decision = insertDecision(operator.Id);
        Application__c application = insertApplication(operator.Id);
        Agreement__c agreement = insertAgreementUnderRevision(operator.Id);
        List<Database.SaveResult> direct;
        List<AAREG_AdminActionService.ActionResult> results;

        System.Test.startTest();
        System.runAs(operator) {
            direct = Database.update(
                new List<SObject>{
                    new P360_Archive_Job__c(Id = job.Id, Next_Attempt_Date__c = null),
                    new Application_Decision__c(Id = decision.Id, Ready_For_P360_Archive__c = true),
                    new Application__c(Id = application.Id, CasehandlerOwner__c = operator.Id),
                    new Agreement__c(Id = agreement.Id, isRevision__c = false)
                },
                false,
                AccessLevel.USER_MODE
            );
            results = AAREG_AdminActionService.retryP360Jobs(new List<Id>{ job.Id }, JUSTIFICATION);
        }
        System.Test.stopTest();

        for (Database.SaveResult result : direct) {
            System.Assert.isFalse(result.isSuccess(), 'Operations cannot edit action fields outside the actions');
        }
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, results[0].outcome);
        System.Assert.areEqual('Pending', reloadJob(job.Id).Status__c);
    }

    /**
     * Rejects oversized free text before it can change a target or enter the audit trail.
     *
     * @since 2026-12
     */
    @IsTest
    static void longFreeTextIsRejectedBeforeItCanChangeATarget() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        P360_Archive_Job__c job = insertJobAsSystem('Failed', operator.Id);
        String code;

        System.Test.startTest();
        System.runAs(operator) {
            try {
                AAREG_AdminActionService.retryP360Jobs(
                    new List<Id>{ job.Id },
                    'x'.repeat(AAREG_AdminActionService.MAX_JUSTIFICATION_LENGTH + 1)
                );
            } catch (AAREG_AdminActionService.ActionException error) {
                code = error.code;
            }
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_JUSTIFICATION_TOO_LONG, code);
        System.Assert.areEqual('Failed', reloadJob(job.Id).Status__c);
        System.Assert.areEqual(0, countAudits(), 'Long free text is not stored');
    }

    @IsTest
    static void adminUsersCannotChangeOrDeleteAuditRecords() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        P360_Archive_Job__c job = insertJobAsSystem('Failed', operator.Id);
        Database.SaveResult changed;
        Database.DeleteResult deleted;

        System.Test.startTest();
        System.runAs(operator) {
            AAREG_AdminActionService.retryP360Jobs(new List<Id>{ job.Id }, JUSTIFICATION);
            AAREG_Admin_Action__c audit = [SELECT Id FROM AAREG_Admin_Action__c WITH USER_MODE LIMIT 1];
            changed = Database.update(
                new AAREG_Admin_Action__c(Id = audit.Id, Outcome__c = 'Failed'),
                false,
                AccessLevel.USER_MODE
            );
            deleted = Database.delete(audit, false, AccessLevel.USER_MODE);
        }
        System.Test.stopTest();

        System.Assert.isFalse(changed.isSuccess(), 'Audit records are read-only for admin users');
        System.Assert.isFalse(deleted.isSuccess(), 'Audit records cannot be deleted by admin users');
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, singleAudit().Outcome__c);
    }

    @IsTest
    static void operatorRetriesAFailedJobAndTheRetryIsAudited() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        List<AAREG_AdminActionService.ActionResult> results;
        P360_Archive_Job__c job;

        System.Test.startTest();
        System.runAs(operator) {
            job = insertJob('Manual Review');
            results = AAREG_AdminActionService.retryP360Jobs(new List<Id>{ job.Id }, '  ' + JUSTIFICATION + '  ');
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, results[0].outcome);
        P360_Archive_Job__c stored = reloadJob(job.Id);
        System.Assert.areEqual('Pending', stored.Status__c);
        System.Assert.isNull(stored.Next_Attempt_Date__c);
        System.Assert.isNull(stored.Lease_Expires_Date__c);
        AAREG_Admin_Action__c audit = singleAudit();
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, audit.Outcome__c);
        System.Assert.areEqual(String.valueOf(job.Id), audit.Target_Record_Id__c);
        System.Assert.areEqual(
            System.Label.AAREG_AdminAction_Reason_OperationalFollowUp,
            audit.Justification__c,
            'The selected reason is stored as a fixed label'
        );
        System.Assert.areEqual(operator.Id, audit.CreatedById);
    }

    @IsTest
    static void succeededJobsAreNotRetried() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        List<AAREG_AdminActionService.ActionResult> results;
        P360_Archive_Job__c job;

        System.Test.startTest();
        System.runAs(operator) {
            job = insertJob('Succeeded');
            results = AAREG_AdminActionService.retryP360Jobs(new List<Id>{ job.Id }, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_FAILED, results[0].outcome);
        System.Assert.areEqual(AAREG_AdminActionService.CODE_NOT_ELIGIBLE, results[0].code);
        System.Assert.areEqual('Succeeded', reloadJob(job.Id).Status__c);
        System.Assert.areEqual(AAREG_AdminActionService.CODE_NOT_ELIGIBLE, singleAudit().Reason__c);
    }

    /** An already queued decision document keeps its original job when the decision is released. */
    @IsTest
    static void operatorReleasesADecisionWithoutReplacingItsExistingJob() {
        setOperativeActionsEnabled(true);
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User operator = createAdminUser(true);
        List<AAREG_AdminActionService.ActionResult> results;
        Application_Decision__c decision = insertDecision(operator.Id);
        Id accessRequestId = [
            SELECT Application__r.Access_Request__c
            FROM Application_Decision__c
            WHERE Id = :decision.Id
            WITH SYSTEM_MODE
        ]
        .Application__r.Access_Request__c;
        Id originalJobId = P360_ArchiveJobService.getOrCreateDecisionDocumentJob(
                accessRequestId,
                decision.Id,
                'existing-job'
            )
            .Id;

        System.Test.startTest();
        System.runAs(operator) {
            results = AAREG_AdminActionService.releaseDecisions(new List<Id>{ decision.Id }, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, results[0].outcome);
        System.Assert.isTrue(reloadDecision(decision.Id).Ready_For_P360_Archive__c);
        List<P360_Archive_Job__c> jobs = [
            SELECT Id, Correlation_Id__c
            FROM P360_Archive_Job__c
            WHERE Application_Decision__c = :decision.Id
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, jobs.size());
        System.Assert.areEqual(originalJobId, jobs[0].Id);
        System.Assert.areEqual('existing-job', jobs[0].Correlation_Id__c);
        AAREG_Admin_Action__c audit = singleAudit();
        System.Assert.areEqual(AAREG_AdminActionService.ACTION_RELEASE_DECISION, audit.Action__c);
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, audit.Outcome__c);
    }

    /** Releases a full action batch and persists one document job and audit for each decision. */
    @IsTest
    static void operatorReleases200DecisionsWithOneDocumentJobAndAuditEach() {
        setOperativeActionsEnabled(true);
        P360_TestDataFactory.setArchiveProcessingEnabled(true);
        User operator = createAdminUser(true);
        Application__c application = insertApplication(operator.Id);
        List<Application_Decision__c> decisions = new List<Application_Decision__c>();
        for (Integer index = 0; index < 200; index++) {
            decisions.add(
                new Application_Decision__c(
                    Application__c = application.Id,
                    Decision_date__c = Date.today(),
                    Decision_description__c = 'Approved for archive'
                )
            );
        }
        insert as system decisions;

        List<Id> decisionIds = new List<Id>();
        Set<String> auditTargetIds = new Set<String>();
        for (Application_Decision__c decision : decisions) {
            decisionIds.add(decision.Id);
            auditTargetIds.add(String.valueOf(decision.Id));
        }

        List<AAREG_AdminActionService.ActionResult> results;
        System.Test.startTest();
        System.runAs(operator) {
            results = AAREG_AdminActionService.releaseDecisions(decisionIds, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(200, results.size());
        for (AAREG_AdminActionService.ActionResult result : results) {
            System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, result.outcome);
        }
        System.Assert.areEqual(
            200,
            [
                SELECT COUNT()
                FROM Application_Decision__c
                WHERE Id IN :decisionIds AND Ready_For_P360_Archive__c = TRUE
                WITH SYSTEM_MODE
            ]
        );
        List<P360_Archive_Job__c> jobs = [
            SELECT Application_Decision__c, Access_Request__c, Archive_Event_Type__c, Status__c
            FROM P360_Archive_Job__c
            WHERE Application_Decision__c IN :decisionIds
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(200, jobs.size());
        Set<Id> queuedDecisionIds = new Set<Id>();
        for (P360_Archive_Job__c job : jobs) {
            queuedDecisionIds.add(job.Application_Decision__c);
            System.Assert.areEqual(application.Access_Request__c, job.Access_Request__c);
            System.Assert.areEqual('DecisionDocument', job.Archive_Event_Type__c);
            System.Assert.areEqual('Pending', job.Status__c);
        }
        System.Assert.areEqual(new Set<Id>(decisionIds), queuedDecisionIds);

        String releaseAction = AAREG_AdminActionService.ACTION_RELEASE_DECISION;
        String succeeded = AAREG_AdminActionService.OUTCOME_SUCCEEDED;
        Set<String> auditedDecisionIds = new Set<String>();
        for (AAREG_Admin_Action__c audit : [
            SELECT Target_Record_Id__c
            FROM AAREG_Admin_Action__c
            WHERE Target_Record_Id__c IN :auditTargetIds AND Action__c = :releaseAction AND Outcome__c = :succeeded
            WITH SYSTEM_MODE
        ]) {
            auditedDecisionIds.add(audit.Target_Record_Id__c);
        }
        System.Assert.areEqual(200, countAudits());
        System.Assert.areEqual(auditTargetIds, auditedDecisionIds);
    }

    @IsTest
    static void decisionsAreNotReleasedWhileArchiveProcessingIsOff() {
        setOperativeActionsEnabled(true);
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        User operator = createAdminUser(true);
        List<AAREG_AdminActionService.ActionResult> results;
        Application_Decision__c decision;

        System.Test.startTest();
        System.runAs(operator) {
            decision = insertDecision(operator.Id);
            results = AAREG_AdminActionService.releaseDecisions(new List<Id>{ decision.Id }, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_ARCHIVE_PROCESSING_OFF, results[0].code);
        System.Assert.isFalse(reloadDecision(decision.Id).Ready_For_P360_Archive__c);
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_FAILED, singleAudit().Outcome__c);
    }

    @IsTest
    static void operatorChangesTheCaseHandlerToAnEligibleCaseworker() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        User caseworker = createCaseworker(true);
        AAREG_AdminActionService.ActionResult result;
        Application__c application;

        System.Test.startTest();
        System.runAs(operator) {
            application = insertApplication(operator.Id);
            result = AAREG_AdminActionService.changeCaseHandler(application.Id, caseworker.Id, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, result.outcome);
        Application__c stored = [
            SELECT CasehandlerOwner__c, applicationOwner__c
            FROM Application__c
            WHERE Id = :application.Id
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(caseworker.Id, stored.CasehandlerOwner__c);
        System.Assert.areEqual('Admin Caseworker', stored.applicationOwner__c);
        AAREG_Admin_Action__c audit = singleAudit();
        System.Assert.areEqual(AAREG_AdminActionService.ACTION_CHANGE_CASE_HANDLER, audit.Action__c);
        System.Assert.areEqual(String.valueOf(caseworker.Id), audit.Detail__c, 'The new case handler is recorded');
    }

    /** A missing selection cannot clear an existing handler even when eligible handlers are available. */
    @IsTest
    static void missingCaseHandlerDoesNotClearAnExistingHandler() {
        setOperativeActionsEnabled(true);
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        User operator = createAdminUser(true);
        User caseworker = createCaseworker(true);
        Application__c application = insertApplication(operator.Id);
        update as system new Application__c(
            Id = application.Id,
            CasehandlerOwner__c = caseworker.Id,
            applicationOwner__c = 'Existing handler'
        );

        AAREG_AdminActionService.ActionResult result;
        System.Test.startTest();
        System.runAs(operator) {
            result = AAREG_AdminActionService.changeCaseHandler(application.Id, null, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_HANDLER_NOT_ELIGIBLE, result.code);
        Application__c stored = [
            SELECT CasehandlerOwner__c, applicationOwner__c
            FROM Application__c
            WHERE Id = :application.Id
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(caseworker.Id, stored.CasehandlerOwner__c);
        System.Assert.areEqual('Existing handler', stored.applicationOwner__c);
        AAREG_Admin_Action__c audit = singleAudit();
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_FAILED, audit.Outcome__c);
        System.Assert.areEqual(result.code, audit.Reason__c);
    }

    /** The action permission allows the system write only where record sharing grants Edit. */
    @IsTest
    static void operatorCanChangeHandlerWithEditSharingButNotReadSharing() {
        setOperativeActionsEnabled(true);
        P360_TestDataFactory.setArchiveProcessingEnabled(false);
        User operator = createAdminUser(true);
        User caseworker = createCaseworker(true);
        Id ownerId = UserInfo.getUserId();
        Application__c readShared = insertApplication(ownerId);
        Application__c editShared = insertApplication(ownerId);
        insert as system new List<Application__Share>{
            new Application__Share(
                ParentId = readShared.Id,
                UserOrGroupId = operator.Id,
                AccessLevel = 'Read',
                RowCause = Schema.Application__Share.RowCause.Manual
            ),
            new Application__Share(
                ParentId = editShared.Id,
                UserOrGroupId = operator.Id,
                AccessLevel = 'Edit',
                RowCause = Schema.Application__Share.RowCause.Manual
            )
        };

        Set<Id> applicationIds = new Set<Id>{ readShared.Id, editShared.Id };
        AAREG_AdminActionService.ActionResult readResult;
        AAREG_AdminActionService.ActionResult editResult;
        System.Test.startTest();
        System.runAs(operator) {
            System.Assert.areEqual(
                2,
                [SELECT COUNT() FROM Application__c WHERE Id IN :applicationIds WITH USER_MODE],
                'The operator must be able to read both applications'
            );
            readResult = AAREG_AdminActionService.changeCaseHandler(readShared.Id, caseworker.Id, JUSTIFICATION);
            editResult = AAREG_AdminActionService.changeCaseHandler(editShared.Id, caseworker.Id, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_FAILED, readResult.outcome);
        System.Assert.areEqual(AAREG_AdminActionService.CODE_SAVE_FAILED, readResult.code);
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, editResult.outcome);
        Map<Id, Application__c> stored = new Map<Id, Application__c>(
            [
                SELECT CasehandlerOwner__c, applicationOwner__c
                FROM Application__c
                WHERE Id IN :applicationIds
                WITH SYSTEM_MODE
            ]
        );
        System.Assert.isNull(stored.get(readShared.Id).CasehandlerOwner__c);
        System.Assert.isNull(stored.get(readShared.Id).applicationOwner__c);
        System.Assert.areEqual(caseworker.Id, stored.get(editShared.Id).CasehandlerOwner__c);

        Map<String, AAREG_Admin_Action__c> audits = new Map<String, AAREG_Admin_Action__c>();
        for (AAREG_Admin_Action__c audit : [
            SELECT Target_Record_Id__c, Action__c, Outcome__c, Reason__c, CreatedById
            FROM AAREG_Admin_Action__c
            WITH SYSTEM_MODE
        ]) {
            audits.put(audit.Target_Record_Id__c, audit);
        }
        System.Assert.areEqual(2, audits.size());
        AAREG_Admin_Action__c failureAudit = audits.get(String.valueOf(readShared.Id));
        System.Assert.areEqual(AAREG_AdminActionService.ACTION_CHANGE_CASE_HANDLER, failureAudit.Action__c);
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_FAILED, failureAudit.Outcome__c);
        System.Assert.areEqual(readResult.code, failureAudit.Reason__c);
        System.Assert.areEqual(operator.Id, failureAudit.CreatedById);
        System.Assert.areEqual(
            AAREG_AdminActionService.OUTCOME_SUCCEEDED,
            audits.get(String.valueOf(editShared.Id)).Outcome__c
        );
    }

    @IsTest
    static void caseHandlerMustBelongToTheCaseHandlingGroups() {
        setOperativeActionsEnabled(true);
        User operator = createAdminUser(true);
        User outsider = createCaseworker(false);
        AAREG_AdminActionService.ActionResult result;
        Application__c application;

        System.Test.startTest();
        System.runAs(operator) {
            application = insertApplication(operator.Id);
            result = AAREG_AdminActionService.changeCaseHandler(application.Id, outsider.Id, JUSTIFICATION);
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_HANDLER_NOT_ELIGIBLE, result.code);
        System.Assert.isNull(
            [SELECT CasehandlerOwner__c FROM Application__c WHERE Id = :application.Id WITH SYSTEM_MODE]
            .CasehandlerOwner__c
        );
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_FAILED, singleAudit().Outcome__c);
    }

    @IsTest
    static void operatorEndsARevisionAsContinued() {
        setOperativeActionsEnabled(true);
        setRevisionOutcomeEnabled(true);
        User operator = createAdminUser(true);
        Agreement__c agreement = insertAgreementUnderRevision(operator.Id);
        AAREG_AdminActionService.ActionResult result;

        System.Test.startTest();
        System.runAs(operator) {
            result = AAREG_AdminActionService.endAgreementRevision(
                agreement.Id,
                AAREG_AgreementRevisionService.OUTCOME_CONTINUED,
                lastModified(agreement.Id),
                JUSTIFICATION
            );
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_SUCCEEDED, result.outcome);
        Agreement__c stored = [
            SELECT isRevision__c, Status__c, LastRevisionOutcome__c, LastRevisionReason__c
            FROM Agreement__c
            WHERE Id = :agreement.Id
            WITH SYSTEM_MODE
        ];
        System.Assert.isFalse(stored.isRevision__c);
        System.Assert.areEqual('Active', stored.Status__c);
        System.Assert.areEqual('Continued', stored.LastRevisionOutcome__c);
        System.Assert.areEqual(
            System.Label.AAREG_AdminAction_Reason_OperationalFollowUp,
            stored.LastRevisionReason__c,
            'The agreement stores a predefined reason, never user-supplied free text'
        );
        AAREG_Admin_Action__c audit = singleAudit();
        System.Assert.areEqual(AAREG_AdminActionService.ACTION_END_REVISION, audit.Action__c);
        System.Assert.areEqual('Continued', audit.Detail__c);
    }

    @IsTest
    static void terminationIsNotAvailableFromAdmin() {
        setOperativeActionsEnabled(true);
        setRevisionOutcomeEnabled(true);
        User operator = createAdminUser(true);
        Agreement__c agreement = insertAgreementUnderRevision(operator.Id);
        String code;

        System.Test.startTest();
        System.runAs(operator) {
            try {
                AAREG_AdminActionService.endAgreementRevision(
                    agreement.Id,
                    AAREG_AgreementRevisionService.OUTCOME_TERMINATED,
                    lastModified(agreement.Id),
                    JUSTIFICATION
                );
            } catch (AAREG_AdminActionService.ActionException error) {
                code = error.code;
            }
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_OUTCOME_NOT_SUPPORTED, code);
        System.Assert.isTrue(
            [SELECT isRevision__c FROM Agreement__c WHERE Id = :agreement.Id WITH SYSTEM_MODE].isRevision__c
        );
    }

    @IsTest
    static void revisionIsNotEndedWhileStructuredOutcomeIsOff() {
        setOperativeActionsEnabled(true);
        setRevisionOutcomeEnabled(false);
        User operator = createAdminUser(true);
        Agreement__c agreement = insertAgreementUnderRevision(operator.Id);
        AAREG_AdminActionService.ActionResult result;

        System.Test.startTest();
        System.runAs(operator) {
            result = AAREG_AdminActionService.endAgreementRevision(
                agreement.Id,
                AAREG_AgreementRevisionService.OUTCOME_CHANGED,
                lastModified(agreement.Id),
                JUSTIFICATION
            );
        }
        System.Test.stopTest();

        System.Assert.areEqual(AAREG_AdminActionService.CODE_REVISION_OUTCOME_OFF, result.code);
        System.Assert.isTrue(
            [SELECT isRevision__c FROM Agreement__c WHERE Id = :agreement.Id WITH SYSTEM_MODE].isRevision__c
        );
        System.Assert.areEqual(AAREG_AdminActionService.OUTCOME_FAILED, singleAudit().Outcome__c);
    }

    @IsTest
    static void adminPermissionSetsGrantNoEditOnActionTargets() {
        User operator = createAdminUser(true);

        System.Test.startTest();
        Boolean canEdit;
        System.runAs(operator) {
            canEdit =
                Schema.SObjectType.P360_Archive_Job__c.isUpdateable() ||
                Schema.SObjectType.Application__c.isUpdateable() ||
                Schema.SObjectType.Agreement__c.isUpdateable() ||
                Schema.SObjectType.Application_Decision__c.fields.Ready_For_P360_Archive__c.isUpdateable();
        }
        System.Test.stopTest();

        System.Assert.isFalse(canEdit, 'Viewer and Operations read only; the actions write');
    }

    static void setOperativeActionsEnabled(Boolean enabled) {
        putFeatureFlag(AAREG_AdminOperativeActionsGate.OPERATIVE_ACTIONS, enabled);
    }

    static void setRevisionOutcomeEnabled(Boolean enabled) {
        putFeatureFlag(AAREG_AgreementRevisionGate.STRUCTURED_OUTCOME, enabled);
    }

    private static void putFeatureFlag(String developerName, Boolean enabled) {
        List<Feature_Flag__mdt> flags = new List<Feature_Flag__mdt>();
        List<SObject> existing = CustomMetadataDAO.customMetadataRecordsMap.get(FeatureToggleBase.METADATA_QUERY);
        for (SObject record : existing == null ? new List<SObject>() : existing) {
            Feature_Flag__mdt flag = (Feature_Flag__mdt) record;
            if (flag.DeveloperName != developerName) {
                flags.add(flag);
            }
        }
        flags.add(
            new Feature_Flag__mdt(
                MasterLabel = developerName,
                DeveloperName = developerName,
                Description__c = 'Test fixture.',
                Is_Enabled__c = enabled
            )
        );
        CustomMetadataDAO.customMetadataRecordsMap.put(FeatureToggleBase.METADATA_QUERY, flags);
        AAREG_AdminOperativeActionsGate.resetFeatureToggle();
        AAREG_AgreementRevisionGate.featureToggle = null;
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

    private static User createCaseworker(Boolean inCaseHandlingGroup) {
        User caseworker;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            caseworker = new User(
                FirstName = 'Admin',
                LastName = 'Caseworker',
                Email = 'admin.caseworker@example.com',
                Username = 'admin.caseworker.' + System.currentTimeMillis() + '@example.com',
                Alias = 'admcw',
                LanguageLocaleKey = 'en_US',
                LocaleSidKey = 'en_US',
                TimeZoneSidKey = 'Europe/Oslo',
                EmailEncodingKey = 'UTF-8',
                ProfileId = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1]
                .Id
            );
            insert as system caseworker;
            if (inCaseHandlingGroup) {
                Group caseHandling = [
                    SELECT Id
                    FROM Group
                    WHERE DeveloperName = 'AAREG_Casehandling' AND Type = 'Regular'
                    LIMIT 1
                ];
                insert as system new GroupMember(GroupId = caseHandling.Id, UserOrGroupId = caseworker.Id);
            }
        }
        return caseworker;
    }

    private static P360_Archive_Job__c insertJob(String status) {
        return insertJobAsSystem(status, UserInfo.getUserId());
    }

    private static P360_Archive_Job__c insertJobAsSystem(String status, Id ownerId) {
        Access_Request__c accessRequest = new Access_Request__c(OwnerId = ownerId);
        insert as system accessRequest;
        P360_Archive_Job__c job = new P360_Archive_Job__c(
            Access_Request__c = accessRequest.Id,
            Idempotency_Key__c = 'admin-action-' + accessRequest.Id,
            Status__c = status,
            Archive_Event_Type__c = 'ApplicationDocument',
            Attempt_Count__c = 3,
            Correlation_Id__c = 'admin-action-test',
            Next_Attempt_Date__c = System.now().addHours(1),
            Lease_Expires_Date__c = System.now().addMinutes(5)
        );
        insert as system job;
        return job;
    }

    private static Application__c insertApplication(Id ownerId) {
        Access_Request__c accessRequest = new Access_Request__c(OwnerId = ownerId);
        insert as system accessRequest;
        Application__c application = new Application__c(Access_Request__c = accessRequest.Id, OwnerId = ownerId);
        insert as system application;
        return application;
    }

    private static Application_Decision__c insertDecision(Id ownerId) {
        Application_Decision__c decision = new Application_Decision__c(
            Application__c = insertApplication(ownerId).Id,
            Decision_date__c = Date.today(),
            Decision_description__c = 'Approved for archive'
        );
        insert as system decision;
        return decision;
    }

    private static Agreement__c insertAgreementUnderRevision(Id ownerId) {
        Agreement__c agreement = AAREG_TestDataFactory.getAgreement([SELECT Id FROM Account LIMIT 1].Id);
        agreement.Status__c = 'Under review';
        agreement.isRevision__c = true;
        agreement.OnlineAccess__c = true;
        agreement.RevisionStartDate__c = System.today().addDays(-7);
        agreement.OwnerId = ownerId;
        insert as system agreement;
        return agreement;
    }

    private static Datetime lastModified(Id agreementId) {
        return [SELECT LastModifiedDate FROM Agreement__c WHERE Id = :agreementId WITH SYSTEM_MODE].LastModifiedDate;
    }

    private static P360_Archive_Job__c reloadJob(Id jobId) {
        return [
            SELECT Status__c, Next_Attempt_Date__c, Lease_Expires_Date__c
            FROM P360_Archive_Job__c
            WHERE Id = :jobId
            WITH SYSTEM_MODE
        ];
    }

    private static Application_Decision__c reloadDecision(Id decisionId) {
        return [
            SELECT Ready_For_P360_Archive__c
            FROM Application_Decision__c
            WHERE Id = :decisionId
            WITH SYSTEM_MODE
        ];
    }

    private static Integer countAudits() {
        return [SELECT COUNT() FROM AAREG_Admin_Action__c WITH SYSTEM_MODE];
    }

    private static AAREG_Admin_Action__c singleAudit() {
        List<AAREG_Admin_Action__c> audits = [
            SELECT Action__c, Outcome__c, Reason__c, Detail__c, Target_Record_Id__c, Justification__c, CreatedById
            FROM AAREG_Admin_Action__c
            WITH SYSTEM_MODE
        ];
        System.Assert.areEqual(1, audits.size(), 'Each action writes exactly one audit record');
        return audits[0];
    }
}
