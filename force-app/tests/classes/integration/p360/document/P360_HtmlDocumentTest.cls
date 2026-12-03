/**
 * Verifies that generated archive documents are standalone, accessible HTML that P360 can store and convert,
 * and that no Salesforce value can inject markup or active content into the archived document.
 *
 * @author Kenneth Sørensen
 * @since 2026-11
 * @group P360 Document
 */
@IsTest
private class P360_HtmlDocumentTest {
    @IsTest
    static void rendersStandaloneNorwegianDocumentWithTitleHeading() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            String html = new P360_HtmlDocument('Søknad om tilgang').heading('Om søker').render();
            System.Test.stopTest();

            System.Assert.isTrue(html.startsWith('<!DOCTYPE html>'), 'The document must declare HTML5.');
            System.Assert.isTrue(html.contains('<html lang="nb">'), 'The document language must be declared.');
            System.Assert.isTrue(html.contains('<meta charset="utf-8">'), 'The encoding must be declared.');
            System.Assert.isTrue(html.contains('<title>Søknad om tilgang</title>'));
            System.Assert.isTrue(html.contains('<h1>Søknad om tilgang</h1>'));
            System.Assert.isTrue(html.contains('<h2>Om søker</h2>'));
            System.Assert.isFalse(html.contains('http'), 'The document must not depend on external resources.');
        }
    }

    @IsTest
    static void escapesEveryPlainValueSoMarkupCannotBeInjected() {
        String html = new P360_HtmlDocument('<b>Tittel</b>')
            .fact('Organisasjon', '<script>alert("x")</script> & co')
            .paragraph('1 < 2')
            .render();

        System.Assert.isFalse(html.contains('<script>'), 'Plain values must never become markup.');
        System.Assert.isTrue(html.contains('&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt; &amp; co'));
        System.Assert.isTrue(html.contains('<h1>&lt;b&gt;Tittel&lt;/b&gt;</h1>'));
        System.Assert.isTrue(html.contains('<p>1 &lt; 2</p>'));
    }

    @IsTest
    static void groupsConsecutiveFactsInOneLabelledTable() {
        String html = new P360_HtmlDocument('Vedtak')
            .fact('Organisasjonsnummer', '999999999')
            .fact('Vedtaksdato', Date.newInstance(2026, 1, 5))
            .fact('Sendt', DateTime.newInstanceGmt(2026, 1, 5, 11, 30, 0))
            .fact('API-tilgang', true)
            .fact('Uttrekk', false)
            .fact('Databehandler', null)
            .heading('Neste')
            .render();

        System.Assert.areEqual(1, html.countMatches('<table'), 'Consecutive facts must share one table.');
        System.Assert.isTrue(html.contains('<tr><th scope="row">Organisasjonsnummer</th><td>999999999</td></tr>'));
        System.Assert.isTrue(html.contains('<td>05.01.2026</td>'), 'Dates must use the Norwegian format.');
        System.Assert.isTrue(html.contains('<td>05.01.2026 12:30</td>'), 'Times must use Norwegian time.');
        System.Assert.isTrue(html.contains('<td>Ja</td>'));
        System.Assert.isTrue(html.contains('<td>Nei</td>'));
        System.Assert.isTrue(html.contains('<td>Ikke oppgitt</td>'), 'Missing values must be explicit.');
        System.Assert.isTrue(html.indexOf('</table>') < html.indexOf('<h2>Neste</h2>'));
    }

    @IsTest
    static void rendersTableWithColumnHeaders() {
        String html = new P360_HtmlDocument('Søknad')
            .table(
                new List<String>{ 'Namn', 'E-post' },
                new List<List<Object>>{ new List<Object>{ 'Ola <Nordmann>', 'ola@example.invalid' } }
            )
            .render();

        System.Assert.isTrue(html.contains('<th scope="col">Namn</th><th scope="col">E-post</th>'));
        System.Assert.isTrue(html.contains('<td>Ola &lt;Nordmann&gt;</td><td>ola@example.invalid</td>'));
    }

    @IsTest
    static void richTextKeepsFormattingAndRemovesActiveContent() {
        String html = new P360_HtmlDocument('Vedtak')
            .richText(
                '<p style="color:red" onclick="steal()">Du får <strong>tilgang</strong>.</p>' +
                    '<script>steal()</script><style>p{}</style><!-- intern -->' +
                    '<a href="javascript:steal()">lenkje</a> <a href="https://www.nav.no" target="_blank">nav.no</a>' +
                    '<img src="https://evil.invalid/x.png"><iframe src="https://evil.invalid"></iframe>' +
                    '<ul><li>Vilkår</li></ul><br>'
            )
            .render()
            .substringAfter('<body>');

        System.Assert.isTrue(html.contains('<p>Du får <strong>tilgang</strong>.</p>'));
        System.Assert.isTrue(html.contains('<a>lenkje</a>'), 'Script URLs must be removed.');
        System.Assert.isTrue(html.contains('<a href="https://www.nav.no">nav.no</a>'));
        System.Assert.isTrue(html.contains('<ul><li>Vilkår</li></ul><br>'));
        for (
            String forbidden : new List<String>{
                'script',
                'steal',
                'style=',
                '<style',
                'intern',
                'img',
                'iframe',
                'evil'
            }
        ) {
            System.Assert.isFalse(html.contains(forbidden), 'Rich text must not keep: ' + forbidden);
        }
    }

    @IsTest
    static void encodesDocumentAsUtf8Blob() {
        Blob content = new P360_HtmlDocument('Avtale æøå').toBlob();

        System.Assert.isTrue(content.toString().contains('<h1>Avtale æøå</h1>'));
    }

    @IsTest
    static void letterheadShowsRecipientReferencesAndDateBeforeTitle() {
        User minimumAccessUser = P360_TestDataFactory.createMinimumAccessUser();
        P360_HtmlDocument.Letterhead head = new P360_HtmlDocument.Letterhead();
        head.recipientName = 'Testkommune';
        head.recipientAddress = new List<String>{ 'Testveien 1', '0001 Testby' };
        head.organisationNumber = '999999999';
        head.attention = 'Kari Kontakt';
        head.dataProcessorName = 'Databehandlar AS';
        head.dataProcessorOrganisationNumber = '888888888';
        head.ourReference = '26/00379';
        head.yourReference = 'S-000001';
        head.letterDate = Date.newInstance(2026, 2, 10);

        System.runAs(minimumAccessUser) {
            System.Test.startTest();
            String html = new P360_HtmlDocument('Vedtak').letterhead(head).paragraph('Brødtekst').render();
            System.Test.stopTest();

            Integer letterheadStart = html.indexOf('<header class="letterhead">');
            System.Assert.isTrue(letterheadStart > 0, 'The letter must have a letterhead.');
            System.Assert.isTrue(letterheadStart < html.indexOf('<h1>'), 'The letterhead comes before the title.');
            System.Assert.isTrue(html.contains('<img class="logo" alt="Nav" src="data:image/png;base64,'));
            System.Assert.isTrue(
                html.contains(
                    '<address class="recipient">Testkommune<br>Testveien 1<br>0001 Testby<br>' +
                        'Org.nr. 999999999<br>Att.: Kari Kontakt<br>' +
                        'Databehandler: Databehandlar AS (org.nr. 888888888)</address>'
                )
            );
            System.Assert.isTrue(html.contains('<th scope="row">Vår referanse</th><td>26/00379</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Deres referanse</th><td>S-000001</td>'));
            System.Assert.isTrue(html.contains('<th scope="row">Dato</th><td>10.02.2026</td>'));
        }
    }

    @IsTest
    static void letterheadOmitsMissingValuesAndEscapesInput() {
        P360_HtmlDocument.Letterhead head = new P360_HtmlDocument.Letterhead();
        head.recipientName = '<b>Org</b>';
        head.letterDate = Date.newInstance(2026, 2, 10);

        String html = new P360_HtmlDocument('Avtale').letterhead(head).render();

        System.Assert.isTrue(html.contains('<address class="recipient">&lt;b&gt;Org&lt;/b&gt;</address>'));
        System.Assert.isFalse(html.contains('Att.:'), 'A missing contact person is not shown.');
        System.Assert.isFalse(html.contains('Databehandler:'), 'A missing data processor is not shown.');
        System.Assert.isFalse(html.contains('Vår referanse'), 'A missing case number is not shown.');
        System.Assert.isFalse(html.contains(P360_HtmlDocument.MISSING_VALUE), 'The letterhead shows no placeholders.');
    }

    @IsTest
    static void styleFollowsAkselTypographyAndNumbersPages() {
        String html = new P360_HtmlDocument('Vedtak').render();

        System.Assert.isTrue(html.contains('font-family:"Source Sans 3","Source Sans Pro",Arial,Helvetica,sans-serif'));
        System.Assert.isTrue(html.contains('color:#202733'), 'Body text uses the Aksel text-neutral colour.');
        System.Assert.isTrue(html.contains('content:"Side " counter(page) " av " counter(pages)'));
        System.Assert.isFalse(html.contains('Arial,Helvetica,sans-serif;font-size:11pt'), 'The old style is gone.');
    }

    @IsTest
    static void electronicApprovalNoteIsShownAtTheEnd() {
        String html = new P360_HtmlDocument('Vedtak').paragraph('Tekst').electronicApprovalNote().render();

        System.Assert.isTrue(
            html.endsWith(
                '<p class="note">Brevet er elektronisk godkjent og har derfor ingen håndskrevet signatur.</p>' +
                '</body></html>'
            )
        );
    }
}
