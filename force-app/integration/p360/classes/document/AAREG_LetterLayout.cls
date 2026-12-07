/**
 * Applies the letter configuration in `AAREG_Letter_Element__mdt` to the Aa-registeret letters. The letter classes
 * define the default texts, elements and section order in Apex, so a letter without configuration records is
 * unchanged. A record can, for one letter kind, channel and set of variants:
 *
 * - `Override`: change the text of an element, hide or show it, or move a section (`Sort_Order__c`);
 * - `Heading`, `Subheading`, `Paragraph`, `Note`, `ArchiveNote` or `Fact`: add an element at a section position.
 *
 * Texts are plain text and are escaped by {@link P360_HtmlDocument}. Field values are inserted with `{token}`
 * placeholders; only the tokens in {@link #TOKENS} can be used, so configuration cannot reach other record fields.
 * Unknown tokens, element keys, kinds, channels, actions and variants are reported by the validation methods.
 * Invalid active configuration stops rendering with {@link ConfigurationException}, so a misconfigured letter is
 * never sent.
 *
 * When several `Override` records match an element, the most specific wins: letter kind, channel and each required
 * variant count one point. Ties are resolved by the lowest `DeveloperName`.
 *
 * Sharing: `with sharing`; the class reads only custom metadata and performs no DML or callouts.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 * @see AAREG_LetterDocuments
 */
public with sharing class AAREG_LetterLayout {
    /** Channel of the document archived in P360. */
    public static final String CHANNEL_P360 = 'P360';
    /** Channel of the customer copy. */
    public static final String CHANNEL_CUSTOMER = 'CUSTOMER';

    /** Variant: a first application. */
    public static final String VARIANT_NEW = 'NEW';
    /** Variant: a change application. */
    public static final String VARIANT_CHANGE = 'CHANGE';
    /** Variant: the first submission of an application. */
    public static final String VARIANT_FIRST_SUBMISSION = 'FIRST_SUBMISSION';
    /** Variant: an application sent again after a request for more information. */
    public static final String VARIANT_RESUBMISSION = 'RESUBMISSION';
    /** Variant: a decision that grants every purpose. */
    public static final String VARIANT_APPROVED = 'APPROVED';
    /** Variant: a decision that grants some purposes. */
    public static final String VARIANT_PARTIAL = 'PARTIAL';
    /** Variant: a decision that grants no purpose. */
    public static final String VARIANT_REJECTED = 'REJECTED';
    /** Variant: an active agreement. */
    public static final String VARIANT_ACTIVE = 'ACTIVE';
    /** Variant: an agreement under review. */
    public static final String VARIANT_UNDER_REVIEW = 'UNDER_REVIEW';
    /** Variant: a deactivated agreement. */
    public static final String VARIANT_DEACTIVATED = 'DEACTIVATED';
    /** Variant: an agreement that has not been revised. */
    public static final String VARIANT_ORIGINAL = 'ORIGINAL';
    /** Variant: a revised agreement. */
    public static final String VARIANT_REVISED = 'REVISED';
    /** Variant: the termination of an agreement. */
    public static final String VARIANT_TERMINATED = 'TERMINATED';
    /** Variant: a letter produced by the migration of existing records to P360. */
    public static final String VARIANT_MIGRATION = 'MIGRATION';

    private static final String ACTION_OVERRIDE = 'Override';
    private static final Set<String> ADD_ACTIONS = new Set<String>{
        'Heading',
        'Subheading',
        'Paragraph',
        'Note',
        'ArchiveNote',
        'Fact'
    };
    private static final String VISIBILITY_HIDDEN = 'Hidden';
    private static final String VISIBILITY_SHOWN = 'Shown';
    private static final Set<String> VISIBILITIES = new Set<String>{ 'Default', VISIBILITY_HIDDEN, VISIBILITY_SHOWN };
    private static final Set<String> CHANNELS = new Set<String>{ CHANNEL_P360, CHANNEL_CUSTOMER };
    private static final Set<String> VARIANTS = new Set<String>{
        VARIANT_NEW,
        VARIANT_CHANGE,
        VARIANT_FIRST_SUBMISSION,
        VARIANT_RESUBMISSION,
        VARIANT_APPROVED,
        VARIANT_PARTIAL,
        VARIANT_REJECTED,
        VARIANT_ACTIVE,
        VARIANT_UNDER_REVIEW,
        VARIANT_DEACTIVATED,
        VARIANT_ORIGINAL,
        VARIANT_REVISED,
        VARIANT_TERMINATED,
        VARIANT_MIGRATION
    };
    private static final Integer SECTION_STEP = 10;
    private static final Decimal LAST_POSITION = 1000000;
    private static final Pattern PLACEHOLDER = Pattern.compile('\\{([^{}]*)\\}');

    private static final Set<String> COMMON_TOKENS = new Set<String>{ 'today', 'letter.date', 'caseNumber' };
    /** Field tokens that configuration can use, per letter kind. */
    @TestVisible
    private static final Map<String, Set<String>> TOKENS = new Map<String, Set<String>>{
        'APPLICATION' => new Set<String>{
            'application.name',
            'application.submittedDate',
            'application.access',
            'applicant.name',
            'applicant.organisationNumber',
            'applicant.address',
            'contact.name',
            'contact.email',
            'dataProcessor.name',
            'dataProcessor.organisationNumber',
            'purpose.number'
        },
        'DECISION' => new Set<String>{
            'application.name',
            'application.submittedDate',
            'applicant.name',
            'applicant.organisationNumber',
            'decision.name',
            'decision.date',
            'decision.status',
            'casehandler.name'
        },
        'AGREEMENT' => new Set<String>{
            'agreement.name',
            'agreement.status',
            'agreement.createdDate',
            'agreement.lastRevisionDate',
            'application.name',
            'applicant.name',
            'applicant.organisationNumber',
            'dataProcessor.name',
            'dataProcessor.organisationNumber'
        },
        'AGREEMENT_TERMINATION' => new Set<String>{
            'agreement.name',
            'agreement.status',
            'agreement.endDate',
            'application.name',
            'applicant.name',
            'applicant.organisationNumber'
        }
    };

    private static final Set<String> COMMON_KEYS = new Set<String>{
        'letter.missingValue',
        'letterhead.organisationNumber',
        'letterhead.attention',
        'letterhead.dataProcessor',
        'letterhead.dataProcessorOrganisationNumber',
        'letterhead.ourReference',
        'letterhead.yourReference',
        'letterhead.date'
    };
    private static final Set<String> CONTACT_KEYS = new Set<String>{
        'contacts.none',
        'contacts.name',
        'contacts.email',
        'contacts.phone',
        'contacts.role',
        'contacts.role.Submitter',
        'contacts.role.NotificationContact',
        'contacts.notifications',
        'contacts.notifications.agreement',
        'contacts.notifications.change',
        'contacts.notifications.errorMessage',
        'contacts.notifications.security'
    };
    private static final Set<String> AGREEMENT_STATUS_KEYS = new Set<String>{
        'agreement.status.active',
        'agreement.status.deactivated',
        'agreement.status.underReview'
    };
    /** Element keys of the default letter content, per letter kind. */
    @TestVisible
    private static final Map<String, Set<String>> KEYS = new Map<String, Set<String>>{
        'APPLICATION' => new Set<String>{
            'application.title',
            'application.fileTitle',
            'application.caseTitle',
            'application.archiveTitle',
            'application.applicant',
            'application.applicant.name',
            'application.applicant.organisationNumber',
            'application.applicant.address',
            'application.applicant.sector',
            'application.applicant.industry',
            'application.applicant.structure',
            'application.contact',
            'application.contact.name',
            'application.contact.email',
            'application.changes',
            'application.changes.text',
            'application.access',
            'application.access.type',
            'application.purposes',
            'application.purposes.none',
            'application.purposes.subheading',
            'application.purposes.purpose',
            'application.purposes.legalBasis',
            'application.purposes.processingBasis',
            'application.purposes.accessTypes',
            'application.purposes.accessTypes.api',
            'application.purposes.accessTypes.online',
            'application.purposes.accessTypes.extraction',
            'application.contacts',
            'application.dataProcessor',
            'application.dataProcessor.name',
            'application.dataProcessor.organisationNumber',
            'application.declarations',
            'application.declarations.accepted',
            'application.declarations.notAccepted',
            'application.archiveNote'
        },
        'DECISION' => new Set<String>{
            'decision.title',
            'decision.fileTitle',
            'decision.summary',
            'decision.summary.received',
            'decision.summary.decision',
            'decision.summary.intro',
            'decision.reasoning',
            'decision.reasoning.description',
            'decision.details.approvedHeading',
            'decision.details.rejectedHeading',
            'decision.details.approvedPurpose',
            'decision.details.rejectedPurpose',
            'decision.details.processingBasis',
            'decision.details.legalBasis',
            'decision.details.accessTypes',
            'decision.details.accessTypes.api',
            'decision.details.accessTypes.online',
            'decision.details.accessTypes.extraction',
            'decision.details.description',
            'decision.terms',
            'decision.complaint',
            'decision.information',
            'decision.webAccess',
            'decision.signature',
            'decision.electronicApproval'
        },
        'AGREEMENT' => new Set<String>{
            'agreement.title',
            'agreement.fileTitle',
            'agreement.summary',
            'agreement.summary.agreement',
            'agreement.summary.status',
            'agreement.summary.created',
            'agreement.summary.revised',
            'agreement.party',
            'agreement.party.name',
            'agreement.party.organisationNumber',
            'agreement.party.dataProcessor',
            'agreement.party.dataProcessorOrganisationNumber',
            'agreement.access',
            'agreement.access.api',
            'agreement.access.online',
            'agreement.access.extraction',
            'agreement.access.none',
            'agreement.purposes',
            'agreement.purposes.none',
            'agreement.purposes.purpose',
            'agreement.purposes.legalBasis',
            'agreement.purposes.processingBasis',
            'agreement.decision',
            'agreement.contacts',
            'agreement.archiveNote'
        },
        'AGREEMENT_TERMINATION' => new Set<String>{
            'termination.title',
            'termination.fileTitle',
            'termination.summary',
            'termination.summary.agreement',
            'termination.summary.status',
            'termination.summary.ended',
            'termination.party',
            'termination.party.name',
            'termination.party.organisationNumber',
            'termination.text',
            'termination.archiveNote'
        }
    };

    static {
        KEYS.get('APPLICATION').addAll(CONTACT_KEYS);
        KEYS.get('AGREEMENT').addAll(CONTACT_KEYS);
        KEYS.get('AGREEMENT').addAll(AGREEMENT_STATUS_KEYS);
        KEYS.get('AGREEMENT_TERMINATION').addAll(AGREEMENT_STATUS_KEYS);
        for (Set<String> keys : KEYS.values()) {
            keys.addAll(COMMON_KEYS);
        }
        for (Set<String> tokens : TOKENS.values()) {
            tokens.addAll(COMMON_TOKENS);
        }
    }

    /** Test override of the configuration records; `null` reads `AAREG_Letter_Element__mdt`. */
    @TestVisible
    private static List<AAREG_Letter_Element__mdt> configuredElements;
    private static List<AAREG_Letter_Element__mdt> metadataElements;

    /** Thrown when a letter uses an unknown variant or invalid active configuration. */
    public class ConfigurationException extends Exception {
    }

    /** Renders one default section of a letter. */
    public interface SectionRenderer {
        /**
         * Appends a section to the document.
         *
         * @param sectionKey Key of the section, from the list given to {@link #renderSections}.
         * @param document Document to append to.
         */
        void renderSection(String sectionKey, P360_HtmlDocument document);
    }

    /** Letter kind. */
    public final AAREG_LetterDocuments.Kind letterKind;
    /** Channel: {@link #CHANNEL_P360} or {@link #CHANNEL_CUSTOMER}. */
    public final String channel;
    private final String kindName;
    private final Set<String> activeVariants = new Set<String>();
    private final Map<String, Object> values = new Map<String, Object>();
    private final List<AAREG_Letter_Element__mdt> elements = new List<AAREG_Letter_Element__mdt>();

    /**
     * Creates the layout of one letter and loads the active configuration records for its kind and channel.
     *
     * @param letterKind Letter kind.
     * @param channel {@link #CHANNEL_P360} or {@link #CHANNEL_CUSTOMER}.
     * @throws ConfigurationException When the kind is missing or the channel is unknown.
     */
    public AAREG_LetterLayout(AAREG_LetterDocuments.Kind letterKind, String channel) {
        if (letterKind == null || !CHANNELS.contains(channel)) {
            throw new ConfigurationException('Unknown letter kind or channel: ' + letterKind + ' ' + channel);
        }
        this.letterKind = letterKind;
        this.channel = channel;
        this.kindName = letterKind.name();
        for (AAREG_Letter_Element__mdt element : activeElements()) {
            if (matches(element.Letter_Kind__c, kindName) && matches(element.Channel__c, channel)) {
                elements.add(element);
            }
        }
        elements.sort(new ByDeveloperName());
    }

    /**
     * Adds a variant, such as {@link #VARIANT_CHANGE}, that selects configuration records.
     *
     * @param variant Variant name.
     * @return This layout.
     * @throws ConfigurationException When the variant is unknown.
     */
    public AAREG_LetterLayout variant(String variant) {
        if (String.isNotBlank(variant)) {
            String normalized = variant.trim().toUpperCase();
            if (!VARIANTS.contains(normalized)) {
                throw new ConfigurationException('Unknown letter variant: ' + variant);
            }
            activeVariants.add(normalized);
        }
        return this;
    }

    /**
     * Tells whether a variant applies to this letter.
     *
     * @param variant Variant name.
     * @return True when the variant has been added.
     */
    public Boolean hasVariant(String variant) {
        return variant != null && activeVariants.contains(variant.toUpperCase());
    }

    /**
     * Sets the value of a field token used by `{token}` placeholders and added facts.
     *
     * @param token Token, such as `application.name`.
     * @param value Value; dates are shown as `dd.MM.yyyy`.
     * @return This layout.
     * @throws ConfigurationException When the token is not allowed for the letter kind.
     */
    public AAREG_LetterLayout value(String token, Object value) {
        requireToken(token);
        values.put(token, value);
        return this;
    }

    /**
     * Tells whether a default element or section is shown.
     *
     * @param key Element key.
     * @return False when a matching record hides the element.
     */
    public Boolean shows(String key) {
        return shows(key, true);
    }

    /**
     * Tells whether a default element or section is shown, for elements that the default layout leaves out in some
     * variants.
     *
     * @param key Element key.
     * @param shownByDefault Whether the default layout shows the element in this letter.
     * @return The visibility of the most specific matching record, or `shownByDefault`.
     */
    public Boolean shows(String key, Boolean shownByDefault) {
        AAREG_Letter_Element__mdt element = overrideFor(key);
        if (element?.Visibility__c == VISIBILITY_HIDDEN) {
            return false;
        }
        return shownByDefault || element?.Visibility__c == VISIBILITY_SHOWN;
    }

    /**
     * Returns the configured or default text of an element, with `{token}` placeholders replaced.
     *
     * @param key Element key.
     * @param defaultText Default text, which may contain placeholders.
     * @return Plain text.
     * @throws ConfigurationException When the text uses an unknown token.
     */
    public String text(String key, String defaultText) {
        AAREG_Letter_Element__mdt element = overrideFor(key);
        return resolve(String.isNotBlank(element?.Text__c) ? element.Text__c : defaultText);
    }

    /**
     * Creates a document with the configured title and missing-value text.
     *
     * @param titleKey Key of the title.
     * @param defaultTitle Default title.
     * @return New document.
     */
    public P360_HtmlDocument newDocument(String titleKey, String defaultTitle) {
        P360_HtmlDocument document = new P360_HtmlDocument(text(titleKey, defaultTitle))
            .withMissingValue(text('letter.missingValue', P360_HtmlDocument.MISSING_VALUE));
        if (!shows(titleKey)) {
            document.withoutTitleHeading();
        }
        return document;
    }

    /**
     * Applies the configured letterhead labels and leaves out hidden letterhead lines.
     *
     * @param head Letterhead with values.
     * @return The same letterhead.
     */
    public P360_HtmlDocument.Letterhead letterhead(P360_HtmlDocument.Letterhead head) {
        head.organisationNumberLabel = text('letterhead.organisationNumber', head.organisationNumberLabel);
        head.attentionLabel = text('letterhead.attention', head.attentionLabel);
        head.dataProcessorLabel = text('letterhead.dataProcessor', head.dataProcessorLabel);
        head.dataProcessorOrganisationNumberLabel = text(
            'letterhead.dataProcessorOrganisationNumber',
            head.dataProcessorOrganisationNumberLabel
        );
        head.ourReferenceLabel = text('letterhead.ourReference', head.ourReferenceLabel);
        head.yourReferenceLabel = text('letterhead.yourReference', head.yourReferenceLabel);
        head.dateLabel = text('letterhead.date', head.dateLabel);
        if (!shows('letterhead.organisationNumber')) {
            head.organisationNumber = null;
        }
        if (!shows('letterhead.attention')) {
            head.attention = null;
        }
        if (!shows('letterhead.dataProcessor')) {
            head.dataProcessorName = null;
        }
        if (!shows('letterhead.dataProcessorOrganisationNumber')) {
            head.dataProcessorOrganisationNumber = null;
        }
        if (!shows('letterhead.ourReference')) {
            head.ourReference = null;
        }
        if (!shows('letterhead.yourReference')) {
            head.yourReference = null;
        }
        if (!shows('letterhead.date')) {
            head.letterDate = null;
        }
        return head;
    }

    /**
     * Adds a configurable section heading.
     *
     * @param document Document to append to.
     * @param key Element key.
     * @param defaultText Default heading.
     */
    public void heading(P360_HtmlDocument document, String key, String defaultText) {
        if (shows(key)) {
            document.heading(text(key, defaultText));
        }
    }

    /**
     * Adds a configurable subsection heading.
     *
     * @param document Document to append to.
     * @param key Element key.
     * @param defaultText Default heading.
     */
    public void subheading(P360_HtmlDocument document, String key, String defaultText) {
        if (shows(key)) {
            document.subheading(text(key, defaultText));
        }
    }

    /**
     * Adds a configurable paragraph.
     *
     * @param document Document to append to.
     * @param key Element key.
     * @param defaultText Default text.
     */
    public void paragraph(P360_HtmlDocument document, String key, String defaultText) {
        if (shows(key)) {
            document.paragraph(text(key, defaultText));
        }
    }

    /**
     * Adds a configurable small-print note.
     *
     * @param document Document to append to.
     * @param key Element key.
     * @param defaultText Default text.
     */
    public void note(P360_HtmlDocument document, String key, String defaultText) {
        if (shows(key)) {
            document.note(text(key, defaultText));
        }
    }

    /**
     * Adds a configurable note that only belongs in the archived document.
     *
     * @param document Document to append to.
     * @param key Element key.
     * @param defaultText Default text.
     */
    public void archiveNote(P360_HtmlDocument document, String key, String defaultText) {
        if (shows(key)) {
            document.archiveNote(text(key, defaultText));
        }
    }

    /**
     * Adds a labelled value with a configurable label.
     *
     * @param document Document to append to.
     * @param key Element key.
     * @param defaultLabel Default label.
     * @param value Value.
     */
    public void fact(P360_HtmlDocument document, String key, String defaultLabel, Object value) {
        if (shows(key)) {
            document.fact(text(key, defaultLabel), value);
        }
    }

    /**
     * Adds sanitized rich text from a record unless the element is hidden. The text itself is not configurable.
     *
     * @param document Document to append to.
     * @param key Element key.
     * @param html Rich text.
     */
    public void richText(P360_HtmlDocument document, String key, String html) {
        if (shows(key)) {
            document.richText(html);
        }
    }

    /**
     * Renders the sections of a letter in configured order, with added elements placed among them. Section `n`
     * (from 0) has the default position `(n + 1) * 10`; an added element without a position comes last.
     *
     * @param document Document to append to.
     * @param sectionKeys Default section keys in default order.
     * @param renderer Renderer of the default sections.
     * @throws ConfigurationException When an active configuration record is invalid.
     */
    public void renderSections(P360_HtmlDocument document, List<String> sectionKeys, SectionRenderer renderer) {
        validateConfiguration();
        List<Placement> placements = new List<Placement>();
        for (Integer index = 0; index < sectionKeys.size(); index++) {
            String key = sectionKeys[index];
            requireKey(key);
            if (shows(key)) {
                Decimal position = overrideFor(key)?.Sort_Order__c;
                placements.add(
                    new Placement(position == null ? (index + 1) * SECTION_STEP : position, index, key, null)
                );
            }
        }
        for (Integer index = 0; index < elements.size(); index++) {
            AAREG_Letter_Element__mdt element = elements[index];
            if (ADD_ACTIONS.contains(element.Action__c) && appliesToVariants(element)) {
                if (element.Visibility__c != VISIBILITY_HIDDEN) {
                    Decimal position = element.Sort_Order__c == null ? LAST_POSITION : element.Sort_Order__c;
                    placements.add(new Placement(position, sectionKeys.size() + index, null, element));
                }
            }
        }
        placements.sort();
        for (Placement placement : placements) {
            if (placement.sectionKey != null) {
                renderer.renderSection(placement.sectionKey, document);
            } else {
                addElement(document, placement.element);
            }
        }
    }

    /**
     * Replaces `{token}` placeholders with field values. Missing values are left empty.
     *
     * @param text Text with placeholders.
     * @return Text with values.
     * @throws ConfigurationException When a placeholder names a token that is not allowed for the letter kind.
     */
    public String resolve(String text) {
        if (String.isBlank(text)) {
            return text;
        }
        Matcher placeholder = PLACEHOLDER.matcher(text);
        List<String> parts = new List<String>();
        Integer lastEnd = 0;
        while (placeholder.find()) {
            String token = placeholder.group(1).trim();
            requireToken(token);
            parts.add(text.substring(lastEnd, placeholder.start()));
            parts.add(display(tokenValue(token)));
            lastEnd = placeholder.end();
        }
        parts.add(text.substring(lastEnd));
        return String.join(parts, '');
    }

    /**
     * Checks configuration records and returns one message per problem: unknown letter kind, channel, action,
     * visibility, variant, element key or field token, an override without an element key and a fact without a
     * field token. Inactive records are skipped.
     *
     * @param elementsToCheck Configuration records.
     * @return Problems, empty when every active record is valid.
     */
    public static List<String> validate(List<AAREG_Letter_Element__mdt> elementsToCheck) {
        List<String> errors = new List<String>();
        for (
            AAREG_Letter_Element__mdt element : elementsToCheck == null
                ? new List<AAREG_Letter_Element__mdt>()
                : elementsToCheck
        ) {
            if (element.Is_Active__c != true) {
                continue;
            }
            String prefix = element.DeveloperName + ': ';
            Set<String> kinds = kindsOf(element.Letter_Kind__c);
            if (kinds.isEmpty()) {
                errors.add(prefix + 'Unknown letter kind ' + element.Letter_Kind__c);
                continue;
            }
            if (String.isNotBlank(element.Channel__c) && !CHANNELS.contains(element.Channel__c.trim().toUpperCase())) {
                errors.add(prefix + 'Unknown channel ' + element.Channel__c);
            }
            if (String.isNotBlank(element.Visibility__c) && !VISIBILITIES.contains(element.Visibility__c)) {
                errors.add(prefix + 'Unknown visibility ' + element.Visibility__c);
            }
            for (String variant : split(element.Variants__c)) {
                if (!VARIANTS.contains(variant)) {
                    errors.add(prefix + 'Unknown variant ' + variant);
                }
            }
            for (String variant : split(element.Excluded_Variants__c)) {
                if (!VARIANTS.contains(variant)) {
                    errors.add(prefix + 'Unknown variant ' + variant);
                }
            }
            String action = String.isBlank(element.Action__c) ? ACTION_OVERRIDE : element.Action__c;
            if (action == ACTION_OVERRIDE) {
                if (String.isBlank(element.Element_Key__c)) {
                    errors.add(prefix + 'Override needs an element key');
                } else if (!allContain(KEYS, kinds, element.Element_Key__c)) {
                    errors.add(prefix + 'Unknown element key ' + element.Element_Key__c);
                }
            } else if (!ADD_ACTIONS.contains(action)) {
                errors.add(prefix + 'Unknown action ' + action);
            } else if (action == 'Fact') {
                if (String.isBlank(element.Field_Token__c)) {
                    errors.add(prefix + 'Fact needs a field token');
                } else if (!allContain(TOKENS, kinds, element.Field_Token__c.trim())) {
                    errors.add(prefix + 'Unknown field token ' + element.Field_Token__c);
                }
            }
            Matcher placeholder = PLACEHOLDER.matcher(element.Text__c == null ? '' : element.Text__c);
            while (placeholder.find()) {
                String token = placeholder.group(1).trim();
                if (!allContain(TOKENS, kinds, token)) {
                    errors.add(prefix + 'Unknown field token ' + token);
                }
            }
        }
        return errors;
    }

    /**
     * Validates every active letter element in the org using complete Custom Metadata field values.
     *
     * @return Problems, empty when every active record is valid.
     * @example {@code System.debug(AAREG_LetterLayout.validateActiveConfiguration());}
     */
    public static List<String> validateActiveConfiguration() {
        return validate(queryActiveElements());
    }

    private void validateConfiguration() {
        List<String> errors = validate(activeElements());
        if (!errors.isEmpty()) {
            throw new ConfigurationException('Invalid letter configuration: ' + String.join(errors, '; '));
        }
    }

    private void addElement(P360_HtmlDocument document, AAREG_Letter_Element__mdt element) {
        String content = resolve(element.Text__c == null ? '' : element.Text__c);
        switch on element.Action__c {
            when 'Heading' {
                document.heading(content);
            }
            when 'Subheading' {
                document.subheading(content);
            }
            when 'Paragraph' {
                document.paragraph(content);
            }
            when 'Note' {
                document.note(content);
            }
            when 'ArchiveNote' {
                document.archiveNote(content);
            }
            when 'Fact' {
                String token = element.Field_Token__c == null ? null : element.Field_Token__c.trim();
                requireToken(token);
                document.fact(content, tokenValue(token));
            }
        }
    }

    private Object tokenValue(String token) {
        if (token == 'today') {
            return System.today();
        }
        return values.get(token);
    }

    private AAREG_Letter_Element__mdt overrideFor(String key) {
        requireKey(key);
        AAREG_Letter_Element__mdt best;
        Integer bestScore = -1;
        for (AAREG_Letter_Element__mdt element : elements) {
            Boolean isOverride = String.isBlank(element.Action__c) || element.Action__c == ACTION_OVERRIDE;
            if (isOverride && element.Element_Key__c == key && appliesToVariants(element)) {
                Integer score = specificity(element);
                if (score > bestScore) {
                    best = element;
                    bestScore = score;
                }
            }
        }
        return best;
    }

    private Boolean appliesToVariants(AAREG_Letter_Element__mdt element) {
        for (String variant : split(element.Variants__c)) {
            if (!activeVariants.contains(variant)) {
                return false;
            }
        }
        for (String variant : split(element.Excluded_Variants__c)) {
            if (activeVariants.contains(variant)) {
                return false;
            }
        }
        return true;
    }

    private static Integer specificity(AAREG_Letter_Element__mdt element) {
        return (String.isBlank(element.Letter_Kind__c) ? 0 : 1) +
            (String.isBlank(element.Channel__c) ? 0 : 1) +
            split(element.Variants__c).size();
    }

    private void requireToken(String token) {
        if (String.isBlank(token) || !TOKENS.get(kindName).contains(token)) {
            throw new ConfigurationException('Unknown letter field token for ' + kindName + ': ' + token);
        }
    }

    private void requireKey(String key) {
        if (!KEYS.get(kindName).contains(key)) {
            throw new ConfigurationException('Unknown letter element key for ' + kindName + ': ' + key);
        }
    }

    private static String display(Object value) {
        if (value == null || (value instanceof String && String.isBlank((String) value))) {
            return '';
        }
        return P360_HtmlDocument.formatValue(value);
    }

    private static List<AAREG_Letter_Element__mdt> activeElements() {
        List<AAREG_Letter_Element__mdt> source = configuredElements != null
            ? configuredElements
            : queryActiveElements();
        List<AAREG_Letter_Element__mdt> active = new List<AAREG_Letter_Element__mdt>();
        for (AAREG_Letter_Element__mdt element : source) {
            if (element.Is_Active__c == true) {
                active.add(element);
            }
        }
        return active;
    }

    private static List<AAREG_Letter_Element__mdt> queryActiveElements() {
        if (metadataElements == null) {
            metadataElements = [
                SELECT
                    DeveloperName,
                    Letter_Kind__c,
                    Channel__c,
                    Element_Key__c,
                    Action__c,
                    Is_Active__c,
                    Text__c,
                    Visibility__c,
                    Variants__c,
                    Excluded_Variants__c,
                    Sort_Order__c,
                    Field_Token__c
                FROM AAREG_Letter_Element__mdt
                WHERE Is_Active__c = TRUE
            ];
        }
        return metadataElements;
    }

    private static Boolean matches(String configured, String actual) {
        return String.isBlank(configured) || configured.trim().equalsIgnoreCase(actual);
    }

    private static Set<String> kindsOf(String configured) {
        if (String.isBlank(configured)) {
            return KEYS.keySet();
        }
        String kind = configured.trim().toUpperCase();
        return KEYS.containsKey(kind) ? new Set<String>{ kind } : new Set<String>();
    }

    private static Boolean allContain(Map<String, Set<String>> catalog, Set<String> kinds, String value) {
        for (String kind : kinds) {
            if (!catalog.get(kind).contains(value)) {
                return false;
            }
        }
        return true;
    }

    private static List<String> split(String value) {
        List<String> parts = new List<String>();
        for (String part : String.isBlank(value) ? new List<String>() : value.split(',')) {
            if (String.isNotBlank(part)) {
                parts.add(part.trim().toUpperCase());
            }
        }
        return parts;
    }

    private class Placement implements Comparable {
        final Decimal position;
        final Integer sequence;
        final String sectionKey;
        final AAREG_Letter_Element__mdt element;

        Placement(Decimal position, Integer sequence, String sectionKey, AAREG_Letter_Element__mdt element) {
            this.position = position;
            this.sequence = sequence;
            this.sectionKey = sectionKey;
            this.element = element;
        }

        public Integer compareTo(Object other) {
            Placement that = (Placement) other;
            if (position != that.position) {
                return position < that.position ? -1 : 1;
            }
            return sequence - that.sequence;
        }
    }

    private class ByDeveloperName implements System.Comparator<AAREG_Letter_Element__mdt> {
        public Integer compare(AAREG_Letter_Element__mdt first, AAREG_Letter_Element__mdt second) {
            return (first.DeveloperName == null ? '' : first.DeveloperName)
                .compareTo(second.DeveloperName == null ? '' : second.DeveloperName);
        }
    }
}
