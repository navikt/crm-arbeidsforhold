# Felles brevmal og dokumentkjelde

Status: vedteken 2026-12-03. Gjeld søknad, vedtak, avtale og avslutning av avtale.

## Bakgrunn

Vedtaket blir i dag laga to gonger: som Visualforce-PDF til kunden (`AAREG_decisionInternalPDF`)
og som HTML til P360 (`AAREG_DecisionArchiveDocument`). Dei to kan gli frå kvarandre.
Ingen av dokumenta følgjer Nav sitt visuelle uttrykk, og brevhovudet manglar
referansar, kontaktperson, databehandlar, brevdato, merknad om elektronisk godkjenning og sidetal.

## Avgjerder

| Tema              | Avgjerd                                                                                                                                 |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| Kjelde            | Éin HTML-mal i Apex (`P360_HtmlDocument` og dokumentklassane). P360 får HTML-en. Visualforce-sida gjengir same HTML som PDF til kunden. |
| Utsjånad          | Eigen mal etter Aksel: Source Sans 3 med reservefontar, Aksel-typografiskala og fargetokens, Nav-logo og standard brevhovud.            |
| Nye kundedokument | Søknadskopi, avtale og avslutning av avtale skal kunne lastast ned i portalen.                                                          |
| Gamal side        | `AAREG_decisionPDF` og `DecisionController` er ubrukte og blir fjerna etter runbook.                                                    |

## Brevhovud

Brevhovudet blir vist øvst på alle dokument. Felt utan verdi blir ikkje viste.

| Felt                       | Kjelde                                                               |
| -------------------------- | -------------------------------------------------------------------- |
| Nav-logo                   | Statisk ressurs `logo`, bygd inn som data-URI                        |
| Mottakar, adresse, org.nr. | Søknad eller avtale, med reserve frå konto                           |
| Att.                       | Kontaktperson på søknaden (`Application__c.Contact__r.Name`)         |
| Databehandlar              | `DataProcessorName__c` og `DataProcessorOrganizationNumber__c`       |
| Vår referanse              | P360-saksnummer (`Access_Request__c.P360_Case_Number__c`)            |
| Deres referanse            | Søknadsnummer (`Application__c.Name`)                                |
| Dato                       | Brevdato: vedtaksdato, avtaledato, avslutningsdato eller søknadsdato |

Botnen viser «Side X av Y». Vedtaket får merknaden
«Brevet er elektronisk godkjent og har derfor ingen håndskrevet signatur.».
Eksisterande brevtekst blir ikkje endra.

## Typografi og fargar

Aksel har ingen eigen brevmal. Malen nyttar Aksel-skalaen tilpassa A4:

| Element             | Aksel-stil     | Storleik/linjehøgd |
| ------------------- | -------------- | ------------------ |
| Tittel (`h1`)       | Heading Medium | 24px / 32px        |
| Seksjon (`h2`)      | Heading Small  | 20px / 28px        |
| Underseksjon (`h3`) | Heading Xsmall | 18px / 24px        |
| Brødtekst           | BodyLong Small | 16px / 24px        |
| Merknad, sidetal    | Detail         | 14px / 20px        |

Fargar: tekst `text-neutral` (#202733), nedtona tekst `text-neutral-subtle` (#49515e),
linjer `border-neutral-subtle` (#cfd3d8), bakgrunn i faktatabellar `bg-neutral-soft` (#f5f6f7).

Fontstabelen er `"Source Sans 3", "Source Sans Pro", Arial, Helvetica, sans-serif`.
Salesforce sin PDF-motor støttar ikkje eigne fontar, så kunde-PDF-en fell tilbake til Arial/Helvetica.
P360 sin konvertering nyttar Source Sans 3 dersom fonten finst på konverteringsserveren.

## Avgrensingar

- Visualforce-PDF er framleis motoren for kundekopien til P360 kan levere PDF tilbake, sjå
  https://github.com/navikt/crm-arbeidsforhold/issues/1329.
- «Ekstern ref.» i P360 er parkert til P360-administrator har lagt feltet til i SIF-konfigurasjonen.

## Issues

- https://github.com/navikt/crm-arbeidsforhold/issues/1330: felles kjelde for vedtaket
- https://github.com/navikt/crm-arbeidsforhold/issues/1338: felles Nav/Aksel-brevmal med brevhovud
- https://github.com/navikt/crm-arbeidsforhold/issues/1339: avtalepart vist som «Ikke oppgitt»
- https://github.com/navikt/crm-arbeidsforhold/issues/1340: kundekopi av søknad, avtale og avslutning
- https://github.com/navikt/crm-arbeidsforhold/issues/1341: fjern `AAREG_decisionPDF` og `DecisionController`
