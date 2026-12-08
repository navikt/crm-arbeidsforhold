/**
 * Builds the Aa-registeret letters from their source records. This is the single source for both the HTML archived in
 * P360 and the customer PDF copies rendered by `AAREG_LetterPDF`, so the two always show the same content.
 *
 * Data access: records are read by {@link AAREG_LetterSourceReader} in system mode. Callers must authorise the record
 * id first.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 */
public with sharing class AAREG_LetterDocuments {
    /** Letter kinds. */
    public enum Kind {
        APPLICATION,
        DECISION,
        AGREEMENT,
        AGREEMENT_TERMINATION
    }

    /**
     * A built letter with its source records.
     */
    public class Letter {
        /** Letter kind. */
        public Kind letterKind;
        /** File title, such as `Søknad S-000123`, `Vedtak V-0001`, `Avtale A-0001` or `Avslutning av avtale A-0001`. */
        public String title;
        /** Document date: event date, with historical migration fallbacks and today's fallback for live letters. */
        public Date documentDate;
        /** The rendered letter. */
        public P360_HtmlDocument document;
        /** Source application for application letters. */
        public Application__c application;
        /** Source decision, with `Application__r`, for decision letters. */
        public Application_Decision__c decision;
        /** Source agreement for agreement and termination letters. */
        public Agreement__c agreement;
        /** Title of the P360 case created for the first application; set for application letters. */
        public String caseTitle;
        /** Title of the P360 document; the file title for other kinds than application. */
        public String archiveTitle;
        /** The layout used, with the variants that applied. */
        public AAREG_LetterLayout layout;
    }

    /**
     * Options for building a letter.
     */
    public class Options {
        /** Channel: `AAREG_LetterLayout.CHANNEL_P360` (default) or `AAREG_LetterLayout.CHANNEL_CUSTOMER`. */
        public String channel = AAREG_LetterLayout.CHANNEL_P360;
        /**
         * Extra variants, such as `AAREG_LetterLayout.VARIANT_MIGRATION`. For application letters,
         * `VARIANT_FIRST_SUBMISSION` or `VARIANT_RESUBMISSION` replaces the choice made from archive job count.
         */
        public Set<String> variants = new Set<String>();

        /**
         * Creates options for a channel.
         *
         * @param channel Channel name.
         */
        public Options(String channel) {
            this.channel = channel;
        }

        /**
         * Creates options for the P360 channel.
         */
        public Options() {
            this(AAREG_LetterLayout.CHANNEL_P360);
        }
    }

    /**
     * Creates options for a letter archived in P360. Migrated letters get the MIGRATION variant and a default
     * archive-only note dated with the fixed migration cutoff.
     *
     * @param isMigration Whether the letter belongs to a P360 migration job.
     * @return Options for the P360 channel.
     * @since 2026-12
     */
    public static Options archiveOptions(Boolean isMigration) {
        Options options = new Options();
        if (isMigration == true) {
            options.variants.add(AAREG_LetterLayout.VARIANT_MIGRATION);
        }
        return options;
    }

    /**
     * Parses a letter kind, ignoring case.
     *
     * @param value Kind name, such as `decision`.
     * @return The kind, or `null` when the value is blank or unknown.
     */
    public static Kind kindOf(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        for (Kind candidate : Kind.values()) {
            if (candidate.name().equalsIgnoreCase(value.trim())) {
                return candidate;
            }
        }
        return null;
    }

    /**
     * Builds a letter.
     *
     * @param letterKind Letter kind.
     * @param recordId Application__c id for application letters, Application_Decision__c id for decision letters and
     *        Agreement__c id for agreement and termination letters.
     * @return The letter, or `null` when the kind or id is missing, or the id does not identify a record of the kind's
     *         object.
     */
    public static Letter build(Kind letterKind, Id recordId) {
        return build(letterKind, recordId, new Options());
    }

    /**
     * Builds a letter for a channel, with extra variants. The layout reads `AAREG_Letter_Element__mdt`.
     *
     * @param letterKind Letter kind.
     * @param recordId Record id, as for {@link #build(Kind, Id)}.
     * @param options Channel and extra variants; `null` means the P360 channel.
     * @return The letter, or `null` as for {@link #build(Kind, Id)}.
     * @throws AAREG_LetterLayout.ConfigurationException When the channel, variant or active configuration is invalid.
     * @throws P360_ContractException When a migration letter is requested without a configured cutoff date.
     * @since 2026-12
     */
    public static Letter build(Kind letterKind, Id recordId, Options options) {
        if (letterKind == null || recordId == null) {
            return null;
        }
        Options chosen = options == null ? new Options() : options;
        AAREG_LetterLayout layout = new AAREG_LetterLayout(letterKind, chosen.channel);
        for (String variant : chosen.variants) {
            layout.variant(variant);
        }
        AAREG_LetterSourceReader reader = new AAREG_LetterSourceReader();
        Letter letter;
        switch on letterKind {
            when APPLICATION {
                if (recordId.getSObjectType() != Application__c.SObjectType) {
                    return null;
                }
                letter = application(reader, recordId, layout);
            }
            when DECISION {
                if (recordId.getSObjectType() != Application_Decision__c.SObjectType) {
                    return null;
                }
                letter = decision(reader, recordId, layout);
            }
            when else {
                if (recordId.getSObjectType() != Agreement__c.SObjectType) {
                    return null;
                }
                letter = agreement(reader, recordId, letterKind, layout);
            }
        }
        if (letter != null && layout.hasVariant(AAREG_LetterLayout.VARIANT_MIGRATION)) {
            letter.document.archiveNote(
                'Migrert frå Salesforce ' + P360_HtmlDocument.formatValue(migrationCutoffDate())
            );
        }
        return letter;
    }

    private static Letter application(AAREG_LetterSourceReader reader, Id applicationId, AAREG_LetterLayout layout) {
        List<Application__c> applications = reader.application(applicationId);
        if (applications.isEmpty()) {
            return null;
        }
        Letter letter = new Letter();
        letter.letterKind = Kind.APPLICATION;
        letter.application = applications[0];
        if (
            !layout.hasVariant(AAREG_LetterLayout.VARIANT_FIRST_SUBMISSION) &&
            !layout.hasVariant(AAREG_LetterLayout.VARIANT_RESUBMISSION)
        ) {
            layout.variant(
                reader.applicationSubmissionCount(applicationId) > 1
                    ? AAREG_LetterLayout.VARIANT_RESUBMISSION
                    : AAREG_LetterLayout.VARIANT_FIRST_SUBMISSION
            );
        }
        letter.layout = layout;
        letter.title = AAREG_ApplicationArchiveDocument.fileTitle(layout, letter.application);
        letter.caseTitle = AAREG_ApplicationArchiveDocument.caseTitle(layout, letter.application);
        letter.archiveTitle = AAREG_ApplicationArchiveDocument.archiveTitle(layout, letter.application);
        letter.documentDate = letter.application.ApplicationSubmittedDate__c == null
            ? System.today()
            : letter.application.ApplicationSubmittedDate__c;
        letter.document = AAREG_ApplicationArchiveDocument.render(
            layout,
            letter.application,
            reader.applicationBases(applicationId),
            reader.applicationContacts(applicationId)
        );
        return letter;
    }

    private static Letter decision(AAREG_LetterSourceReader reader, Id decisionId, AAREG_LetterLayout layout) {
        List<Application_Decision__c> decisions = reader.decision(decisionId);
        if (decisions.isEmpty() || decisions[0].Application__r == null) {
            return null;
        }
        Letter letter = new Letter();
        letter.letterKind = Kind.DECISION;
        letter.decision = decisions[0];
        letter.layout = layout;
        if (letter.decision.Decision_date__c != null) {
            letter.documentDate = letter.decision.Decision_date__c;
        } else if (layout.hasVariant(AAREG_LetterLayout.VARIANT_MIGRATION)) {
            letter.documentDate = letter.decision.CreatedDate.date();
        } else {
            letter.documentDate = System.today();
        }
        letter.document = AAREG_DecisionArchiveDocument.render(
            layout,
            letter.decision.Application__r,
            letter.decision,
            reader.decisionDetails(decisionId)
        );
        letter.title = AAREG_DecisionArchiveDocument.fileTitle(layout, letter.decision);
        letter.archiveTitle = letter.title;
        return letter;
    }

    private static Letter agreement(
        AAREG_LetterSourceReader reader,
        Id agreementId,
        Kind letterKind,
        AAREG_LetterLayout layout
    ) {
        List<Agreement__c> agreements = reader.agreement(agreementId);
        if (agreements.isEmpty()) {
            return null;
        }
        Letter letter = new Letter();
        letter.letterKind = letterKind;
        letter.agreement = agreements[0];
        letter.layout = layout;
        if (letterKind == Kind.AGREEMENT_TERMINATION) {
            if (letter.agreement.AA_ConfirmedAgreementCancellationDate__c != null) {
                letter.documentDate = letter.agreement.AA_ConfirmedAgreementCancellationDate__c;
            } else if (layout.hasVariant(AAREG_LetterLayout.VARIANT_MIGRATION)) {
                letter.documentDate = letter.agreement.LastModifiedDate.date();
            } else {
                letter.documentDate = System.today();
            }
            letter.document = AAREG_AgreementArchiveDocument.renderTermination(
                layout,
                letter.agreement,
                letter.documentDate
            );
            letter.title = AAREG_AgreementArchiveDocument.terminationFileTitle(layout, letter.agreement);
        } else {
            letter.documentDate = letter.agreement.lastRevisionDate__c == null
                ? letter.agreement.CreatedDate.date()
                : letter.agreement.lastRevisionDate__c;
            letter.document = AAREG_AgreementArchiveDocument.render(
                layout,
                letter.agreement,
                reader.agreementPurposes(agreementId),
                reader.agreementContacts(agreementId)
            );
            letter.title = AAREG_AgreementArchiveDocument.fileTitle(layout, letter.agreement);
        }
        letter.archiveTitle = letter.title;
        return letter;
    }

    private static Date migrationCutoffDate() {
        P360_Integration_Setting__c settings = P360_Integration_Setting__c.getOrgDefaults();
        if (settings == null || settings.Migration_Cutoff__c == null) {
            throw new P360_ContractException('A P360 migration cutoff date must be configured before archiving.');
        }
        return settings.Migration_Cutoff__c;
    }
}
