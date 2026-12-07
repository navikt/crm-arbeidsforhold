/**
 * Renders the readable application or change application that is archived in P360.
 * The content follows the existing submission template: applicant, requesting contact, requested access,
 * purposes with legal and processing basis, contact persons, data processor and the applicant's declarations.
 * Texts, elements and section order can be configured with `AAREG_Letter_Element__mdt` through
 * {@link AAREG_LetterLayout}; without configuration the default content below is used.
 * The caller reads the records; this class performs no SOQL, DML or callouts.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
public with sharing class AAREG_ApplicationArchiveDocument {
    private static final String APPLICATION_TITLE = 'Søknad om tilgang til arbeidsgiver- og arbeidstakerregisteret';
    private static final String CHANGE_TITLE = 'Endringssøknad om tilgang til arbeidsgiver- og arbeidstakerregisteret';
    private static final String CASE_TITLE = 'Søknad om tilgang til Aa-registeret {application.name}';
    private static final String CHANGE_ARCHIVE_TITLE = 'Endringssøknad om tilgang til Aa-registeret {application.name}';
    private static final String OTHER_CHOICE_PREFIX = 'Annet';
    private static final List<String> SECTIONS = new List<String>{
        'application.applicant',
        'application.contact',
        'application.changes',
        'application.access',
        'application.purposes',
        'application.contacts',
        'application.dataProcessor',
        'application.declarations',
        'application.archiveNote'
    };

    /**
     * Returns the P360 file title, which tells a new application from a change application.
     *
     * @param application Application with `Name` and `AA_changesInApplication__c`.
     * @return File title such as `Søknad S-000123` or `Endringssøknad S-000123`.
     */
    public static String fileTitle(Application__c application) {
        return (isChange(application) ? 'Endringssøknad ' : 'Søknad ') + application.Name;
    }

    /**
     * Returns the configured file title (`application.fileTitle`).
     *
     * @param layout Letter layout of kind `APPLICATION`.
     * @param application Application with `Name` and `AA_changesInApplication__c`.
     * @return File title.
     * @since 2026-12
     */
    public static String fileTitle(AAREG_LetterLayout layout, Application__c application) {
        prepare(layout, application);
        return layout.text(
            'application.fileTitle',
            (isChange(application) ? 'Endringssøknad ' : 'Søknad ') + '{application.name}'
        );
    }

    /**
     * Returns the configured title of the P360 case created for the first application (`application.caseTitle`).
     *
     * @param layout Letter layout of kind `APPLICATION`.
     * @param application Application with `Name`.
     * @return Case title, such as `Søknad om tilgang til Aa-registeret S-000123`.
     * @since 2026-12
     */
    public static String caseTitle(AAREG_LetterLayout layout, Application__c application) {
        prepare(layout, application);
        return layout.text('application.caseTitle', CASE_TITLE);
    }

    /**
     * Returns the configured title of the P360 document (`application.archiveTitle`).
     *
     * @param layout Letter layout of kind `APPLICATION`.
     * @param application Application with `Name` and `AA_changesInApplication__c`.
     * @return Document title.
     * @since 2026-12
     */
    public static String archiveTitle(AAREG_LetterLayout layout, Application__c application) {
        prepare(layout, application);
        return layout.text('application.archiveTitle', isChange(application) ? CHANGE_ARCHIVE_TITLE : CASE_TITLE);
    }

    /**
     * Renders the application document with the default layout of the P360 archive.
     *
     * @param application Application with applicant, contact, access, change and data processor fields.
     * @param bases Requested purposes with legal and processing basis.
     * @param contacts Contact persons registered on the application.
     * @return Document ready to render as HTML.
     */
    public static P360_HtmlDocument render(
        Application__c application,
        List<ApplicationBasisCode__c> bases,
        List<RelatedContact__c> contacts
    ) {
        return render(defaultLayout(), application, bases, contacts);
    }

    /**
     * Renders the application document with a configured layout. Adds the variant `NEW` or `CHANGE`.
     *
     * @param layout Letter layout of kind `APPLICATION`.
     * @param application Application with applicant, contact, access, change and data processor fields.
     * @param bases Requested purposes with legal and processing basis.
     * @param contacts Contact persons registered on the application.
     * @return Document ready to render as HTML.
     * @throws AAREG_LetterLayout.ConfigurationException When the configuration uses an unknown field token.
     * @since 2026-12
     */
    public static P360_HtmlDocument render(
        AAREG_LetterLayout layout,
        Application__c application,
        List<ApplicationBasisCode__c> bases,
        List<RelatedContact__c> contacts
    ) {
        prepare(layout, application);
        P360_HtmlDocument document = layout.newDocument(
                'application.title',
                isChange(application) ? CHANGE_TITLE : APPLICATION_TITLE
            )
            .letterhead(layout.letterhead(partyLetterhead(application, application.ApplicationSubmittedDate__c)));
        layout.renderSections(document, SECTIONS, new Sections(layout, application, bases, contacts));
        return document;
    }

    private class Sections implements AAREG_LetterLayout.SectionRenderer {
        final AAREG_LetterLayout layout;
        final Application__c application;
        final List<ApplicationBasisCode__c> bases;
        final List<RelatedContact__c> contacts;

        Sections(
            AAREG_LetterLayout layout,
            Application__c application,
            List<ApplicationBasisCode__c> bases,
            List<RelatedContact__c> contacts
        ) {
            this.layout = layout;
            this.application = application;
            this.bases = bases;
            this.contacts = contacts;
        }

        public void renderSection(String sectionKey, P360_HtmlDocument document) {
            Account account = application.Account__r == null ? new Account() : application.Account__r;
            switch on sectionKey {
                when 'application.applicant' {
                    layout.heading(document, sectionKey, 'Om søker');
                    layout.fact(
                        document,
                        'application.applicant.name',
                        'Virksomhetsnavn',
                        firstNonBlank(account.Name, application.AccountName__c)
                    );
                    layout.fact(
                        document,
                        'application.applicant.organisationNumber',
                        'Organisasjonsnummer',
                        firstNonBlank(account.INT_OrganizationNumber__c, application.OrganizationNumber__c)
                    );
                    layout.fact(document, 'application.applicant.address', 'Adresse', address(application));
                    layout.fact(document, 'application.applicant.sector', 'Sektor', account.INT_Sector__c);
                    layout.fact(document, 'application.applicant.industry', 'Næring', account.INT_Industry__c);
                    layout.fact(
                        document,
                        'application.applicant.structure',
                        'Organisasjonsstruktur',
                        account.INT_OrganizationalStructureDesc__c
                    );
                }
                when 'application.contact' {
                    layout.heading(document, sectionKey, 'Kontaktperson som søker');
                    layout.fact(document, 'application.contact.name', 'Navn', contactName(application.Contact__r));
                    layout.fact(document, 'application.contact.email', 'E-post', application.Contact__r?.Email);
                }
                when 'application.changes' {
                    if (layout.shows(sectionKey, isChange(application))) {
                        layout.heading(document, sectionKey, 'Endringer i søknaden');
                        if (layout.shows('application.changes.text')) {
                            document.paragraph(
                                firstNonBlank(
                                    application.AA_changeApplicationText__c,
                                    layout.text('letter.missingValue', P360_HtmlDocument.MISSING_VALUE)
                                )
                            );
                        }
                    }
                }
                when 'application.access' {
                    layout.heading(document, sectionKey, 'Type tilgang det søkes om');
                    layout.fact(document, 'application.access.type', 'Tilgang', application.AA_AccessText__c);
                }
                when 'application.purposes' {
                    layout.heading(document, sectionKey, 'Grunnlag det søkes på');
                    addBases(layout, document, bases);
                }
                when 'application.contacts' {
                    layout.heading(document, sectionKey, 'Kontaktpersoner');
                    addContacts(layout, document, contacts);
                }
                when 'application.dataProcessor' {
                    layout.heading(document, sectionKey, 'Databehandler');
                    layout.fact(document, 'application.dataProcessor.name', 'Navn', application.DataProcessorName__c);
                    layout.fact(
                        document,
                        'application.dataProcessor.organisationNumber',
                        'Organisasjonsnummer',
                        application.DataProcessorOrganizationNumber__c
                    );
                }
                when 'application.declarations' {
                    layout.heading(document, sectionKey, 'Erklæringer');
                    if (application.TermsOfUse__c == true) {
                        layout.paragraph(
                            document,
                            'application.declarations.accepted',
                            'Søker har godkjent bruksvilkårene. Dette er obligatorisk for å kunne sende inn søknaden.'
                        );
                    } else {
                        layout.paragraph(
                            document,
                            'application.declarations.notAccepted',
                            'Søker har ikke godkjent bruksvilkårene.'
                        );
                    }
                }
                when 'application.archiveNote' {
                    layout.archiveNote(
                        document,
                        sectionKey,
                        'Dette dokumentet er elektronisk generert for oversendelse til arkivet og skal ikke signeres.'
                    );
                }
            }
        }
    }

    private static AAREG_LetterLayout defaultLayout() {
        return new AAREG_LetterLayout(AAREG_LetterDocuments.Kind.APPLICATION, AAREG_LetterLayout.CHANNEL_P360);
    }

    private static void prepare(AAREG_LetterLayout layout, Application__c application) {
        Account account = application.Account__r == null ? new Account() : application.Account__r;
        layout.variant(isChange(application) ? AAREG_LetterLayout.VARIANT_CHANGE : AAREG_LetterLayout.VARIANT_NEW)
            .value('application.name', application.Name)
            .value('application.submittedDate', application.ApplicationSubmittedDate__c)
            .value('application.access', application.AA_AccessText__c)
            .value('applicant.name', firstNonBlank(application.AccountName__c, account.Name))
            .value(
                'applicant.organisationNumber',
                firstNonBlank(application.OrganizationNumber__c, account.INT_OrganizationNumber__c)
            )
            .value('applicant.address', address(application))
            .value('contact.name', contactName(application.Contact__r))
            .value('contact.email', application.Contact__r?.Email)
            .value('dataProcessor.name', application.DataProcessorName__c)
            .value('dataProcessor.organisationNumber', application.DataProcessorOrganizationNumber__c)
            .value('caseNumber', application.Access_Request__r?.P360_Case_Number__c)
            .value('letter.date', application.ApplicationSubmittedDate__c);
    }

    private static void addBases(
        AAREG_LetterLayout layout,
        P360_HtmlDocument document,
        List<ApplicationBasisCode__c> bases
    ) {
        if (bases == null || bases.isEmpty()) {
            layout.paragraph(document, 'application.purposes.none', 'Ingen formål er registrert.');
            return;
        }
        Integer purposeNumber = 0;
        for (ApplicationBasisCode__c basis : bases) {
            purposeNumber++;
            layout.value('purpose.number', purposeNumber);
            String type = organizationType(basis.OrganizationType__c);
            layout.subheading(document, 'application.purposes.subheading', 'Formål {purpose.number}');
            layout.fact(
                document,
                'application.purposes.purpose',
                'Formål',
                chosenOrOther(valueFor(basis, 'Purpose', type), basis.OtherPurpose__c, type)
            );
            layout.fact(
                document,
                'application.purposes.legalBasis',
                'Hjemmel',
                chosenOrOther(valueFor(basis, 'LegalBasis', type), basis.OtherLegalBasis__c, type)
            );
            layout.fact(
                document,
                'application.purposes.processingBasis',
                'Behandlingsgrunnlag',
                basis.ProcessingBasis__c
            );
            layout.fact(document, 'application.purposes.accessTypes', 'Tilgang', accessTypes(layout, basis));
        }
        layout.value('purpose.number', null);
    }

    /**
     * Appends the contact persons table with role and notification choices, using the default labels.
     *
     * @param document Document to append to.
     * @param contacts Contact persons; a sentence is shown when none are registered.
     */
    public static void addContacts(P360_HtmlDocument document, List<RelatedContact__c> contacts) {
        addContacts(defaultLayout(), document, contacts);
    }

    /**
     * Appends the contact persons table with configurable column labels, role and notification texts. Hidden columns
     * (`contacts.name`, `contacts.email`, `contacts.phone`, `contacts.role`, `contacts.notifications`) are left out.
     *
     * @param layout Letter layout of a kind that shows contacts.
     * @param document Document to append to.
     * @param contacts Contact persons; a sentence is shown when none are registered.
     * @since 2026-12
     */
    public static void addContacts(
        AAREG_LetterLayout layout,
        P360_HtmlDocument document,
        List<RelatedContact__c> contacts
    ) {
        if (contacts == null || contacts.isEmpty()) {
            layout.paragraph(document, 'contacts.none', 'Ingen kontaktpersoner er registrert.');
            return;
        }
        Map<String, String> columns = new Map<String, String>{
            'contacts.name' => 'Navn',
            'contacts.email' => 'E-post',
            'contacts.phone' => 'Telefon',
            'contacts.role' => 'Rolle',
            'contacts.notifications' => 'Varsler'
        };
        List<String> shownColumns = new List<String>();
        List<String> headers = new List<String>();
        for (String column : columns.keySet()) {
            if (layout.shows(column)) {
                shownColumns.add(column);
                headers.add(layout.text(column, columns.get(column)));
            }
        }
        List<List<Object>> rows = new List<List<Object>>();
        for (RelatedContact__c contact : contacts) {
            List<Object> row = new List<Object>();
            for (String column : shownColumns) {
                row.add(contactValue(layout, column, contact));
            }
            rows.add(row);
        }
        document.table(headers, rows);
    }

    private static Object contactValue(AAREG_LetterLayout layout, String column, RelatedContact__c contact) {
        switch on column {
            when 'contacts.name' {
                return contact.Name;
            }
            when 'contacts.email' {
                return contact.Email__c;
            }
            when 'contacts.phone' {
                return contact.Phone__c;
            }
            when 'contacts.role' {
                return roleLabel(layout, contact.Role__c);
            }
            when else {
                return notifications(layout, contact);
            }
        }
    }

    private static String roleLabel(AAREG_LetterLayout layout, String role) {
        switch on role {
            when 'Submitter' {
                return layout.shows('contacts.role.Submitter')
                    ? layout.text('contacts.role.Submitter', 'Innsender')
                    : null;
            }
            when 'NotificationContact' {
                return layout.shows('contacts.role.NotificationContact')
                    ? layout.text('contacts.role.NotificationContact', 'Varslingskontakt')
                    : null;
            }
            when else {
                return role;
            }
        }
    }

    // All State variants (for example "State - Legal") use the State purpose and legal basis fields.
    private static String organizationType(String value) {
        if (String.isBlank(value)) {
            return 'Other';
        }
        return value.startsWith('State') ? 'State' : value.deleteWhitespace();
    }

    private static String valueFor(ApplicationBasisCode__c basis, String prefix, String type) {
        if (type == 'Other') {
            return null;
        }
        try {
            return (String) basis.get(prefix + type + '__c');
        } catch (SObjectException unknownType) {
            return null;
        }
    }

    private static String chosenOrOther(String chosen, String other, String type) {
        if (type == 'Other' || String.isBlank(chosen) || chosen.startsWith(OTHER_CHOICE_PREFIX)) {
            return other;
        }
        return chosen;
    }

    private static String accessTypes(AAREG_LetterLayout layout, ApplicationBasisCode__c basis) {
        List<String> types = new List<String>();
        if (basis.API_Access__c == true && layout.shows('application.purposes.accessTypes.api')) {
            types.add(layout.text('application.purposes.accessTypes.api', 'API'));
        }
        if (basis.Online_Access__c == true && layout.shows('application.purposes.accessTypes.online')) {
            types.add(layout.text('application.purposes.accessTypes.online', 'Oppslag'));
        }
        if (basis.Extraction_Access__c == true && layout.shows('application.purposes.accessTypes.extraction')) {
            types.add(layout.text('application.purposes.accessTypes.extraction', 'Uttrekk'));
        }
        return String.join(types, ', ');
    }

    private static String notifications(AAREG_LetterLayout layout, RelatedContact__c contact) {
        List<String> chosen = new List<String>();
        if (contact.AgreementNotifications__c == true && layout.shows('contacts.notifications.agreement')) {
            chosen.add(layout.text('contacts.notifications.agreement', 'Avtale'));
        }
        if (contact.ChangeNotifications__c == true && layout.shows('contacts.notifications.change')) {
            chosen.add(layout.text('contacts.notifications.change', 'Endring'));
        }
        if (contact.ErrorMessageNotifications__c == true && layout.shows('contacts.notifications.errorMessage')) {
            chosen.add(layout.text('contacts.notifications.errorMessage', 'Feilmelding'));
        }
        if (contact.SecurityNotifications__c == true && layout.shows('contacts.notifications.security')) {
            chosen.add(layout.text('contacts.notifications.security', 'Sikkerhet'));
        }
        return String.join(chosen, ', ');
    }

    private static String address(Application__c application) {
        return String.join(addressLines(application), ', ');
    }

    private static List<String> addressLines(Application__c application) {
        String postalArea = String.join(
            nonBlank(new List<String>{ application.MailingPostalCode__c, application.MailingCity__c }),
            ' '
        );
        return nonBlank(new List<String>{ application.MailingAddress__c, postalArea });
    }

    /**
     * Builds the letterhead for a letter from Nav to the applicant organisation: organisation, address,
     * organisation number, contact person (Att.), data processor, P360 case number and application number.
     *
     * @param application Application with applicant, `Contact__r`, data processor and
     *        `Access_Request__r.P360_Case_Number__c`.
     * @param letterDate Letter date.
     * @return Letterhead for {@link P360_HtmlDocument#letterhead(P360_HtmlDocument.Letterhead)}.
     * @since 2026-12
     */
    public static P360_HtmlDocument.Letterhead letterhead(Application__c application, Date letterDate) {
        P360_HtmlDocument.Letterhead head = partyLetterhead(application, letterDate);
        String attention = contactName(application.Contact__r);
        head.attention = String.isNotBlank(attention) ? attention : application.Contact__r?.Name;
        head.dataProcessorName = application.DataProcessorName__c;
        head.dataProcessorOrganisationNumber = application.DataProcessorOrganizationNumber__c;
        return head;
    }

    private static P360_HtmlDocument.Letterhead partyLetterhead(Application__c application, Date letterDate) {
        P360_HtmlDocument.Letterhead head = new P360_HtmlDocument.Letterhead();
        head.recipientName = firstNonBlank(application.AccountName__c, application.Account__r?.Name);
        head.recipientAddress = addressLines(application);
        head.organisationNumber = firstNonBlank(
            application.OrganizationNumber__c,
            application.Account__r?.INT_OrganizationNumber__c
        );
        head.ourReference = application.Access_Request__r?.P360_Case_Number__c;
        head.yourReference = application.Name;
        head.letterDate = letterDate;
        return head;
    }

    private static String contactName(Contact contact) {
        return contact == null
            ? null
            : String.join(nonBlank(new List<String>{ contact.FirstName, contact.LastName }), ' ');
    }

    private static List<String> nonBlank(List<String> values) {
        List<String> result = new List<String>();
        for (String value : values) {
            if (String.isNotBlank(value)) {
                result.add(value);
            }
        }
        return result;
    }

    private static String firstNonBlank(String first, String second) {
        return String.isNotBlank(first) ? first : second;
    }

    private static Boolean isChange(Application__c application) {
        return application.AA_changesInApplication__c == true;
    }
}
