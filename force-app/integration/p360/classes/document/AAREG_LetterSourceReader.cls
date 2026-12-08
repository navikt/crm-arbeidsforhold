/**
 * Reads the records behind the Aa-registeret letters (application, decision, agreement and agreement termination)
 * independent of the running user's sharing and field access. The same reader feeds the P360 archive documents and the
 * customer PDF copies, so both show the same content.
 *
 * Security: every query runs in system mode without sharing and is limited to one record id. Callers must authorise
 * the id before reading: the P360 builders read only records referenced by a claimed archive job, and
 * {@link AAREG_LetterPdfController} requires the running user to have read access to the record.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 */
public without sharing class AAREG_LetterSourceReader {
    /**
     * Reads an application with the applicant, contact, access, change, data processor and case number fields.
     *
     * @param applicationId Application__c id.
     * @return The application, or an empty list when it does not exist.
     */
    public List<Application__c> application(Id applicationId) {
        return [
            SELECT
                Id,
                Name,
                AccountName__c,
                OrganizationNumber__c,
                MailingAddress__c,
                MailingPostalCode__c,
                MailingCity__c,
                ApplicationSubmittedDate__c,
                AA_AccessText__c,
                AA_changesInApplication__c,
                AA_changeApplicationText__c,
                DataProcessorName__c,
                DataProcessorOrganizationNumber__c,
                TermsOfUse__c,
                Account__r.Name,
                Account__r.INT_OrganizationNumber__c,
                Account__r.INT_Sector__c,
                Account__r.INT_Industry__c,
                Account__r.INT_OrganizationalStructureDesc__c,
                Contact__r.FirstName,
                Contact__r.LastName,
                Contact__r.Email,
                AA_CaseHandlerNavIdent__c,
                Access_Request__c,
                Access_Request__r.P360_Case_Number__c
            FROM Application__c
            WHERE Id = :applicationId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * Reads the purposes requested in an application.
     *
     * @param applicationId Application__c id.
     * @return Purposes with legal basis, processing basis and access types, oldest first.
     */
    public List<ApplicationBasisCode__c> applicationBases(Id applicationId) {
        return [
            SELECT
                OrganizationType__c,
                PurposeCounty__c,
                PurposeElectricitySupervision__c,
                PurposeMunicipality__c,
                PurposePension__c,
                PurposeState__c,
                OtherPurpose__c,
                LegalBasisCounty__c,
                LegalBasisElectricitySupervision__c,
                LegalBasisMunicipality__c,
                LegalBasisPension__c,
                LegalBasisState__c,
                OtherLegalBasis__c,
                ProcessingBasis__c,
                API_Access__c,
                Online_Access__c,
                Extraction_Access__c
            FROM ApplicationBasisCode__c
            WHERE Application__c = :applicationId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Reads the contact persons registered on an application.
     *
     * @param applicationId Application__c id.
     * @return Contact persons, oldest first.
     */
    public List<RelatedContact__c> applicationContacts(Id applicationId) {
        return [
            SELECT
                Name,
                Email__c,
                Phone__c,
                Role__c,
                AgreementNotifications__c,
                ChangeNotifications__c,
                ErrorMessageNotifications__c,
                SecurityNotifications__c
            FROM RelatedContact__c
            WHERE Application__c = :applicationId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Reads the latest version of every file uploaded to an application. Generated letters, marked with
     * `ContentVersion.LetterKind__c`, are customer copies and are left out.
     *
     * @param applicationId Application__c id.
     * @return Latest uploaded file versions with title, extension and content, oldest first.
     */
    public List<ContentVersion> currentAttachments(Id applicationId) {
        Set<Id> documentIds = linkedDocumentIds(applicationId);
        if (documentIds.isEmpty()) {
            return new List<ContentVersion>();
        }
        return [
            SELECT Title, FileExtension, VersionData
            FROM ContentVersion
            WHERE ContentDocumentId IN :documentIds AND IsLatest = TRUE AND LetterKind__c = NULL
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Reads the latest version of every file on an application, including saved letter PDFs, for migration.
     *
     * @param applicationId Application__c id.
     * @return Latest linked file versions with title, extension and content, oldest first.
     * @since 2026-12
     */
    public List<ContentVersion> migrationAttachments(Id applicationId) {
        Set<Id> documentIds = linkedDocumentIds(applicationId);
        if (documentIds.isEmpty()) {
            return new List<ContentVersion>();
        }
        return [
            SELECT Title, FileExtension, VersionData
            FROM ContentVersion
            WHERE ContentDocumentId IN :documentIds AND IsLatest = TRUE
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Reads the ids of the latest version of every file uploaded to an application, without file content.
     *
     * @param applicationId Application__c id.
     * @return ContentVersion ids in the same order as {@link #currentAttachments}.
     * @since 2026-12
     */
    public List<Id> currentAttachmentVersionIds(Id applicationId) {
        List<Id> versionIds = new List<Id>();
        Set<Id> documentIds = linkedDocumentIds(applicationId);
        if (documentIds.isEmpty()) {
            return versionIds;
        }
        for (ContentVersion version : [
            SELECT Id
            FROM ContentVersion
            WHERE ContentDocumentId IN :documentIds AND IsLatest = TRUE AND LetterKind__c = NULL
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ]) {
            versionIds.add(version.Id);
        }
        return versionIds;
    }

    /**
     * Reads exact file versions that are still filed on an application, such as the versions captured at submission.
     *
     * @param applicationId Application__c id.
     * @param versionIds ContentVersion ids.
     * @return The versions with title, extension and content that belong to the application, oldest first.
     * @since 2026-12
     */
    public List<ContentVersion> attachmentVersions(Id applicationId, List<Id> versionIds) {
        Set<Id> documentIds = linkedDocumentIds(applicationId);
        if (documentIds.isEmpty() || versionIds == null || versionIds.isEmpty()) {
            return new List<ContentVersion>();
        }
        return [
            SELECT Title, FileExtension, VersionData
            FROM ContentVersion
            WHERE Id IN :versionIds AND ContentDocumentId IN :documentIds AND LetterKind__c = NULL
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    private static Set<Id> linkedDocumentIds(Id applicationId) {
        Set<Id> documentIds = new Set<Id>();
        for (ContentDocumentLink link : [
            SELECT ContentDocumentId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :applicationId
            WITH SYSTEM_MODE
        ]) {
            documentIds.add(link.ContentDocumentId);
        }
        return documentIds;
    }

    /**
     * Reads a decision with its letter texts and the application fields used in the letterhead.
     *
     * @param decisionId Application_Decision__c id.
     * @return The decision, or an empty list when it does not exist.
     */
    public List<Application_Decision__c> decision(Id decisionId) {
        return [
            SELECT
                Id,
                Name,
                Status__c,
                Decision_date__c,
                CreatedDate,
                Process_status__c,
                decision_description__c,
                Letter_terms_text__c,
                Letter_complaint_text__c,
                Letter_github_text__c,
                Letter_webaccess_text__c,
                Web_access_count__c,
                Application__c,
                Application__r.Name,
                Application__r.Access_Request__c,
                Application__r.AccountName__c,
                Application__r.OrganizationNumber__c,
                Application__r.Account__r.Name,
                Application__r.Account__r.INT_OrganizationNumber__c,
                Application__r.MailingAddress__c,
                Application__r.MailingPostalCode__c,
                Application__r.MailingCity__c,
                Application__r.ApplicationSubmittedDate__c,
                Application__r.CasehandlerOwner__r.Name,
                Application__r.Contact__r.Name,
                Application__r.Contact__r.FirstName,
                Application__r.Contact__r.LastName,
                Application__r.DataProcessorName__c,
                Application__r.DataProcessorOrganizationNumber__c,
                Application__r.Access_Request__r.P360_Case_Number__c
            FROM Application_Decision__c
            WHERE Id = :decisionId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * Reads the purpose-level details of a decision.
     *
     * @param decisionId Application_Decision__c id.
     * @return Details, approved first and then oldest first.
     */
    public List<Application_Decision_Details__c> decisionDetails(Id decisionId) {
        return [
            SELECT
                Approved__c,
                Purpose__c,
                Processing_Basis__c,
                Legal_Basis__c,
                API_Access__c,
                Online_Access__c,
                Extraction_Access__c,
                Decision_description__c
            FROM Application_Decision_Details__c
            WHERE Application_Decision__c = :decisionId
            WITH SYSTEM_MODE
            ORDER BY Approved__c DESC, CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Reads an agreement with its party, data processor, access and case number fields.
     *
     * @param agreementId Agreement__c id.
     * @return The agreement, or an empty list when it does not exist.
     */
    public List<Agreement__c> agreement(Id agreementId) {
        return [
            SELECT
                Id,
                Name,
                Access_Request__c,
                Application__c,
                Status__c,
                CreatedDate,
                LastModifiedDate,
                lastRevisionDate__c,
                AA_ConfirmedAgreementCancellationDate__c,
                AccountName__c,
                OrganizationNumber__c,
                Application__r.AccountName__c,
                Application__r.OrganizationNumber__c,
                Application__r.Name,
                Application__r.Contact__r.Name,
                Access_Request__r.P360_Case_Number__c,
                Access_Request__r.Account__r.Name,
                Access_Request__r.Account__r.INT_OrganizationNumber__c,
                DataProcessorName__c,
                DataProcessorOrganizationNumber__c,
                APIAccess__c,
                OnlineAccess__c,
                ExtractionAccess__c,
                Decision__c
            FROM Agreement__c
            WHERE Id = :agreementId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * Reads the approved purposes granted by an agreement.
     *
     * @param agreementId Agreement__c id.
     * @return Approved decision details, oldest first.
     */
    public List<Application_Decision_Details__c> agreementPurposes(Id agreementId) {
        return [
            SELECT Purpose__c, Legal_Basis__c, Processing_Basis__c
            FROM Application_Decision_Details__c
            WHERE Agreement__c = :agreementId AND Approved__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Reads the contact persons registered on an agreement.
     *
     * @param agreementId Agreement__c id.
     * @return Contact persons, oldest first.
     */
    public List<RelatedContact__c> agreementContacts(Id agreementId) {
        return [
            SELECT
                Name,
                Email__c,
                Phone__c,
                Role__c,
                AgreementNotifications__c,
                ChangeNotifications__c,
                ErrorMessageNotifications__c,
                SecurityNotifications__c
            FROM RelatedContact__c
            WHERE Agreement__c = :agreementId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Reads the P360 case number of an access request.
     *
     * @param accessRequestId Access_Request__c id.
     * @return The case number, or `null` when the access request has none or does not exist.
     */
    public String caseNumber(Id accessRequestId) {
        List<Access_Request__c> accessRequests = [
            SELECT P360_Case_Number__c
            FROM Access_Request__c
            WHERE Id = :accessRequestId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return accessRequests.isEmpty() ? null : accessRequests[0].P360_Case_Number__c;
    }

    /**
     * Counts the P360 archive jobs for submissions of an application. Every submission, including re-submission
     * after a request for more information, gets its own `ApplicationDocument` job.
     *
     * @param applicationId Application__c id.
     * @return Number of submissions archived or queued for archiving; `0` when P360 archiving has not been used.
     * @since 2026-12
     */
    public Integer applicationSubmissionCount(Id applicationId) {
        return [
            SELECT COUNT()
            FROM P360_Archive_Job__c
            WHERE Application__c = :applicationId AND Archive_Event_Type__c = 'ApplicationDocument'
            WITH SYSTEM_MODE
        ];
    }
}
