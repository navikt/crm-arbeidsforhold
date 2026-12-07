/**
 * Builds the complete P360 archive request for a submitted Aa-registeret application.
 * A submission job archives the letter and attachment versions frozen in its
 * {@link AAREG_SubmissionSnapshotService} snapshot. Migration jobs always rebuild the current letter with the
 * MIGRATION variant and include every current linked file, even when the job has a submission snapshot.
 * P360 stores the HTML as the production format and is responsible for converting it to the archive format. A new case is requested only when the access request has no P360 case number.
 *
 * Internal choices (configurable, pending confirmation by the P360 team): the external system defaults to
 * `Salesforce Aa-registeret` and can be overridden by `P360_Integration_Setting__c.External_System__c`;
 * the case identity is `ACCESS_REQUEST:<id>`; the document identity is the archive job idempotency key.
 *
 * Data access: the archive source (the application with its purposes and contact persons, its access request case
 * number and its linked files) is read in system mode by {@link AAREG_LetterSourceReader}, limited to the application
 * referenced by the claimed archive job. The processing user is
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
     * @param job Archive job with `Application__c`, `Idempotency_Key__c`, `Correlation_Id__c` and either
     *        `Submission_Snapshot_Id__c` or `Is_Migration__c`.
     * @return Archive request with CreateDocument and, for a new case, CreateCase parameters.
     * @throws P360_ContractException When the application cannot be read or the files exceed the inline limit.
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
                'Application archive request could not be built: ' + unexpectedError.getTypeName()
            );
        }
    }

    private static Id snapshotId(String value) {
        try {
            return Id.valueOf(value);
        } catch (StringException invalidId) {
            throw new P360_ContractException('Application archive snapshot id is invalid.');
        }
    }

    private P360_ArchiveRequestDto buildRequest(P360_Archive_Job__c job) {
        if (job == null || job.Application__c == null || String.isBlank(job.Idempotency_Key__c)) {
            throw new P360_ContractException('Application archive job is incomplete.');
        }
        ArchiveSource source;
        if (job.Is_Migration__c == true) {
            source = migrationSource(job);
        } else if (String.isNotBlank(job.Submission_Snapshot_Id__c)) {
            source = snapshotSource(job);
        } else {
            throw new P360_ContractException('Application archive job is incomplete.');
        }
        Application__c application = source.application;
        String externalSystem = externalSystem();
        String existingCaseNumber = application.Access_Request__r.P360_Case_Number__c;
        String title = source.caseTitle;
        String documentTitle = source.archiveTitle;
        Date documentDate = source.documentDate;
        List<AAREG_ApplicationFileToP360FileMapper.Input> files = source.files;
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

    private static ArchiveSource snapshotSource(P360_Archive_Job__c job) {
        Application__c application = application(job.Application__c);
        AAREG_SubmissionSnapshotService.Snapshot snapshot = AAREG_SubmissionSnapshotService.read(
            application.Id,
            snapshotId(job.Submission_Snapshot_Id__c)
        );
        ArchiveSource source = new ArchiveSource(application, snapshot.caseTitle, snapshot.archiveTitle);
        source.documentDate = snapshot.documentDate;
        source.files.add(
            file(snapshot.letterTitle, 'html', EncodingUtil.base64Encode(Blob.valueOf(snapshot.archiveHtml)))
        );
        List<ContentVersion> attachments = new AAREG_LetterSourceReader()
            .attachmentVersions(application.Id, snapshot.attachmentVersionIds);
        if (attachments.size() != new Set<Id>(snapshot.attachmentVersionIds).size()) {
            throw new P360_ContractException('Application submission attachments are unavailable.');
        }
        source.addAttachments(attachments);
        return source;
    }

    private static ArchiveSource migrationSource(P360_Archive_Job__c job) {
        if (job.Is_Migration__c != true) {
            throw new P360_ContractException('Application archive job is incomplete.');
        }
        AAREG_LetterDocuments.Letter letter = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.APPLICATION,
            job.Application__c,
            AAREG_LetterDocuments.archiveOptions(true)
        );
        if (letter == null || letter.application.Access_Request__c == null) {
            throw new P360_ContractException('Application archive source is unavailable.');
        }
        ArchiveSource source = new ArchiveSource(letter.application, letter.caseTitle, letter.archiveTitle);
        source.documentDate = letter.documentDate;
        source.files.add(file(letter.title, 'html', EncodingUtil.base64Encode(letter.document.toBlob())));
        source.addAttachments(new AAREG_LetterSourceReader().migrationAttachments(letter.application.Id));
        return source;
    }

    private static Application__c application(Id applicationId) {
        List<Application__c> applications = new AAREG_LetterSourceReader().application(applicationId);
        if (applications.isEmpty() || applications[0].Access_Request__c == null) {
            throw new P360_ContractException('Application archive source is unavailable.');
        }
        return applications[0];
    }

    /**
     * The letter and files to archive: frozen at submission, or read live for a migrated application.
     */
    private class ArchiveSource {
        final Application__c application;
        final String caseTitle;
        final String archiveTitle;
        Date documentDate;
        final List<AAREG_ApplicationFileToP360FileMapper.Input> files = new List<AAREG_ApplicationFileToP360FileMapper.Input>();

        ArchiveSource(Application__c application, String caseTitle, String archiveTitle) {
            this.application = application;
            this.caseTitle = caseTitle;
            this.archiveTitle = archiveTitle;
        }

        void addAttachments(List<ContentVersion> attachments) {
            for (ContentVersion version : attachments) {
                files.add(file(version.Title, version.FileExtension, EncodingUtil.base64Encode(version.VersionData)));
            }
        }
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
}
