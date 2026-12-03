/**
 * Builds the complete P360 archive request for a submitted Aa-registeret application.
 * The document contains the readable application (or change application) as HTML, rendered by
 * {@link AAREG_ApplicationArchiveDocument}, followed by every current attachment linked to the application.
 * P360 stores the HTML as the production format and is responsible for converting it to the archive format. A new case is requested only when the access request has no P360 case number.
 *
 * Internal choices (configurable, pending confirmation by the P360 team): the external system defaults to
 * `Salesforce Aa-registeret` and can be overridden by `P360_Integration_Setting__c.External_System__c`;
 * the case identity is `ACCESS_REQUEST:<id>`; the document identity is the archive job idempotency key.
 *
 * Data access: the archive source (the application with its purposes and contact persons, its access request case
 * number and its linked files) is read
 * in system mode without sharing, limited to the application referenced by the claimed archive job. The processing user is
 * therefore not granted record or field access to applications, access requests or files.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Mapper
 */
public with sharing class AAREG_ApplicationArchiveRequestBuilder {
    /** External system used when no override is configured. */
    public static final String DEFAULT_EXTERNAL_SYSTEM = 'Salesforce Aa-registeret';

    @TestVisible
    private static final Integer MAX_INLINE_BASE64_LENGTH = 4000000;
    private static final String CASE_EXTERNAL_ID_PREFIX = 'ACCESS_REQUEST:';
    private static final String TITLE = 'Søknad om tilgang til Aa-registeret';
    private static final String CHANGE_TITLE = 'Endringssøknad om tilgang til Aa-registeret';

    private final P360_ICodeTableService codeTableService;

    /**
     * Creates a builder that resolves P360 defaults from the code-table custom metadata.
     */
    public AAREG_ApplicationArchiveRequestBuilder() {
        this(new P360_CodeTableMetadataService());
    }

    /**
     * Creates a builder with an injected code-table service.
     *
     * @param codeTableService Service used to resolve P360 default values.
     */
    public AAREG_ApplicationArchiveRequestBuilder(P360_ICodeTableService codeTableService) {
        this.codeTableService = codeTableService;
    }

    /**
     * Builds the archive request for one application document job.
     *
     * @param job Archive job with `Application__c`, `Idempotency_Key__c` and `Correlation_Id__c`.
     * @return Archive request with CreateDocument and, for a new case, CreateCase parameters.
     * @throws P360_ContractException When the application cannot be read or the files exceed the inline limit.
     * @throws P360_MissingCodeTableMappingException When a P360 default value is not configured or readable.
     */
    public P360_ArchiveRequestDto build(P360_Archive_Job__c job) {
        try {
            return buildRequest(job);
        } catch (P360_IntegrationException integrationError) {
            throw integrationError;
        } catch (Exception unexpectedError) {
            throw new P360_ContractException(
                'Application archive request could not be built: ' + unexpectedError.getTypeName()
            );
        }
    }

    private P360_ArchiveRequestDto buildRequest(P360_Archive_Job__c job) {
        if (job == null || job.Application__c == null || String.isBlank(job.Idempotency_Key__c)) {
            throw new P360_ContractException('Application archive job is incomplete.');
        }
        ArchiveSourceReader reader = new ArchiveSourceReader();
        List<Application__c> applications = reader.application(job.Application__c);
        if (applications.isEmpty() || applications[0].Access_Request__c == null) {
            throw new P360_ContractException('Application archive source is unavailable.');
        }
        Application__c application = applications[0];
        String externalSystem = externalSystem();
        String existingCaseNumber = application.Access_Request__r.P360_Case_Number__c;
        String title = TITLE + ' ' + application.Name;
        String documentTitle = application.AA_changesInApplication__c == true
            ? CHANGE_TITLE + ' ' + application.Name
            : title;
        Date documentDate = application.ApplicationSubmittedDate__c == null
            ? System.today()
            : application.ApplicationSubmittedDate__c;

        List<ContentVersion> attachments = reader.currentAttachments(application.Id);
        List<AAREG_ApplicationFileToP360FileMapper.Input> files = new List<AAREG_ApplicationFileToP360FileMapper.Input>{
            applicationDocumentFile(application, reader.bases(application.Id), reader.contacts(application.Id))
        };
        for (ContentVersion version : attachments) {
            files.add(file(version.Title, version.FileExtension, EncodingUtil.base64Encode(version.VersionData)));
        }
        requireInlineSize(files);

        AAREG_ApplicationToP360DocumentMapper.Input documentInput = new AAREG_ApplicationToP360DocumentMapper.Input();
        documentInput.title = documentTitle;
        documentInput.documentDate = documentDate;
        documentInput.caseNumber = existingCaseNumber;
        documentInput.externalId = job.Idempotency_Key__c;
        documentInput.externalSystem = externalSystem;
        documentInput.files = files;
        documentInput.organisation = applicant(application);

        P360_ArchiveRequestDto request = new P360_ArchiveRequestDto();
        request.correlationId = job.Correlation_Id__c;
        request.externalId = job.Idempotency_Key__c;
        request.title = documentTitle;
        request.createDocument = new AAREG_ApplicationToP360DocumentMapper(codeTableService)
            .mapToCreateDocument(documentInput);
        if (String.isBlank(existingCaseNumber)) {
            AAREG_ApplicationToP360CaseMapper.Input caseInput = new AAREG_ApplicationToP360CaseMapper.Input();
            caseInput.title = title;
            caseInput.externalId = CASE_EXTERNAL_ID_PREFIX + application.Access_Request__c;
            caseInput.externalSystem = externalSystem;
            caseInput.responsiblePersonIdNumber = application.AA_CaseHandlerNavIdent__c;
            request.createCase = new AAREG_ApplicationToP360CaseMapper(codeTableService).mapToCreateCase(caseInput);
        }
        return request;
    }

    private static AAREG_OrganisationToP360ContactMapper.Input applicant(Application__c application) {
        AAREG_OrganisationToP360ContactMapper.Input organisation = new AAREG_OrganisationToP360ContactMapper.Input();
        organisation.name = firstNonBlank(application.AccountName__c, application.Account__r?.Name);
        organisation.organisationNumber = firstNonBlank(
            application.OrganizationNumber__c,
            application.Account__r?.INT_OrganizationNumber__c
        );
        organisation.address = application.MailingAddress__c;
        organisation.zipCode = application.MailingPostalCode__c;
        organisation.zipPlace = application.MailingCity__c;
        return organisation;
    }

    /**
     * Returns the first value that is not blank.
     *
     * @param preferred Value to use when present.
     * @param fallback Value to use otherwise.
     * @return `preferred` when not blank, otherwise `fallback`.
     */
    public static String firstNonBlank(String preferred, String fallback) {
        return String.isBlank(preferred) ? fallback : preferred;
    }

    private static AAREG_ApplicationFileToP360FileMapper.Input applicationDocumentFile(
        Application__c application,
        List<ApplicationBasisCode__c> bases,
        List<RelatedContact__c> contacts
    ) {
        return file(
            AAREG_ApplicationArchiveDocument.fileTitle(application),
            'html',
            EncodingUtil.base64Encode(AAREG_ApplicationArchiveDocument.render(application, bases, contacts).toBlob())
        );
    }

    private static AAREG_ApplicationFileToP360FileMapper.Input file(String title, String format, String base64Data) {
        AAREG_ApplicationFileToP360FileMapper.Input input = new AAREG_ApplicationFileToP360FileMapper.Input();
        input.title = title;
        input.format = String.isBlank(format) ? null : format.toLowerCase();
        input.base64Data = base64Data;
        return input;
    }

    private static void requireInlineSize(List<AAREG_ApplicationFileToP360FileMapper.Input> files) {
        Integer totalLength = 0;
        for (AAREG_ApplicationFileToP360FileMapper.Input input : files) {
            totalLength += input.base64Data == null ? 0 : input.base64Data.length();
        }
        if (totalLength > MAX_INLINE_BASE64_LENGTH) {
            throw new P360_ContractException('Application files exceed the inline P360 upload limit.');
        }
    }

    /**
     * Returns the external system sent with archive identities.
     *
     * @return `P360_Integration_Setting__c.External_System__c`, or {@link DEFAULT_EXTERNAL_SYSTEM} when unset.
     */
    public static String externalSystem() {
        P360_Integration_Setting__c settings = P360_Integration_Setting__c.getOrgDefaults();
        return settings == null || String.isBlank(settings.External_System__c)
            ? DEFAULT_EXTERNAL_SYSTEM
            : settings.External_System__c.trim();
    }

    /**
     * Reads the archive source independent of the processing user's sharing and field access,
     * limited to the single application referenced by a claimed archive job.
     */
    private without sharing class ArchiveSourceReader {
        List<Application__c> application(Id applicationId) {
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

        List<ApplicationBasisCode__c> bases(Id applicationId) {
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

        List<RelatedContact__c> contacts(Id applicationId) {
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

        List<ContentVersion> currentAttachments(Id applicationId) {
            Set<Id> documentIds = new Set<Id>();
            for (ContentDocumentLink link : [
                SELECT ContentDocumentId
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :applicationId
                WITH SYSTEM_MODE
            ]) {
                documentIds.add(link.ContentDocumentId);
            }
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
    }
}
