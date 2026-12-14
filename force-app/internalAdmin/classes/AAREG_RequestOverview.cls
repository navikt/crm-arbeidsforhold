/**
 * Header and summary cards for the newest readable records under one Access Request.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group Arbeidsforhold Admin
 */
public class AAREG_RequestOverview {
    /** Organisation name from the related account. */
    @AuraEnabled
    public String organizationName;
    /** Organisation number. */
    @AuraEnabled
    public String organizationNumber;
    /** P360 case number, when the user can read it. */
    @AuraEnabled
    public String p360CaseNumber;
    /** Case handler of the latest application. */
    @AuraEnabled
    public String caseHandlerName;
    /** Latest application, or null when there is none. */
    @AuraEnabled
    public ApplicationSummary application;
    /** Latest decision, or null when there is none. */
    @AuraEnabled
    public DecisionSummary decision;
    /** Latest agreement, or null when there is none. */
    @AuraEnabled
    public AgreementSummary agreement;
    /** True when the user cannot read applications. */
    @AuraEnabled
    public Boolean applicationHidden = false;
    /** True when the user cannot read decisions. */
    @AuraEnabled
    public Boolean decisionHidden = false;
    /** True when the user cannot read agreements. */
    @AuraEnabled
    public Boolean agreementHidden = false;

    /** Summary of the latest application. */
    public class ApplicationSummary {
        /** Record id. */
        @AuraEnabled
        public Id id;
        /** Translated status label. */
        @AuraEnabled
        public String status;
        /** Date the application was submitted. */
        @AuraEnabled
        public Date submittedDate;
        /** Deadline for reply. */
        @AuraEnabled
        public Date deadline;
        /** Translated legal basis labels. */
        @AuraEnabled
        public List<String> legalBasis = new List<String>();
    }

    /** Summary of the latest decision. */
    public class DecisionSummary {
        /** Record id. */
        @AuraEnabled
        public Id id;
        /** Decision result. */
        @AuraEnabled
        public String result;
        /** Decision date. */
        @AuraEnabled
        public Date decisionDate;
        /** Whether the decision has been released for P360 archiving, or null if unreadable. */
        @AuraEnabled
        public Boolean releasedToP360;
    }

    /** Summary of the latest agreement. */
    public class AgreementSummary {
        /** Record id. */
        @AuraEnabled
        public Id id;
        /** Translated status label. */
        @AuraEnabled
        public String status;
        /** Whether API access is granted, or null if unreadable. */
        @AuraEnabled
        public Boolean apiAccess;
        /** Whether extraction access is granted, or null if unreadable. */
        @AuraEnabled
        public Boolean extractionAccess;
        /** Whether online access is granted, or null if unreadable. */
        @AuraEnabled
        public Boolean onlineAccess;
        /** Whether a revision is in progress, or null if unreadable. */
        @AuraEnabled
        public Boolean inRevision;
        /** Start date of the current revision. */
        @AuraEnabled
        public Date revisionStartDate;
        /** Date the last revision ended. */
        @AuraEnabled
        public Date lastRevisionDate;
        /** Translated outcome of the last revision. */
        @AuraEnabled
        public String lastRevisionOutcome;
        /** Date the agreement was terminated. */
        @AuraEnabled
        public Date terminatedDate;
    }
}
