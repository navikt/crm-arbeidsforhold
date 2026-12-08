/**
 * Verifies the readable application document archived in P360 for both new and change applications.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
@IsTest
private class AAREG_ApplicationArchiveDocumentTest {
    static {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
    }

    @IsTest
    static void newApplicationDocumentDescribesApplicantPurposesAndContacts() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            String html = AAREG_ApplicationArchiveDocument.render(
                    application(false),
                    new List<ApplicationBasisCode__c>{ stateBasis(), otherBasis() },
                    new List<RelatedContact__c>{ contact() }
                )
                .render();
            System.Test.stopTest();

            System.Assert.isTrue(
                html.contains('<h1>Søknad om tilgang til arbeidsgiver- og arbeidstakerregisteret</h1>')
            );
            System.Assert.isTrue(
                html.contains(
                    '<address class="recipient">Testkommune &amp; Co<br>Testveien 1<br>0001 Testby<br>' +
                    'Org.nr. 999999999</address>'
                ),
                'The letterhead names the applicant, and values must be escaped.'
            );
            System.Assert.isTrue(html.contains('<th scope="row">Vår referanse</th><td>26/00379</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Deres referanse</th><td>APP-0001</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Dato</th><td>05.01.2026</td>'));
            System.Assert.isTrue(html.contains('<td>Testkommune &amp; Co</td>'), 'Values must be escaped.');
            System.Assert.isTrue(html.contains('<td>Testveien 1, 0001 Testby</td>'));
            System.Assert.isTrue(html.contains('<td>Kari Testperson</td>'));
            System.Assert.isTrue(html.contains('<td>Kontroll av førerkort</td>'), 'State purpose must be shown.');
            System.Assert.isTrue(html.contains('<td>Lov om test § 1</td>'), 'State legal basis must be shown.');
            System.Assert.isTrue(html.contains('<td>Eget formål</td>'), 'Other purpose text must be shown.');
            System.Assert.isTrue(html.contains('<td>Egen hjemmel</td>'), 'Other legal basis text must be shown.');
            System.Assert.isTrue(html.contains('<td>API, Oppslag</td>'), 'Requested access per purpose must be shown.');
            System.Assert.isTrue(
                html.contains('<td>Ola Testkontakt</td><td>ola@example.invalid</td><td>12345678</td><td>Innsender</td>')
            );
            System.Assert.isTrue(html.contains('<td>Avtale, Sikkerhet</td>'), 'Chosen notifications must be shown.');
            System.Assert.isTrue(html.contains('Søker har godkjent bruksvilkårene.'));
            System.Assert.isTrue(html.contains('skal ikke signeres.'));
            System.Assert.isFalse(html.contains('Endringer i søknaden'), 'A new application has no change section.');
        }
    }

    @IsTest
    static void changeApplicationDocumentHasChangeTitleAndDescription() {
        String html = AAREG_ApplicationArchiveDocument.render(
                application(true),
                new List<ApplicationBasisCode__c>(),
                new List<RelatedContact__c>()
            )
            .render();

        System.Assert.isTrue(
            html.contains('<h1>Endringssøknad om tilgang til arbeidsgiver- og arbeidstakerregisteret</h1>')
        );
        System.Assert.isTrue(html.contains('<h2>Endringer i søknaden</h2><p>Ny databehandler<br>fra 1. mars</p>'));
        System.Assert.isTrue(html.contains('<p>Ingen formål er registrert.</p>'));
        System.Assert.isTrue(html.contains('<p>Ingen kontaktpersoner er registrert.</p>'));
    }

    /**
     * Hides the main heading and configured role labels in both application letter copies.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void hiddenTitleAndContactRoleOverridesAreHonouredInBothCopies() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideApplicationTitle',
                Letter_Kind__c = 'APPLICATION',
                Element_Key__c = 'application.title',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideApplicationSubmitterRole',
                Letter_Kind__c = 'APPLICATION',
                Element_Key__c = 'contacts.role.Submitter',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideApplicationNotificationRole',
                Letter_Kind__c = 'APPLICATION',
                Element_Key__c = 'contacts.role.NotificationContact',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            )
        };
        RelatedContact__c submitter = contact();
        RelatedContact__c notificationContact = contact();
        notificationContact.Name = 'Nina Varslingskontakt';
        notificationContact.Role__c = 'NotificationContact';
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            P360_HtmlDocument letter = AAREG_ApplicationArchiveDocument.render(
                new AAREG_LetterLayout(AAREG_LetterDocuments.Kind.APPLICATION, AAREG_LetterLayout.CHANNEL_P360),
                application(false),
                new List<ApplicationBasisCode__c>(),
                new List<RelatedContact__c>{ submitter, notificationContact }
            );
            String archiveHtml = letter.render();
            String customerHtml = letter.renderCustomerCopy(null);
            System.Test.stopTest();

            for (String html : new List<String>{ archiveHtml, customerHtml }) {
                System.Assert.isFalse(html.contains('<h1>'));
                System.Assert.isTrue(
                    html.contains('<title>Søknad om tilgang til arbeidsgiver- og arbeidstakerregisteret</title>')
                );
                System.Assert.isFalse(html.contains('<td>Innsender</td>'));
                System.Assert.isFalse(html.contains('<td>Varslingskontakt</td>'));
                System.Assert.isTrue(html.contains('Ola Testkontakt'));
                System.Assert.isTrue(html.contains('Nina Varslingskontakt'));
            }
        }
    }

    @IsTest
    static void documentTitleIdentifiesKindAndReference() {
        System.Assert.areEqual('Søknad APP-0001', AAREG_ApplicationArchiveDocument.fileTitle(application(false)));
        System.Assert.areEqual(
            'Endringssøknad APP-0001',
            AAREG_ApplicationArchiveDocument.fileTitle(application(true))
        );
    }

    private static Application__c application(Boolean isChange) {
        Application__c application = (Application__c) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{
                    'attributes' => new Map<String, Object>{ 'type' => 'Application__c' },
                    'Name' => 'APP-0001',
                    'AA_AccessText__c' => 'Tilgang til oppslag'
                }
            ),
            Application__c.class
        );
        application.ApplicationSubmittedDate__c = Date.newInstance(2026, 1, 5);
        application.AccountName__c = 'Testkommune & Co';
        application.OrganizationNumber__c = '999999999';
        application.MailingAddress__c = 'Testveien 1';
        application.MailingPostalCode__c = '0001';
        application.MailingCity__c = 'Testby';
        application.AA_changesInApplication__c = isChange;
        application.AA_changeApplicationText__c = isChange ? 'Ny databehandler\nfra 1. mars' : null;
        application.DataProcessorName__c = 'Databehandler AS';
        application.DataProcessorOrganizationNumber__c = '888888888';
        application.TermsOfUse__c = true;
        application.Access_Request__r = new Access_Request__c(P360_Case_Number__c = '26/00379');
        application.Contact__r = new Contact(
            FirstName = 'Kari',
            LastName = 'Testperson',
            Email = 'kari@example.invalid'
        );
        return application;
    }

    private static ApplicationBasisCode__c stateBasis() {
        return new ApplicationBasisCode__c(
            OrganizationType__c = 'State - Legal',
            PurposeState__c = 'Kontroll av førerkort',
            LegalBasisState__c = 'Lov om test § 1',
            ProcessingBasis__c = 'Behandlingsgrunnlag',
            API_Access__c = true,
            Online_Access__c = true,
            Extraction_Access__c = false
        );
    }

    private static ApplicationBasisCode__c otherBasis() {
        return new ApplicationBasisCode__c(
            OrganizationType__c = 'Municipality',
            PurposeMunicipality__c = 'Annet - oppgi i tekstfelt under',
            OtherPurpose__c = 'Eget formål',
            LegalBasisMunicipality__c = 'Annet - oppgi i tekstfelt under',
            OtherLegalBasis__c = 'Egen hjemmel'
        );
    }

    private static RelatedContact__c contact() {
        RelatedContact__c contact = (RelatedContact__c) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{
                    'attributes' => new Map<String, Object>{ 'type' => 'RelatedContact__c' },
                    'Name' => 'Ola Testkontakt'
                }
            ),
            RelatedContact__c.class
        );
        contact.Email__c = 'ola@example.invalid';
        contact.Phone__c = '12345678';
        contact.Role__c = 'Submitter';
        contact.AgreementNotifications__c = true;
        contact.SecurityNotifications__c = true;
        return contact;
    }
}
