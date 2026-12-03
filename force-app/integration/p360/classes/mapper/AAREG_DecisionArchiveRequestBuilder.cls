/**
 * Builds the P360 archive request for a decision letter. The letter is rendered as HTML by
 * {@link AAREG_DecisionArchiveDocument} and filed in the access request's existing P360 case.
 * A decision never creates a case: until the application job has saved the case number, the build fails as
 * retryable so the job is retried after the application has been archived.
 *
 * Data access: the decision, its details and its application are read in system mode without sharing, limited to
 * the decision referenced by the claimed archive job.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Mapper
 */
public with sharing class AAREG_DecisionArchiveRequestBuilder {
    private final P360_ICodeTableService codeTableService;

    /**
     * Creates a builder that resolves P360 defaults from the code-table custom metadata.
     */
    public AAREG_DecisionArchiveRequestBuilder() {
        this(new P360_CodeTableMetadataService());
    }

    /**
     * Creates a builder with an injected code-table service.
     *
     * @param codeTableService Service used to resolve P360 default values.
     */
    public AAREG_DecisionArchiveRequestBuilder(P360_ICodeTableService codeTableService) {
        this.codeTableService = codeTableService;
    }

    /**
     * Builds the archive request for one decision document job.
     *
     * @param job Archive job with `Application_Decision__c`, `Access_Request__c`, `Idempotency_Key__c` and
     *        `Correlation_Id__c`.
     * @return Archive request with CreateDocument parameters for the existing case.
     * @throws P360_RetryableException When the access request has no P360 case number yet.
     * @throws P360_ContractException When the job is incomplete, the decision cannot be read, or the decision's
     *         application belongs to another access request than the job.
     * @throws P360_MissingCodeTableMappingException When a P360 default value is not configured or readable.
     */
    public P360_ArchiveRequestDto build(P360_Archive_Job__c job) {
        try {
            return buildRequest(job);
        } catch (P360_IntegrationException integrationError) {
            throw integrationError;
        } catch (Exception unexpectedError) {
            throw new P360_ContractException(
                'Decision archive request could not be built: ' + unexpectedError.getTypeName()
            );
        }
    }

    private P360_ArchiveRequestDto buildRequest(P360_Archive_Job__c job) {
        if (
            job == null ||
            job.Application_Decision__c == null ||
            job.Access_Request__c == null ||
            String.isBlank(job.Idempotency_Key__c)
        ) {
            throw new P360_ContractException('Decision archive job is incomplete.');
        }
        DecisionSourceReader reader = new DecisionSourceReader();
        List<Application_Decision__c> decisions = reader.decision(job.Application_Decision__c);
        if (decisions.isEmpty() || decisions[0].Application__r == null) {
            throw new P360_ContractException('Decision archive source is unavailable.');
        }
        if (decisions[0].Application__r.Access_Request__c != job.Access_Request__c) {
            throw new P360_ContractException('The decision does not belong to the archive job access request.');
        }
        String caseNumber = reader.caseNumber(job.Access_Request__c);
        if (String.isBlank(caseNumber)) {
            throw new P360_RetryableException('The P360 case for the decision has not been created yet.');
        }
        Application_Decision__c decision = decisions[0];
        String fileTitle = AAREG_DecisionArchiveDocument.fileTitle(decision);
        Blob letter = AAREG_DecisionArchiveDocument.render(
                decision.Application__r,
                decision,
                reader.details(decision.Id)
            )
            .toBlob();

        AAREG_ApplicationFileToP360FileMapper.Input file = new AAREG_ApplicationFileToP360FileMapper.Input();
        file.title = fileTitle;
        file.format = 'html';
        file.base64Data = EncodingUtil.base64Encode(letter);

        AAREG_DecisionToP360DocumentMapper.Input input = new AAREG_DecisionToP360DocumentMapper.Input();
        input.title = fileTitle;
        input.documentDate = decision.Decision_date__c == null ? System.today() : decision.Decision_date__c;
        input.caseNumber = caseNumber;
        input.externalId = job.Idempotency_Key__c;
        input.externalSystem = AAREG_ApplicationArchiveRequestBuilder.externalSystem();
        input.files = new List<AAREG_ApplicationFileToP360FileMapper.Input>{ file };
        input.organisation = new AAREG_OrganisationToP360ContactMapper.Input();
        input.organisation.name = AAREG_ApplicationArchiveRequestBuilder.firstNonBlank(
            decision.Application__r.AccountName__c,
            decision.Application__r.Account__r?.Name
        );
        input.organisation.organisationNumber = AAREG_ApplicationArchiveRequestBuilder.firstNonBlank(
            decision.Application__r.OrganizationNumber__c,
            decision.Application__r.Account__r?.INT_OrganizationNumber__c
        );

        P360_ArchiveRequestDto request = new P360_ArchiveRequestDto();
        request.correlationId = job.Correlation_Id__c;
        request.externalId = job.Idempotency_Key__c;
        request.title = fileTitle;
        request.createDocument = new AAREG_DecisionToP360DocumentMapper(codeTableService).mapToCreateDocument(input);
        return request;
    }

    /**
     * Reads the decision source independent of the processing user's sharing and field access,
     * limited to the single decision referenced by a claimed archive job.
     */
    private without sharing class DecisionSourceReader {
        List<Application_Decision__c> decision(Id decisionId) {
            return [
                SELECT
                    Id,
                    Name,
                    Status__c,
                    Decision_date__c,
                    decision_description__c,
                    Letter_terms_text__c,
                    Letter_complaint_text__c,
                    Letter_github_text__c,
                    Letter_webaccess_text__c,
                    Web_access_count__c,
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

        List<Application_Decision_Details__c> details(Id decisionId) {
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

        String caseNumber(Id accessRequestId) {
            List<Access_Request__c> accessRequests = [
                SELECT P360_Case_Number__c
                FROM Access_Request__c
                WHERE Id = :accessRequestId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            return accessRequests.isEmpty() ? null : accessRequests[0].P360_Case_Number__c;
        }
    }
}
