# L1 – Tekniske avvik og åpne verifiseringsgater

**Oppdatert:** 8. desember 2026  
**Status:** Analyse, ikke implementeringsgodkjenning.

Dette dokumentet registrerer tekniske avvik og forhold som må verifiseres før
L1 kan implementeres. Det er ikke funnet Git-mergekonflikter eller
motstridende brukerbeslutninger. Brukerbeslutningene står i
[beslutningsloggen](decision-log.md); dette dokumentet skiller dem fra
observerte kodeforhold og åpne verifikasjonskrav.

## 1. Bekreftet avvik mellom G6-beslutningen og dagens kode

**Besluttet atferd:** Oppretteren kan fortsette i opprinnelig
organisasjonskontekst etter kontekstbytte dersom serverens rettighets- og
scopekontroller fortsatt godkjenner hver handling. Utkast eller innsending
flyttes ikke til ny organisasjon.

**Observert kode/test:** `AAREG_MessageUploadService` kontrollerer at valgt
organisasjon fortsatt samsvarer med `User.LastUsedOrganization__c`.
Eksisterende tester forventer avslag ved oppdatering, innsending og
filoperasjon etter bytte. Dette er et implementasjonsavvik mot besluttet
atferd, ikke en ny beslutningskonflikt.

**Gjenstår:** Skill kontrollen ved opprettelse fra revalidering av et
serverbundet utkast i opprinnelig scope. Hver operasjon må fortsatt kontrollere
oppretter, status, lagret organisasjon, aktuell rettighet og filscope. Endre
ikke kode eller tester før implementering er godkjent.

Kilder: [AAREG_MessageUploadService](../../force-app/dialog/classes/AAREG_MessageUploadService.cls),
[AAREG_MessageUploadServiceTest](../../force-app/tests/classes/dialog/AAREG_MessageUploadServiceTest.cls).

## 2. Søknadsrelatert støtte går utenom den nye utkast-/filflyten

L1 omfatter nå både generell støtte og «Søknad under behandling».

**Observert kode:**

- Skjemaet kan opprette et midlertidig Inquiry-utkast og laste opp filer dit.
- Søknadsgrenen oppretter i stedet en Thread direkte knyttet til valgt
  Application; den ferdigstiller ikke utkastet og sender ikke den nye
  `uploadedFiles`-listen.
- LWC-kallet inkluderer `inquiryType` og `files`, mens Apex-metoden
  `createThreadForApplication` har parametere for `userId`,
  `relatedApplicationId`, `description` og `subject`. Virkningen av de
  ekstra klientfeltene må avklares/testes før klient-/serverkontrakten endres.

**Besluttet mål:** Bevar søknadskoblingen og knytt søknadsgrenens vedlegg til
Thread etter servervalidering av at filene tilhører oppretterens bundne
utkast.

**Gjenstår:** Kontroller valgt søknads-ID mot opprinnelig virksomhet og
brukerens eksisterende tilgang. `SUPPORT` alene skal ikke gi søknadstilgang.
Sørg for at feil i innsending ikke etterlater filer på et ubrukt utkast eller
viser suksess uten at tråden og vedleggene er opprettet riktig.

Kilder: [aareg_contactSupportForm.js](../../force-app/main/default/lwc/aareg_contactSupportForm/aareg_contactSupportForm.js),
[AAREG_contactSupportController](../../force-app/dialog/classes/AAREG_contactSupportController.cls).

## 3. Vedleggsforelder og viewer-/tilgangsgrense

Thread er valgt som mål for søknadsrelaterte vedlegg. Den lokale
`crm-thread-view`-mappen inneholder bare en referanse-README, ikke viewerens
implementasjon. Det kan derfor ikke bekreftes fra repoet om viewer og faktisk
tilgangsmodell viser filer koblet til Thread.

**Verifiseringsgate før implementering:** Pakkeeier-/integrasjonstest må
bekrefte at Thread-filer kan vises og håndteres av riktige brukere, uten å
åpne tilgang til andre søknader eller organisasjoner. Hvis grensen ikke støtter
valgt kontrakt, stopp og avklar endret løsningsforslag før kodeendring.

Dette er en åpen verifisering, ikke en motstridende beslutning.

## 4. Eksisterende filmetoder gir ikke nok utkast-/filbevis

- `enrichUploadedFiles` validerer utkast når målposten er `Inquiry__c`, men
  verifiserer ikke at hvert dokument i input-listen faktisk tilhører det
  utkastet og oppretteren før kobling. En Thread-ID følger ikke den
  Inquiry-spesifikke valideringen.
- `deleteFiles` sletter `ContentDocument`, ikke bare koblingen til det aktuelle
  utkastet. Den kan derfor ikke uten videre brukes som «fjern vedlegg fra dette
  utkastet»-operasjon.
- Generell innsending ferdigstiller Inquiry og kobler/beriker filer i et
  separat Apex-kall. Feil i det siste kallet kan gi en ferdigstilt henvendelse
  uten forventet filkobling.
- UI viser grense på ti filer og tillatte filtyper. Serverhåndheving av begge
  grenser er ikke påvist og må verifiseres.

**Gjenstår:** Definer en serverkontrollert filkontrakt som binder dokument,
oppretter, utkast og måltråd; begrenser sletting til forventet scope; og gir
tydelig feil ved delvis fullføring. Ikke bruk eksisterende filmetoder uendret
som bevis på denne kontrakten.

Kilde: [AAREG_contactSupportController](../../force-app/dialog/classes/AAREG_contactSupportController.cls).

## 5. Eldre ubundne utkast

**Besluttet:** Gjenbruk bare når serveren kan verifisere oppretter, opprinnelig
virksomhet, status og filscope. Ellers kreves nytt utkast. Ingen automatisk
massebinding eller migrering.

**Gjenstår:** Kartlegg om autoritativ serverhistorikk finnes for hvert vilkår.
Hvis ett vilkår ikke kan dokumenteres, klassifiser utkastet som ikke
verifiserbart og krev nytt utkast.

## 6. Status og neste verifisering

| Forhold                                            | Status                                        | Neste nødvendige steg                                    |
| -------------------------------------------------- | --------------------------------------------- | -------------------------------------------------------- |
| G6: opprinnelig kontekst etter bytte               | Kode/test avviker fra besluttet atferd        | Design og atferdstest etter implementeringsgodkjenning   |
| Søknadsgren og klient-/serverkontrakt              | Avvik observert                               | Avklar API-kontrakt og autoriser valgt søknad            |
| Thread som vedleggsforelder                        | Mål besluttet; viewer/tilgang ikke verifisert | Pakkeeier-/integrasjonsevidens                           |
| Filbinding og sletting                             | Eksisterende metodekontrakt utilstrekkelig    | Servervalidert scope for opplasting, kobling og fjerning |
| Eldre ubundne utkast                               | Policy besluttet; historikk ikke kartlagt     | Kartlegg bevis, ellers krev nytt utkast                  |
| Ekstern minimumstilgang, feature flags og rollback | L1-gates gjenstår                             | Verifiser og dokumenter før samlet løsningsgodkjenning   |

Ingen kode, metadata eller orgkonfigurasjon er endret som del av denne
analysen. Ingen Apex- eller orgtester er kjørt.
