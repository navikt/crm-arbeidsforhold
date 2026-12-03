/**
 * Renders the readable agreement document that is archived in P360.
 * The content follows the agreement page shown to the organisation: parties, data processor, granted access types,
 * granted purposes with legal and processing basis, the decision text and the contact persons.
 * The decision text is Salesforce rich text and is sanitized; all other values are escaped.
 * The caller reads the records; this class performs no SOQL, DML or callouts.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
public with sharing class AAREG_AgreementArchiveDocument {
    private static final String TITLE = 'Avtale om tilgang til Arbeidsgiver- og arbeidstakerregisteret';
    private static final String TERMINATION_TITLE = 'Avslutning av avtale om tilgang til Arbeidsgiver- og arbeidstakerregisteret';
    private static final String GENERATED_NOTE = 'Dette dokumentet er elektronisk generert for oversendelse til arkivet.';
    private static final Map<String, String> STATUS_LABELS = new Map<String, String>{
        'Active' => 'Aktiv',
        'Deactivated' => 'Deaktivert',
        'Under review' => 'Under revisjon'
    };

    /**
     * Returns the P360 file title for the agreement.
     *
     * @param agreement Agreement with `Name`.
     * @return File title such as `Avtale A-0001`.
     */
    public static String fileTitle(Agreement__c agreement) {
        return 'Avtale ' + agreement.Name;
    }

    /**
     * Returns the P360 file title for the termination of the agreement.
     *
     * @param agreement Agreement with `Name`.
     * @return File title such as `Avslutning av avtale A-0001`.
     * @since 2026-12
     */
    public static String terminationFileTitle(Agreement__c agreement) {
        return 'Avslutning av avtale ' + agreement.Name;
    }

    /**
     * Renders the letter that records that the agreement has ended. It names the agreement and the organisation,
     * but no contact persons.
     *
     * @param agreement Agreement with `Name`, `Status__c`, `AccountName__c` and `OrganizationNumber__c`.
     * @param endDate Date the agreement ended.
     * @return Document ready to render as HTML.
     * @since 2026-12
     */
    public static P360_HtmlDocument renderTermination(Agreement__c agreement, Date endDate) {
        return new P360_HtmlDocument(TERMINATION_TITLE)
            .letterhead(letterhead(agreement, endDate))
            .fact('Avtale', agreement.Name)
            .fact('Status', statusLabel(agreement.Status__c))
            .fact('Avsluttet', endDate)
            .heading('Avtalepart')
            .fact('Virksomhet', partyName(agreement))
            .fact('Organisasjonsnummer', partyOrganisationNumber(agreement))
            .paragraph('Avtalen er avsluttet.')
            .archiveNote(GENERATED_NOTE);
    }

    /**
     * Renders the agreement document.
     *
     * @param agreement Agreement with parties, data processor, access types, status, dates and `Decision__c`.
     * @param purposes Granted decision details linked to the agreement.
     * @param contacts Contact persons linked to the agreement.
     * @return Document ready to render as HTML.
     */
    public static P360_HtmlDocument render(
        Agreement__c agreement,
        List<Application_Decision_Details__c> purposes,
        List<RelatedContact__c> contacts
    ) {
        P360_HtmlDocument document = new P360_HtmlDocument(TITLE)
            .letterhead(
                letterhead(
                    agreement,
                    agreement.lastRevisionDate__c != null
                        ? agreement.lastRevisionDate__c
                        : agreement.CreatedDate == null ? null : agreement.CreatedDate.date()
                )
            )
            .fact('Avtale', agreement.Name)
            .fact('Status', statusLabel(agreement.Status__c))
            .fact('Opprettet', agreement.CreatedDate == null ? null : agreement.CreatedDate.date())
            .fact('Sist revidert', agreement.lastRevisionDate__c)
            .heading('Avtalepart')
            .fact('Virksomhet', partyName(agreement))
            .fact('Organisasjonsnummer', partyOrganisationNumber(agreement))
            .fact('Databehandler', agreement.DataProcessorName__c)
            .fact('Databehandlers organisasjonsnummer', agreement.DataProcessorOrganizationNumber__c)
            .heading('Tilganger')
            .bulletList(accessTypes(agreement))
            .heading('Formål som er innvilget');

        if (purposes == null || purposes.isEmpty()) {
            document.paragraph('Ingen formål er knyttet til avtalen.');
        } else {
            List<List<Object>> rows = new List<List<Object>>();
            for (Application_Decision_Details__c purpose : purposes) {
                rows.add(new List<Object>{ purpose.Purpose__c, purpose.Legal_Basis__c, purpose.Processing_Basis__c });
            }
            document.table(new List<String>{ 'Formål', 'Hjemmel', 'Behandlingsgrunnlag' }, rows);
        }

        if (String.isNotBlank(agreement.Decision__c)) {
            document.heading('Vedtak').richText(agreement.Decision__c);
        }
        document.heading('Kontaktpersoner');
        AAREG_ApplicationArchiveDocument.addContacts(document, contacts);
        return document.archiveNote(GENERATED_NOTE);
    }

    private static String statusLabel(String status) {
        return STATUS_LABELS.containsKey(status) ? STATUS_LABELS.get(status) : status;
    }

    private static P360_HtmlDocument.Letterhead letterhead(Agreement__c agreement, Date letterDate) {
        P360_HtmlDocument.Letterhead head = new P360_HtmlDocument.Letterhead();
        head.recipientName = partyName(agreement);
        head.organisationNumber = partyOrganisationNumber(agreement);
        head.attention = agreement.Application__r?.Contact__r?.Name;
        head.dataProcessorName = agreement.DataProcessorName__c;
        head.dataProcessorOrganisationNumber = agreement.DataProcessorOrganizationNumber__c;
        head.ourReference = agreement.Access_Request__r?.P360_Case_Number__c;
        head.yourReference = agreement.Application__r?.Name;
        head.letterDate = letterDate;
        return head;
    }

    // Agreement party fields are formulas over the linked account, which can be empty; fall back like the P360 contact.
    private static String partyName(Agreement__c agreement) {
        return firstNonBlank(
            new List<String>{
                agreement.AccountName__c,
                agreement.Application__r?.AccountName__c,
                agreement.Access_Request__r?.Account__r?.Name
            }
        );
    }

    private static String partyOrganisationNumber(Agreement__c agreement) {
        return firstNonBlank(
            new List<String>{
                agreement.OrganizationNumber__c,
                agreement.Application__r?.OrganizationNumber__c,
                agreement.Access_Request__r?.Account__r?.INT_OrganizationNumber__c
            }
        );
    }

    private static String firstNonBlank(List<String> values) {
        for (String value : values) {
            if (String.isNotBlank(value)) {
                return value;
            }
        }
        return null;
    }

    private static List<String> accessTypes(Agreement__c agreement) {
        List<String> types = new List<String>();
        if (agreement.APIAccess__c == true) {
            types.add('Integrert oppslag (API)');
        }
        if (agreement.OnlineAccess__c == true) {
            types.add('Web-oppslag');
        }
        if (agreement.ExtractionAccess__c == true) {
            types.add('Uttrekk');
        }
        if (types.isEmpty()) {
            types.add('Ingen tilganger er aktive.');
        }
        return types;
    }
}
