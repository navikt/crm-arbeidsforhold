/**
 * Builds the P360 archive request for an agreement. The agreement is rendered as HTML by
 * {@link AAREG_AgreementArchiveDocument} and filed in the access request's existing P360 case as an outgoing
 * document, using the approved decision-document defaults until the P360 team confirms agreement-specific values.
 * An agreement never creates a case: until the application job has saved the case number, the build fails as
 * retryable. A termination job (`AgreementTermination`) files a short letter recording that the agreement has
 * ended, dated with the confirmed cancellation date.
 *
 * Data access: the agreement, its granted purposes and its contact persons are read in system mode without sharing,
 * limited to the agreement referenced by the claimed archive job.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Mapper
 */
public with sharing class AAREG_AgreementArchiveRequestBuilder {
    private static final String AGREEMENT_TERMINATION_EVENT = 'AgreementTermination';
    private final P360_ICodeTableService codeTableService;

    /**
     * Creates a builder that resolves P360 defaults from the code-table custom metadata.
     */
    public AAREG_AgreementArchiveRequestBuilder() {
        this(new P360_CodeTableMetadataService());
    }

    /**
     * Creates a builder with an injected code-table service.
     *
     * @param codeTableService Service used to resolve P360 default values.
     */
    public AAREG_AgreementArchiveRequestBuilder(P360_ICodeTableService codeTableService) {
        this.codeTableService = codeTableService;
    }

    /**
     * Builds the archive request for one agreement document job.
     *
     * @param job Archive job with `Agreement__c`, `Access_Request__c`, `Idempotency_Key__c`, `Correlation_Id__c` and
     *        `Archive_Event_Type__c`.
     * @return Archive request with CreateDocument parameters for the existing case.
     * @throws P360_RetryableException When the access request has no P360 case number yet.
     * @throws P360_ContractException When the job is incomplete, the agreement cannot be read, or the agreement
     *         belongs to another access request than the job.
     * @throws P360_MissingCodeTableMappingException When a P360 default value is not configured or readable.
     */
    public P360_ArchiveRequestDto build(P360_Archive_Job__c job) {
        try {
            return buildRequest(job);
        } catch (P360_IntegrationException integrationError) {
            throw integrationError;
        } catch (Exception unexpectedError) {
            throw new P360_ContractException(
                'Agreement archive request could not be built: ' + unexpectedError.getTypeName()
            );
        }
    }

    private P360_ArchiveRequestDto buildRequest(P360_Archive_Job__c job) {
        if (
            job == null ||
            job.Agreement__c == null ||
            job.Access_Request__c == null ||
            String.isBlank(job.Idempotency_Key__c)
        ) {
            throw new P360_ContractException('Agreement archive job is incomplete.');
        }
        AgreementSourceReader reader = new AgreementSourceReader();
        List<Agreement__c> agreements = reader.agreement(job.Agreement__c);
        if (agreements.isEmpty()) {
            throw new P360_ContractException('Agreement archive source is unavailable.');
        }
        if (agreements[0].Access_Request__c != job.Access_Request__c) {
            throw new P360_ContractException('The agreement does not belong to the archive job access request.');
        }
        String caseNumber = reader.caseNumber(job.Access_Request__c);
        if (String.isBlank(caseNumber)) {
            throw new P360_RetryableException('The P360 case for the agreement has not been created yet.');
        }
        Agreement__c agreement = agreements[0];
        Boolean termination = job.Archive_Event_Type__c == AGREEMENT_TERMINATION_EVENT;
        String fileTitle;
        Blob document;
        Date documentDate;
        if (termination) {
            documentDate = agreement.AA_ConfirmedAgreementCancellationDate__c != null
                ? agreement.AA_ConfirmedAgreementCancellationDate__c
                : System.today();
            fileTitle = AAREG_AgreementArchiveDocument.terminationFileTitle(agreement);
            document = AAREG_AgreementArchiveDocument.renderTermination(agreement, documentDate).toBlob();
        } else {
            documentDate = agreement.lastRevisionDate__c != null
                ? agreement.lastRevisionDate__c
                : agreement.CreatedDate.date();
            fileTitle = AAREG_AgreementArchiveDocument.fileTitle(agreement);
            document = AAREG_AgreementArchiveDocument.render(
                    agreement,
                    reader.purposes(agreement.Id),
                    reader.contacts(agreement.Id)
                )
                .toBlob();
        }

        AAREG_ApplicationFileToP360FileMapper.Input file = new AAREG_ApplicationFileToP360FileMapper.Input();
        file.title = fileTitle;
        file.format = 'html';
        file.base64Data = EncodingUtil.base64Encode(document);

        AAREG_DecisionToP360DocumentMapper.Input input = new AAREG_DecisionToP360DocumentMapper.Input();
        input.title = fileTitle;
        input.documentDate = documentDate;
        input.caseNumber = caseNumber;
        input.externalId = job.Idempotency_Key__c;
        input.externalSystem = AAREG_ApplicationArchiveRequestBuilder.externalSystem();
        input.files = new List<AAREG_ApplicationFileToP360FileMapper.Input>{ file };
        input.organisation = new AAREG_OrganisationToP360ContactMapper.Input();
        input.organisation.name = AAREG_ApplicationArchiveRequestBuilder.firstNonBlank(
            AAREG_ApplicationArchiveRequestBuilder.firstNonBlank(
                agreement.AccountName__c,
                agreement.Application__r?.AccountName__c
            ),
            agreement.Access_Request__r?.Account__r?.Name
        );
        input.organisation.organisationNumber = AAREG_ApplicationArchiveRequestBuilder.firstNonBlank(
            AAREG_ApplicationArchiveRequestBuilder.firstNonBlank(
                agreement.OrganizationNumber__c,
                agreement.Application__r?.OrganizationNumber__c
            ),
            agreement.Access_Request__r?.Account__r?.INT_OrganizationNumber__c
        );

        P360_ArchiveRequestDto request = new P360_ArchiveRequestDto();
        request.correlationId = job.Correlation_Id__c;
        request.externalId = job.Idempotency_Key__c;
        request.title = fileTitle;
        request.createDocument = new AAREG_DecisionToP360DocumentMapper(codeTableService).mapToCreateDocument(input);
        return request;
    }

    /**
     * Reads the agreement source independent of the processing user's sharing and field access,
     * limited to the single agreement referenced by a claimed archive job.
     */
    private without sharing class AgreementSourceReader {
        List<Agreement__c> agreement(Id agreementId) {
            return [
                SELECT
                    Id,
                    Name,
                    Access_Request__c,
                    Status__c,
                    CreatedDate,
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

        List<Application_Decision_Details__c> purposes(Id agreementId) {
            return [
                SELECT Purpose__c, Legal_Basis__c, Processing_Basis__c
                FROM Application_Decision_Details__c
                WHERE Agreement__c = :agreementId AND Approved__c = TRUE
                WITH SYSTEM_MODE
                ORDER BY CreatedDate ASC, Id ASC
            ];
        }

        List<RelatedContact__c> contacts(Id agreementId) {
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
