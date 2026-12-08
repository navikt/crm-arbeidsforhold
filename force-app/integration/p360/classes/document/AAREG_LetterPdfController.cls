/**
 * Controller for `AAREG_LetterPDF`, which renders an Aa-registeret letter as the customer PDF copy.
 * The page takes the parameters `type` (`application`, `decision`, `agreement` or `agreement_termination`) and `id`.
 * The letter is the same document that is archived in P360, built by {@link AAREG_LetterDocuments}.
 *
 * Security: the letter source is read in system mode, so the controller first requires the running user to have
 * read access to the requested record. Decisions must be completed unless an internal user can edit the record
 * and its process status; termination letters require a deactivated agreement. Unavailable letters show no record data.
 *
 * @author Kenneth Sørensen
 * @since 2026-12
 * @group P360 Document
 */
public with sharing class AAREG_LetterPdfController {
    /** Message shown when the letter cannot be shown. */
    public static final String UNAVAILABLE_MESSAGE = 'Dokumentet er ikke tilgjengelig.';
    /** Placeholder content returned by {@link #renderPdf} in tests. */
    @TestVisible
    private static final String TEST_PDF_CONTENT = 'TEST PDF';

    /** The letter as an HTML document, or a neutral message when the letter is unavailable. */
    public String html { get; private set; }

    /**
     * Builds the letter from the current page parameters.
     */
    public AAREG_LetterPdfController() {
        Map<String, String> parameters = ApexPages.currentPage().getParameters();
        html = render(
            AAREG_LetterDocuments.kindOf(parameters.get('type')),
            toId(parameters.get('id')),
            toId(parameters.get('snapshotId'))
        );
    }

    /**
     * Returns the URL of the letter page for a record.
     *
     * @param letterKind Letter kind.
     * @param recordId Record the letter is built from.
     * @return Page reference with the `type` and `id` parameters.
     */
    public static PageReference page(AAREG_LetterDocuments.Kind letterKind, Id recordId) {
        return page(letterKind, recordId, null);
    }

    /**
     * Returns the URL of the letter page for a specific application submission snapshot.
     *
     * @param letterKind Letter kind.
     * @param recordId Application record.
     * @param snapshotId Immutable application snapshot record id.
     * @return Page reference with the `type`, `id` and `snapshotId` parameters.
     */
    public static PageReference page(AAREG_LetterDocuments.Kind letterKind, Id recordId, Id snapshotId) {
        PageReference letterPage = Page.AAREG_LetterPDF;
        letterPage.getParameters().put('type', letterKind.name().toLowerCase());
        letterPage.getParameters().put('id', recordId);
        if (snapshotId != null) {
            letterPage.getParameters().put('snapshotId', snapshotId);
        }
        return letterPage;
    }

    /**
     * Renders a letter as PDF through `AAREG_LetterPDF`, as the running user. The rendering cannot run in a trigger;
     * in tests, where Visualforce cannot render, a fixed placeholder is returned instead.
     *
     * @param letterKind Letter kind.
     * @param recordId Record the letter is built from.
     * @return The PDF content.
     */
    public static Blob renderPdf(AAREG_LetterDocuments.Kind letterKind, Id recordId) {
        return renderPdf(letterKind, recordId, null);
    }

    /**
     * Renders the immutable submission snapshot as PDF.
     *
     * @param letterKind Letter kind.
     * @param recordId Application record.
     * @param snapshotId Immutable application snapshot record id.
     * @return The PDF content.
     */
    public static Blob renderPdf(AAREG_LetterDocuments.Kind letterKind, Id recordId, Id snapshotId) {
        return System.Test.isRunningTest()
            ? Blob.valueOf(TEST_PDF_CONTENT)
            : page(letterKind, recordId, snapshotId).getContentAsPDF();
    }

    private static String render(AAREG_LetterDocuments.Kind letterKind, Id recordId) {
        return render(letterKind, recordId, null);
    }

    private static String render(AAREG_LetterDocuments.Kind letterKind, Id recordId, Id snapshotId) {
        if (letterKind == null || recordId == null || !AAREG_CustomerLetterCopyGate.isEnabled()) {
            return unavailable();
        }
        UserRecordAccess access = recordAccess(recordId);
        if (access == null || !access.HasReadAccess) {
            return unavailable();
        }
        if (letterKind == AAREG_LetterDocuments.Kind.APPLICATION && snapshotId != null) {
            try {
                return AAREG_SubmissionSnapshotService.read(recordId, snapshotId).customerHtml;
            } catch (P360_ContractException unavailableSnapshot) {
                return unavailable();
            }
        }
        AAREG_LetterDocuments.Letter letter = AAREG_LetterDocuments.build(
            letterKind,
            recordId,
            new AAREG_LetterDocuments.Options(AAREG_LetterLayout.CHANNEL_CUSTOMER)
        );
        if (letter == null) {
            return unavailable();
        }
        if (
            letterKind == AAREG_LetterDocuments.Kind.DECISION &&
            letter.decision.Process_status__c != 'Completed' &&
            !canPrepareDecision(access)
        ) {
            return unavailable();
        }
        if (
            letterKind == AAREG_LetterDocuments.Kind.AGREEMENT_TERMINATION &&
            letter.agreement.Status__c != 'Deactivated'
        ) {
            return unavailable();
        }
        return letter.document.linkLogo(PageReference.forResource(P360_HtmlDocument.LOGO_RESOURCE).getUrl())
            .withoutArchiveNotes()
            .render();
    }

    private static Boolean canPrepareDecision(UserRecordAccess access) {
        return UserInfo.getUserType() == 'Standard' &&
            access.HasEditAccess &&
            Application_Decision__c.SObjectType.getDescribe().isUpdateable() &&
            Application_Decision__c.Process_status__c.getDescribe().isUpdateable();
    }

    /**
     * Tells whether the running user may see the letter of a record, which is required before the letter is rendered.
     *
     * @param recordId Record the letter is built from.
     * @return True when the running user has read access to the record.
     */
    public static Boolean canRead(Id recordId) {
        return recordAccess(recordId)?.HasReadAccess == true;
    }

    private static UserRecordAccess recordAccess(Id recordId) {
        if (recordId == null) {
            return null;
        }
        List<UserRecordAccess> access = [
            SELECT RecordId, HasReadAccess, HasEditAccess
            FROM UserRecordAccess
            WHERE UserId = :UserInfo.getUserId() AND RecordId = :recordId
            LIMIT 1
        ];
        return access.isEmpty() ? null : access[0];
    }

    private static Id toId(String value) {
        try {
            return String.isBlank(value) ? null : Id.valueOf(value);
        } catch (StringException invalidId) {
            return null;
        }
    }

    private static String unavailable() {
        return new P360_HtmlDocument(UNAVAILABLE_MESSAGE).render();
    }
}
