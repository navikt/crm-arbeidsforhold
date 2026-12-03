/**
 * Controller for `AAREG_LetterPDF`, which renders an Aa-registeret letter as the customer PDF copy.
 * The page takes the parameters `type` (`application`, `decision`, `agreement` or `agreement_termination`) and `id`.
 * The letter is the same document that is archived in P360, built by {@link AAREG_LetterDocuments}.
 *
 * Security: the letter source is read in system mode, so the controller first requires the running user to have
 * read access to the requested record. Without access, or for an unknown type or record, the page shows only a
 * neutral message and no record data.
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
        html = render(AAREG_LetterDocuments.kindOf(parameters.get('type')), toId(parameters.get('id')));
    }

    /**
     * Returns the URL of the letter page for a record.
     *
     * @param letterKind Letter kind.
     * @param recordId Record the letter is built from.
     * @return Page reference with the `type` and `id` parameters.
     */
    public static PageReference page(AAREG_LetterDocuments.Kind letterKind, Id recordId) {
        PageReference letterPage = Page.AAREG_LetterPDF;
        letterPage.getParameters().put('type', letterKind.name().toLowerCase());
        letterPage.getParameters().put('id', recordId);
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
        return System.Test.isRunningTest()
            ? Blob.valueOf(TEST_PDF_CONTENT)
            : page(letterKind, recordId).getContentAsPDF();
    }

    private static String render(AAREG_LetterDocuments.Kind letterKind, Id recordId) {
        if (letterKind == null || recordId == null || !AAREG_CustomerLetterCopyGate.isEnabled() || !canRead(recordId)) {
            return unavailable();
        }
        AAREG_LetterDocuments.Letter letter = AAREG_LetterDocuments.build(
            letterKind,
            recordId,
            new AAREG_LetterDocuments.Options(AAREG_LetterLayout.CHANNEL_CUSTOMER)
        );
        return letter == null
            ? unavailable()
            : letter.document.linkLogo(PageReference.forResource(P360_HtmlDocument.LOGO_RESOURCE).getUrl())
                  .withoutArchiveNotes()
                  .render();
    }

    /**
     * Tells whether the running user may see the letter of a record, which is required before the letter is rendered.
     *
     * @param recordId Record the letter is built from.
     * @return True when the running user has read access to the record.
     */
    public static Boolean canRead(Id recordId) {
        if (recordId == null) {
            return false;
        }
        List<UserRecordAccess> access = [
            SELECT RecordId, HasReadAccess
            FROM UserRecordAccess
            WHERE UserId = :UserInfo.getUserId() AND RecordId = :recordId
            LIMIT 1
        ];
        return !access.isEmpty() && access[0].HasReadAccess;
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
