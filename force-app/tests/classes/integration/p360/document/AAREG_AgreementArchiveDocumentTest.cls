/**
 * Verifies the readable agreement document archived in P360.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
@IsTest
private class AAREG_AgreementArchiveDocumentTest {
    static {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
    }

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

    /**
     * Hides configured agreement status values in agreement and termination documents.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void hiddenStatusLabelsAreOmittedFromAgreementAndTerminationDocuments() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideActiveAgreementStatus',
                Letter_Kind__c = 'AGREEMENT',
                Element_Key__c = 'agreement.status.active',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideDeactivatedAgreementStatus',
                Letter_Kind__c = 'AGREEMENT',
                Element_Key__c = 'agreement.status.deactivated',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideUnderReviewAgreementStatus',
                Letter_Kind__c = 'AGREEMENT',
                Element_Key__c = 'agreement.status.underReview',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideDeactivatedTerminationStatus',
                Letter_Kind__c = 'AGREEMENT_TERMINATION',
                Element_Key__c = 'agreement.status.deactivated',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'AgreementTitleUsesHiddenStatus',
                Letter_Kind__c = 'AGREEMENT',
                Element_Key__c = 'agreement.title',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Agreement {agreement.status}'
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'TerminationTitleUsesHiddenStatus',
                Letter_Kind__c = 'AGREEMENT_TERMINATION',
                Element_Key__c = 'termination.title',
                Action__c = 'Override',
                Is_Active__c = true,
                Text__c = 'Termination {agreement.status}'
            )
        };
        Agreement__c activeAgreement = agreement();
        Agreement__c deactivatedAgreement = agreement();
        deactivatedAgreement.Status__c = 'Deactivated';
        Agreement__c underReviewAgreement = agreement();
        underReviewAgreement.Status__c = 'Under review';
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            List<String> documents = new List<String>{
                AAREG_AgreementArchiveDocument.render(
                        activeAgreement,
                        new List<Application_Decision_Details__c>(),
                        new List<RelatedContact__c>()
                    )
                    .render(),
                AAREG_AgreementArchiveDocument.render(
                        deactivatedAgreement,
                        new List<Application_Decision_Details__c>(),
                        new List<RelatedContact__c>()
                    )
                    .render(),
                AAREG_AgreementArchiveDocument.render(
                        underReviewAgreement,
                        new List<Application_Decision_Details__c>(),
                        new List<RelatedContact__c>()
                    )
                    .render(),
                AAREG_AgreementArchiveDocument.renderTermination(deactivatedAgreement, Date.today()).render()
            };
            System.Test.stopTest();

            for (String document : documents) {
                System.Assert.isFalse(document.contains('<th scope="row">Status</th>'));
                System.Assert.isFalse(document.contains('Aktiv'));
                System.Assert.isFalse(document.contains('Deaktivert'));
                System.Assert.isFalse(document.contains('Under revisjon'));
            }
        }
    }

    /**
     * Hides only the configured contact role labels in agreement documents.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void hiddenContactRoleLabelsAreOmittedFromAgreementDocument() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideAgreementSubmitterRole',
                Letter_Kind__c = 'AGREEMENT',
                Element_Key__c = 'contacts.role.Submitter',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideAgreementNotificationRole',
                Letter_Kind__c = 'AGREEMENT',
                Element_Key__c = 'contacts.role.NotificationContact',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            )
        };
        RelatedContact__c submitter = new RelatedContact__c(Name = 'Ola Submitter', Role__c = 'Submitter');
        RelatedContact__c notificationContact = new RelatedContact__c(
            Name = 'Nina Notification',
            Role__c = 'NotificationContact'
        );
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            String document = AAREG_AgreementArchiveDocument.render(
                    agreement(),
                    new List<Application_Decision_Details__c>(),
                    new List<RelatedContact__c>{ submitter, notificationContact }
                )
                .render();
            System.Test.stopTest();

            System.Assert.isFalse(document.contains('Innsender'));
            System.Assert.isFalse(document.contains('Varslingskontakt'));
            System.Assert.isTrue(document.contains('Ola Submitter'));
            System.Assert.isTrue(document.contains('Nina Notification'));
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
            System.Assert.isFalse(
                html.contains('<h2>Kontaktpersoner</h2>'),
                'The termination letter lists no contact persons.'
            );
        }
    }

    @IsTest
    static void terminationFileTitleIdentifiesAgreement() {
        System.Assert.areEqual(
            'Avslutning av avtale A-0001',
            AAREG_AgreementArchiveDocument.terminationFileTitle(agreement())
        );
    }

    @IsTest
    static void agreementLetterheadNamesPartyContactAndReferences() {
        String html = AAREG_AgreementArchiveDocument.render(
                agreement(),
                new List<Application_Decision_Details__c>(),
                new List<RelatedContact__c>()
            )
            .render();

        System.Assert.isTrue(
            html.contains(
                '<address class="recipient">Testkommune<br>Org.nr. 999999999<br>Att.: Kari Kontakt<br>' +
                'Databehandler: Databehandler AS (org.nr. 888888888)</address>'
            )
        );
        System.Assert.isTrue(html.contains('<th scope="row">Vår referanse</th><td>26/00379</td>'));
        System.Assert.isTrue(html.contains('<th scope="row">Deres referanse</th><td>S-000001</td>'));
        System.Assert.isTrue(
            html.contains('<th scope="row">Dato</th><td>10.02.2026</td>'),
            'Without a revision the agreement is dated when it was created.'
        );
    }

    @IsTest
    static void terminationLetterIsDatedWhenTheAgreementEnded() {
        String html = AAREG_AgreementArchiveDocument.renderTermination(agreement(), Date.newInstance(2026, 12, 3))
            .render();

        System.Assert.isTrue(html.contains('<th scope="row">Dato</th><td>03.12.2026</td>'));
        System.Assert.isTrue(html.contains('<th scope="row">Vår referanse</th><td>26/00379</td>'));
        System.Assert.isTrue(html.contains('Att.: Kari Kontakt'));
    }

    @IsTest
    static void partyFallsBackToApplicationWhenAgreementLacksIt() {
        Map<String, Object> fields = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(agreement()));
        fields.remove('AccountName__c');
        fields.remove('OrganizationNumber__c');
        Agreement__c agreement = (Agreement__c) JSON.deserialize(JSON.serialize(fields), Agreement__c.class);

        String agreementHtml = AAREG_AgreementArchiveDocument.render(
                agreement,
                new List<Application_Decision_Details__c>(),
                new List<RelatedContact__c>()
            )
            .render();
        String terminationHtml = AAREG_AgreementArchiveDocument.renderTermination(agreement, Date.today()).render();

        for (String html : new List<String>{ agreementHtml, terminationHtml }) {
            System.Assert.isTrue(html.contains('<th scope="row">Virksomhet</th><td>Søkarkommune</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Organisasjonsnummer</th><td>777777777</td>'));
        }
    }

    /**
     * Does not replace hidden granted access labels with a no-access message.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void hiddenGrantedAccessDoesNotShowNoAccessMessage() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideApiAccess',
                Letter_Kind__c = 'AGREEMENT',
                Element_Key__c = 'agreement.access.api',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            ),
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideOnlineAccess',
                Letter_Kind__c = 'AGREEMENT',
                Element_Key__c = 'agreement.access.online',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            )
        };
        String grantedAccess = AAREG_AgreementArchiveDocument.render(
                agreement(),
                new List<Application_Decision_Details__c>(),
                new List<RelatedContact__c>()
            )
            .render();
        System.Assert.isFalse(grantedAccess.contains('Ingen tilganger er aktive.'));

        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            new AAREG_Letter_Element__mdt(
                DeveloperName = 'HideNoAccess',
                Letter_Kind__c = 'AGREEMENT',
                Element_Key__c = 'agreement.access.none',
                Visibility__c = 'Hidden',
                Is_Active__c = true
            )
        };
        Agreement__c noAccess = agreement();
        noAccess.APIAccess__c = false;
        noAccess.OnlineAccess__c = false;
        noAccess.ExtractionAccess__c = false;
        String hiddenNoAccess = AAREG_AgreementArchiveDocument.render(
                noAccess,
                new List<Application_Decision_Details__c>(),
                new List<RelatedContact__c>()
            )
            .render();
        System.Assert.isFalse(hiddenNoAccess.contains('Ingen tilganger er aktive.'));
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
                    'CreatedDate' => '2026-02-10T08:00:00.000+0000',
                    'Application__r' => new Map<String, Object>{
                        'attributes' => new Map<String, Object>{ 'type' => 'Application__c' },
                        'Name' => 'S-000001',
                        'AccountName__c' => 'Søkarkommune',
                        'OrganizationNumber__c' => '777777777',
                        'Contact__r' => new Map<String, Object>{
                            'attributes' => new Map<String, Object>{ 'type' => 'Contact' },
                            'Name' => 'Kari Kontakt'
                        }
                    },
                    'Access_Request__r' => new Map<String, Object>{
                        'attributes' => new Map<String, Object>{ 'type' => 'Access_Request__c' },
                        'P360_Case_Number__c' => '26/00379'
                    }
                }
            ),
            Agreement__c.class
        );
    }
}
