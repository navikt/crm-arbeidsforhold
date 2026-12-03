/**
 * Renders the readable application or change application that is archived in P360.
 * The content follows the existing submission template: applicant, requesting contact, requested access,
 * purposes with legal and processing basis, contact persons, data processor and the applicant's declarations.
 * The caller reads the records; this class performs no SOQL, DML or callouts.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
public with sharing class AAREG_ApplicationArchiveDocument {
    private static final String APPLICATION_TITLE = 'Søknad om tilgang til arbeidsgiver- og arbeidstakerregisteret';
    private static final String CHANGE_TITLE = 'Endringssøknad om tilgang til arbeidsgiver- og arbeidstakerregisteret';
    private static final String OTHER_CHOICE_PREFIX = 'Annet';
    private static final Map<String, String> ROLE_LABELS = new Map<String, String>{
        'Submitter' => 'Innsender',
        'NotificationContact' => 'Varslingskontakt'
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
     * Renders the application document.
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
        Account account = application.Account__r == null ? new Account() : application.Account__r;
        P360_HtmlDocument document = new P360_HtmlDocument(isChange(application) ? CHANGE_TITLE : APPLICATION_TITLE)
            .letterhead(partyLetterhead(application, application.ApplicationSubmittedDate__c))
            .heading('Om søker')
            .fact('Virksomhetsnavn', firstNonBlank(account.Name, application.AccountName__c))
            .fact(
                'Organisasjonsnummer',
                firstNonBlank(account.INT_OrganizationNumber__c, application.OrganizationNumber__c)
            )
            .fact('Adresse', address(application))
            .fact('Sektor', account.INT_Sector__c)
            .fact('Næring', account.INT_Industry__c)
            .fact('Organisasjonsstruktur', account.INT_OrganizationalStructureDesc__c)
            .heading('Kontaktperson som søker')
            .fact('Navn', contactName(application.Contact__r))
            .fact('E-post', application.Contact__r?.Email);

        if (isChange(application)) {
            document.heading('Endringer i søknaden')
                .paragraph(firstNonBlank(application.AA_changeApplicationText__c, P360_HtmlDocument.MISSING_VALUE));
        }

        document.heading('Type tilgang det søkes om')
            .fact('Tilgang', application.AA_AccessText__c)
            .heading('Grunnlag det søkes på');
        addBases(document, bases);

        document.heading('Kontaktpersoner');
        addContacts(document, contacts);

        return document.heading('Databehandler')
            .fact('Navn', application.DataProcessorName__c)
            .fact('Organisasjonsnummer', application.DataProcessorOrganizationNumber__c)
            .heading('Erklæringer')
            .paragraph(
                application.TermsOfUse__c == true
                    ? 'Søker har godkjent bruksvilkårene. Dette er obligatorisk for å kunne sende inn søknaden.'
                    : 'Søker har ikke godkjent bruksvilkårene.'
            )
            .archiveNote(
                'Dette dokumentet er elektronisk generert for oversendelse til arkivet og skal ikke signeres.'
            );
    }

    private static void addBases(P360_HtmlDocument document, List<ApplicationBasisCode__c> bases) {
        if (bases == null || bases.isEmpty()) {
            document.paragraph('Ingen formål er registrert.');
            return;
        }
        Integer purposeNumber = 0;
        for (ApplicationBasisCode__c basis : bases) {
            purposeNumber++;
            String type = organizationType(basis.OrganizationType__c);
            document.subheading('Formål ' + purposeNumber)
                .fact('Formål', chosenOrOther(valueFor(basis, 'Purpose', type), basis.OtherPurpose__c, type))
                .fact('Hjemmel', chosenOrOther(valueFor(basis, 'LegalBasis', type), basis.OtherLegalBasis__c, type))
                .fact('Behandlingsgrunnlag', basis.ProcessingBasis__c)
                .fact('Tilgang', accessTypes(basis));
        }
    }

    /**
     * Appends the contact persons table with role and notification choices.
     *
     * @param document Document to append to.
     * @param contacts Contact persons; a sentence is shown when none are registered.
     */
    public static void addContacts(P360_HtmlDocument document, List<RelatedContact__c> contacts) {
        if (contacts == null || contacts.isEmpty()) {
            document.paragraph('Ingen kontaktpersoner er registrert.');
            return;
        }
        List<List<Object>> rows = new List<List<Object>>();
        for (RelatedContact__c contact : contacts) {
            rows.add(
                new List<Object>{
                    contact.Name,
                    contact.Email__c,
                    contact.Phone__c,
                    ROLE_LABELS.containsKey(contact.Role__c) ? ROLE_LABELS.get(contact.Role__c) : contact.Role__c,
                    notifications(contact)
                }
            );
        }
        document.table(new List<String>{ 'Navn', 'E-post', 'Telefon', 'Rolle', 'Varsler' }, rows);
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

    private static String accessTypes(ApplicationBasisCode__c basis) {
        List<String> types = new List<String>();
        if (basis.API_Access__c == true) {
            types.add('API');
        }
        if (basis.Online_Access__c == true) {
            types.add('Oppslag');
        }
        if (basis.Extraction_Access__c == true) {
            types.add('Uttrekk');
        }
        return String.join(types, ', ');
    }

    private static String notifications(RelatedContact__c contact) {
        List<String> chosen = new List<String>();
        if (contact.AgreementNotifications__c == true) {
            chosen.add('Avtale');
        }
        if (contact.ChangeNotifications__c == true) {
            chosen.add('Endring');
        }
        if (contact.ErrorMessageNotifications__c == true) {
            chosen.add('Feilmelding');
        }
        if (contact.SecurityNotifications__c == true) {
            chosen.add('Sikkerhet');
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
