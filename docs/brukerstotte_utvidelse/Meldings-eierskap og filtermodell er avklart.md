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

### Beslutning for innsendte arbeidsgiverhenvendelser

Oppdragsgiver besluttet 8. desember 2026 at representanter med nødvendig
meldingsrettighet for samme virksomhet skal kunne lese innsendte
arbeidsgiverhenvendelser. Serverkontroll og nødvendige delingsregler gjelder.
Oppdragsgiver besluttet senere samme dag at representanter med nødvendig
svarrett for samme virksomhet også skal kunne svare i en åpen tråd etter ny
serverkontroll. Dette omfatter ikke uferdige utkast og avgjør ikke filtilgang.
Eksakt rettighetsgrunnlag og effektiv lese-/svartilgang i liste og viewer må
fortsatt avklares og verifiseres; dagens organisasjonsfilter er ikke
tilstrekkelig bevis. Partner- og personflytene er fortsatt uavklart.

Oppdragsgiver besluttet også at representanter med nødvendig tilgang for samme
virksomhet skal kunne se og laste ned vedlegg som hører til en innsendt
arbeidsgiverhenvendelse, etter serverkontroll. Dette gir ikke automatisk tilgang
til andre søknadsfiler eller uferdige utkast. Opplasting og sletting etter
innsending er fortsatt åpne; rettigheter og faktisk viewer-/filtilgang må
avklares og verifiseres.

Oppdragsgiver besluttet senere samme dag at representanter med nødvendig
svarrett for samme virksomhet kan legge ved nye filer i sitt svar i en åpen
tråd etter serverkontroll. Sletting eller endring av allerede innsendte filer
er ikke avgjort. Nødvendig rettighetsgrunnlag, filbinding og faktisk viewer-
og tilgangsstøtte må avklares og verifiseres.

Oppdragsgiver besluttet også at eksterne representanter ikke kan slette
vedlegg som allerede er sendt inn. Feil håndteres gjennom Navs gjeldende
rutiner. Oppretteren kan fortsatt håndtere vedlegg i sitt eget uferdige
utkast. Endring av innsendte filer og interne sletteprosesser er ikke avgjort.

Oppdragsgiver besluttet senere at eksterne representanter heller ikke kan
endre eller erstatte innsendte filer. En korrigert fil kan sendes i et nytt
svar, mens originalen beholdes. Dette avgjør ikke Navs interne håndtering
eller hvilke arkiv- og personvernkrav som gjelder.

For arbeidsgiverens avtalte meldingshandlinger i L1 har oppdragsgiver besluttet
at hver av `nav_arbeidsforhold_aa-registeret-sok-tilgang`,
`nav_arbeidsforhold_aa-registeret-brukerstotte` og
`nav_arbeidsforhold_aa-registeret-innsyn-arbeidsgiver` for aktuell virksomhet
kan gi grunnlag for handlingen, med serverkontroll. De to første finnes i lokal
`MESSAGES`-metadata. Oppdragsgiver har lukket L1s rettighetsbeslutning uten
separat kontraktverifisering; faktisk Altinn-kontrakt er ikke verifisert, og
teknisk støtte gjenstår. Beslutningen endrer ikke rettighetsgrunnlaget for
støtteutkast.

Oppdragsgiver besluttet at de nye reglene for lesing, svar og vedlegg også
kan gjelde eldre innsendte arbeidsgiverhenvendelser når serveren kan
verifisere riktig virksomhet, aktuell rettighet, trådstatus og relevant
filbinding. Ingen automatisk migrering eller sletting er besluttet.
Kartlegging av historiske data og viewer gjenstår, og eksisterende tilgang ved
manglende verifisering er ikke avgjort.

Oppdragsgiver besluttet deretter at en handling stoppes i den nye flyten når
en nødvendig kontroll ikke kan bekreftes, med tydelig beskjed om å kontakte
Nav. Ingen data slettes eller migreres. Eksisterende tilgang i gammel flyt
endres ikke gjennom dette vedtaket; endringer der vurderes separat.

Oppdragsgiver besluttet at eksterne representanter ikke kan redigere sendte
meldinger. Korrigering kan sendes som nytt svar i åpen tråd når
serverkontrollene består. Sletting av meldinger, Navs interne håndtering og
faktisk viewerstøtte er fortsatt åpne.

Oppdragsgiver besluttet senere at eksterne representanter heller ikke kan
slette sendte meldinger selv. Ved feil kan brukeren sende en korrigering
eller kontakte Nav. Navs interne håndtering, eventuelle lovpålagte slettekrav
og faktisk viewerstøtte er fortsatt åpne.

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
