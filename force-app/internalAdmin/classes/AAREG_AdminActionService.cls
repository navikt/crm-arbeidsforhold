/**
 * Operative actions in Arbeidsforhold Admin, each with an audit trail in `AAREG_Admin_Action__c`.
 *
 * Every action is off unless `AAREG_Admin_Operative_Actions` is on (fail-closed), requires a justification of at
 * most 500 characters, handles at most 200 records and checks its own custom permission before any target is read.
 * A request from a user without the permission is refused with one aggregated `Denied` audit record and no change.
 *
 * Access model, a deliberate deviation from "runs in user mode" in
 * https://github.com/navikt/crm-arbeidsforhold/issues/1353: the targets are read in user mode, so the running user
 * must be able to see them, but only the concrete action fields are written in system mode. The admin permission
 * sets therefore grant no edit access to these fields, and an operator cannot make the same change on the ordinary
 * record page without justification and audit. The class runs `with sharing`, so record-level edit access still
 * applies to the writes. The custom permission and the feature flag are the authorisation.
 *
 * System mode is otherwise used only to insert audit records, because no permission set may create, edit or delete
 * them. All queries, including the case handling group membership, run in user mode. The audit records hold the
 * action, the target, the outcome, a technical code and the justification, never a payload.
 *
 * The actions reuse the existing domain logic: the P360 archive job state machine, the decision release guard in
 * `P360_ApplicationDecisionArchiveGuard`, the case handler groups from the screen flow
 * `AAREG_Application_update_case_owner` and `AAREG_AgreementRevisionService`.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 * @see AAREG_AdminOperativeActionsGate
 * @see AAREG_AdminActionController
 */
public with sharing class AAREG_AdminActionService {
    /** Largest number of records one action may handle. */
    public static final Integer MAX_RECORDS = 200;
    /** Longest justification an action accepts. */
    public static final Integer MAX_JUSTIFICATION_LENGTH = 500;

    /** Outcome when the action changed the target. */
    public static final String OUTCOME_SUCCEEDED = 'Succeeded';
    /** Outcome when the action was allowed but did not change the target. */
    public static final String OUTCOME_FAILED = 'Failed';
    /** Outcome when the running user lacks the custom permission for the action. */
    public static final String OUTCOME_DENIED = 'Denied';

    /** Audit action name for retrying a P360 archive job. */
    public static final String ACTION_RETRY_JOB = 'P360 job retry';
    /** Audit action name for releasing a decision for P360 archiving. */
    public static final String ACTION_RELEASE_DECISION = 'Decision release';
    /** Audit action name for changing the case handler of an application. */
    public static final String ACTION_CHANGE_CASE_HANDLER = 'Case handler change';
    /** Audit action name for ending an agreement revision. */
    public static final String ACTION_END_REVISION = 'Agreement revision end';

    /** Predefined reason code for routine operational follow-up. */
    public static final String REASON_OPERATIONAL_FOLLOW_UP = 'OPERATIONAL_FOLLOW_UP';
    /** Predefined reason code for correcting a technical issue. */
    public static final String REASON_TECHNICAL_CORRECTION = 'TECHNICAL_CORRECTION';
    /** Predefined reason code for a case-handling need. */
    public static final String REASON_CASE_HANDLING = 'CASE_HANDLING';

    /** The operative actions are switched off. */
    public static final String CODE_FEATURE_OFF = 'FEATURE_OFF';
    /** The justification is missing. */
    public static final String CODE_JUSTIFICATION_REQUIRED = 'JUSTIFICATION_REQUIRED';
    /** The justification is longer than `MAX_JUSTIFICATION_LENGTH` characters. */
    public static final String CODE_JUSTIFICATION_TOO_LONG = 'JUSTIFICATION_TOO_LONG';
    /** The justification is not one of the predefined, non-free-text reasons. */
    public static final String CODE_JUSTIFICATION_NOT_ALLOWED = 'JUSTIFICATION_NOT_ALLOWED';
    /** No target record was given. */
    public static final String CODE_NO_RECORDS = 'NO_RECORDS';
    /** More than 200 target records were given. */
    public static final String CODE_TOO_MANY_RECORDS = 'TOO_MANY_RECORDS';
    /** The running user lacks the custom permission. */
    public static final String CODE_NO_PERMISSION = 'NO_PERMISSION';
    /** The target was not found or the running user cannot read it. */
    public static final String CODE_NOT_FOUND = 'NOT_FOUND';
    /** The target is not in a state where the action applies. */
    public static final String CODE_NOT_ELIGIBLE = 'NOT_ELIGIBLE';
    /** The update was rejected, for example by access, validation or a concurrent change. */
    public static final String CODE_SAVE_FAILED = 'SAVE_FAILED';
    /** The decision is already released for archiving. */
    public static final String CODE_ALREADY_RELEASED = 'ALREADY_RELEASED';
    /** P360 archive processing is off, so a release would not be archived. */
    public static final String CODE_ARCHIVE_PROCESSING_OFF = 'ARCHIVE_PROCESSING_OFF';
    /** The selected user is not an active member of the case handling groups. */
    public static final String CODE_HANDLER_NOT_ELIGIBLE = 'HANDLER_NOT_ELIGIBLE';
    /** The structured revision outcome is off. */
    public static final String CODE_REVISION_OUTCOME_OFF = 'REVISION_OUTCOME_OFF';
    /** The revision outcome cannot be set from Admin. */
    public static final String CODE_OUTCOME_NOT_SUPPORTED = 'OUTCOME_NOT_SUPPORTED';
    /** The revision service rejected the request, for example because the agreement changed. */
    public static final String CODE_REVISION_REJECTED = 'REVISION_REJECTED';

    private static final String PERMISSION_RETRY_JOB = 'AAREG_P360_Job_Retry';
    private static final String PERMISSION_RELEASE_DECISION = 'P360_Archive_Release';
    private static final String PERMISSION_CHANGE_CASE_HANDLER = 'AAREG_Change_Case_Handler';
    private static final String PERMISSION_END_REVISION = 'AAREG_Agreement_Revision';

    private static final String STATUS_PENDING = 'Pending';
    private static final Set<String> RETRYABLE_STATUSES = new Set<String>{ 'Failed', 'Manual Review' };
    private static final Set<String> ADMIN_REVISION_OUTCOMES = new Set<String>{
        AAREG_AgreementRevisionService.OUTCOME_CONTINUED,
        AAREG_AgreementRevisionService.OUTCOME_CHANGED
    };
    private static final Set<String> CASE_HANDLING_GROUPS = new Set<String>{ 'AAREG_Casehandling', 'group_4534' };
    private static final Integer MAX_CASE_HANDLERS = 1000;

    /** Thrown when a request is invalid or the actions are off. Nothing is changed or audited. */
    public class ActionException extends Exception {
        /** Machine-readable reason, one of the `CODE_` constants. */
        public String code;
    }

    /** Outcome of an action for one target record. */
    public class ActionResult {
        /** The target record. */
        @AuraEnabled
        public Id targetId;
        /** `Succeeded`, `Failed` or `Denied`. */
        @AuraEnabled
        public String outcome;
        /** Technical reason for `Failed` or `Denied`, one of the `CODE_` constants. */
        @AuraEnabled
        public String code;
    }

    /**
     * Puts failed or manual-review P360 archive jobs back in the queue. The attempt count is kept, so a job that
     * fails again on its last attempt returns to manual review. Migration jobs are not retried here.
     *
     * @param jobIds Archive jobs to retry, at most 200.
     * @param justification Why the jobs are retried.
     * @return One result per distinct job, in the given order.
     * @throws ActionException When the actions are off or the request is invalid.
     */
    public static List<ActionResult> retryP360Jobs(List<Id> jobIds, String justification) {
        Audit audit = new Audit(ACTION_RETRY_JOB, PERMISSION_RETRY_JOB, jobIds, justification);
        if (audit.denied) {
            return audit.save();
        }
        Map<Id, P360_Archive_Job__c> jobs = new Map<Id, P360_Archive_Job__c>();
        try {
            jobs.putAll(
                [
                    SELECT Id, Status__c, Is_Migration__c
                    FROM P360_Archive_Job__c
                    WHERE Id IN :audit.targetIds
                    WITH USER_MODE
                    FOR UPDATE
                ]
            );
        } catch (QueryException error) {
            jobs.clear();
        }
        List<P360_Archive_Job__c> updates = new List<P360_Archive_Job__c>();
        for (Id jobId : audit.targetIds) {
            P360_Archive_Job__c job = jobs.get(jobId);
            if (job == null) {
                audit.fail(jobId, CODE_NOT_FOUND);
            } else if (!RETRYABLE_STATUSES.contains(job.Status__c) || job.Is_Migration__c == true) {
                audit.fail(jobId, CODE_NOT_ELIGIBLE);
            } else {
                audit.detail(jobId, job.Status__c);
                updates.add(
                    new P360_Archive_Job__c(
                        Id = jobId,
                        Status__c = STATUS_PENDING,
                        Next_Attempt_Date__c = null,
                        Lease_Expires_Date__c = null
                    )
                );
            }
        }
        audit.applyUpdates(updates);
        return audit.save();
    }

    /**
     * Releases decisions for P360 archiving. The release guard and the archive job trigger then behave exactly as
     * for a release from the decision record. Refused while P360 archive processing is off.
     *
     * @param decisionIds Decisions to release, at most 200.
     * @param justification Why the decisions are released.
     * @return One result per distinct decision, in the given order.
     * @throws ActionException When the actions are off or the request is invalid.
     */
    public static List<ActionResult> releaseDecisions(List<Id> decisionIds, String justification) {
        Audit audit = new Audit(ACTION_RELEASE_DECISION, PERMISSION_RELEASE_DECISION, decisionIds, justification);
        if (audit.denied) {
            return audit.save();
        }
        if (!P360_ArchiveProcessingGate.isEnabled()) {
            for (Id decisionId : audit.targetIds) {
                audit.fail(decisionId, CODE_ARCHIVE_PROCESSING_OFF);
            }
            return audit.save();
        }
        Map<Id, Application_Decision__c> decisions = new Map<Id, Application_Decision__c>();
        try {
            decisions.putAll(
                [
                    SELECT Id, Ready_For_P360_Archive__c
                    FROM Application_Decision__c
                    WHERE Id IN :audit.targetIds
                    WITH USER_MODE
                    FOR UPDATE
                ]
            );
        } catch (QueryException error) {
            decisions.clear();
        }
        List<Application_Decision__c> updates = new List<Application_Decision__c>();
        for (Id decisionId : audit.targetIds) {
            Application_Decision__c decision = decisions.get(decisionId);
            if (decision == null) {
                audit.fail(decisionId, CODE_NOT_FOUND);
            } else if (decision.Ready_For_P360_Archive__c == true) {
                audit.fail(decisionId, CODE_ALREADY_RELEASED);
            } else {
                updates.add(new Application_Decision__c(Id = decisionId, Ready_For_P360_Archive__c = true));
            }
        }
        audit.applyUpdates(updates);
        return audit.save();
    }

    /**
     * Makes an active, direct member of the case handling groups the case handler of an application. Status, email
     * and the task that the screen flow creates are not part of this action. When P360 archive processing is on,
     * the existing trigger queues the update of the responsible person in P360.
     *
     * @param applicationId The application.
     * @param caseHandlerId The new case handler.
     * @param justification Why the case handler is changed.
     * @return The result for the application.
     * @throws ActionException When the actions are off or the request is invalid.
     */
    public static ActionResult changeCaseHandler(Id applicationId, Id caseHandlerId, String justification) {
        Audit audit = new Audit(
            ACTION_CHANGE_CASE_HANDLER,
            PERMISSION_CHANGE_CASE_HANDLER,
            new List<Id>{ applicationId },
            justification
        );
        if (audit.denied) {
            return audit.save()[0];
        }
        if (caseHandlerId == null) {
            audit.fail(applicationId, CODE_HANDLER_NOT_ELIGIBLE);
            return audit.save()[0];
        }
        audit.detail(applicationId, String.valueOf(caseHandlerId));
        List<User> handlers = caseHandlers(caseHandlerId);
        Application__c application = loadApplication(applicationId);
        if (handlers.isEmpty()) {
            audit.fail(applicationId, CODE_HANDLER_NOT_ELIGIBLE);
        } else if (application == null) {
            audit.fail(applicationId, CODE_NOT_FOUND);
        } else if (application.CasehandlerOwner__c == caseHandlerId) {
            audit.fail(applicationId, CODE_NOT_ELIGIBLE);
        } else {
            audit.applyUpdates(
                new List<Application__c>{
                    new Application__c(
                        Id = applicationId,
                        CasehandlerOwner__c = caseHandlerId,
                        applicationOwner__c = handlers[0].Name.left(50)
                    )
                }
            );
        }
        return audit.save()[0];
    }

    /**
     * Ends an agreement revision as Continued or Changed through `AAREG_AgreementRevisionService`, with the
     * justification as the revision reason. The agreement is read in user mode and updated in system mode. Requires
     * the structured revision outcome to be on. Terminated is not offered here because it changes access and triggers
     * deactivation.
     *
     * @param agreementId The agreement under revision.
     * @param outcome `Continued` or `Changed`.
     * @param expectedLastModified When the agreement was last modified as shown to the user.
     * @param justification Why the revision ends; stored as the revision reason.
     * @return The result for the agreement.
     * @throws ActionException When the actions are off, the request is invalid or the outcome is not supported.
     */
    public static ActionResult endAgreementRevision(
        Id agreementId,
        String outcome,
        Datetime expectedLastModified,
        String justification
    ) {
        Audit audit = new Audit(
            ACTION_END_REVISION,
            PERMISSION_END_REVISION,
            new List<Id>{ agreementId },
            justification
        );
        if (audit.denied) {
            return audit.save()[0];
        }
        if (!ADMIN_REVISION_OUTCOMES.contains(outcome)) {
            throw actionException(CODE_OUTCOME_NOT_SUPPORTED);
        }
        audit.detail(agreementId, outcome);
        if (!AAREG_AgreementRevisionGate.isStructuredOutcomeEnabled(new List<Id>{ agreementId })[0]) {
            audit.fail(agreementId, CODE_REVISION_OUTCOME_OFF);
            return audit.save()[0];
        }
        AAREG_AgreementRevisionService.EndRevisionRequest request = new AAREG_AgreementRevisionService.EndRevisionRequest();
        request.agreementId = agreementId;
        request.outcome = outcome;
        request.reason = audit.justification;
        request.expectedLastModified = expectedLastModified;
        try {
            if (
                AAREG_AgreementRevisionService.endRevision(
                        new List<AAREG_AgreementRevisionService.EndRevisionRequest>{ request },
                        AccessLevel.SYSTEM_MODE
                    )[0]
                    .ended
            ) {
                audit.succeed(agreementId);
            } else {
                audit.fail(agreementId, CODE_NOT_ELIGIBLE);
            }
        } catch (AAREG_AgreementRevisionService.RevisionException error) {
            audit.fail(agreementId, CODE_REVISION_REJECTED);
        }
        return audit.save()[0];
    }

    /**
     * Lists the users who may be made case handler: active standard users who are direct members of the case
     * handling groups used by the screen flow `AAREG_Application_update_case_owner`.
     *
     * @return Up to 1000 users ordered by name, with Id and Name.
     */
    public static List<User> listCaseHandlers() {
        return caseHandlers(null);
    }

    private static List<User> caseHandlers(Id onlyUserId) {
        Set<Id> memberIds = new Set<Id>();
        for (GroupMember member : caseHandlingMembers(onlyUserId)) {
            if (member.UserOrGroupId.getSObjectType() == User.SObjectType) {
                memberIds.add(member.UserOrGroupId);
            }
        }
        if (memberIds.isEmpty()) {
            return new List<User>();
        }
        return [
            SELECT Id, Name
            FROM User
            WHERE Id IN :memberIds AND IsActive = TRUE AND UserType = 'Standard'
            WITH USER_MODE
            ORDER BY Name
            LIMIT :MAX_CASE_HANDLERS
        ];
    }

    // Only member ids are selected, and a change checks only the selected case handler.
    private static List<GroupMember> caseHandlingMembers(Id onlyUserId) {
        if (onlyUserId != null) {
            return [
                SELECT UserOrGroupId
                FROM GroupMember
                WHERE
                    Group.DeveloperName IN :CASE_HANDLING_GROUPS
                    AND Group.Type = 'Regular'
                    AND UserOrGroupId = :onlyUserId
                WITH USER_MODE
            ];
        }
        return [
            SELECT UserOrGroupId
            FROM GroupMember
            WHERE Group.DeveloperName IN :CASE_HANDLING_GROUPS AND Group.Type = 'Regular'
            WITH USER_MODE
        ];
    }

    private static Application__c loadApplication(Id applicationId) {
        try {
            List<Application__c> applications = [
                SELECT Id, CasehandlerOwner__c
                FROM Application__c
                WHERE Id = :applicationId
                WITH USER_MODE
                FOR UPDATE
            ];
            return applications.isEmpty() ? null : applications[0];
        } catch (QueryException error) {
            return null;
        }
    }

    private static ActionException actionException(String code) {
        ActionException error = new ActionException(code);
        error.code = code;
        return error;
    }

    private static String justificationLabel(String reasonCode) {
        if (reasonCode == REASON_OPERATIONAL_FOLLOW_UP) {
            return System.Label.AAREG_AdminAction_Reason_OperationalFollowUp;
        }
        if (reasonCode == REASON_TECHNICAL_CORRECTION) {
            return System.Label.AAREG_AdminAction_Reason_TechnicalCorrection;
        }
        if (reasonCode == REASON_CASE_HANDLING) {
            return System.Label.AAREG_AdminAction_Reason_CaseHandling;
        }
        throw actionException(CODE_JUSTIFICATION_NOT_ALLOWED);
    }

    /**
     * Collects one result per target and saves the audit records together: one per target, or one aggregated
     * record when the running user lacks the custom permission.
     */
    private with sharing class Audit {
        final String action;
        final String justification;
        final List<Id> targetIds = new List<Id>();
        Boolean denied = false;
        final Map<Id, ActionResult> results = new Map<Id, ActionResult>();
        final Map<Id, String> details = new Map<Id, String>();

        Audit(String action, String permission, List<Id> requestedIds, String justification) {
            this.action = action;
            if (!AAREG_AdminOperativeActionsGate.isEnabled()) {
                throw actionException(CODE_FEATURE_OFF);
            }
            if (String.isBlank(justification)) {
                throw actionException(CODE_JUSTIFICATION_REQUIRED);
            }
            String reasonCode = justification.trim();
            if (reasonCode.length() > MAX_JUSTIFICATION_LENGTH) {
                throw actionException(CODE_JUSTIFICATION_TOO_LONG);
            }
            this.justification = justificationLabel(reasonCode);
            Set<Id> seen = new Set<Id>();
            for (Id targetId : requestedIds == null ? new List<Id>() : requestedIds) {
                if (targetId != null && seen.add(targetId)) {
                    targetIds.add(targetId);
                }
            }
            if (targetIds.isEmpty()) {
                throw actionException(CODE_NO_RECORDS);
            }
            if (targetIds.size() > MAX_RECORDS) {
                throw actionException(CODE_TOO_MANY_RECORDS);
            }
            if (!FeatureManagement.checkPermission(permission)) {
                denied = true;
                for (Id targetId : targetIds) {
                    setResult(targetId, OUTCOME_DENIED, CODE_NO_PERMISSION);
                }
            }
        }

        void detail(Id targetId, String value) {
            details.put(targetId, value);
        }

        void succeed(Id targetId) {
            setResult(targetId, OUTCOME_SUCCEEDED, null);
        }

        void fail(Id targetId, String code) {
            setResult(targetId, OUTCOME_FAILED, code);
        }

        // The records were read in user mode and the custom permission was checked, so only the action fields are
        // written in system mode. Sharing still applies because the class runs with sharing.
        void applyUpdates(List<SObject> records) {
            if (records.isEmpty()) {
                return;
            }
            try {
                List<Database.SaveResult> saveResults = Database.update(records, false, AccessLevel.SYSTEM_MODE);
                for (Integer index = 0; index < records.size(); index++) {
                    if (saveResults[index].isSuccess()) {
                        succeed(records[index].Id);
                    } else {
                        fail(records[index].Id, CODE_SAVE_FAILED);
                    }
                }
            } catch (Exception error) {
                for (SObject record : records) {
                    fail(record.Id, CODE_SAVE_FAILED);
                }
            }
        }

        List<ActionResult> save() {
            List<AAREG_Admin_Action__c> audits = new List<AAREG_Admin_Action__c>();
            List<ActionResult> ordered = new List<ActionResult>();
            for (Id targetId : targetIds) {
                ordered.add(results.get(targetId));
            }
            if (denied) {
                audits.add(
                    new AAREG_Admin_Action__c(
                        Action__c = action,
                        Outcome__c = OUTCOME_DENIED,
                        Reason__c = CODE_NO_PERMISSION,
                        Detail__c = targetIds.size() + ' targets',
                        Justification__c = justification
                    )
                );
                Database.insert(audits, AccessLevel.SYSTEM_MODE);
                return ordered;
            }
            for (Id targetId : targetIds) {
                ActionResult result = results.get(targetId);
                String detail = details.get(targetId);
                audits.add(
                    new AAREG_Admin_Action__c(
                        Action__c = action,
                        Target_Record_Id__c = String.valueOf(targetId),
                        Outcome__c = result.outcome,
                        Reason__c = result.code,
                        Detail__c = detail == null ? null : detail.left(255),
                        Justification__c = justification
                    )
                );
            }
            Database.insert(audits, AccessLevel.SYSTEM_MODE);
            return ordered;
        }

        private void setResult(Id targetId, String outcome, String code) {
            ActionResult result = new ActionResult();
            result.targetId = targetId;
            result.outcome = outcome;
            result.code = code;
            results.put(targetId, result);
        }
    }
}
