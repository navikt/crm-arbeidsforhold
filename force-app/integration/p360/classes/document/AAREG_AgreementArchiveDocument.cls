/**
 * Renders the readable agreement document that is archived in P360.
 * The content follows the agreement page shown to the organisation: parties, data processor, granted access types,
 * granted purposes with legal and processing basis, the decision text and the contact persons.
 * The decision text is Salesforce rich text and is sanitized; all other values are escaped.
 * Texts, elements and section order can be configured with `AAREG_Letter_Element__mdt` through
 * {@link AAREG_LetterLayout}; without configuration the default content below is used.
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
    private static final List<String> SECTIONS = new List<String>{
        'agreement.summary',
        'agreement.party',
        'agreement.access',
        'agreement.purposes',
        'agreement.decision',
        'agreement.contacts',
        'agreement.archiveNote'
    };
    private static final List<String> TERMINATION_SECTIONS = new List<String>{
        'termination.summary',
        'termination.party',
        'termination.text',
        'termination.archiveNote'
    };

    /**
     * Returns the P360 file title for the agreement.
     *
     * @param agreement Agreement with `Name`.
     * @return File title such as `Avtale A-0001`.
     */
    public static String fileTitle(Agreement__c agreement) {
        return fileTitle(defaultLayout(AAREG_LetterDocuments.Kind.AGREEMENT), agreement);
    }

    /**
     * Returns the configured file title (`agreement.fileTitle`).
     *
     * @param layout Letter layout of kind `AGREEMENT`.
     * @param agreement Agreement with `Name`.
     * @return File title.
     * @since 2026-12
     */
    public static String fileTitle(AAREG_LetterLayout layout, Agreement__c agreement) {
        layout.value('agreement.name', agreement.Name);
        return layout.text('agreement.fileTitle', 'Avtale {agreement.name}');
    }

    /**
     * Returns the P360 file title for the termination of the agreement.
     *
     * @param agreement Agreement with `Name`.
     * @return File title such as `Avslutning av avtale A-0001`.
     * @since 2026-12
     */
    public static String terminationFileTitle(Agreement__c agreement) {
        return terminationFileTitle(defaultLayout(AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION), agreement);
    }

    /**
     * Returns the configured file title of the termination letter (`termination.fileTitle`).
     *
     * @param layout Letter layout of kind `AGREEMENT_TERMINATION`.
     * @param agreement Agreement with `Name`.
     * @return File title.
     * @since 2026-12
     */
    public static String terminationFileTitle(AAREG_LetterLayout layout, Agreement__c agreement) {
        layout.value('agreement.name', agreement.Name);
        return layout.text('termination.fileTitle', 'Avslutning av avtale {agreement.name}');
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
        return renderTermination(defaultLayout(AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION), agreement, endDate);
    }

    /**
     * Renders the termination letter with a configured layout. Adds the variant `TERMINATED`.
     *
     * @param layout Letter layout of kind `AGREEMENT_TERMINATION`.
     * @param agreement Agreement with `Name`, `Status__c`, `AccountName__c` and `OrganizationNumber__c`.
     * @param endDate Date the agreement ended.
     * @return Document ready to render as HTML.
     * @throws AAREG_LetterLayout.ConfigurationException When the configuration uses an unknown field token.
     * @since 2026-12
     */
    public static P360_HtmlDocument renderTermination(AAREG_LetterLayout layout, Agreement__c agreement, Date endDate) {
        layout.variant(AAREG_LetterLayout.VARIANT_TERMINATED).value('agreement.endDate', endDate);
        prepare(layout, agreement, endDate);
        P360_HtmlDocument document = layout.newDocument('termination.title', TERMINATION_TITLE)
            .letterhead(layout.letterhead(letterhead(agreement, endDate)));
        layout.renderSections(document, TERMINATION_SECTIONS, new Sections(layout, agreement, null, null, endDate));
        return document;
    }

    /**
     * Renders the agreement document with the default layout of the P360 archive.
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
        return render(defaultLayout(AAREG_LetterDocuments.Kind.AGREEMENT), agreement, purposes, contacts);
    }

    /**
     * Renders the agreement document with a configured layout. Adds the status variant (`ACTIVE`, `UNDER_REVIEW` or
     * `DEACTIVATED`) and `ORIGINAL` or `REVISED`.
     *
     * @param layout Letter layout of kind `AGREEMENT`.
     * @param agreement Agreement with parties, data processor, access types, status, dates and `Decision__c`.
     * @param purposes Granted decision details linked to the agreement.
     * @param contacts Contact persons linked to the agreement.
     * @return Document ready to render as HTML.
     * @throws AAREG_LetterLayout.ConfigurationException When the configuration uses an unknown field token.
     * @since 2026-12
     */
    public static P360_HtmlDocument render(
        AAREG_LetterLayout layout,
        Agreement__c agreement,
        List<Application_Decision_Details__c> purposes,
        List<RelatedContact__c> contacts
    ) {
        Date created = agreement.CreatedDate == null ? null : agreement.CreatedDate.date();
        Date letterDate = agreement.lastRevisionDate__c != null ? agreement.lastRevisionDate__c : created;
        layout.variant(
                agreement.lastRevisionDate__c == null
                    ? AAREG_LetterLayout.VARIANT_ORIGINAL
                    : AAREG_LetterLayout.VARIANT_REVISED
            )
            .value('agreement.createdDate', created)
            .value('agreement.lastRevisionDate', agreement.lastRevisionDate__c)
            .value('dataProcessor.name', agreement.DataProcessorName__c)
            .value('dataProcessor.organisationNumber', agreement.DataProcessorOrganizationNumber__c);
        prepare(layout, agreement, letterDate);
        P360_HtmlDocument document = layout.newDocument('agreement.title', TITLE)
            .letterhead(layout.letterhead(letterhead(agreement, letterDate)));
        layout.renderSections(document, SECTIONS, new Sections(layout, agreement, purposes, contacts, null));
        return document;
    }

    private class Sections implements AAREG_LetterLayout.SectionRenderer {
        final AAREG_LetterLayout layout;
        final Agreement__c agreement;
        final List<Application_Decision_Details__c> purposes;
        final List<RelatedContact__c> contacts;
        final Date endDate;

        Sections(
            AAREG_LetterLayout layout,
            Agreement__c agreement,
            List<Application_Decision_Details__c> purposes,
            List<RelatedContact__c> contacts,
            Date endDate
        ) {
            this.layout = layout;
            this.agreement = agreement;
            this.purposes = purposes;
            this.contacts = contacts;
            this.endDate = endDate;
        }

        public void renderSection(String sectionKey, P360_HtmlDocument document) {
            switch on sectionKey {
                when 'agreement.summary' {
                    layout.fact(document, 'agreement.summary.agreement', 'Avtale', agreement.Name);
                    addStatusFact(layout, document, 'agreement.summary.status', agreement.Status__c);
                    layout.fact(
                        document,
                        'agreement.summary.created',
                        'Opprettet',
                        agreement.CreatedDate == null ? null : agreement.CreatedDate.date()
                    );
                    layout.fact(document, 'agreement.summary.revised', 'Sist revidert', agreement.lastRevisionDate__c);
                }
                when 'agreement.party' {
                    layout.heading(document, sectionKey, 'Avtalepart');
                    layout.fact(document, 'agreement.party.name', 'Virksomhet', partyName(agreement));
                    layout.fact(
                        document,
                        'agreement.party.organisationNumber',
                        'Organisasjonsnummer',
                        partyOrganisationNumber(agreement)
                    );
                    layout.fact(
                        document,
                        'agreement.party.dataProcessor',
                        'Databehandler',
                        agreement.DataProcessorName__c
                    );
                    layout.fact(
                        document,
                        'agreement.party.dataProcessorOrganisationNumber',
                        'Databehandlers organisasjonsnummer',
                        agreement.DataProcessorOrganizationNumber__c
                    );
                }
                when 'agreement.access' {
                    layout.heading(document, sectionKey, 'Tilganger');
                    document.bulletList(accessTypes(layout, agreement));
                }
                when 'agreement.purposes' {
                    layout.heading(document, sectionKey, 'Formål som er innvilget');
                    addPurposes(layout, document, purposes);
                }
                when 'agreement.decision' {
                    if (String.isNotBlank(agreement.Decision__c)) {
                        layout.heading(document, sectionKey, 'Vedtak');
                        document.richText(agreement.Decision__c);
                    }
                }
                when 'agreement.contacts' {
                    layout.heading(document, sectionKey, 'Kontaktpersoner');
                    AAREG_ApplicationArchiveDocument.addContacts(layout, document, contacts);
                }
                when 'agreement.archiveNote' {
                    layout.archiveNote(document, sectionKey, GENERATED_NOTE);
                }
                when 'termination.summary' {
                    layout.fact(document, 'termination.summary.agreement', 'Avtale', agreement.Name);
                    addStatusFact(layout, document, 'termination.summary.status', agreement.Status__c);
                    layout.fact(document, 'termination.summary.ended', 'Avsluttet', endDate);
                }
                when 'termination.party' {
                    layout.heading(document, sectionKey, 'Avtalepart');
                    layout.fact(document, 'termination.party.name', 'Virksomhet', partyName(agreement));
                    layout.fact(
                        document,
                        'termination.party.organisationNumber',
                        'Organisasjonsnummer',
                        partyOrganisationNumber(agreement)
                    );
                }
                when 'termination.text' {
                    layout.paragraph(document, sectionKey, 'Avtalen er avsluttet.');
                }
                when 'termination.archiveNote' {
                    layout.archiveNote(document, sectionKey, GENERATED_NOTE);
                }
            }
        }
    }

    private static AAREG_LetterLayout defaultLayout(AAREG_LetterDocuments.Kind letterKind) {
        return new AAREG_LetterLayout(letterKind, AAREG_LetterLayout.CHANNEL_P360);
    }

    private static AAREG_LetterLayout prepare(AAREG_LetterLayout layout, Agreement__c agreement, Date letterDate) {
        return layout.variant(statusVariant(agreement.Status__c))
            .value('agreement.name', agreement.Name)
            .value('application.name', agreement.Application__r?.Name)
            .value('applicant.name', partyName(agreement))
            .value('applicant.organisationNumber', partyOrganisationNumber(agreement))
            .value('caseNumber', agreement.Access_Request__r?.P360_Case_Number__c)
            .value('letter.date', letterDate)
            .value('agreement.status', statusLabel(layout, agreement.Status__c));
    }

    private static void addPurposes(
        AAREG_LetterLayout layout,
        P360_HtmlDocument document,
        List<Application_Decision_Details__c> purposes
    ) {
        if (purposes == null || purposes.isEmpty()) {
            layout.paragraph(document, 'agreement.purposes.none', 'Ingen formål er knyttet til avtalen.');
            return;
        }
        Map<String, String> columns = new Map<String, String>{
            'agreement.purposes.purpose' => 'Formål',
            'agreement.purposes.legalBasis' => 'Hjemmel',
            'agreement.purposes.processingBasis' => 'Behandlingsgrunnlag'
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
        for (Application_Decision_Details__c purpose : purposes) {
            List<Object> row = new List<Object>();
            for (String column : shownColumns) {
                row.add(
                    column == 'agreement.purposes.purpose'
                        ? purpose.Purpose__c
                        : column == 'agreement.purposes.legalBasis'
                              ? purpose.Legal_Basis__c
                              : purpose.Processing_Basis__c
                );
            }
            rows.add(row);
        }
        document.table(headers, rows);
    }

    private static String statusVariant(String status) {
        switch on status {
            when 'Active' {
                return AAREG_LetterLayout.VARIANT_ACTIVE;
            }
            when 'Deactivated' {
                return AAREG_LetterLayout.VARIANT_DEACTIVATED;
            }
            when 'Under review' {
                return AAREG_LetterLayout.VARIANT_UNDER_REVIEW;
            }
            when else {
                return null;
            }
        }
    }

    private static String statusLabel(AAREG_LetterLayout layout, String status) {
        String elementKey = statusElementKey(status);
        if (elementKey == null) {
            return status;
        }
        if (!layout.shows(elementKey)) {
            return null;
        }
        String defaultLabel;
        switch on status {
            when 'Active' {
                defaultLabel = 'Aktiv';
            }
            when 'Deactivated' {
                defaultLabel = 'Deaktivert';
            }
            when 'Under review' {
                defaultLabel = 'Under revisjon';
            }
            when else {
                return status;
            }
        }
        return layout.text(elementKey, defaultLabel);
    }

    private static void addStatusFact(
        AAREG_LetterLayout layout,
        P360_HtmlDocument document,
        String elementKey,
        String status
    ) {
        String statusLabelKey = statusElementKey(status);
        if (statusLabelKey == null || layout.shows(statusLabelKey)) {
            layout.fact(document, elementKey, 'Status', statusLabel(layout, status));
        }
    }

    private static String statusElementKey(String status) {
        switch on status {
            when 'Active' {
                return 'agreement.status.active';
            }
            when 'Deactivated' {
                return 'agreement.status.deactivated';
            }
            when 'Under review' {
                return 'agreement.status.underReview';
            }
            when else {
                return null;
            }
        }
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

    private static List<String> accessTypes(AAREG_LetterLayout layout, Agreement__c agreement) {
        List<String> types = new List<String>();
        Boolean hasGrantedAccess =
            agreement.APIAccess__c == true ||
            agreement.OnlineAccess__c == true ||
            agreement.ExtractionAccess__c == true;
        if (agreement.APIAccess__c == true && layout.shows('agreement.access.api')) {
            types.add(layout.text('agreement.access.api', 'Integrert oppslag (API)'));
        }
        if (agreement.OnlineAccess__c == true && layout.shows('agreement.access.online')) {
            types.add(layout.text('agreement.access.online', 'Web-oppslag'));
        }
        if (agreement.ExtractionAccess__c == true && layout.shows('agreement.access.extraction')) {
            types.add(layout.text('agreement.access.extraction', 'Uttrekk'));
        }
        if (!hasGrantedAccess && layout.shows('agreement.access.none')) {
            types.add(layout.text('agreement.access.none', 'Ingen tilganger er aktive.'));
        }
        return types;
    }
}
