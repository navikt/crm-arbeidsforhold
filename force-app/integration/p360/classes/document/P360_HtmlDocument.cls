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

    private static final String STYLE =
        'body{font-family:Arial,Helvetica,sans-serif;font-size:11pt;line-height:1.4;color:#000;margin:2em;}' +
        'h1{font-size:16pt;}h2{font-size:13pt;margin-top:1.5em;}h3{font-size:11pt;}' +
        'table{border-collapse:collapse;width:100%;margin:0.5em 0;}' +
        'th,td{border:1px solid #6a6a6a;padding:4px 6px;text-align:left;vertical-align:top;}' +
        'th{background:#f1f1f1;}.facts th{width:35%;}.note{font-size:9pt;color:#333;}';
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

    /**
     * Creates a document with the given title as both the HTML title and the main heading.
     *
     * @param title Plain-text document title.
     */
    public P360_HtmlDocument(String title) {
        this.title = escape(title);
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
        body.add('<tr><th scope="row">' + escape(label) + '</th><td>' + escape(formatValue(value)) + '</td></tr>');
        return this;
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
                parts.add('<td>' + escape(formatValue(value)) + '</td>');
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
        closeFactTable();
        return '<!DOCTYPE html><html lang="nb"><head><meta charset="utf-8"><title>' +
            title +
            '</title><style>' +
            STYLE +
            '</style></head><body><h1>' +
            title +
            '</h1>' +
            String.join(body, '') +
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

    private P360_HtmlDocument append(String markup) {
        closeFactTable();
        body.add(markup);
        return this;
    }

    private void closeFactTable() {
        if (factTableOpen) {
            body.add('</tbody></table>');
            factTableOpen = false;
        }
    }
}
