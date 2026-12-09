/**
 * Lightning controller for the operative actions in Arbeidsforhold Admin.
 *
 * Tells the UI which actions the running user may perform, lists the targets on an application and runs the actions
 * through `AAREG_AdminActionService`. Everything is off while `AAREG_Admin_Operative_Actions` is off. Reads run in
 * user mode; the service writes the action fields in system mode after checking the custom permission.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 * @see AAREG_AdminActionService
 */
public with sharing class AAREG_AdminActionController {
    private static final Integer MAX_TARGETS = 50;

    /** Which actions the running user may perform. All false while the actions are off. */
    public class ActionContext {
        @AuraEnabled
        public Boolean enabled = false;
        @AuraEnabled
        public Boolean canRetryJobs = false;
        @AuraEnabled
        public Boolean canReleaseDecisions = false;
        @AuraEnabled
        public Boolean canChangeCaseHandler = false;
        @AuraEnabled
        public Boolean canEndRevision = false;
        @AuraEnabled
        public Integer maxRecords = AAREG_AdminActionService.MAX_RECORDS;
    }

    /** Targets for the actions on one application. */
    public class ApplicationActions {
        @AuraEnabled
        public ActionContext context;
        @AuraEnabled
        public Id caseHandlerId;
        @AuraEnabled
        public String caseHandlerName;
        @AuraEnabled
        public List<Target> decisions = new List<Target>();
        @AuraEnabled
        public List<Target> agreementsUnderRevision = new List<Target>();
    }

    /** A decision or agreement that an action can target. */
    public class Target {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public Boolean released = false;
        @AuraEnabled
        public Datetime lastModified;
    }

    /** A selectable user. */
    public class Option {
        @AuraEnabled
        public String label;
        @AuraEnabled
        public String value;
    }

    /**
     * Returns which operative actions the running user may perform.
     *
     * @return The action context; all actions are false while the flag is off.
     */
    @AuraEnabled(cacheable=true)
    public static ActionContext getActionContext() {
        ActionContext context = new ActionContext();
        if (!AAREG_AdminOperativeActionsGate.isEnabled()) {
            return context;
        }
        context.enabled = true;
        context.canRetryJobs = FeatureManagement.checkPermission('AAREG_P360_Job_Retry');
        context.canReleaseDecisions = FeatureManagement.checkPermission('P360_Archive_Release');
        context.canChangeCaseHandler = FeatureManagement.checkPermission('AAREG_Change_Case_Handler');
        context.canEndRevision = FeatureManagement.checkPermission('AAREG_Agreement_Revision');
        return context;
    }

    /**
     * Lists the current case handler, the decisions and the agreements under revision for an application. Targets
     * are only listed for actions the user may perform.
     *
     * @param applicationId The application.
     * @return The targets; empty while the actions are off or when the user cannot read the application.
     */
    @AuraEnabled
    public static ApplicationActions getApplicationActions(Id applicationId) {
        ApplicationActions actions = new ApplicationActions();
        actions.context = getActionContext();
        if (!actions.context.enabled || applicationId == null) {
            return actions;
        }
        try {
            if (actions.context.canChangeCaseHandler) {
                for (Application__c application : [
                    SELECT CasehandlerOwner__c, CasehandlerOwner__r.Name
                    FROM Application__c
                    WHERE Id = :applicationId
                    WITH USER_MODE
                ]) {
                    actions.caseHandlerId = application.CasehandlerOwner__c;
                    actions.caseHandlerName = application.CasehandlerOwner__r?.Name;
                }
            }
            if (actions.context.canReleaseDecisions) {
                for (Application_Decision__c decision : [
                    SELECT Id, Name, Ready_For_P360_Archive__c
                    FROM Application_Decision__c
                    WHERE Application__c = :applicationId
                    WITH USER_MODE
                    ORDER BY Ready_For_P360_Archive__c ASC, CreatedDate DESC
                    LIMIT :MAX_TARGETS
                ]) {
                    Target target = target(decision.Id, decision.Name);
                    target.released = decision.Ready_For_P360_Archive__c == true;
                    actions.decisions.add(target);
                }
            }
            if (actions.context.canEndRevision) {
                for (Agreement__c agreement : [
                    SELECT Id, Name, LastModifiedDate
                    FROM Agreement__c
                    WHERE Application__c = :applicationId AND isRevision__c = TRUE
                    WITH USER_MODE
                    ORDER BY CreatedDate DESC
                    LIMIT :MAX_TARGETS
                ]) {
                    Target target = target(agreement.Id, agreement.Name);
                    target.lastModified = agreement.LastModifiedDate;
                    actions.agreementsUnderRevision.add(target);
                }
            }
        } catch (QueryException error) {
            throw new AuraHandledException(AAREG_AdminActionService.CODE_NOT_FOUND);
        }
        return actions;
    }

    /**
     * Lists the users who may be made case handler.
     *
     * @return Active direct members of the case handling groups; empty while the action is unavailable.
     */
    @AuraEnabled
    public static List<Option> getCaseHandlers() {
        List<Option> options = new List<Option>();
        if (!getActionContext().canChangeCaseHandler) {
            return options;
        }
        for (User caseHandler : AAREG_AdminActionService.listCaseHandlers()) {
            Option option = new Option();
            option.label = caseHandler.Name;
            option.value = caseHandler.Id;
            options.add(option);
        }
        return options;
    }

    /**
     * Retries P360 archive jobs.
     *
     * @param jobIds At most 200 jobs.
     * @param justification Why.
     * @return One result per job.
     * @throws AuraHandledException With the service code when the request is rejected.
     */
    @AuraEnabled
    public static List<AAREG_AdminActionService.ActionResult> retryP360Jobs(List<Id> jobIds, String justification) {
        try {
            return AAREG_AdminActionService.retryP360Jobs(jobIds, justification);
        } catch (AAREG_AdminActionService.ActionException error) {
            throw handled(error);
        }
    }

    /**
     * Releases decisions for P360 archiving.
     *
     * @param decisionIds At most 200 decisions.
     * @param justification Why.
     * @return One result per decision.
     * @throws AuraHandledException With the service code when the request is rejected.
     */
    @AuraEnabled
    public static List<AAREG_AdminActionService.ActionResult> releaseDecisions(
        List<Id> decisionIds,
        String justification
    ) {
        try {
            return AAREG_AdminActionService.releaseDecisions(decisionIds, justification);
        } catch (AAREG_AdminActionService.ActionException error) {
            throw handled(error);
        }
    }

    /**
     * Changes the case handler of an application.
     *
     * @param applicationId The application.
     * @param caseHandlerId The new case handler.
     * @param justification Why.
     * @return The result.
     * @throws AuraHandledException With the service code when the request is rejected.
     */
    @AuraEnabled
    public static AAREG_AdminActionService.ActionResult changeCaseHandler(
        Id applicationId,
        Id caseHandlerId,
        String justification
    ) {
        try {
            return AAREG_AdminActionService.changeCaseHandler(applicationId, caseHandlerId, justification);
        } catch (AAREG_AdminActionService.ActionException error) {
            throw handled(error);
        }
    }

    /**
     * Ends an agreement revision as Continued or Changed.
     *
     * @param agreementId The agreement.
     * @param outcome `Continued` or `Changed`.
     * @param expectedLastModified The agreement's last modified date as shown.
     * @param justification Why; stored as the revision reason.
     * @return The result.
     * @throws AuraHandledException With the service code when the request is rejected.
     */
    @AuraEnabled
    public static AAREG_AdminActionService.ActionResult endAgreementRevision(
        Id agreementId,
        String outcome,
        Datetime expectedLastModified,
        String justification
    ) {
        try {
            return AAREG_AdminActionService.endAgreementRevision(
                agreementId,
                outcome,
                expectedLastModified,
                justification
            );
        } catch (AAREG_AdminActionService.ActionException error) {
            throw handled(error);
        }
    }

    private static Target target(Id recordId, String name) {
        Target target = new Target();
        target.id = recordId;
        target.name = name;
        return target;
    }

    private static AuraHandledException handled(AAREG_AdminActionService.ActionException error) {
        AuraHandledException handled = new AuraHandledException(error.code);
        handled.setMessage(error.code);
        return handled;
    }
}
