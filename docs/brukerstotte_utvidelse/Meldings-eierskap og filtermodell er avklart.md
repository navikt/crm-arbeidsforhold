# Avklaringsskjema: meldingseierskap og filter

**Oppdatert:** 8. desember 2026. **Status:** G6 delvis besluttet for L1;
G3 og relevante G4/G5 er åpne.
Ingen eierskapsmodell er vedtatt gjennom filnavnet.

## Dagens utgangspunkt

Trådlisten bruker konto fra `LastUsedOrganization__c`. Støtte-/trådflowene
kan sette konto, kontakt og eier. MessageUploadService binder organisasjonsutkast
og filer, men skjemaet bruker ennå gammel utkastopprettelse.
Detalj/svar/nedlasting leveres delvis av pakkeeid viewer.
Privat personflyt er ikke ferdig.

«Eierskap» må skille logisk innsender/scope fra Salesforce OwnerId,
intern kø, record sharing og fil-/svarbinding.
En personhenvendelse må aldri arve tidligere valgt virksomhet.

## Eierskaps- og handlingsmatrise

| Område    | Vedtak som skal fylles ut                                                                            |
| --------- | ---------------------------------------------------------------------------------------------------- |
| Inquiry   | Serverbundet innsender, rolle/kontekst, eventuell kontakt, intern eier/kø, lesing/redigering/lukking |
| Thread    | Inquiry-relasjon, logisk scope, OwnerId, ekstern lesing/svar og intern behandling                    |
| Svar      | Binding til tråd, tillatte innsendere, lukket tråd, redigering/sletting og historikk                 |
| Filer     | Content-/eventuell legacy-filkontrakt, opplasting/kobling/nedlasting/sletting og direkte tilgang     |
| Varsling  | Privat/virksomhetskontaktpunkt, snapshot/aktuell adresse og retting                                  |
| Retensjon | Lagring, sletting og konsekvens for tråd/filer/kontaktpunkt                                          |

Ikke velg legacy `Attachment` som eneste filmodell uten å kontrollere
`lightning-file-upload`, Content-linkene og pakketjenestens kontrakt.

## Scope per brukerflyt

| Flyt                     | Utgangspunkt                                     | Vedtak som skal fylles ut                     |
| ------------------------ | ------------------------------------------------ | --------------------------------------------- |
| Gammel organisasjonsflyt | Bevares som regresjonsgrunnlag                   | Eventuelle godkjente sikkerhetsinnstramminger |
| Employer                 | Organisasjon, aktuell rettighet og serverbinding | Alle orgtråder eller innsenderbegrensning     |
| Partner                  | Godkjent representasjon og org                   | Flere representanter og tilbakekalling        |
| Private                  | Egen person, ingen org                           | Eksakt Inquiry-/tråd-/svar-/filscope          |
| Intern behandling        | Godkjente interne groups/sharing/permissions     | Kø, svarrett og lukking for personhenvendelse |

Intern admin-deling er ikke ekstern personautorisasjon.
Ingen automatisk kryssrolle-synlighet eller deling med alle representanter
skal legges til uten vedtak.

## Kontekst og bytte

- [ ] Autoritativ rolle/kontekst lagres av serveren, ikke klientstemplede felt.
- [x] En allerede startet innsending flyttes aldri til ny org; den kan fullføres
      i opprinnelig org etter bytte bare hvis ny serverkontroll godkjenner.
- [x] Oppretteren kan lese/redigere nytt, serverbundet utkast i opprinnelig
      kontekst etter bytte bare hvis ny serverkontroll godkjenner; det vises
      ikke i ny kontekst.
- [ ] Tråder flyttes ikke mellom personer/organisasjoner uten egen vedtatt handling.
- [ ] Lister/cache oppfriskes uten at gammel data blir synlig i ny kontekst.
- [ ] Rollback beskriver sikker videre oppfølging av sendte personhenvendelser.

## Servergrenser og tester

Oppretting/redigering/innsending krever vedtatt SUPPORT-operasjon og scope.
Liste/detalj/svar og filhandlinger krever egne vedtatte operasjonsgrenser.
Test godkjent bruker, annen person/org/rolle, direkte record-/fil-ID,
tilbakekalling, kildefeil, tom liste, lukket tråd og intern saksbehandlersvar.
Test faktisk Flow-/e-postkødata og ekstern minimumstilgang, ikke bare mocks.

## Godkjenning

| Ansvar                  | Vedtak / dato / ikke-sensitiv saksreferanse |
| ----------------------- | ------------------------------------------- |
| Produkt-/dialogeier     | Fyll ut                                     |
| Teknisk ansvarlig       | Fyll ut                                     |
| Tilgang/personvern      | Fyll ut                                     |
| Salesforce-/pakkeeier   | Fyll ut                                     |
| Kommunikasjonsansvarlig | Fyll ut                                     |

G3/G4/G5 er gates for L3–L4. G6 gjelder berørt binding i L1/L3.
Beslutningene 8. desember lukker brukerregelen for nye bundne L1-utkast og
påbegynt innsending. Eldre ubundne utkast kan bare gjenbrukes etter verifisering
av oppretter, opprinnelig virksomhet, status og filscope; ellers kreves nytt
utkast. Ingen automatisk massebinding eller migrering. Teknisk
binding/revalidering og kartlegging av kvalifiserende historiske utkast står igjen.
Se [register](open-questions.md), [teststrategi](risks-and-testing.md) og
[originalskjema](archive/2026-12-07/Meldings-eierskap%20og%20filtermodell%20er%20avklart.md).
