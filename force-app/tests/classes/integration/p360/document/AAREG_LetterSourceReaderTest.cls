/**
 * Verifies the shared letter source reader.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 */
@IsTest
private class AAREG_LetterSourceReaderTest {
    @IsTest
    static void generatedLetterCopiesAreNotApplicationAttachments() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        insert as system application;
        ContentVersion upload = new ContentVersion(
            Title = 'Vedlegg',
            PathOnClient = 'vedlegg.pdf',
            VersionData = Blob.valueOf('vedlegg'),
            FirstPublishLocationId = application.Id
        );
        ContentVersion letterCopy = new ContentVersion(
            Title = 'Søknad S-000001',
            PathOnClient = 'soknad.pdf',
            VersionData = Blob.valueOf('kopi'),
            FirstPublishLocationId = application.Id,
            LetterKind__c = 'APPLICATION'
        );
        insert as system new List<ContentVersion>{ upload, letterCopy };

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            List<ContentVersion> attachments = new AAREG_LetterSourceReader().currentAttachments(application.Id);
            System.Test.stopTest();

            System.Assert.areEqual(1, attachments.size(), 'Only the uploaded file is an attachment.');
            System.Assert.areEqual('Vedlegg', attachments[0].Title);
        }
    }
}
