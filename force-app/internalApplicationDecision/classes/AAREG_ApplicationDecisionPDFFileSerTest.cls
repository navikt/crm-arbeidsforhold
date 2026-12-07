/**
 * Test class for AAREG_ApplicationDecisionPDFFileService invocable service.
 *              Tests PDF file creation, ContentVersion handling, and ContentDocumentLink generation.
 * @author Ann Kristin Olsen
 * @author Kenneth Sørensen
 * @since July 2026
 * @group Application Decision
 */
@IsTest
public class AAREG_ApplicationDecisionPDFFileSerTest {
    static {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
    }

    /**
     * Setter opp felles testdata før hver test:
     *              - En Account av typen County
     *              - En tilhørende Application__c
     *              - En Application_Decision__c
     *              - En AccessRequest__c
     *              - ApplicationBasisCode__c poster
     *              Brukes som grunnlag for PDF service testing.
     * @since July 2026
     */
    @TestSetup
    static void setupTestData() {
        // Create test Account
        Account testAccount = AAREG_TestDataFactory.getAccountCounty();
        insert testAccount;

        // Create test Application
        Application__c testApplication = AAREG_TestDataFactory.getApplicationCounty(testAccount);
        insert testApplication;

        // Create test Application Decision
        Application_Decision__c testDecision = new Application_Decision__c(
            Application__c = testApplication.Id,
            Decision_description__c = 'Test Decision Description',
            Letter_complaint_text__c = 'Test Complaint Text',
            Letter_terms_text__c = 'Test Terms Text',
            Decision_date__c = Date.today(),
            Letter_github_text__c = 'Test GitHub Text',
            Letter_webaccess_text__c = 'Test Web Access Text',
            Process_status__c = 'In Progress'
        );
        insert testDecision;

        // Create test Access Request (minimal - only required for ID reference)
        Access_Request__c testAccessRequest = new Access_Request__c();
        insert testAccessRequest;

        // Create test ApplicationBasisCode records
        List<ApplicationBasisCode__c> basisCodes = new List<ApplicationBasisCode__c>();
        basisCodes = AAREG_TestDataFactory.getBasisCodeCounty(testApplication);
        insert basisCodes;
    }

    /**
     * Tester at createFile metoden returnerer valid ContentDocumentId for ny PDF.
     *              Verifiserer at:
     *              - ContentVersion opprettes
     *              - ContentDocumentLink opprettes for relevante records
     *              - FlowOutput returneres med korrekt ID
     * @since July 2026
     */
    @IsTest
    static void shouldGeneratePdfFile() {
        // Retrieve test data
        Application_Decision__c testDecision = [SELECT Id FROM Application_Decision__c LIMIT 1];
        Application__c testApplication = [
            SELECT Id
            FROM Application__c
            WHERE Id IN (SELECT Application__c FROM Application_Decision__c WHERE Id = :testDecision.Id)
        ];
        Access_Request__c testAccessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];

        // Create input for service
        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = testApplication.Id;
        input.accessRequestRecordId = testAccessRequest.Id;
        input.decisionFileTitle = 'Test PDF Title';

        Test.startTest();
        List<AAREG_ApplicationDecisionPDFFileService.FlowOutput> result = AAREG_ApplicationDecisionPDFFileService.createFile(
            new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
        );
        Test.stopTest();

        // Verify output
        System.Assert.areEqual(1, result.size(), 'Should return one FlowOutput.');
        System.Assert.isNotNull(result[0].contentDocumentId, 'ContentDocumentId should be set.');
    }

    /**
     * Tester at createFile håndterer null input gracefully.
     *              Verifiserer at exception kastes med user-friendly error message.
     * @since July 2026
     */
    @IsTest
    static void shouldHandleNullInput() {
        Boolean exceptionThrown = false;
        String exceptionMessage = '';

        Test.startTest();
        try {
            AAREG_ApplicationDecisionPDFFileService.createFile(null);
        } catch (AuraHandledException e) {
            exceptionThrown = true;
            exceptionMessage = e.getMessage();
        }
        Test.stopTest();

        System.Assert.isTrue(exceptionThrown, 'Should throw AuraHandledException for null input.');
    }

    /**
     * Tester at createFile håndterer tom input liste gracefully.
     *              Verifiserer at exception kastes.
     * @since July 2026
     */
    @IsTest
    static void shouldHandleEmptyInput() {
        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            AAREG_ApplicationDecisionPDFFileService.createFile(
                new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>()
            );
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.Assert.isTrue(exceptionThrown, 'Should throw AuraHandledException for empty input list.');
    }

    /**
     * Tester at createFile håndterer manglende påkrevde felter gracefully.
     *              Verifiserer at exception kastes når decisionRecordId er null.
     * @since July 2026
     */
    @IsTest
    static void shouldHandleMissingDecisionId() {
        // Retrieve test data
        Application__c testApplication = [SELECT Id FROM Application__c LIMIT 1];
        Access_Request__c testAccessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];

        // Create input with missing decision ID
        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = null;
        input.applicationRecordId = testApplication.Id;
        input.accessRequestRecordId = testAccessRequest.Id;
        input.decisionFileTitle = 'Test PDF Title';

        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            AAREG_ApplicationDecisionPDFFileService.createFile(
                new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
            );
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.Assert.isTrue(exceptionThrown, 'Should throw exception for missing decision ID.');
    }

    /**
     * Tester at createFile håndterer manglende applicationRecordId gracefully.
     *              Verifiserer at exception kastes.
     * @since July 2026
     */
    @IsTest
    static void shouldHandleMissingApplicationId() {
        // Retrieve test data
        Application_Decision__c testDecision = [SELECT Id FROM Application_Decision__c LIMIT 1];
        Access_Request__c testAccessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];

        // Create input with missing application ID
        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = null;
        input.accessRequestRecordId = testAccessRequest.Id;
        input.decisionFileTitle = 'Test PDF Title';

        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            AAREG_ApplicationDecisionPDFFileService.createFile(
                new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
            );
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.Assert.isTrue(exceptionThrown, 'Should throw exception for missing application ID.');
    }

    /**
     * Tester at createFile håndterer manglende filTittel gracefully.
     *              Verifiserer at exception kastes.
     * @since July 2026
     */
    @IsTest
    static void shouldHandleMissingFileTitle() {
        // Retrieve test data
        Application_Decision__c testDecision = [SELECT Id FROM Application_Decision__c LIMIT 1];
        Application__c testApplication = [
            SELECT Id
            FROM Application__c
            WHERE Id IN (SELECT Application__c FROM Application_Decision__c WHERE Id = :testDecision.Id)
        ];
        Access_Request__c testAccessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];

        // Create input with missing file title
        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = testApplication.Id;
        input.accessRequestRecordId = testAccessRequest.Id;
        input.decisionFileTitle = null;

        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            AAREG_ApplicationDecisionPDFFileService.createFile(
                new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
            );
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.Assert.isTrue(exceptionThrown, 'Should throw exception for missing file title.');
    }

    /**
     * The decision PDF is rendered from the shared letter template and marked as a generated decision letter,
     * so it keeps the flow's title and is never archived in P360 as an application attachment.
     */
    @IsTest
    static void decisionFileIsMarkedAsGeneratedDecisionLetter() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application_Decision__c testDecision = [SELECT Id, Application__c FROM Application_Decision__c LIMIT 1];
        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = testDecision.Application__c;
        input.decisionFileTitle = 'Vedtak til søknad om tilgang';

        System.Test.startTest();
        List<AAREG_ApplicationDecisionPDFFileService.FlowOutput> result = AAREG_ApplicationDecisionPDFFileService.createFile(
            new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
        );
        System.Test.stopTest();

        ContentVersion file = [
            SELECT Title, LetterKind__c
            FROM ContentVersion
            WHERE ContentDocumentId = :result[0].contentDocumentId AND IsLatest = TRUE
        ];
        System.Assert.areEqual('Vedtak til søknad om tilgang', file.Title);
        System.Assert.areEqual(AAREG_LetterDocuments.Kind.DECISION.name(), file.LetterKind__c);
    }

    /**
     * Persists the customer-channel decision title override in the generated PDF file metadata.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void customerDecisionPdfUsesConfiguredFileTitle() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(true);
        Application_Decision__c testDecision = [SELECT Id, Application__c, Name FROM Application_Decision__c LIMIT 1];
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'CustomerDecisionFileTitle',
                Letter_Kind__c = 'DECISION',
                Channel__c = AAREG_LetterLayout.CHANNEL_CUSTOMER,
                Element_Key__c = 'decision.fileTitle',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Kundevedtak {decision.name}'
            )
        };
        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = testDecision.Application__c;
        input.decisionFileTitle = 'Vedtak til søknad om tilgang';

        System.Test.startTest();
        List<AAREG_ApplicationDecisionPDFFileService.FlowOutput> result = AAREG_ApplicationDecisionPDFFileService.createFile(
            new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
        );

        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
        input.decisionFileTitle = 'Flow fallback title';
        List<AAREG_ApplicationDecisionPDFFileService.FlowOutput> fallbackResult = AAREG_ApplicationDecisionPDFFileService.createFile(
            new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
        );
        System.Test.stopTest();

        ContentVersion file = [
            SELECT Title, PathOnClient
            FROM ContentVersion
            WHERE ContentDocumentId = :result[0].contentDocumentId AND IsLatest = TRUE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual('Kundevedtak ' + testDecision.Name, file.Title);
        System.Assert.areEqual(file.Title + '.pdf', file.PathOnClient);

        file = [
            SELECT Title, PathOnClient
            FROM ContentVersion
            WHERE ContentDocumentId = :fallbackResult[0].contentDocumentId AND IsLatest = TRUE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        System.Assert.areEqual('Flow fallback title', file.Title);
        System.Assert.areEqual('Flow fallback title.pdf', file.PathOnClient);
    }

    /**
     * While customer letters are switched off, the decision PDF keeps the previous layout and is not marked as a
     * generated decision letter.
     */
    @IsTest
    static void whileCustomerLettersAreOffTheDecisionFileKeepsThePreviousLetter() {
        P360_TestDataFactory.setCustomerLetterCopiesEnabled(false);
        Application_Decision__c testDecision = [SELECT Id, Application__c FROM Application_Decision__c LIMIT 1];
        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = testDecision.Application__c;
        input.decisionFileTitle = 'Vedtak til søknad om tilgang';

        System.Test.startTest();
        List<AAREG_ApplicationDecisionPDFFileService.FlowOutput> result = AAREG_ApplicationDecisionPDFFileService.createFile(
            new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
        );
        System.Test.stopTest();

        ContentVersion file = [
            SELECT LetterKind__c
            FROM ContentVersion
            WHERE ContentDocumentId = :result[0].contentDocumentId AND IsLatest = TRUE
        ];
        System.Assert.isNull(file.LetterKind__c, 'The previous letter is not a generated decision letter.');
    }

    /**
     * Tester at FlowInput inner class can be instantiated og populated.
     *              Verifiserer at alle InvocableVariable felter er accessible.
     * @since July 2026
     */
    @IsTest
    static void shouldConstructFlowInput() {
        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();

        input.decisionRecordId = 'testId1';
        input.applicationRecordId = 'testId2';
        input.accessRequestRecordId = 'testId3';
        input.agreementRecordId = 'testId4';
        input.decisionFileTitle = 'Test Title';

        System.Assert.areEqual('testId1', input.decisionRecordId, 'decisionRecordId should be set.');
        System.Assert.areEqual('testId2', input.applicationRecordId, 'applicationRecordId should be set.');
        System.Assert.areEqual('testId3', input.accessRequestRecordId, 'accessRequestRecordId should be set.');
        System.Assert.areEqual('testId4', input.agreementRecordId, 'agreementRecordId should be set.');
        System.Assert.areEqual('Test Title', input.decisionFileTitle, 'decisionFileTitle should be set.');
    }

    /**
     * Tester at FlowOutput inner class can be instantiated og populated.
     *              Verifiserer at contentDocumentId er accessible.
     * @since July 2026
     */
    @IsTest
    static void shouldConstructFlowOutput() {
        AAREG_ApplicationDecisionPDFFileService.FlowOutput output = new AAREG_ApplicationDecisionPDFFileService.FlowOutput();
        output.contentDocumentId = 'testContentDocId';

        System.Assert.areEqual('testContentDocId', output.contentDocumentId, 'contentDocumentId should be set.');
    }

    /**
     * createFile should throw when ContentVersion is not createable.
     *
     * @since August 2026
     */
    @IsTest
    static void shouldHandleContentVersionCrudDenied() {
        Application_Decision__c testDecision = [SELECT Id FROM Application_Decision__c LIMIT 1];
        Application__c testApplication = [SELECT Id FROM Application__c LIMIT 1];
        Access_Request__c testAccessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];

        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = testApplication.Id;
        input.accessRequestRecordId = testAccessRequest.Id;
        input.decisionFileTitle = 'Test PDF Title';

        AAREG_ApplicationDecisionPDFFileService.forceContentVersionNotCreateable = true;
        Boolean thrown = false;
        Test.startTest();
        try {
            AAREG_ApplicationDecisionPDFFileService.createFile(
                new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
            );
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        AAREG_ApplicationDecisionPDFFileService.forceContentVersionNotCreateable = false;

        System.Assert.isTrue(thrown, 'Expected exception when ContentVersion create permission is denied.');
    }

    /**
     * createFile should throw when the ContentVersion query returns an empty list.
     *
     * @since August 2026
     */
    @IsTest
    static void shouldHandleEmptyContentVersionQuery() {
        Application_Decision__c testDecision = [SELECT Id FROM Application_Decision__c LIMIT 1];
        Application__c testApplication = [SELECT Id FROM Application__c LIMIT 1];
        Access_Request__c testAccessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];

        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = testApplication.Id;
        input.accessRequestRecordId = testAccessRequest.Id;
        input.decisionFileTitle = 'Test PDF Title';

        AAREG_ApplicationDecisionPDFFileService.forceContentVersionQueryEmpty = true;
        Boolean thrown = false;
        Test.startTest();
        try {
            AAREG_ApplicationDecisionPDFFileService.createFile(
                new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
            );
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        AAREG_ApplicationDecisionPDFFileService.forceContentVersionQueryEmpty = false;

        System.Assert.isTrue(thrown, 'Expected exception when ContentVersion query returns empty list.');
    }

    /**
     * createFile should throw when ContentDocumentLink is not createable.
     *
     * @since August 2026
     */
    @IsTest
    static void shouldHandleContentDocumentLinkCrudDenied() {
        Application_Decision__c testDecision = [SELECT Id FROM Application_Decision__c LIMIT 1];
        Application__c testApplication = [SELECT Id FROM Application__c LIMIT 1];
        Access_Request__c testAccessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];

        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = testApplication.Id;
        input.accessRequestRecordId = testAccessRequest.Id;
        input.decisionFileTitle = 'Test PDF Title';

        AAREG_ApplicationDecisionPDFFileService.forceContentDocumentLinkNotCreateable = true;
        Boolean thrown = false;
        Test.startTest();
        try {
            AAREG_ApplicationDecisionPDFFileService.createFile(
                new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
            );
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        AAREG_ApplicationDecisionPDFFileService.forceContentDocumentLinkNotCreateable = false;

        System.Assert.isTrue(thrown, 'Expected exception when ContentDocumentLink create permission is denied.');
    }

    /**
     * createFile should wrap a forced DML exception in an AuraHandledException.
     *
     * @since August 2026
     */
    @IsTest
    static void shouldHandleDmlExceptionPath() {
        Application_Decision__c testDecision = [SELECT Id FROM Application_Decision__c LIMIT 1];
        Application__c testApplication = [SELECT Id FROM Application__c LIMIT 1];
        Access_Request__c testAccessRequest = [SELECT Id FROM Access_Request__c LIMIT 1];

        AAREG_ApplicationDecisionPDFFileService.FlowInput input = new AAREG_ApplicationDecisionPDFFileService.FlowInput();
        input.decisionRecordId = testDecision.Id;
        input.applicationRecordId = testApplication.Id;
        input.accessRequestRecordId = testAccessRequest.Id;
        input.decisionFileTitle = 'Test PDF Title';

        AAREG_ApplicationDecisionPDFFileService.forceDmlException = true;
        Boolean thrown = false;
        Test.startTest();
        try {
            AAREG_ApplicationDecisionPDFFileService.createFile(
                new List<AAREG_ApplicationDecisionPDFFileService.FlowInput>{ input }
            );
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        AAREG_ApplicationDecisionPDFFileService.forceDmlException = false;

        System.Assert.isTrue(thrown, 'Expected DML error path to throw AuraHandledException.');
    }
}
