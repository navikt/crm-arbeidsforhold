---
tittel: PDF og arkivformat (PDF/A) for P360-dokument
kilde: docs/integrations/p360/source/sif-api.pdf
---

# PDF og arkivformat (PDF/A) for P360-dokument

Søknad, vedtak og avtale blir i dag sende til P360 som lesbare HTML-dokument (`Format = html`, `VersionFormat = P`). Dette dokumentet samlar det SIF-dokumentasjonen seier om PDF og PDF/A, kva alternativ vi har, og kva vi tilrår.

## Kort svar

- Salesforce kan berre lage vanleg PDF (`Blob.toPdf()` eller Visualforce `renderAs="pdf"`), ikkje PDF/A. Kvaliteten på layout og teikn er dessutan avgrensa.
- SIF-API-et har ingen operasjon som gjer HTML om til PDF.
- Det enklaste vegen til PDF/A er at **P360 sjølv konverterer** HTML-fila med 360° Format Converter. Det krev berre konfigurasjon hos P360-forvaltarane, ingen kodeendring hos oss.
- Viss vi må ha PDF/A før dokumentet kjem til P360, er neste enklaste vegen **éin HTTP-kall** til ei teneste som gjer HTML om til PDF/A, til dømes NAV sin `pdfgen` på Nais.

## Kva SIF-dokumentasjonen seier

| Tema                    | Innhald                                                                                                     | Kjelde i `sif-api.pdf` |
| ----------------------- | ----------------------------------------------------------------------------------------------------------- | ---------------------- |
| Validering av filformat | SIF kontrollerer og konverterer ikkje filformat ved opplasting. Fila blir lagra slik ho kjem inn.           | §2.6, §2.7             |
| Versjonsformat          | Ei fil har `VersionFormat` `P` (produksjonsformat) eller `A` (arkivformat).                                 | §8.6.8, §10.1          |
| Arkivvariant i ettertid | `FileService/CreateFileVariant` (frå 360° v5.13) kan leggje ein arkivvariant (`A`) til ei eksisterande fil. | §10.11                 |
| Endring av filer        | `DocumentService/UpdateDocument` kan ikkje byte ut filer på eit dokument.                                   | kap. 8                 |
| Malar og rendering      | SIF har ingen operasjon som renderer HTML eller malar til PDF.                                              | —                      |

360° Format Converter (basert på PixEdit) er ein tidsstyrt jobb i P360. Han finn filer som oppfyller konfigurerte kriterium, typisk journalførte eller avslutta dokument, og legg til ein PDF/A-variant. Kriteria og filtypane blir sette opp av P360-administratorane.

## Alternativ

| Alternativ                                                           | PDF/A                                     | Innsats                                         | Vurdering                                                                                            |
| -------------------------------------------------------------------- | ----------------------------------------- | ----------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| 1. P360 Format Converter konverterer HTML-fila                       | Ja                                        | Konfigurasjon i P360, ingen kode                | **Tilrådd.** Arkivformatet blir ansvaret til arkivsystemet, og vi held fram med å sende lesbar HTML. |
| 2. Salesforce `Blob.toPdf()` / Visualforce `renderAs="pdf"`          | Nei                                       | Lite                                            | Gir berre vanleg PDF med avgrensa CSS-støtte. Løyser ikkje arkivkravet.                              |
| 3. Eiga Nais-teneste (`pdfgen` / openhtmltopdf) bak Named Credential | Ja (PDF/A-2u, kan validerast med veraPDF) | Ny integrasjon, Named Credential og godkjenning | Godt alternativ viss P360 ikkje kan konvertere. Same HTML kan sendast vidare.                        |
| 4. OmniStudio Document Generation eller AppExchange-produkt          | Ikkje garantert                           | Lisens og oppsett                               | Ikkje tilrådd for dette behovet.                                                                     |

Med alternativ 3 kan den genererte PDF/A-fila anten erstatte HTML-fila ved opprettinga, eller leggjast til i ettertid som arkivvariant med `CreateFileVariant`.

## Spørsmål til P360-forvaltarane

1. Er 360° Format Converter i bruk i NAV sin P360, og kan han konvertere `html` til PDF/A?
2. Kva kriterium styrer konverteringa: journalstatus, dokumentkategori eller arkiv?
3. Kor ofte køyrer jobben, og kvar ser vi resultatet av konverteringa?
4. Er `CreateFileVariant` tilgjengeleg i versjonen vi køyrer mot?

## Verifisert i P360-test

- Søknad (`Dokument inn`), vedtak og avtale (`Dokument ut`) blir arkiverte som HTML i same sak, med søkjarorganisasjonen som høvesvis avsendar og mottakar.
- Dokumentarkivet må vere ein kode som finst i `code table: Document archive`, til dømes `Saksdokument`.
