/**
 * Verifies Salesforce application mapping to the P360 CreateDocument request.
 *
 * @author Kenneth Sørensen
 * @since 2026-09
 * @group P360 Mapper
 */
@IsTest
private class AAREG_CreateDocumentMapperTest {
    /**
     * Verifies that an application document uses approved document defaults and preserves input identity fields.
     *
     * @since 2026-09
     */
    @IsTest
    static void mapsApplicationDocumentToCreateDocumentRequest() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        PermissionSet codeTableAccess = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'P360_Code_Table_Access'
            LIMIT 1
        ];
        insert new PermissionSetAssignment(AssigneeId = minimumAccessUser.Id, PermissionSetId = codeTableAccess.Id);

        System.runAs(minimumAccessUser) {
            AAREG_ApplicationToP360DocumentMapper.Input input = new AAREG_ApplicationToP360DocumentMapper.Input();
            input.title = 'Søknad - Tilgang til Aa-registeret - S111001';
            input.documentDate = Date.newInstance(2024, 12, 8);
            input.caseNumber = '25/204';
            input.externalId = 'S111001-document';
            input.externalSystem = 'crm-arbeidsforhold';
            AAREG_ApplicationFileToP360FileMapper.Input fileInput = new AAREG_ApplicationFileToP360FileMapper.Input();
            fileInput.title = input.title;
            fileInput.format = 'docx';
            fileInput.base64Data = 'UEsDBA==';
            input.files = new List<AAREG_ApplicationFileToP360FileMapper.Input>{ fileInput };
            input.organisation = new AAREG_OrganisationToP360ContactMapper.Input();
            input.organisation.name = 'Syntetisk Kommune';
            input.organisation.organisationNumber = '999999999';
            input.organisation.address = 'Postboks 1';
            input.organisation.zipCode = '0001';
            input.organisation.zipPlace = 'Oslo';

            P360_CreateDocumentRequestDto request = new AAREG_ApplicationToP360DocumentMapper(
                    new P360_CodeTableMetadataService()
                )
                .mapToCreateDocument(input);

            System.Assert.areEqual(input.title, request.title, 'Expected the document title.');
            System.Assert.areEqual(input.documentDate, request.documentDate, 'Expected the document date.');
            System.Assert.areEqual(input.caseNumber, request.caseNumber, 'Expected the case number.');
            System.Assert.areEqual(input.externalId, request.externalId, 'Expected the external document id.');
            System.Assert.areEqual(input.externalSystem, request.externalSystem, 'Expected the source system.');
            System.Assert.areEqual('Saksdokument', request.archive, 'Expected the approved document archive.');
            System.Assert.areEqual('J', request.status, 'Expected the approved journal status.');
            System.Assert.areEqual('U', request.accessCode, 'Expected the approved access code.');
            System.Assert.areEqual('Alle ansatte i Nav', request.accessGroup, 'Expected the approved access group.');
            System.Assert.areEqual('Dokument inn', request.category, 'Expected the configured incoming category.');
            System.Assert.areEqual(1, request.files.size(), 'Expected the document file to be mapped.');
            System.Assert.areEqual('docx', request.files[0].format, 'Expected the file format.');
            System.Assert.areEqual('UEsDBA==', request.files[0].base64Data, 'Expected the base64 file data.');
            System.Assert.areEqual(
                1,
                request.unregisteredContacts.size(),
                'Expected the applicant as the only contact.'
            );
            P360_UnregisteredContactParameterDto sender = request.unregisteredContacts[0];
            System.Assert.areEqual('Avsender', sender.role, 'Expected the applicant to be the external sender.');
            System.Assert.areEqual('Syntetisk Kommune', sender.contactName, 'Expected the organisation name.');
            System.Assert.areEqual('999999999', sender.referenceNumber, 'Expected the organisation number.');
            System.Assert.areEqual('Postboks 1', sender.address, 'Expected the mailing address.');
            System.Assert.areEqual('0001', sender.zipCode, 'Expected the postal code.');
            System.Assert.areEqual('Oslo', sender.zipPlace, 'Expected the postal place.');
        }
    }

    /**
     * Rejects an incoming document without an applicant, because P360 requires an external sender.
     *
     * @since 2026-12
     */
    @IsTest
    static void applicationDocumentWithoutApplicantIsRejected() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            AAREG_ApplicationToP360DocumentMapper.Input input = new AAREG_ApplicationToP360DocumentMapper.Input();
            input.title = 'Søknad - Tilgang til Aa-registeret - S111001';
            input.documentDate = Date.newInstance(2024, 12, 8);
            input.externalId = 'S111001-document';
            input.externalSystem = 'crm-arbeidsforhold';
            input.organisation = new AAREG_OrganisationToP360ContactMapper.Input();

            try {
                new AAREG_ApplicationToP360DocumentMapper(new P360_CodeTableMetadataService())
                    .mapToCreateDocument(input);
                System.Assert.fail('Expected a contract exception for a missing sender.');
            } catch (P360_ContractException expected) {
                System.Assert.isTrue(
                    expected.getMessage().contains('organisation name'),
                    'Expected the missing organisation name to be named: ' + expected.getMessage()
                );
            }
        }
    }
}
