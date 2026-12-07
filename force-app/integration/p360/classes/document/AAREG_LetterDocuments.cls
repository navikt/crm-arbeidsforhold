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
        /** Document date: submission, decision, agreement or cancellation date, or today when unknown. */
        public Date documentDate;
        /** The rendered letter. */
        public P360_HtmlDocument document;
        /** Source application for application letters. */
        public Application__c application;
        /** Source decision, with `Application__r`, for decision letters. */
        public Application_Decision__c decision;
        /** Source agreement for agreement and termination letters. */
        public Agreement__c agreement;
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
        if (letterKind == null || recordId == null) {
            return null;
        }
        AAREG_LetterSourceReader reader = new AAREG_LetterSourceReader();
        switch on letterKind {
            when APPLICATION {
                return recordId.getSObjectType() == Application__c.SObjectType ? application(reader, recordId) : null;
            }
            when DECISION {
                return recordId.getSObjectType() == Application_Decision__c.SObjectType
                    ? decision(reader, recordId)
                    : null;
            }
            when else {
                return recordId.getSObjectType() == Agreement__c.SObjectType
                    ? agreement(reader, recordId, letterKind)
                    : null;
            }
        }
    }

    private static Letter application(AAREG_LetterSourceReader reader, Id applicationId) {
        List<Application__c> applications = reader.application(applicationId);
        if (applications.isEmpty()) {
            return null;
        }
        Letter letter = new Letter();
        letter.letterKind = Kind.APPLICATION;
        letter.application = applications[0];
        letter.title = AAREG_ApplicationArchiveDocument.fileTitle(letter.application);
        letter.documentDate = letter.application.ApplicationSubmittedDate__c == null
            ? System.today()
            : letter.application.ApplicationSubmittedDate__c;
        letter.document = AAREG_ApplicationArchiveDocument.render(
            letter.application,
            reader.applicationBases(applicationId),
            reader.applicationContacts(applicationId)
        );
        return letter;
    }

    private static Letter decision(AAREG_LetterSourceReader reader, Id decisionId) {
        List<Application_Decision__c> decisions = reader.decision(decisionId);
        if (decisions.isEmpty() || decisions[0].Application__r == null) {
            return null;
        }
        Letter letter = new Letter();
        letter.letterKind = Kind.DECISION;
        letter.decision = decisions[0];
        letter.title = AAREG_DecisionArchiveDocument.fileTitle(letter.decision);
        letter.documentDate = letter.decision.Decision_date__c == null
            ? System.today()
            : letter.decision.Decision_date__c;
        letter.document = AAREG_DecisionArchiveDocument.render(
            letter.decision.Application__r,
            letter.decision,
            reader.decisionDetails(decisionId)
        );
        return letter;
    }

    private static Letter agreement(AAREG_LetterSourceReader reader, Id agreementId, Kind letterKind) {
        List<Agreement__c> agreements = reader.agreement(agreementId);
        if (agreements.isEmpty()) {
            return null;
        }
        Letter letter = new Letter();
        letter.letterKind = letterKind;
        letter.agreement = agreements[0];
        if (letterKind == Kind.AGREEMENT_TERMINATION) {
            letter.documentDate = letter.agreement.AA_ConfirmedAgreementCancellationDate__c == null
                ? System.today()
                : letter.agreement.AA_ConfirmedAgreementCancellationDate__c;
            letter.title = AAREG_AgreementArchiveDocument.terminationFileTitle(letter.agreement);
            letter.document = AAREG_AgreementArchiveDocument.renderTermination(letter.agreement, letter.documentDate);
        } else {
            letter.documentDate = letter.agreement.lastRevisionDate__c == null
                ? letter.agreement.CreatedDate.date()
                : letter.agreement.lastRevisionDate__c;
            letter.title = AAREG_AgreementArchiveDocument.fileTitle(letter.agreement);
            letter.document = AAREG_AgreementArchiveDocument.render(
                letter.agreement,
                reader.agreementPurposes(agreementId),
                reader.agreementContacts(agreementId)
            );
        }
        return letter;
    }
}
