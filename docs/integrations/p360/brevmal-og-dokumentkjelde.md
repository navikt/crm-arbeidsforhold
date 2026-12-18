# Felles brevmal og dokumentkjelde

Status: vedteken 2026-12-03. Gjeld søknad, vedtak, avtale og avslutning av avtale.
Kundekopiar er styrte av `AAREG_Customer_Letter_Copies`, som er av i
repoet som standard. Kode i repoet dokumenterer ikkje kva som er aktivert i
eit bestemt org.

Bakgrunnen og avgjerdene nedanfor er historiske. Sjå «Kundekopiar i portalen»
for korleis løysinga er implementert og kor kanalane kan skilje seg.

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
| Gamal side        | `AAREG_decisionPDF` og `DecisionController` er lagde tilbake. Eventuell seinare sletting følgjer runbooken.                             |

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

## Kundekopiar i portalen

Når kundekopibrytaren er på og nødvendige tilgangar er på plass, kan kunden
laste ned søknad, avtale og avslutning som PDF. Vedtak har ein eigen
PDF-flyt også når brytaren er av. Når brytaren er på, bruker vedtaksflyten
den felles brevmalen via `AAREG_LetterPDF`; når han er av, bruker ho den
tidlegare PDF-sida. P360- og kundekanalen kan ha ulikt konfigurert innhald.

| Dokument   | Lagra når                                     | Knapp i portalen                       | `LetterKind__c`                           |
| ---------- | --------------------------------------------- | -------------------------------------- | ----------------------------------------- |
| Søknad     | Søknaden blir send inn eller send inn på nytt | «Last ned søknad» i «Mine søknader»    | `APPLICATION`                             |
| Vedtak     | Vedtaket blir fatta                           | «Last ned vedtak» i «Mine søknader»    | `DECISION` når brytaren er på, elles tomt |
| Avtale     | Avtalen blir oppretta                         | «Last ned avtale» i «Mine avtaler»     | `AGREEMENT`                               |
| Avslutning | Avtalen blir avslutta                         | «Last ned avslutning» i «Mine avtaler» | `AGREEMENT_TERMINATION`                   |

- `AAREG_CustomerLetterCopyService` lagar og lagrar kopiar av søknad, avtale og avslutning.
  `AAREG_CustomerLetterCopyJob` køyrer han i bakgrunnen, opptil ti dokument per jobb.
  Vedtaks-PDF blir i staden lagra av `AAREG_ApplicationDecisionPDFFileService`.
- For søknad, avtale og avslutning prøver tenesta å lagre ein ny kopi som versjon av den førre.
  Viss det ikkje lykkast, opprettar ho ei ny fil. Portalen slår opp den nyaste kopien som brukaren kan sjå.
- Kopiar av søknad, avtale og avslutning blir lenkja til eigen post med deling `V` og synlegheit `AllUsers`.
  Lenkjer til relaterte postar blir forsøkte separat; ein feil der hindrar ikkje at kopien blir lagra på eigen post.
  Koden åleine stadfestar ikkje effektiv tilgang for ein portalbrukar i eit org.
- For portalbrukarar bruker tenesta gjeldande `NetworkId` dersom det finst; elles slår ho opp ein nettstad
  frå `NetworkMember`. Ho kan returnere `null` dersom ho ikkje finn medlemskap.
- `getContentAsPDF` tel som callout. Jobben lagar derfor alle PDF-ane før han skriv noko til databasen.
- Feil kan bli logga med post-ID og unntaksmelding. Innhaldet i ei
  unntaksmelding er ikkje garantert å vere fritt for personopplysningar;
  handter og del loggar deretter.
- Kundekopien har ikkje notatet om at dokumentet er generert for oversending til arkivet. Arkivdokumenta legg
  notatet til med `archiveNote`, og `AAREG_LetterPDF` brukar `withoutArchiveNotes`. P360 får notatet som før.
- Testen med ekte portalbrukar, `AAREG_CustomerLetterCopyPortalTest`, krev nettstaden i scratch-org. Han ligg
  derfor i `scripts/scratch/p360/tests/` og blir køyrd med `npm run p360:scratch -- test`, ikkje i CI.

## Sletting av gamal side

`AAREG_decisionPDF`, `DecisionController` og `DecisionControllerTest` finst
i repoet. Ei tidlegare sletting er utsett og metadataa er lagde tilbake.
Sjekk faktisk måltilstand og føresetnadene i
[runbooken](../../operations/aareg-decisionpdf-sletting-runbook.md) før
seinare sletting; tidlegare scratch-evidens seier ikkje kva som finst i eit org no.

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
