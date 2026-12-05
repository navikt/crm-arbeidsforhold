/**
 * Verifies Salesforce decision mapping to the P360 outgoing decision document request.
 *
 * @author Kenneth Sørensen
 * @since 2026-09
 * @group P360 Mapper
 */
@IsTest
private class AAREG_DecisionDocumentMapperTest {
    /**
     * Verifies that a decision document uses approved outgoing-document defaults and preserves identity fields.
     *
     * @since 2026-09
     */
    @IsTest
    static void mapsDecisionDocumentToCreateDocumentRequest() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        PermissionSet codeTableAccess = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'P360_Code_Table_Access'
            LIMIT 1
        ];
        insert new PermissionSetAssignment(AssigneeId = minimumAccessUser.Id, PermissionSetId = codeTableAccess.Id);

        System.runAs(minimumAccessUser) {
            AAREG_DecisionToP360DocumentMapper.Input input = new AAREG_DecisionToP360DocumentMapper.Input();
            input.title = 'Vedtak - Tilgang til Aa-registeret - S111001';
            input.documentDate = Date.newInstance(2024, 12, 8);
            input.caseNumber = '25/204';
            input.externalId = 'S111001-decision-document';
            input.externalSystem = 'crm-arbeidsforhold';
            AAREG_ApplicationFileToP360FileMapper.Input fileInput = new AAREG_ApplicationFileToP360FileMapper.Input();
            fileInput.title = input.title;
            fileInput.format = 'docx';
            fileInput.base64Data = 'UEsDBA==';
            input.files = new List<AAREG_ApplicationFileToP360FileMapper.Input>{ fileInput };
            input.organisation = new AAREG_OrganisationToP360ContactMapper.Input();
            input.organisation.name = 'Syntetisk Kommune';
            input.organisation.organisationNumber = '999999999';

            P360_CreateDocumentRequestDto request = new AAREG_DecisionToP360DocumentMapper(
                    new P360_CodeTableMetadataService()
                )
                .mapToCreateDocument(input);

            System.Assert.areEqual(input.title, request.title, 'Expected the decision title.');
            System.Assert.areEqual(input.documentDate, request.documentDate, 'Expected the decision document date.');
            System.Assert.areEqual(input.caseNumber, request.caseNumber, 'Expected the case number.');
            System.Assert.areEqual(input.externalId, request.externalId, 'Expected the external document id.');
            System.Assert.areEqual(
                'Saksdokument',
                request.archive,
                'Decision letters must use an archive code that exists in P360.'
            );
            System.Assert.areEqual('Dokument ut', request.category, 'Expected the approved decision category.');
            System.Assert.areEqual('J', request.status, 'Expected the approved journal status.');
            System.Assert.areEqual('U', request.accessCode, 'Expected the approved access code.');
            System.Assert.areEqual('Alle ansatte i Nav', request.accessGroup, 'Expected the approved access group.');
            System.Assert.areEqual(1, request.files.size(), 'Expected the decision file to be mapped.');
            System.Assert.areEqual('docx', request.files[0].format, 'Expected the file format.');
            System.Assert.areEqual('UEsDBA==', request.files[0].base64Data, 'Expected the base64 file data.');
            System.Assert.areEqual(
                1,
                request.unregisteredContacts.size(),
                'Expected the applicant as the only contact.'
            );
            P360_UnregisteredContactParameterDto recipient = request.unregisteredContacts[0];
            System.Assert.areEqual('Mottaker', recipient.role, 'Expected the applicant to be the external recipient.');
            System.Assert.areEqual('Syntetisk Kommune', recipient.contactName, 'Expected the organisation name.');
            System.Assert.areEqual('999999999', recipient.referenceNumber, 'Expected the organisation number.');
            System.Assert.isNull(recipient.address, 'Expected no invented address.');
        }
    }

    /**
     * Rejects an outgoing document without a recipient, because P360 requires an external recipient.
     *
     * @since 2026-12
     */
    @IsTest
    static void decisionDocumentWithoutRecipientIsRejected() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            AAREG_DecisionToP360DocumentMapper.Input input = new AAREG_DecisionToP360DocumentMapper.Input();
            input.title = 'Vedtak - Tilgang til Aa-registeret - S111001';
            input.documentDate = Date.newInstance(2024, 12, 8);
            input.caseNumber = '25/204';
            input.externalId = 'S111001-decision-document';
            input.externalSystem = 'crm-arbeidsforhold';

            try {
                new AAREG_DecisionToP360DocumentMapper(new P360_CodeTableMetadataService()).mapToCreateDocument(input);
                System.Assert.fail('Expected a contract exception for a missing recipient.');
            } catch (P360_ContractException expected) {
                System.Assert.isTrue(
                    expected.getMessage().contains('organisation'),
                    'Expected the missing organisation to be named: ' + expected.getMessage()
                );
            }
        }
    }
}
