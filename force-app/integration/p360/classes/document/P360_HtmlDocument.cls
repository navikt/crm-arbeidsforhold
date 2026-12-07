/**
 * Builds a standalone, accessible HTML document for archiving in P360.
 * P360 stores the HTML as the production format and is responsible for any archive-format (PDF/A) conversion,
 * so the document carries its own styling and never references external resources.
 *
 * Security: every plain value is HTML-escaped. Rich text from Salesforce is reduced to an allowlist of
 * formatting tags without attributes (links keep only an http, https or mailto `href`), and script, style,
 * embedded content and comments are removed.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
public with sharing class P360_HtmlDocument {
    /** Text shown for a value that is not provided. */
    public static final String MISSING_VALUE = 'Ikke oppgitt';
    /** Note stating that a letter is approved electronically and has no handwritten signature. */
    public static final String ELECTRONIC_APPROVAL_NOTE = 'Brevet er elektronisk godkjent og har derfor ingen håndskrevet signatur.';

    /** Static resource with the Nav logo used in the letterhead. */
    public static final String LOGO_RESOURCE = 'logo';
    // Aksel typography (Source Sans 3; Heading Medium/Small/Xsmall, BodyLong Small, Detail) and colour tokens
    // text-neutral #202733, text-neutral-subtle #49515e, border-neutral-subtle #cfd3d8, bg-neutral-soft #f5f6f7.
    private static final String FONT = 'font-family:"Source Sans 3","Source Sans Pro",Arial,Helvetica,sans-serif;';
    private static final String STYLE =
        '@page{size:A4;margin:20mm 20mm 25mm 20mm;' +
        '@bottom-right{content:"Side " counter(page) " av " counter(pages);' +
        FONT +
        'font-size:14px;color:#49515e;}}' +
        'body{' +
        FONT +
        'font-size:16px;line-height:24px;color:#202733;margin:0;}' +
        'h1{font-size:24px;line-height:32px;font-weight:600;margin:32px 0 16px;}' +
        'h2{font-size:20px;line-height:28px;font-weight:600;margin:28px 0 8px;}' +
        'h3{font-size:18px;line-height:24px;font-weight:600;margin:20px 0 8px;}' +
        'p{margin:0 0 12px;}' +
        'table{border-collapse:collapse;width:100%;margin:8px 0 16px;}' +
        'th,td{border-bottom:1px solid #cfd3d8;padding:6px 8px;text-align:left;vertical-align:top;}' +
        'th{font-weight:600;}thead th,.facts th{background:#f5f6f7;}.facts th{width:35%;}' +
        '.note{font-size:14px;line-height:20px;color:#49515e;}' +
        '.letterhead{margin-bottom:8px;}.logo{display:block;width:99px;height:65px;margin-bottom:24px;}' +
        '.recipient{float:left;width:55%;font-style:normal;}' +
        '.references{float:right;width:40%;margin:0;}' +
        '.references th,.references td{border:0;background:none;padding:0 8px 0 0;font-size:14px;line-height:20px;}' +
        '.references th{font-weight:400;color:#49515e;}' +
        '.clear{clear:both;}';
    private static String logoDataUri;
    private static final Set<String> ALLOWED_RICH_TEXT_TAGS = new Set<String>{
        'a',
        'b',
        'blockquote',
        'br',
        'div',
        'em',
        'h2',
        'h3',
        'h4',
        'hr',
        'i',
        'li',
        'ol',
        'p',
        's',
        'span',
        'strong',
        'table',
        'tbody',
        'td',
        'th',
        'thead',
        'tr',
        'u',
        'ul'
    };
    private static final Pattern REMOVED_BLOCKS = Pattern.compile(
        '(?is)<(script|style|iframe|object|embed|template|noscript|svg|math)\\b.*?</\\1\\s*>|<!--.*?-->'
    );
    private static final Pattern TAG = Pattern.compile('(?s)<(/?)([a-zA-Z][a-zA-Z0-9]*)([^>]*)>');
    private static final Pattern HREF = Pattern.compile('(?i)\\bhref\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))');

    private final String title;
    private final List<String> body = new List<String>();
    private Boolean factTableOpen = false;
    private String letterheadMarkup;
    private String linkedLogoUrl;
    private final Set<Integer> archiveNoteIndexes = new Set<Integer>();
    private Boolean archiveNotesHidden = false;
    private Boolean titleHeadingHidden = false;
    private String missingValueText = MISSING_VALUE;

    /**
     * Letterhead values shown above the title. Blank values are left out.
     */
    public class Letterhead {
        /** Recipient organisation name. */
        public String recipientName;
        /** Recipient address lines, such as street and postal area. */
        public List<String> recipientAddress;
        /** Recipient organisation number. */
        public String organisationNumber;
        /** Contact person the letter is addressed to (Att.). */
        public String attention;
        /** Data processor name. */
        public String dataProcessorName;
        /** Data processor organisation number. */
        public String dataProcessorOrganisationNumber;
        /** Nav's reference: the P360 case number. */
        public String ourReference;
        /** The recipient's reference: the application number. */
        public String yourReference;
        /** Letter date. */
        public Date letterDate;
        /** Label before the organisation number. */
        public String organisationNumberLabel = 'Org.nr.';
        /** Label before the contact person. */
        public String attentionLabel = 'Att.:';
        /** Label before the data processor. */
        public String dataProcessorLabel = 'Databehandler:';
        /** Label before the data processor's organisation number. */
        public String dataProcessorOrganisationNumberLabel = 'org.nr.';
        /** Label of Nav's reference. */
        public String ourReferenceLabel = 'Vår referanse';
        /** Label of the recipient's reference. */
        public String yourReferenceLabel = 'Deres referanse';
        /** Label of the letter date. */
        public String dateLabel = 'Dato';
    }

    /**
     * Creates a document with the given title as both the HTML title and the main heading.
     *
     * @param title Plain-text document title.
     */
    public P360_HtmlDocument(String title) {
        this.title = escape(title);
    }

    /**
     * Adds the Nav letterhead with logo, recipient block and references above the title.
     *
     * @param head Letterhead values; blank values are left out.
     * @return This document.
     */
    public P360_HtmlDocument letterhead(Letterhead head) {
        List<String> recipient = new List<String>();
        addLine(recipient, head.recipientName);
        for (String line : head.recipientAddress == null ? new List<String>() : head.recipientAddress) {
            addLine(recipient, line);
        }
        if (String.isNotBlank(head.organisationNumber)) {
            recipient.add(escape(head.organisationNumberLabel) + ' ' + escape(head.organisationNumber));
        }
        if (String.isNotBlank(head.attention)) {
            recipient.add(escape(head.attentionLabel) + ' ' + escape(head.attention));
        }
        if (String.isNotBlank(head.dataProcessorName)) {
            recipient.add(
                escape(head.dataProcessorLabel) +
                    ' ' +
                    escape(head.dataProcessorName) +
                    (String.isBlank(head.dataProcessorOrganisationNumber)
                        ? ''
                        : ' (' +
                          escape(head.dataProcessorOrganisationNumberLabel) +
                          ' ' +
                          escape(head.dataProcessorOrganisationNumber) +
                          ')')
            );
        }

        List<String> references = new List<String>();
        addReference(references, head.ourReferenceLabel, head.ourReference);
        addReference(references, head.yourReferenceLabel, head.yourReference);
        addReference(references, head.dateLabel, head.letterDate == null ? null : formatValue(head.letterDate));

        letterheadMarkup =
            (recipient.isEmpty() ? '' : '<address class="recipient">' + String.join(recipient, '<br>') + '</address>') +
            (references.isEmpty()
                ? ''
                : '<table class="references"><tbody>' + String.join(references, '') + '</tbody></table>') +
            '<div class="clear"></div></header>';
        return this;
    }

    /**
     * Links the letterhead logo instead of embedding it. Use this for the Visualforce PDF renderer, which cannot
     * show embedded images. The archived document keeps the embedded logo.
     *
     * @param url URL of the logo, such as a static resource URL.
     * @return This document.
     */
    public P360_HtmlDocument linkLogo(String url) {
        linkedLogoUrl = url;
        return this;
    }

    /**
     * Leaves out notes added with {@link #archiveNote(String)}. Use this for the copy the customer sees. The archived
     * document keeps the notes.
     *
     * @return This document.
     */
    public P360_HtmlDocument withoutArchiveNotes() {
        archiveNotesHidden = true;
        return this;
    }

    /**
     * Leaves the document title in the HTML head but omits its visible heading.
     *
     * @return This document.
     * @since 2026-12
     */
    public P360_HtmlDocument withoutTitleHeading() {
        titleHeadingHidden = true;
        return this;
    }

    /**
     * Adds the note that the letter is approved electronically and has no handwritten signature.
     *
     * @return This document.
     */
    public P360_HtmlDocument electronicApprovalNote() {
        return note(ELECTRONIC_APPROVAL_NOTE);
    }

    /**
     * Adds a section heading.
     *
     * @param text Plain-text heading.
     * @return This document.
     */
    public P360_HtmlDocument heading(String text) {
        return append('<h2>' + escape(text) + '</h2>');
    }

    /**
     * Adds a subsection heading.
     *
     * @param text Plain-text heading.
     * @return This document.
     */
    public P360_HtmlDocument subheading(String text) {
        return append('<h3>' + escape(text) + '</h3>');
    }

    /**
     * Adds a paragraph. Line breaks in the text are kept.
     *
     * @param text Plain text.
     * @return This document.
     */
    public P360_HtmlDocument paragraph(String text) {
        return append('<p>' + escape(text).replace('\n', '<br>') + '</p>');
    }

    /**
     * Adds a small-print paragraph.
     *
     * @param text Plain text.
     * @return This document.
     */
    public P360_HtmlDocument note(String text) {
        return append('<p class="note">' + escape(text) + '</p>');
    }

    /**
     * Adds a small-print paragraph that only belongs in the archived document, such as a note that the document was
     * generated for the archive.
     *
     * @param text Plain text.
     * @return This document.
     * @see #withoutArchiveNotes()
     */
    public P360_HtmlDocument archiveNote(String text) {
        note(text);
        archiveNoteIndexes.add(body.size() - 1);
        return this;
    }

    /**
     * Adds a bulleted list. Blank items are skipped and nothing is added when no item remains.
     *
     * @param items Plain-text items.
     * @return This document.
     */
    public P360_HtmlDocument bulletList(List<String> items) {
        List<String> listItems = new List<String>();
        for (String item : items == null ? new List<String>() : items) {
            if (String.isNotBlank(item)) {
                listItems.add('<li>' + escape(item) + '</li>');
            }
        }
        return listItems.isEmpty() ? this : append('<ul>' + String.join(listItems, '') + '</ul>');
    }

    /**
     * Adds a labelled value. Consecutive facts are grouped in one two-column table with row headers.
     *
     * @param label Plain-text label.
     * @param value Value formatted by {@link #formatValue(Object)}.
     * @return This document.
     */
    public P360_HtmlDocument fact(String label, Object value) {
        if (!factTableOpen) {
            body.add('<table class="facts"><tbody>');
            factTableOpen = true;
        }
        body.add('<tr><th scope="row">' + escape(label) + '</th><td>' + escape(display(value)) + '</td></tr>');
        return this;
    }

    /**
     * Replaces the text shown for missing values in facts and tables of this document.
     *
     * @param text Plain text; blank keeps {@link #MISSING_VALUE}.
     * @return This document.
     * @since 2026-12
     */
    public P360_HtmlDocument withMissingValue(String text) {
        missingValueText = String.isBlank(text) ? MISSING_VALUE : text;
        return this;
    }

    private String display(Object value) {
        String shown = formatValue(value);
        return shown == MISSING_VALUE ? missingValueText : shown;
    }

    /**
     * Adds a table with column headers.
     *
     * @param headers Plain-text column headers.
     * @param rows Row values formatted by {@link #formatValue(Object)}.
     * @return This document.
     */
    public P360_HtmlDocument table(List<String> headers, List<List<Object>> rows) {
        List<String> parts = new List<String>{ '<table><thead><tr>' };
        for (String header : headers) {
            parts.add('<th scope="col">' + escape(header) + '</th>');
        }
        parts.add('</tr></thead><tbody>');
        for (List<Object> row : rows) {
            parts.add('<tr>');
            for (Object value : row) {
                parts.add('<td>' + escape(display(value)) + '</td>');
            }
            parts.add('</tr>');
        }
        parts.add('</tbody></table>');
        return append(String.join(parts, ''));
    }

    /**
     * Adds sanitized rich text from Salesforce. Nothing is added for blank input.
     *
     * @param html Rich text that may contain markup.
     * @return This document.
     */
    public P360_HtmlDocument richText(String html) {
        return String.isBlank(html) ? this : append('<div>' + sanitize(html) + '</div>');
    }

    /**
     * Renders the complete HTML document.
     *
     * @return Standalone HTML5 document.
     */
    public String render() {
        return renderDocument(!archiveNotesHidden, linkedLogoUrl);
    }

    /**
     * Renders the customer-copy variant without archive-only notes and with a linked logo for Visualforce PDF.
     *
     * @param logoUrl URL of the static-resource logo used by the PDF renderer.
     * @return Standalone customer-facing HTML5 document.
     * @since 2026-12
     */
    public String renderCustomerCopy(String logoUrl) {
        return renderDocument(false, logoUrl);
    }

    private String renderDocument(Boolean includeArchiveNotes, String logoUrl) {
        closeFactTable();
        return '<!DOCTYPE html><html lang="nb"><head><meta charset="utf-8"><title>' +
            title +
            '</title><style>' +
            STYLE +
            '</style></head><body>' +
            renderLetterhead(logoUrl) +
            (titleHeadingHidden ? '' : '<h1>' + title + '</h1>') +
            String.join(visibleBody(includeArchiveNotes), '') +
            '</body></html>';
    }

    /**
     * Renders the document as UTF-8 bytes.
     *
     * @return Rendered document content.
     */
    public Blob toBlob() {
        return Blob.valueOf(render());
    }

    /**
     * Formats a value for display: dates as `dd.MM.yyyy`, date-times in Norwegian time, booleans as Ja/Nei,
     * multi-select values separated by commas and missing values as {@link #MISSING_VALUE}.
     *
     * @param value Value to format.
     * @return Plain-text display value.
     */
    public static String formatValue(Object value) {
        if (value == null || (value instanceof String && String.isBlank((String) value))) {
            return MISSING_VALUE;
        }
        if (value instanceof Boolean) {
            return (Boolean) value ? 'Ja' : 'Nei';
        }
        // A Date held in an Object is also an instance of DateTime, but a DateTime is never an instance of Date.
        if (value instanceof Date) {
            Date day = (Date) value;
            return String.valueOf(day.day()).leftPad(2, '0') +
                '.' +
                String.valueOf(day.month()).leftPad(2, '0') +
                '.' +
                day.year();
        }
        if (value instanceof DateTime) {
            return ((DateTime) value).format('dd.MM.yyyy HH:mm', 'Europe/Oslo');
        }
        return String.valueOf(value).replace(';', ', ');
    }

    /**
     * Reduces Salesforce rich text to safe formatting markup.
     *
     * @param html Rich text that may contain markup.
     * @return Sanitized markup.
     */
    public static String sanitize(String html) {
        if (String.isBlank(html)) {
            return '';
        }
        String source = REMOVED_BLOCKS.matcher(html).replaceAll('');
        Matcher tagMatcher = TAG.matcher(source);
        List<String> parts = new List<String>();
        Integer lastEnd = 0;
        while (tagMatcher.find()) {
            parts.add(source.substring(lastEnd, tagMatcher.start()).replace('<', '&lt;').replace('>', '&gt;'));
            parts.add(safeTag(tagMatcher.group(1) == '/', tagMatcher.group(2).toLowerCase(), tagMatcher.group(3)));
            lastEnd = tagMatcher.end();
        }
        parts.add(source.substring(lastEnd).replace('<', '&lt;').replace('>', '&gt;'));
        return String.join(parts, '');
    }

    private static String safeTag(Boolean closing, String name, String attributes) {
        if (!ALLOWED_RICH_TEXT_TAGS.contains(name)) {
            return '';
        }
        if (closing) {
            return '</' + name + '>';
        }
        if (name == 'a') {
            String href = safeHref(attributes);
            return href == null ? '<a>' : '<a href="' + escape(href) + '">';
        }
        return '<' + name + '>';
    }

    private static String safeHref(String attributes) {
        Matcher hrefMatcher = HREF.matcher(attributes == null ? '' : attributes);
        if (!hrefMatcher.find()) {
            return null;
        }
        String raw = hrefMatcher.group(1) != null
            ? hrefMatcher.group(1)
            : hrefMatcher.group(2) != null ? hrefMatcher.group(2) : hrefMatcher.group(3);
        String url = raw.unescapeHtml4().trim();
        String scheme = url.replaceAll('[\\s\\u0000-\\u001f]', '').toLowerCase();
        return scheme.startsWith('https://') ||
            scheme.startsWith('http://') ||
            scheme.startsWith('mailto:')
            ? url
            : null;
    }

    private static String escape(Object value) {
        if (value == null) {
            return '';
        }
        return String.valueOf(value)
            .replace('&', '&amp;')
            .replace('<', '&lt;')
            .replace('>', '&gt;')
            .replace('"', '&quot;')
            .replace('\'', '&#39;');
    }

    private List<String> visibleBody(Boolean includeArchiveNotes) {
        if (includeArchiveNotes) {
            return body;
        }
        List<String> visible = new List<String>();
        for (Integer index = 0; index < body.size(); index++) {
            if (!archiveNoteIndexes.contains(index)) {
                visible.add(body[index]);
            }
        }
        return visible;
    }

    private P360_HtmlDocument append(String markup) {
        closeFactTable();
        body.add(markup);
        return this;
    }

    private static void addLine(List<String> lines, String value) {
        if (String.isNotBlank(value)) {
            lines.add(escape(value));
        }
    }

    private static void addReference(List<String> rows, String label, String value) {
        if (String.isNotBlank(value)) {
            rows.add('<tr><th scope="row">' + escape(label) + '</th><td>' + escape(value) + '</td></tr>');
        }
    }

    private String renderLetterhead(String logoUrl) {
        if (letterheadMarkup == null) {
            return '';
        }
        String logo = logoDataUri();
        if (logo != null && String.isNotBlank(logoUrl)) {
            logo = escape(logoUrl);
        }
        return '<header class="letterhead">' +
            (logo == null ? '' : '<img class="logo" alt="Nav" src="' + logo + '">') +
            letterheadMarkup;
    }

    // The logo is embedded so the archived document has no external dependencies in P360.
    private static String logoDataUri() {
        if (logoDataUri == null) {
            List<StaticResource> resources = [
                SELECT Body
                FROM StaticResource
                WHERE Name = :LOGO_RESOURCE AND NamespacePrefix = NULL
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            logoDataUri = resources.isEmpty()
                ? ''
                : 'data:image/png;base64,' + EncodingUtil.base64Encode(resources[0].Body);
        }
        return String.isBlank(logoDataUri) ? null : logoDataUri;
    }

    private void closeFactTable() {
        if (factTableOpen) {
            body.add('</tbody></table>');
            factTableOpen = false;
        }
    }
}
