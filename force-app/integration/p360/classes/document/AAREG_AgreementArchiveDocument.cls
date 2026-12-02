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
            .fact('Avtale', agreement.Name)
            .fact(
                'Status',
                STATUS_LABELS.containsKey(agreement.Status__c)
                    ? STATUS_LABELS.get(agreement.Status__c)
                    : agreement.Status__c
            )
            .fact('Opprettet', agreement.CreatedDate == null ? null : agreement.CreatedDate.date())
            .fact('Sist revidert', agreement.lastRevisionDate__c)
            .heading('Avtalepart')
            .fact('Virksomhet', agreement.AccountName__c)
            .fact('Organisasjonsnummer', agreement.OrganizationNumber__c)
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
        return document.note('Dette dokumentet er elektronisk generert for oversendelse til arkivet.');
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
