/**
 * Renders the readable decision letter that is archived in P360.
 * The content follows the decision letter template (`AAREG_decisionInternalPDF`): recipient, granted and rejected
 * purposes, the overall reasoning, terms, complaint information, further information, web access information and
 * signature. Section headings are fixed bokmål text so the archived letter does not depend on the processing user's language. Letter texts are Salesforce rich text and are sanitized; all other values are escaped.
 * The caller reads the records; this class performs no SOQL, DML or callouts.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
public with sharing class AAREG_DecisionArchiveDocument {
    private static final String TITLE = 'Vedtak om tilgang til Arbeidsgiver- og arbeidstakerregisteret';
    private static final String REJECTED_STATUS = 'avslått';
    // Fixed bokmål headings: Custom Label translations depend on the running user and active org languages.
    private static final String TERMS_HEADING = 'Ansvar og vilkår for bruk av tjenestene.';
    private static final String COMPLAINT_HEADING = 'Dere har rett til å klage.';
    private static final String INFORMATION_HEADING = 'Informasjon og veiledning.';

    /**
     * Returns the P360 file title for the decision.
     *
     * @param decision Decision with `Name`.
     * @return File title such as `Vedtak V-0001`.
     */
    public static String fileTitle(Application_Decision__c decision) {
        return 'Vedtak ' + decision.Name;
    }

    /**
     * Renders the decision letter.
     *
     * @param application Application with recipient, submission date and `CasehandlerOwner__r.Name`.
     * @param decision Decision with status, date and letter texts.
     * @param details Purpose-level decision details.
     * @return Document ready to render as HTML.
     */
    public static P360_HtmlDocument render(
        Application__c application,
        Application_Decision__c decision,
        List<Application_Decision_Details__c> details
    ) {
        String status = decision.Status__c == null ? '' : decision.Status__c.toLowerCase();
        Boolean rejected = status == REJECTED_STATUS;
        P360_HtmlDocument document = new P360_HtmlDocument(TITLE)
            .fact('Mottaker', application.AccountName__c)
            .fact('Adresse', address(application))
            .fact('Organisasjonsnummer', application.OrganizationNumber__c)
            .fact('Søknad', application.Name)
            .fact('Søknad mottatt', application.ApplicationSubmittedDate__c)
            .fact('Vedtak', decision.Name)
            .fact('Vedtaksdato', decision.Decision_date__c)
            .paragraph(
                'Vi viser til deres søknad ' +
                    application.Name +
                    ' om tilgang til Arbeidsgiver- og arbeidstakerregisteret (Aa-registeret) mottatt ' +
                    P360_HtmlDocument.formatValue(application.ApplicationSubmittedDate__c) +
                    '. Søknaden er ' +
                    status +
                    '.'
            )
            .heading('Begrunnelse');

        for (
            Application_Decision_Details__c detail : details == null
                ? new List<Application_Decision_Details__c>()
                : details
        ) {
            addDetail(document, detail);
        }
        document.richText(decision.decision_description__c);

        if (!rejected) {
            document.heading(TERMS_HEADING).richText(decision.Letter_terms_text__c);
        }
        document.heading(COMPLAINT_HEADING).richText(decision.Letter_complaint_text__c);
        if (!rejected) {
            document.heading(INFORMATION_HEADING).richText(decision.Letter_github_text__c);
        }
        if (!rejected && decision.Web_access_count__c != null && decision.Web_access_count__c > 0) {
            document.richText(decision.Letter_webaccess_text__c);
        }

        return document.paragraph(
            'Med vennlig hilsen\n' +
                (application.CasehandlerOwner__r?.Name == null ? '' : application.CasehandlerOwner__r.Name) +
                '\n\nNav registerforvaltning\nArbeids- og velferdsetaten\nwww.nav.no'
        );
    }

    private static void addDetail(P360_HtmlDocument document, Application_Decision_Details__c detail) {
        Boolean approved = detail.Approved__c == true;
        document.subheading(approved ? 'Formål som er innvilget' : 'Formål som er avslått')
            .fact(
                approved ? 'Formålet som er innvilget er knyttet til' : 'Formålet som er avslått er knyttet til',
                detail.Purpose__c
            )
            .fact('Behandlingsgrunnlaget er', detail.Processing_Basis__c)
            .fact('Rett til å kreve opplysningene er regulert i', detail.Legal_Basis__c);
        if (approved) {
            document.fact('Innvilget tilgang av typen', accessTypes(detail));
        }
        if (String.isNotBlank(detail.Decision_description__c)) {
            document.paragraph(detail.Decision_description__c);
        }
    }

    private static String accessTypes(Application_Decision_Details__c detail) {
        List<String> types = new List<String>();
        if (detail.API_Access__c == true) {
            types.add('API-tilgang');
        }
        if (detail.Online_Access__c == true) {
            types.add('Web-oppslag');
        }
        if (detail.Extraction_Access__c == true) {
            types.add('Uttrekk');
        }
        return String.join(types, ', ');
    }

    private static String address(Application__c application) {
        List<String> parts = new List<String>();
        if (String.isNotBlank(application.MailingAddress__c)) {
            parts.add(application.MailingAddress__c);
        }
        String postalArea = ((application.MailingPostalCode__c == null ? '' : application.MailingPostalCode__c) +
            ' ' +
            (application.MailingCity__c == null ? '' : application.MailingCity__c))
            .trim();
        if (String.isNotBlank(postalArea)) {
            parts.add(postalArea);
        }
        return String.join(parts, ', ');
    }
}
