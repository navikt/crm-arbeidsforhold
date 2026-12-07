/**
 * Renders the readable decision letter that is archived in P360.
 * The content follows the decision letter template (`AAREG_decisionInternalPDF`): recipient, granted and rejected
 * purposes, the overall reasoning, terms, complaint information, further information, web access information and
 * signature. Section headings are fixed bokmål text so the archived letter does not depend on the processing user's language. Letter texts are Salesforce rich text and are sanitized; all other values are escaped.
 * Texts, elements and section order can be configured with `AAREG_Letter_Element__mdt` through
 * {@link AAREG_LetterLayout}; without configuration the default content below is used.
 * The caller reads the records; this class performs no SOQL, DML or callouts.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
public with sharing class AAREG_DecisionArchiveDocument {
    private static final String TITLE = 'Vedtak om tilgang til Arbeidsgiver- og arbeidstakerregisteret';
    private static final String REJECTED_STATUS = 'avslått';
    private static final String APPROVED_STATUS = 'innvilget';
    // Fixed bokmål headings: Custom Label translations depend on the running user and active org languages.
    private static final String TERMS_HEADING = 'Ansvar og vilkår for bruk av tjenestene.';
    private static final String COMPLAINT_HEADING = 'Dere har rett til å klage.';
    private static final String INFORMATION_HEADING = 'Informasjon og veiledning.';

    private static final String INTRO = 'Vi viser til deres søknad {application.name} om tilgang til Arbeidsgiver- og arbeidstakerregisteret (Aa-registeret) mottatt {application.submittedDate}. Søknaden er {decision.status}.';
    private static final String SIGNATURE = 'Med vennlig hilsen\n{casehandler.name}\n\nNav registerforvaltning\nArbeids- og velferdsetaten\nwww.nav.no';
    private static final List<String> SECTIONS = new List<String>{
        'decision.summary',
        'decision.reasoning',
        'decision.terms',
        'decision.complaint',
        'decision.information',
        'decision.webAccess',
        'decision.signature',
        'decision.electronicApproval'
    };

    /**
     * Returns the P360 file title for the decision.
     *
     * @param decision Decision with `Name`.
     * @return File title such as `Vedtak V-0001`.
     */
    public static String fileTitle(Application_Decision__c decision) {
        return fileTitle(defaultLayout(), decision);
    }

    /**
     * Returns the configured file title (`decision.fileTitle`).
     *
     * @param layout Letter layout of kind `DECISION`.
     * @param decision Decision with `Name`.
     * @return File title.
     * @since 2026-12
     */
    public static String fileTitle(AAREG_LetterLayout layout, Application_Decision__c decision) {
        layout.value('decision.name', decision.Name);
        return layout.text('decision.fileTitle', 'Vedtak {decision.name}');
    }

    /**
     * Renders the decision letter with the default layout of the P360 archive.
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
        return render(defaultLayout(), application, decision, details);
    }

    /**
     * Renders the decision letter with a configured layout. Adds the variant `APPROVED`, `PARTIAL` or `REJECTED`.
     * Terms, information and web access are shown by default only when the decision is not rejected.
     *
     * @param layout Letter layout of kind `DECISION`.
     * @param application Application with recipient, submission date and `CasehandlerOwner__r.Name`.
     * @param decision Decision with status, date and letter texts.
     * @param details Purpose-level decision details.
     * @return Document ready to render as HTML.
     * @throws AAREG_LetterLayout.ConfigurationException When the configuration uses an unknown field token.
     * @since 2026-12
     */
    public static P360_HtmlDocument render(
        AAREG_LetterLayout layout,
        Application__c application,
        Application_Decision__c decision,
        List<Application_Decision_Details__c> details
    ) {
        String status = decision.Status__c == null ? '' : decision.Status__c.toLowerCase();
        layout.variant(variant(status))
            .value('application.name', application.Name)
            .value('application.submittedDate', application.ApplicationSubmittedDate__c)
            .value('applicant.name', firstNonBlank(application.AccountName__c, application.Account__r?.Name))
            .value(
                'applicant.organisationNumber',
                firstNonBlank(application.OrganizationNumber__c, application.Account__r?.INT_OrganizationNumber__c)
            )
            .value('decision.name', decision.Name)
            .value('decision.date', decision.Decision_date__c)
            .value('decision.status', status)
            .value('casehandler.name', application.CasehandlerOwner__r?.Name)
            .value('caseNumber', application.Access_Request__r?.P360_Case_Number__c)
            .value('letter.date', decision.Decision_date__c);
        P360_HtmlDocument document = layout.newDocument('decision.title', TITLE)
            .letterhead(
                layout.letterhead(AAREG_ApplicationArchiveDocument.letterhead(application, decision.Decision_date__c))
            );
        layout.renderSections(document, SECTIONS, new Sections(layout, application, decision, details));
        return document;
    }

    private class Sections implements AAREG_LetterLayout.SectionRenderer {
        final AAREG_LetterLayout layout;
        final Application__c application;
        final Application_Decision__c decision;
        final List<Application_Decision_Details__c> details;
        final Boolean rejected;

        Sections(
            AAREG_LetterLayout layout,
            Application__c application,
            Application_Decision__c decision,
            List<Application_Decision_Details__c> details
        ) {
            this.layout = layout;
            this.application = application;
            this.decision = decision;
            this.details = details == null ? new List<Application_Decision_Details__c>() : details;
            this.rejected = layout.hasVariant(AAREG_LetterLayout.VARIANT_REJECTED);
        }

        public void renderSection(String sectionKey, P360_HtmlDocument document) {
            switch on sectionKey {
                when 'decision.summary' {
                    layout.fact(
                        document,
                        'decision.summary.received',
                        'Søknad mottatt',
                        application.ApplicationSubmittedDate__c
                    );
                    layout.fact(document, 'decision.summary.decision', 'Vedtak', decision.Name);
                    layout.paragraph(document, 'decision.summary.intro', INTRO);
                }
                when 'decision.reasoning' {
                    layout.heading(document, sectionKey, 'Begrunnelse');
                    for (Application_Decision_Details__c detail : details) {
                        addDetail(layout, document, detail);
                    }
                    layout.richText(document, 'decision.reasoning.description', decision.decision_description__c);
                }
                when 'decision.terms' {
                    if (layout.shows(sectionKey, !rejected)) {
                        layout.heading(document, sectionKey, TERMS_HEADING);
                        document.richText(decision.Letter_terms_text__c);
                    }
                }
                when 'decision.complaint' {
                    layout.heading(document, sectionKey, COMPLAINT_HEADING);
                    document.richText(decision.Letter_complaint_text__c);
                }
                when 'decision.information' {
                    if (layout.shows(sectionKey, !rejected)) {
                        layout.heading(document, sectionKey, INFORMATION_HEADING);
                        document.richText(decision.Letter_github_text__c);
                    }
                }
                when 'decision.webAccess' {
                    Boolean hasWebAccess = decision.Web_access_count__c != null && decision.Web_access_count__c > 0;
                    if (layout.shows(sectionKey, !rejected && hasWebAccess)) {
                        document.richText(decision.Letter_webaccess_text__c);
                    }
                }
                when 'decision.signature' {
                    layout.paragraph(document, sectionKey, SIGNATURE);
                }
                when 'decision.electronicApproval' {
                    layout.note(document, sectionKey, P360_HtmlDocument.ELECTRONIC_APPROVAL_NOTE);
                }
            }
        }
    }

    private static AAREG_LetterLayout defaultLayout() {
        return new AAREG_LetterLayout(AAREG_LetterDocuments.Kind.DECISION, AAREG_LetterLayout.CHANNEL_P360);
    }

    private static String variant(String status) {
        if (status == REJECTED_STATUS) {
            return AAREG_LetterLayout.VARIANT_REJECTED;
        }
        return status == APPROVED_STATUS ? AAREG_LetterLayout.VARIANT_APPROVED : AAREG_LetterLayout.VARIANT_PARTIAL;
    }

    private static void addDetail(
        AAREG_LetterLayout layout,
        P360_HtmlDocument document,
        Application_Decision_Details__c detail
    ) {
        Boolean approved = detail.Approved__c == true;
        if (approved) {
            layout.subheading(document, 'decision.details.approvedHeading', 'Formål som er innvilget');
            layout.fact(
                document,
                'decision.details.approvedPurpose',
                'Formålet som er innvilget er knyttet til',
                detail.Purpose__c
            );
        } else {
            layout.subheading(document, 'decision.details.rejectedHeading', 'Formål som er avslått');
            layout.fact(
                document,
                'decision.details.rejectedPurpose',
                'Formålet som er avslått er knyttet til',
                detail.Purpose__c
            );
        }
        layout.fact(
            document,
            'decision.details.processingBasis',
            'Behandlingsgrunnlaget er',
            detail.Processing_Basis__c
        );
        layout.fact(
            document,
            'decision.details.legalBasis',
            'Rett til å kreve opplysningene er regulert i',
            detail.Legal_Basis__c
        );
        if (approved) {
            layout.fact(
                document,
                'decision.details.accessTypes',
                'Innvilget tilgang av typen',
                accessTypes(layout, detail)
            );
        }
        if (String.isNotBlank(detail.Decision_description__c) && layout.shows('decision.details.description')) {
            document.paragraph(detail.Decision_description__c);
        }
    }

    private static String accessTypes(AAREG_LetterLayout layout, Application_Decision_Details__c detail) {
        List<String> types = new List<String>();
        if (detail.API_Access__c == true && layout.shows('decision.details.accessTypes.api')) {
            types.add(layout.text('decision.details.accessTypes.api', 'API-tilgang'));
        }
        if (detail.Online_Access__c == true && layout.shows('decision.details.accessTypes.online')) {
            types.add(layout.text('decision.details.accessTypes.online', 'Web-oppslag'));
        }
        if (detail.Extraction_Access__c == true && layout.shows('decision.details.accessTypes.extraction')) {
            types.add(layout.text('decision.details.accessTypes.extraction', 'Uttrekk'));
        }
        return String.join(types, ', ');
    }

    private static String firstNonBlank(String first, String second) {
        return String.isNotBlank(first) ? first : second;
    }
}
