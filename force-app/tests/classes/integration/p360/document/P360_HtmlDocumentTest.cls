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
}
