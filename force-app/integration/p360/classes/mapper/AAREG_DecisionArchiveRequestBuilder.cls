/**
 * Builds the P360 archive request for a decision letter. The letter is built by {@link AAREG_LetterDocuments},
 * the same source as the customer PDF, and filed in the access request's existing P360 case.
 * A decision never creates a case: until the application job has saved the case number, the build fails as
 * retryable so the job is retried after the application has been archived.
 *
 * Data access: the decision, its details and its application are read in system mode by
 * {@link AAREG_LetterSourceReader}, limited to the decision referenced by the claimed archive job.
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
        } catch (AAREG_LetterLayout.ConfigurationException configurationError) {
            throw new P360_ContractException('Letter configuration is invalid: ' + configurationError.getMessage());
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
        AAREG_LetterDocuments.Letter source = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.DECISION,
            job.Application_Decision__c,
            AAREG_LetterDocuments.archiveOptions(job.Is_Migration__c)
        );
        if (source == null) {
            throw new P360_ContractException('Decision archive source is unavailable.');
        }
        Application_Decision__c decision = source.decision;
        if (decision.Application__r.Access_Request__c != job.Access_Request__c) {
            throw new P360_ContractException('The decision does not belong to the archive job access request.');
        }
        String caseNumber = new AAREG_LetterSourceReader().caseNumber(job.Access_Request__c);
        if (String.isBlank(caseNumber)) {
            throw new P360_RetryableException('The P360 case for the decision has not been created yet.');
        }
        String fileTitle = source.title;
        Blob letter = source.document.toBlob();

        AAREG_ApplicationFileToP360FileMapper.Input file = new AAREG_ApplicationFileToP360FileMapper.Input();
        file.title = fileTitle;
        file.format = 'html';
        file.base64Data = EncodingUtil.base64Encode(letter);

        AAREG_DecisionToP360DocumentMapper.Input input = new AAREG_DecisionToP360DocumentMapper.Input();
        input.title = fileTitle;
        input.documentDate = source.documentDate;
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
}
