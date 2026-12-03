/**
 * Verifies the readable agreement document archived in P360.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
@IsTest
private class AAREG_AgreementArchiveDocumentTest {
    @IsTest
    static void agreementDescribesPartiesAccessPurposesAndContacts() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            String html = AAREG_AgreementArchiveDocument.render(
                    agreement(),
                    new List<Application_Decision_Details__c>{
                        new Application_Decision_Details__c(
                            Purpose__c = 'Kontroll av førerkort',
                            Legal_Basis__c = 'Lov om test § 1',
                            Processing_Basis__c = 'Behandlingsgrunnlag'
                        )
                    },
                    new List<RelatedContact__c>{
                        new RelatedContact__c(
                            Name = 'Kari Kontakt',
                            Email__c = 'kari@example.com',
                            Role__c = 'Submitter'
                        )
                    }
                )
                .render();
            System.Test.stopTest();

            System.Assert.isTrue(
                html.contains('<h1>Avtale om tilgang til Arbeidsgiver- og arbeidstakerregisteret</h1>')
            );
            System.Assert.isTrue(html.contains('<th scope="row">Avtale</th><td>A-0001</td>'));
            System.Assert.isTrue(
                html.contains('<th scope="row">Status</th><td>Aktiv</td>'),
                'Status must be in Norwegian.'
            );
            System.Assert.isTrue(html.contains('<th scope="row">Virksomhet</th><td>Testkommune</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Databehandler</th><td>Databehandler AS</td>'));
            System.Assert.isTrue(html.contains('<li>Integrert oppslag (API)</li>'));
            System.Assert.isFalse(html.contains('<li>Uttrekk</li>'), 'Only granted access types are listed.');
            System.Assert.isTrue(html.contains('<td>Kontroll av førerkort</td><td>Lov om test § 1</td>'));
            System.Assert.isTrue(html.contains('<td>Kari Kontakt</td>'));
            System.Assert.isTrue(html.contains('<p>Vedtaket gjelder</p>'));
            System.Assert.isFalse(html.contains('<script'), 'Rich text must be sanitized.');
        }
    }

    @IsTest
    static void fileTitleIdentifiesAgreement() {
        System.Assert.areEqual('Avtale A-0001', AAREG_AgreementArchiveDocument.fileTitle(agreement()));
    }

    @IsTest
    static void terminationLetterStatesThatTheAgreementHasEnded() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            Agreement__c agreement = agreement();
            agreement.Status__c = 'Deactivated';
            System.Test.startTest();
            String html = AAREG_AgreementArchiveDocument.renderTermination(agreement, Date.newInstance(2026, 12, 3))
                .render();
            System.Test.stopTest();

            System.Assert.isTrue(
                html.contains('<h1>Avslutning av avtale om tilgang til Arbeidsgiver- og arbeidstakerregisteret</h1>')
            );
            System.Assert.isTrue(html.contains('<th scope="row">Avtale</th><td>A-0001</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Status</th><td>Deaktivert</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Avsluttet</th><td>03.12.2026</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Virksomhet</th><td>Testkommune</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Organisasjonsnummer</th><td>999999999</td>'));
            System.Assert.isTrue(html.contains('<p>Avtalen er avsluttet.</p>'));
            System.Assert.isFalse(html.contains('Kari Kontakt'), 'The termination letter names no contact persons.');
        }
    }

    @IsTest
    static void terminationFileTitleIdentifiesAgreement() {
        System.Assert.areEqual(
            'Avslutning av avtale A-0001',
            AAREG_AgreementArchiveDocument.terminationFileTitle(agreement())
        );
    }

    private static Agreement__c agreement() {
        return (Agreement__c) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{
                    'attributes' => new Map<String, Object>{ 'type' => 'Agreement__c' },
                    'Name' => 'A-0001',
                    'Status__c' => 'Active',
                    'AccountName__c' => 'Testkommune',
                    'OrganizationNumber__c' => '999999999',
                    'DataProcessorName__c' => 'Databehandler AS',
                    'DataProcessorOrganizationNumber__c' => '888888888',
                    'APIAccess__c' => true,
                    'OnlineAccess__c' => true,
                    'ExtractionAccess__c' => false,
                    'Decision__c' => '<p>Vedtaket gjelder</p><script>alert(1)</script>',
                    'CreatedDate' => '2026-02-10T08:00:00.000+0000'
                }
            ),
            Agreement__c.class
        );
    }
}
