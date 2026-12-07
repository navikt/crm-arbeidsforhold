/**
 * Verifies the readable decision letter archived in P360, which replaces the Visualforce PDF as the archived copy.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
@IsTest
private class AAREG_DecisionArchiveDocumentTest {
    static {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
    }

    @IsTest
    static void grantedDecisionDescribesPurposesTermsComplaintAndSignature() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            String html = AAREG_DecisionArchiveDocument.render(
                    application(),
                    decision('Innvilget', 1),
                    new List<Application_Decision_Details__c>{ detail(true), detail(false) }
                )
                .render();
            System.Test.stopTest();

            System.Assert.isTrue(
                html.contains('<h1>Vedtak om tilgang til Arbeidsgiver- og arbeidstakerregisteret</h1>')
            );
            System.Assert.isTrue(
                html.contains(
                    '<address class="recipient">Testkommune<br>Testveien 1<br>0001 Testby<br>' +
                        'Org.nr. 999999999<br>Att.: Kari Kontakt<br>' +
                        'Databehandler: Databehandlar AS (org.nr. 888888888)</address>'
                ),
                'The letter is addressed to the organisation and its contact person.'
            );
            System.Assert.isTrue(html.contains('<th scope="row">Vår referanse</th><td>26/00379</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Deres referanse</th><td>S-000001</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Dato</th><td>10.02.2026</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Søknad mottatt</th><td>05.01.2026</td>'));
            System.Assert.isFalse(
                html.contains('<th scope="row">Mottaker</th>'),
                'The recipient is in the letterhead.'
            );
            System.Assert.isTrue(
                html.contains(
                    '<p>Vi viser til deres søknad S-000001 om tilgang til Arbeidsgiver- og arbeidstakerregisteret ' +
                    '(Aa-registeret) mottatt 05.01.2026. Søknaden er innvilget.</p>'
                )
            );
            System.Assert.isTrue(html.contains('<h3>Formål som er innvilget</h3>'));
            System.Assert.isTrue(
                html.contains('<td>API-tilgang, Web-oppslag</td>'),
                'Granted access types must be shown.'
            );
            System.Assert.isTrue(html.contains('<h3>Formål som er avslått</h3>'));
            System.Assert.isTrue(html.contains('<p>Begrunnelse for formålet</p>'));
            System.Assert.isTrue(html.contains('<p>Samlet <strong>begrunnelse</strong></p>'));
            System.Assert.isTrue(html.contains('<h2>' + 'Ansvar og vilkår for bruk av tjenestene.' + '</h2>'));
            System.Assert.isTrue(html.contains('<p>Vilkår</p>'));
            System.Assert.isTrue(html.contains('<h2>' + 'Dere har rett til å klage.' + '</h2>'));
            System.Assert.isTrue(html.contains('<h2>' + 'Informasjon og veiledning.' + '</h2>'));
            System.Assert.isTrue(html.contains('<p>Webtilgang</p>'), 'Web access text applies when access is granted.');
            System.Assert.isTrue(html.contains('Saksbehandler Test<br><br>Nav registerforvaltning'));
            System.Assert.isTrue(
                html.endsWith('<p class="note">' + P360_HtmlDocument.ELECTRONIC_APPROVAL_NOTE + '</p></body></html>'),
                'The decision states that it is approved electronically.'
            );
            System.Assert.isFalse(html.contains('onclick'), 'Rich text must be sanitized.');
        }
    }

    @IsTest
    static void rejectedDecisionOmitsTermsInformationAndWebAccess() {
        String html = AAREG_DecisionArchiveDocument.render(
                application(),
                decision('Avslått', 0),
                new List<Application_Decision_Details__c>{ detail(false) }
            )
            .render();

        System.Assert.isTrue(html.contains('Søknaden er avslått.'));
        System.Assert.isFalse(html.contains('Ansvar og vilkår for bruk av tjenestene.'), 'A rejection has no terms.');
        System.Assert.isFalse(html.contains('Informasjon og veiledning.'));
        System.Assert.isFalse(html.contains('Webtilgang'));
        System.Assert.isTrue(html.contains('<h2>' + 'Dere har rett til å klage.' + '</h2>'));
    }

    @IsTest
    static void fileTitleIdentifiesDecision() {
        System.Assert.areEqual('Vedtak V-0001', AAREG_DecisionArchiveDocument.fileTitle(decision('Innvilget', 0)));
    }

    private static Application__c application() {
        return (Application__c) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{
                    'attributes' => new Map<String, Object>{ 'type' => 'Application__c' },
                    'Name' => 'S-000001',
                    'AccountName__c' => 'Testkommune',
                    'OrganizationNumber__c' => '999999999',
                    'MailingAddress__c' => 'Testveien 1',
                    'MailingPostalCode__c' => '0001',
                    'MailingCity__c' => 'Testby',
                    'ApplicationSubmittedDate__c' => '2026-01-05',
                    'DataProcessorName__c' => 'Databehandlar AS',
                    'DataProcessorOrganizationNumber__c' => '888888888',
                    'Contact__r' => new Map<String, Object>{
                        'attributes' => new Map<String, Object>{ 'type' => 'Contact' },
                        'Name' => 'Kari Kontakt'
                    },
                    'Access_Request__r' => new Map<String, Object>{
                        'attributes' => new Map<String, Object>{ 'type' => 'Access_Request__c' },
                        'P360_Case_Number__c' => '26/00379'
                    },
                    'CasehandlerOwner__r' => new Map<String, Object>{
                        'attributes' => new Map<String, Object>{ 'type' => 'User' },
                        'Name' => 'Saksbehandler Test'
                    }
                }
            ),
            Application__c.class
        );
    }

    private static Application_Decision__c decision(String status, Integer webAccessCount) {
        return (Application_Decision__c) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{
                    'attributes' => new Map<String, Object>{ 'type' => 'Application_Decision__c' },
                    'Name' => 'V-0001',
                    'Status__c' => status,
                    'Decision_date__c' => '2026-02-10',
                    'decision_description__c' => '<p onclick="x()">Samlet <strong>begrunnelse</strong></p>',
                    'Letter_terms_text__c' => '<p>Vilkår</p>',
                    'Letter_complaint_text__c' => '<p>Klage</p>',
                    'Letter_github_text__c' => '<p>Informasjon</p>',
                    'Letter_webaccess_text__c' => '<p>Webtilgang</p>',
                    'Web_access_count__c' => webAccessCount
                }
            ),
            Application_Decision__c.class
        );
    }

    private static Application_Decision_Details__c detail(Boolean approved) {
        return new Application_Decision_Details__c(
            Approved__c = approved,
            Purpose__c = approved ? 'Kontroll av førerkort' : 'Annet formål',
            Processing_Basis__c = 'Behandlingsgrunnlag',
            Legal_Basis__c = 'Lov om test § 1',
            API_Access__c = true,
            Online_Access__c = true,
            Extraction_Access__c = false,
            Decision_description__c = approved ? null : 'Begrunnelse for formålet'
        );
    }
}
