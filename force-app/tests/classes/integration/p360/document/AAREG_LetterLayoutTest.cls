/**
 * Verifies that the letters can be configured with `AAREG_Letter_Element__mdt`: texts, hidden elements, section order
 * and added elements, limited to letter kind, channel and variant, and that unknown field tokens are rejected.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 */
@IsTest
private class AAREG_LetterLayoutTest {
    static {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>();
    }

    @IsTest
    static void aConfiguredHeadingReplacesTheDefaultOnlyForChangeApplications() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            element('ChangeApplicant', 'APPLICATION', 'application.applicant', 'Override')
                .withText('Om virksomheten som søker endring')
                .withVariants('CHANGE')
                .record
        };
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            String newApplication = renderApplication(AAREG_LetterLayout.CHANNEL_P360, false);
            String changeApplication = renderApplication(AAREG_LetterLayout.CHANNEL_P360, true);
            System.Test.stopTest();

            System.Assert.isTrue(newApplication.contains('<h2>Om søker</h2>'), 'A new application keeps the default.');
            System.Assert.isTrue(changeApplication.contains('<h2>Om virksomheten som søker endring</h2>'));
            System.Assert.isFalse(changeApplication.contains('<h2>Om søker</h2>'));
        }
    }

    @IsTest
    static void aHiddenFactIsLeftOutOfTheCustomerCopyButKeptInTheArchive() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            element('HideEmail', 'APPLICATION', 'application.contact.email', 'Override')
                .hidden()
                .withChannel(AAREG_LetterLayout.CHANNEL_CUSTOMER)
                .record,
            element('HideApiAccess', 'APPLICATION', 'application.purposes.accessTypes.api', 'Override').hidden().record,
            element('HideOnlineAccess', 'APPLICATION', 'application.purposes.accessTypes.online', 'Override')
                .hidden()
                .record,
            element('HideExtractionAccess', 'APPLICATION', 'application.purposes.accessTypes.extraction', 'Override')
                .hidden()
                .record,
            element('HideSecurityNotification', 'APPLICATION', 'contacts.notifications.security', 'Override')
                .hidden()
                .record,
            element('HideDecisionApiAccess', 'DECISION', 'decision.details.accessTypes.api', 'Override')
                .hidden()
                .record,
            element('HideDecisionOnlineAccess', 'DECISION', 'decision.details.accessTypes.online', 'Override')
                .hidden()
                .record
        };

        String archived = renderApplication(AAREG_LetterLayout.CHANNEL_P360, false);
        String customerCopy = renderApplication(AAREG_LetterLayout.CHANNEL_CUSTOMER, false);
        String applicationWithHiddenLabels = AAREG_ApplicationArchiveDocument.render(
                new AAREG_LetterLayout(AAREG_LetterDocuments.Kind.APPLICATION, AAREG_LetterLayout.CHANNEL_P360),
                application(false),
                new List<ApplicationBasisCode__c>{
                    new ApplicationBasisCode__c(
                        API_Access__c = true,
                        Online_Access__c = true,
                        Extraction_Access__c = true
                    )
                },
                new List<RelatedContact__c>{
                    new RelatedContact__c(
                        Name = 'Ola Testkontakt',
                        AgreementNotifications__c = true,
                        SecurityNotifications__c = true
                    )
                }
            )
            .render();
        String decisionWithHiddenLabels = renderDecision(
            'Innvilget',
            new List<Application_Decision_Details__c>{
                new Application_Decision_Details__c(
                    Approved__c = true,
                    API_Access__c = true,
                    Online_Access__c = true,
                    Extraction_Access__c = true
                )
            }
        );

        System.Assert.isTrue(archived.contains('<td>kari@example.invalid</td>'));
        System.Assert.isFalse(customerCopy.contains('kari@example.invalid'), 'The customer copy hides the e-mail.');
        System.Assert.isTrue(customerCopy.contains('<td>Kari Testperson</td>'), 'Other facts are still shown.');
        System.Assert.isFalse(applicationWithHiddenLabels.contains('API, Oppslag'));
        System.Assert.isTrue(applicationWithHiddenLabels.contains('Avtale'));
        System.Assert.isFalse(applicationWithHiddenLabels.contains('Sikkerhet'));
        System.Assert.isFalse(decisionWithHiddenLabels.contains('API-tilgang'));
    }

    /**
     * Keeps the minimal legacy application title contract when only its documented fields were queried.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void applicationFileTitleSupportsMinimalQuery() {
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        application.Access_Request__c = accessRequest.Id;
        insert as system application;
        Application__c minimallyQueriedApplication = [
            SELECT Name, AA_changesInApplication__c
            FROM Application__c
            WHERE Id = :application.Id
            WITH SYSTEM_MODE
        ];

        System.Assert.areEqual(
            'Søknad ' + minimallyQueriedApplication.Name,
            AAREG_ApplicationArchiveDocument.fileTitle(minimallyQueriedApplication)
        );
    }

    @IsTest
    static void aSectionCanBeMovedAndAnElementAddedWithFieldValues() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            element('DeclarationsFirst', 'APPLICATION', 'application.declarations', 'Override').withSortOrder(5).record,
            element('CaseIntro', 'APPLICATION', null, 'Paragraph')
                .withText('Søknaden {application.name} gjeld {applicant.name}.')
                .withSortOrder(7)
                .record,
            element('ExtraFact', 'APPLICATION', null, 'Fact')
                .withText('Søknadsnummer')
                .withToken('application.name')
                .withSortOrder(8)
                .record
        };

        String html = renderApplication(AAREG_LetterLayout.CHANNEL_P360, false);

        Integer declarations = html.indexOf('<h2>Erklæringer</h2>');
        Integer intro = html.indexOf('<p>Søknaden APP-0001 gjeld Testkommune &amp; Co.</p>');
        Integer extraFact = html.indexOf('<th scope="row">Søknadsnummer</th><td>APP-0001</td>');
        Integer applicant = html.indexOf('<h2>Om søker</h2>');
        System.Assert.isTrue(declarations > -1 && intro > -1 && extraFact > -1 && applicant > -1, html);
        System.Assert.isTrue(declarations < intro && intro < extraFact && extraFact < applicant, html);
    }

    @IsTest
    static void anUnknownFieldTokenIsRejected() {
        AAREG_Letter_Element__mdt unknownToken = element('Unknown', 'APPLICATION', null, 'Paragraph')
            .withText('Personnummer: {contact.socialSecurityNumber}')
            .record;
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{ unknownToken };

        List<String> errors = AAREG_LetterLayout.validate(new List<AAREG_Letter_Element__mdt>{ unknownToken });
        try {
            renderApplication(AAREG_LetterLayout.CHANNEL_P360, false);
            System.Assert.fail('A letter with an unknown field token must not be rendered.');
        } catch (AAREG_LetterLayout.ConfigurationException expected) {
            System.Assert.isTrue(expected.getMessage().contains('contact.socialSecurityNumber'));
        }

        System.Assert.areEqual(1, errors.size());
        System.Assert.isTrue(errors[0].contains('Unknown') && errors[0].contains('contact.socialSecurityNumber'));
    }

    /**
     * Rejects a configured element key that no renderer uses.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void anUnknownConfiguredElementKeyStopsRendering() {
        AAREG_Letter_Element__mdt unknownKey = element(
                'UnknownDecisionKey',
                'DECISION',
                'decision.complant',
                'Override'
            )
            .record;
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{ unknownKey };

        try {
            renderDecision('Avslått');
            System.Assert.fail('A configured override with an unknown key must not be ignored.');
        } catch (AAREG_LetterLayout.ConfigurationException error) {
            System.Assert.isTrue(error.getMessage().contains('UnknownDecisionKey'));
            System.Assert.isTrue(error.getMessage().contains('decision.complant'));
        }
    }

    /**
     * Rejects an active element with an invalid kind even when it would be filtered out for this letter.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void anInvalidActiveKindOutsideCurrentScopeStopsRendering() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            element('InvalidKind', 'APLICATION', 'application.applicant', 'Override').record
        };
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        Boolean rejected = false;

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            try {
                renderApplication(AAREG_LetterLayout.CHANNEL_P360, false);
                System.Assert.fail('An active element with an invalid kind must stop rendering.');
            } catch (AAREG_LetterLayout.ConfigurationException error) {
                rejected = true;
                System.Assert.isTrue(error.getMessage().contains('InvalidKind'));
                System.Assert.isTrue(error.getMessage().contains('Unknown letter kind'));
            }
            System.Test.stopTest();
        }

        System.Assert.isTrue(rejected);
    }

    /**
     * Validates configured text after the first 255 characters.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void validationInspectsTextBeyond255Characters() {
        String textPrefix = '';
        for (Integer index = 0; index < 256; index++) {
            textPrefix += 'x';
        }
        AAREG_Letter_Element__mdt longText = element('LongTextUnknownToken', 'APPLICATION', null, 'Paragraph')
            .withText(textPrefix + '{contact.socialSecurityNumber}')
            .record;

        List<String> errors = AAREG_LetterLayout.validate(new List<AAREG_Letter_Element__mdt>{ longText });

        System.Assert.areEqual(1, errors.size());
        System.Assert.isTrue(errors[0].contains('contact.socialSecurityNumber'));
    }

    @IsTest
    static void aRejectedDecisionUsesTheTextConfiguredForRejections() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            element('RejectedComplaint', 'DECISION', 'decision.complaint', 'Override')
                .withText('Du kan klage på avslaget.')
                .withVariants('REJECTED')
                .record
        };

        String rejected = renderDecision('Avslått');
        String approved = renderDecision('Innvilget');

        System.Assert.isTrue(rejected.contains('<h2>Du kan klage på avslaget.</h2>'));
        System.Assert.isTrue(approved.contains('<h2>Dere har rett til å klage.</h2>'));
    }

    @IsTest
    static void letterheadLabelsAndFileTitlesAreConfigurable() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            element('OurReference', null, 'letterhead.ourReference', 'Override').withText('Saksnummer').record,
            element('FileTitle', 'APPLICATION', 'application.fileTitle', 'Override')
                .withText('Søknad {application.name} frå {applicant.name}')
                .record
        };

        AAREG_LetterLayout layout = new AAREG_LetterLayout(
            AAREG_LetterDocuments.Kind.APPLICATION,
            AAREG_LetterLayout.CHANNEL_P360
        );
        String html = AAREG_ApplicationArchiveDocument.render(
                layout,
                application(false),
                new List<ApplicationBasisCode__c>(),
                new List<RelatedContact__c>()
            )
            .render();

        System.Assert.isTrue(html.contains('<th scope="row">Saksnummer</th><td>26/00379</td>'));
        System.Assert.areEqual(
            'Søknad APP-0001 frå Testkommune & Co',
            AAREG_ApplicationArchiveDocument.fileTitle(layout, application(false))
        );
    }

    @IsTest
    static void elementsForOtherLetterKindsOrExcludedVariantsAreIgnored() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            element('AgreementOnly', 'AGREEMENT', 'application.applicant', 'Override').hidden().record,
            element('NotForNew', 'APPLICATION', 'application.contact', 'Override')
                .hidden()
                .withExcludedVariants('NEW')
                .record
        };

        String html = renderApplication(AAREG_LetterLayout.CHANNEL_P360, false);

        System.Assert.isTrue(html.contains('<h2>Om søker</h2>'));
        System.Assert.isTrue(html.contains('<h2>Kontaktperson som søker</h2>'));
    }

    @IsTest
    static void aResubmittedApplicationAndItsCustomerCopyUseTheirConfiguredTexts() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            element('ResubmittedTitle', 'APPLICATION', 'application.fileTitle', 'Override')
                .withText('Oppdatert søknad {application.name}')
                .withVariants('RESUBMISSION')
                .record,
            element('CustomerIntro', 'APPLICATION', 'CustomerIntro', 'Paragraph')
                .withText('Kopi til søker')
                .withChannel(AAREG_LetterLayout.CHANNEL_CUSTOMER)
                .withSortOrder(1)
                .record
        };
        Account account = AAREG_TestDataFactory.getAccountCounty();
        insert as system account;
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c application = AAREG_TestDataFactory.getApplicationCounty(account);
        application.Access_Request__c = accessRequest.Id;
        insert as system application;
        insert as system new List<P360_Archive_Job__c>{
            applicationJob(accessRequest.Id, application.Id, 1),
            applicationJob(accessRequest.Id, application.Id, 2)
        };
        String name = [SELECT Name FROM Application__c WHERE Id = :application.Id WITH SYSTEM_MODE].Name;

        System.Test.startTest();
        AAREG_LetterDocuments.Letter archived = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.APPLICATION,
            application.Id
        );
        AAREG_LetterDocuments.Letter customerCopy = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.APPLICATION,
            application.Id,
            new AAREG_LetterDocuments.Options(AAREG_LetterLayout.CHANNEL_CUSTOMER)
        );
        System.Test.stopTest();

        System.Assert.areEqual('Oppdatert søknad ' + name, archived.title, 'A second submission is a resubmission.');
        System.Assert.isTrue(archived.layout.hasVariant(AAREG_LetterLayout.VARIANT_RESUBMISSION));
        System.Assert.isFalse(archived.document.render().contains('Kopi til søker'), 'The archive has no copy text.');
        System.Assert.isTrue(customerCopy.document.render().contains('<p>Kopi til søker</p>'));
        System.Assert.areEqual('Søknad om tilgang til Aa-registeret ' + name, archived.caseTitle);
    }

    @IsTest
    static void everyActiveLetterElementIsValid() {
        System.Assert.areEqual(
            new List<String>(),
            AAREG_LetterLayout.validateActiveConfiguration(),
            'Every deployed letter element must use a known kind, channel, action and field token.'
        );
    }

    /**
     * Resolves decision and agreement titles after their variants and token values are prepared.
     *
     * @since 2026-12-07
     */
    @IsTest
    static void configuredTitlesUsePreparedVariantsAndTokens() {
        AAREG_LetterLayout.configuredElements = new List<AAREG_Letter_Element__mdt>{
            element('RejectedDecisionTitle', 'DECISION', 'decision.fileTitle', 'Override')
                .withText('Avslag for {applicant.name}: {decision.name}')
                .withVariants(AAREG_LetterLayout.VARIANT_REJECTED)
                .record,
            element('ActiveAgreementTitle', 'AGREEMENT', 'agreement.fileTitle', 'Override')
                .withText('Avtale for {applicant.name}: {agreement.name}')
                .withVariants(AAREG_LetterLayout.VARIANT_ACTIVE)
                .record,
            element('TerminationTitle', 'AGREEMENT_TERMINATION', 'termination.fileTitle', 'Override')
                .withText('Avslutning for {applicant.name}: {agreement.name}')
                .withVariants(AAREG_LetterLayout.VARIANT_TERMINATED)
                .record,
            element('OriginalAgreementStatus', 'AGREEMENT', 'agreement.status.active', 'Override')
                .withText('Aktiv for {applicant.name}: {agreement.name}')
                .withVariants('ACTIVE,ORIGINAL')
                .record,
            element('RevisedAgreementStatus', 'AGREEMENT', 'agreement.status.active', 'Override')
                .withText('Revidert for {applicant.name}: {agreement.name}')
                .withVariants('ACTIVE,REVISED')
                .record,
            element('TerminatedAgreementStatus', 'AGREEMENT_TERMINATION', 'agreement.status.deactivated', 'Override')
                .withText('Avsluttet for {applicant.name}: {agreement.name}')
                .withVariants('DEACTIVATED,TERMINATED')
                .record
        };
        Access_Request__c accessRequest = new Access_Request__c();
        insert as system accessRequest;
        Application__c application = new Application__c(
            Access_Request__c = accessRequest.Id,
            ApplicationSubmittedDate__c = Date.newInstance(2026, 1, 5),
            AccountName__c = 'Testkommune',
            OrganizationNumber__c = '999999999'
        );
        insert as system application;
        Application_Decision__c decision = new Application_Decision__c(
            Application__c = application.Id,
            Decision_date__c = Date.newInstance(2026, 2, 10)
        );
        insert as system decision;
        Agreement__c agreement = new Agreement__c(
            Application__c = application.Id,
            Access_Request__c = accessRequest.Id,
            Status__c = 'Active'
        );
        insert as system agreement;
        decision = [SELECT Id, Name FROM Application_Decision__c WHERE Id = :decision.Id WITH SYSTEM_MODE];
        agreement = new AAREG_LetterSourceReader().agreement(agreement.Id).get(0);

        System.Test.startTest();
        AAREG_LetterDocuments.Letter decisionLetter = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.DECISION,
            decision.Id
        );
        AAREG_LetterDocuments.Letter agreementLetter = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.AGREEMENT,
            agreement.Id
        );
        AAREG_LetterDocuments.Letter terminationLetter = AAREG_LetterDocuments.build(
            AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION,
            agreement.Id
        );
        System.Test.stopTest();

        System.Assert.areEqual('Avslag for Testkommune: ' + decision.Name, decisionLetter.title);
        System.Assert.areEqual('Avtale for Testkommune: ' + agreement.Name, agreementLetter.title);
        System.Assert.areEqual('Avslutning for Testkommune: ' + agreement.Name, terminationLetter.title);
        System.Assert.isTrue(agreementLetter.document.render().contains('Aktiv for Testkommune: ' + agreement.Name));

        agreement.lastRevisionDate__c = Date.newInstance(2026, 3, 10);
        String revisedAgreement = AAREG_AgreementArchiveDocument.render(
                new AAREG_LetterLayout(AAREG_LetterDocuments.Kind.AGREEMENT, AAREG_LetterLayout.CHANNEL_P360),
                agreement,
                new List<Application_Decision_Details__c>(),
                new List<RelatedContact__c>()
            )
            .render();
        agreement.Status__c = 'Deactivated';
        String terminatedAgreement = AAREG_AgreementArchiveDocument.renderTermination(
                new AAREG_LetterLayout(
                    AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION,
                    AAREG_LetterLayout.CHANNEL_P360
                ),
                agreement,
                Date.newInstance(2026, 3, 11)
            )
            .render();
        System.Assert.isTrue(revisedAgreement.contains('Revidert for Testkommune: ' + agreement.Name));
        System.Assert.isTrue(terminatedAgreement.contains('Avsluttet for Testkommune: ' + agreement.Name));
    }

    private static String renderApplication(String channel, Boolean isChange) {
        return AAREG_ApplicationArchiveDocument.render(
                new AAREG_LetterLayout(AAREG_LetterDocuments.Kind.APPLICATION, channel),
                application(isChange),
                new List<ApplicationBasisCode__c>(),
                new List<RelatedContact__c>()
            )
            .render();
    }

    private static String renderDecision(String status) {
        return renderDecision(status, new List<Application_Decision_Details__c>());
    }

    private static String renderDecision(String status, List<Application_Decision_Details__c> details) {
        Application_Decision__c decision = (Application_Decision__c) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{
                    'attributes' => new Map<String, Object>{ 'type' => 'Application_Decision__c' },
                    'Name' => 'V-0001',
                    'Status__c' => status
                }
            ),
            Application_Decision__c.class
        );
        return AAREG_DecisionArchiveDocument.render(
                new AAREG_LetterLayout(AAREG_LetterDocuments.Kind.DECISION, AAREG_LetterLayout.CHANNEL_P360),
                application(false),
                decision,
                details
            )
            .render();
    }

    private static Application__c application(Boolean isChange) {
        Application__c application = (Application__c) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{
                    'attributes' => new Map<String, Object>{ 'type' => 'Application__c' },
                    'Name' => 'APP-0001'
                }
            ),
            Application__c.class
        );
        application.ApplicationSubmittedDate__c = Date.newInstance(2026, 1, 5);
        application.AccountName__c = 'Testkommune & Co';
        application.OrganizationNumber__c = '999999999';
        application.AA_changesInApplication__c = isChange;
        application.AA_changeApplicationText__c = isChange ? 'Ny databehandler' : null;
        application.TermsOfUse__c = true;
        application.Access_Request__r = new Access_Request__c(P360_Case_Number__c = '26/00379');
        application.Contact__r = new Contact(
            FirstName = 'Kari',
            LastName = 'Testperson',
            Email = 'kari@example.invalid'
        );
        return application;
    }

    private static P360_Archive_Job__c applicationJob(Id accessRequestId, Id applicationId, Integer submission) {
        return new P360_Archive_Job__c(
            Access_Request__c = accessRequestId,
            Application__c = applicationId,
            Archive_Event_Type__c = 'ApplicationDocument',
            Idempotency_Key__c = P360_IdempotencyKey.forApplicationDocumentSubmission(applicationId, submission),
            Correlation_Id__c = 'letter-layout-test-' + submission,
            Attempt_Count__c = 0,
            Status__c = 'Succeeded'
        );
    }

    private static ElementBuilder element(String name, String letterKind, String key, String action) {
        return new ElementBuilder(name, letterKind, key, action);
    }

    private class ElementBuilder {
        final AAREG_Letter_Element__mdt record = new AAREG_Letter_Element__mdt();

        ElementBuilder(String name, String letterKind, String key, String action) {
            record.DeveloperName = name;
            record.Letter_Kind__c = letterKind;
            record.Element_Key__c = key;
            record.Action__c = action;
            record.Is_Active__c = true;
        }

        ElementBuilder withText(String text) {
            record.Text__c = text;
            return this;
        }

        ElementBuilder withToken(String token) {
            record.Field_Token__c = token;
            return this;
        }

        ElementBuilder withVariants(String variants) {
            record.Variants__c = variants;
            return this;
        }

        ElementBuilder withExcludedVariants(String variants) {
            record.Excluded_Variants__c = variants;
            return this;
        }

        ElementBuilder withChannel(String channel) {
            record.Channel__c = channel;
            return this;
        }

        ElementBuilder withSortOrder(Integer sortOrder) {
            record.Sort_Order__c = sortOrder;
            return this;
        }

        ElementBuilder hidden() {
            record.Visibility__c = 'Hidden';
            return this;
        }
    }
}
