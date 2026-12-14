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

### Status 9. desember – avgrenset redigering

Oppdragsgiver godkjente den foreslåtte G6-retningen og en avgrenset
implementering før samlet L1-godkjenning, uten pilotaktivering. Som første
skive bruker redigering av et serverbundet utkast nå den lagrede
organisasjonen ved ny rettighetskontroll, også etter organisasjonsbytte.
Oppslag av bindingen omgår deling bare for å kontrollere serverlagret
proveniens; selve oppdateringen krever fortsatt brukertilgang. Utkast,
binding og konto låses og kontrolleres før oppdateringen. Håndtering av
ubundne utkast er ikke endret.

En ny atferdstest feilet først i en ikke-permanent scratch-validering.
Etter endringen bestod valideringen med 39 tester, inkludert redigering
etter bytte, manglende rettighet for opprinnelig virksomhet og en synlig
henvendelse med skjult binding. Ingen metadata ble deployet permanent.

**Fortsatt åpent:** Skjemaet oppretter ennå ikke serverbundne utkast.
Filoperasjoner og innsending bruker fortsatt den tidligere
kontekstkontrollen; filproveniens, sikker innsending, faktisk to-fane-flyt
og samtidighet er ikke verifisert. Skiven er derfor ikke en komplett
implementering eller lukking av G6.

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

9. desember besluttet oppdragsgiver at vedlegg skal vises ved meldingen de
   tilhører. Thread-tilknytning alene dokumenterer ikke hvilken melding et
   vedlegg tilhører. En pålitelig meldingskobling og visning uten endringer i
   pakkeeid kode må derfor avklares i tillegg til Thread-tilgangen.

    For eldre vedlegg i brukerstøtte uten sikker meldingskobling har
    oppdragsgiver valgt separat visning som «Eldre vedlegg – melding ukjent»,
    forutsatt verifiserbar filproveniens og sikker tilgang. Ingen
    meldingstilhørighet skal gjettes.

**Verifiseringsgate før implementering:** Pakkeeier-/integrasjonstest må
bekrefte at Thread-filer kan vises og håndteres av riktige brukere, uten å
åpne tilgang til andre søknader eller organisasjoner. Hvis grensen ikke støtter
valgt kontrakt, stopp og avklar endret løsningsforslag før kodeendring.

Dette er en åpen verifisering, ikke en motstridende beslutning.

### Kildeundersøkelse av meldingsviseren

Experience-siden bruker `crmMessagingCommunityThreadViewer`. Kildeundersøkelse
av [komponenten i crm-henvendelse](https://github.com/navikt/crm-henvendelse/blob/e2fe672df7747edb3ed475ee0b58189574847d6b/force-app/main/default/external-components/lwc/crmMessagingCommunityThreadViewer/crmMessagingCommunityThreadViewer.html)
viser en meldingsliste og et tekstfelt for svar, men ingen synlig filopplasting
eller vedleggsvisning i komponenten og dens undersøkte meldingskomponenter.
[Apex-metoden for meldingslisten](https://github.com/navikt/crm-henvendelse/blob/e2fe672df7747edb3ed475ee0b58189574847d6b/force-app/main/default/classes/CRM_MessageHelperExperience.cls)
henter meldingsfelt, ikke en vedleggsliste. Svarkallet tar tråd-ID og tekst,
ikke filer.

Dette er kildeobservasjoner fra den undersøkte revisjonen, ikke bevis for
hvilken kode som er installert i scratch-org eller for effektiv tilgang.
Undersøk pakkeversjonen og mulige andre komponenter med pakkeeier, og test
filvisning, svarvedlegg og direkte tilgang før løsningen godkjennes. Det er
ikke grunnlag for å anta at Thread-kobling alene oppfyller vedleggskravet.

### Lesende avstemming mot scratch

En lesende kontroll mot verifisert scratch-org fant `crm-henvendelse`
versjon `0.209.0.2`. Den installerte `CRM_MessageHelperExperience` inneholder
metodene for meldingsliste og tekstsvar, men ingen referanser til
`ContentDocument`, `ContentVersion` eller `ContentDocumentLink`. De fire
ressursene til `crmMessagingCommunityThreadViewer` ble også undersøkt: svarkall
er til stede, men ingen direkte referanse til filopplasting eller disse
filobjektene ble funnet.

Kontrollen er et kilde- og metadatafunn, ikke en test av brukerreisen.
Underkomponenter, eventuell separat filvisning og faktisk tilgang til
trådfiler er ikke verifisert. Den avklarer heller ikke hvordan vedlegg kan
legges til i svar. Verifiseringsgaten står derfor fortsatt åpen. Ingen
orgdata eller konfigurasjon ble endret.

### Videre scratch-kontroll av meldingsviseren

8. desember ble scratch-målet kontrollert på nytt gjennom den godkjente
   VS Code-vertsterminalen, med uavhengig identitetskontroll og bekreftet
   `IsSandbox=true`. Deretter ble installerte komponentressurser lest uten å
   endre data eller metadata:

- Viseren hadde fire ressurser. Ingen av dem inneholdt direkte referanser til
  Salesforce-filobjektene eller standard filopplaster/-filkort.
- Meldingscontaineren og de installerte komponentene for innkommende melding,
  utgående melding og meldingshendelse ble undersøkt på samme måte. Ingen
  direkte filreferanser ble funnet i deres ressurser heller.
- Én aktiv syntetisk portalbruker og én manuelt delt tråd for den syntetiske
  testvirksomheten ble funnet. Tråden hadde ingen direkte filkoblinger.
- I en separat nettleserkontroll åpnet den syntetiske brukeren denne tråden,
  og selve viewer-komponenten var synlig. Sesjonen ble holdt i minnet;
  eksterne kall utenfor Salesforce ble blokkert.

Dette er positiv evidens for at en viewer kan åpnes, men **ikke** for
vedleggsvisning, nedlasting, filopplasting i svar eller tilgang for en annen
representant. En komponentundersøkelse uten filreferanser beviser heller ikke
at ingen annen komponent eller mekanisme i nettstedet kan vise filer.
Testtråden manglet vedlegg, og kontrollen ble ikke utvidet med endringer på
eksisterende poster. Verifiseringsgaten for Thread-filer står fortsatt åpen.

### Scratch-test av fildeling

9. desember ble tre avgrensede Apex-tester kjørt i en ikke-permanent
   valideringsdeploy mot verifisert scratch-org. Testene brukte tre syntetiske
   Customer Community Plus-brukere, en syntetisk Thread og en syntetisk fil.
   To brukere fikk manuell lesedeling av tråden; den tredje fikk ikke slik
   deling. Ingen testdata eller testklasser ble lagret permanent.

- Standardkoblingen fra den internt opprettede filen fikk `ShareType=V` og
  `Visibility=InternalUsers`. Begge brukerne kunne lese tråden, men ingen av
  dem kunne lese filposten.
- Da testoppsettet endret koblingen til `Visibility=AllUsers`, kunne begge
  brukerne lese både filposten og det syntetiske filinnholdet gjennom SOQL i
  brukermodus. Brukeren uten tråddeling kunne ikke lese filposten.
- Da én manuell tråddeling ble fjernet, kunne den brukeren ikke lenger lese
  tråden eller filposten.
- Når samme fil i tillegg ble koblet til en annen tråd som var manuelt delt
  med den tredje brukeren, kunne vedkommende lese filposten uten tilgang til
  den opprinnelige tråden. Alle tre testene bestod.

Dette viser at Thread-kobling og trådtilgang alene ikke var tilstrekkelig i
testoppsettet, og at ekstern synlighet påvirket resultatet. Manuell deling er
ikke bevis på Altinn-rettighet eller den planlagte tilgangsmodellen.
Testen beviser heller ikke nettleservisning, direkte nedlasting, andre
filopprettingsmåter, tilbakekalling av Altinn-rettighet eller at andre filkoblinger er trygge.
En separat filkobling kan gi en alternativ tilgangsvei og må inngå i
tilgangs- og provenienskontrollen. `AllUsers` skal ikke tas i bruk uten
verifisering av disse grensene. Gaten er fortsatt åpen.

### Scratch-test av kobling til melding

En ikke-permanent valideringsdeploy mot verifisert scratch-org opprettet en
syntetisk tråd, melding og fil i en Apex-test. Den samme filen kunne kobles
både til tråden og direkte til meldingen med `ContentDocumentLink`. Testen
kontrollerte begge koblingene i systemmodus og bestod. Ingen testdata eller
testklasse ble lagret permanent.

Dette viser at den tekniske koblingen er mulig i det isolerte testoppsettet.
Denne testen beviser ikke tilgang for portalbrukere.

En separat ikke-permanent validering kjørte fire tester, inkludert de tre
tidligere kontrollscenarioene. Det nye scenarioet koblet samme fil til både
tråden og meldingen, med `Visibility=AllUsers` på begge koblingene. To
syntetiske Customer Community Plus-brukere med manuell lesedeling av tråden
kunne lese filpost og filinnhold gjennom SOQL i brukermodus. En tredje bruker
uten tråddeling kunne ikke lese filposten. Etter at den ene tråddelingen ble
fjernet, kunne den brukeren ikke lenger lese tråden eller filposten. Alle fire
testene bestod.

Dette er bare evidens for dette syntetiske delingsoppsettet. Testen beviser
ikke Altinn-rettighet, tilbakekalling av slik rettighet, direkte nedlasting,
portalvisning, meldingslesing, filproveniens eller trygg sletting. Andre
filkoblinger kan gi alternative tilgangsveier. `AllUsers` er ikke godkjent
som produksjonsløsning. Gaten er fortsatt åpen.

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

### Bundet utkast og rekkefølge ved innsending

En konkret konsekvens av den eksisterende kallrekkefølgen må håndteres i
L1-forslaget:

1. Skjemaet kaller `createFinalInquiry` og venter på resultatet.
2. Metoden setter henvendelsens status til `New`.
3. Hvis skjemaet har opplastede filer, kaller det deretter
   `enrichUploadedFiles` med samme Inquiry-ID.
4. For et serverbundet utkast krever filmetoden via
   `validateDraftForUpdate` at status fortsatt er `Draft`.

Hvis den nåværende kallrekkefølgen brukes uendret for et bundet utkast,
vil filkallet derfor avvises når status er `New`. Innsendingen kan allerede
være fullført i det første serverkallet. Dette er utledet fra koden, ikke
verifisert som en sammenhengende brukerreise. Dagens skjema oppretter
fortsatt et eldre, ubundet utkast, så funnet er ikke bevis for at alle
dagens innsendinger feiler.

Eksisterende tester dekker separat at et bundet utkast kan ferdigstilles til
`New`, og at filkobling avvises ved organisasjonsbytte. De dokumenterer ikke
denne samlede rekkefølgen. L1 trenger en testbar innsending som håndterer
status, filbinding og feil som én avklart kontrakt, uten å melde suksess ved
delvis fullføring.

Kilder: [skjemaets innsending](../../force-app/main/default/lwc/aareg_contactSupportForm/aareg_contactSupportForm.js),
[utkastvalidering](../../force-app/dialog/classes/AAREG_MessageUploadService.cls) og
[eksisterende tester](../../force-app/tests/classes/dialog/AAREG_MessageUploadServiceTest.cls).

## 5. Eldre ubundne utkast

**Besluttet:** Gjenbruk bare når serveren kan verifisere oppretter, opprinnelig
virksomhet, status og filscope. Ellers kreves nytt utkast. Ingen automatisk
massebinding eller migrering.

**Gjenstår:** Kartlegg om autoritativ serverhistorikk finnes for hvert vilkår.
Hvis ett vilkår ikke kan dokumenteres, klassifiser utkastet som ikke
verifiserbart og krev nytt utkast.

### Kildegrunnlag og praktisk overgang

Den gamle opprettelsen leser organisasjonsnummer fra `LastUsedOrganization__c`
for en bruker-ID mottatt av klienten. Nummeret lagres i et valgfritt
tekstfelt uten felthistorikk i repoets metadata. Community-permission har
redigeringstillatelse for både dette feltet og konto-oppslaget; faktisk
skrivetilgang avhenger også av brukerens øvrige tilgang. Feltverdiene alene
beviser derfor ikke uforanderlig opprinnelig virksomhet. Dette utelukker ikke
at andre autoritative kilder kan finnes.

Dagens skjema beholder utkast-ID i komponentens tilstand. I den undersøkte
komponenten er det ikke funnet lagring eller gjenopptakelse etter sidelasting.
Den nåværende valideringen lar ubundne utkast følge gammel autorisasjonsvei;
den oppfyller ikke i seg selv den besluttede L1-verifiseringen.

Oppdragsgiver har bekreftet nytt utkast i L1 når nødvendig bevis mangler,
uten automatisk kopiering eller ekstra sletting fra overgangen. Eksisterende
daglig opprydding beholdes: Flow-kilden velger Draft-poster og sletter
tilknyttede hele dokumenter og utkastet. Hvilke historiske poster som faktisk
kan verifiseres, trygg gjenopptakelse, brukerbeskjed og tester er fortsatt
åpne.

Kilder: [støttekontrolleren](../../force-app/dialog/classes/AAREG_contactSupportController.cls),
[skjemaet](../../force-app/main/default/lwc/aareg_contactSupportForm/aareg_contactSupportForm.js),
[Community-permission](../../force-app/main/default/permissionsets/AAREG_CommunityPermission.permissionset-meta.xml)
og [oppryddings-Flowen](../../force-app/main/default/flows/AAREG_deleteDraftInquiriesANDrelatedDocuments.flow-meta.xml).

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

## 7. Videre analyse av L1-kontrakten

**Status:** Kildeanalyse og løsningsforslag, ikke implementeringsgodkjenning.
Den senere G6-beslutningen i [beslutningsloggen](decision-log.md) gjelder foran
eldre beskrivelser av stopp ved organisasjonsbytte.

### Grensen mellom skjema og server

- `beginDraft` er en intern Apex-metode, ikke et `@AuraEnabled`-endepunkt.
  Returobjektets felter er heller ikke annotert for LWC. Skjemaet kan derfor
  ikke bare importere metoden slik den står. Den eksisterende
  støttekontrolleren har klassetilgang i `AAREG_CommunityPermission` og er en
  mulig avgrenset klientgrense; input, resultat, feil og faktisk tilgang må
  spesifiseres og testes før den tas i bruk.
- `beginDraft` lager et tilfeldig token og lagrer bare hashen på batchen.
  Søk i lokal produktkode fant ingen validering av tokenet eller binding av
  opplastede filer til denne hashen. Tokenet er derfor ikke i seg selv bevis
  for at en fil tilhører et utkast.
- Skjemaet aktiverer opplastingskontrollen før opprettelsen av utkastet er
  fullført. Deaktiveringsregelen sjekker ikke om utkast-ID faktisk finnes,
  og feil ved opprettelse logges bare i nettleseren. Det gir et tidsvindu
  eller en feiltilstand der opplasteren kan være aktiv uten bekreftet
  utkastbinding. Faktisk nettleseratferd i denne tilstanden er ikke testet.
  Den nye flyten må holde opplasting utilgjengelig til nødvendig binding er
  bekreftet, og vise en tydelig feil hvis opprettelsen feiler.
- Batchoppslaget i `validateDraftForUpdate` skjer i en `with sharing`-klasse.
  En tom liste kan dermed ikke uten videre tolkes som bevis på at en binding
  ikke finnes. Reviewpunktet i
  [#1305](https://github.com/navikt/crm-arbeidsforhold/issues/1305) krever
  en test der utkastet er synlig, men batchen ikke er det, før bindingen
  aktiveres. Et bundet utkast må aldri behandles som ubundet på grunn av
  manglende innsyn i batchen.

Kilder: [utkasttjenesten](../../force-app/dialog/classes/AAREG_MessageUploadService.cls),
[støttekontrolleren](../../force-app/dialog/classes/AAREG_contactSupportController.cls)
og [permission-settet](../../force-app/main/default/permissionsets/AAREG_CommunityPermission.permissionset-meta.xml).

### Foreslått rekkefølge ved lagring og innsending

1. Finn den serverlagrede bindingen og kontroller innlogget oppretter.
   Kontroller deretter aktuell `SUPPORT` for bindingens opprinnelige
   virksomhet. Skille mellom tilgangsavslag og teknisk rettighetsfeil må
   bevares. Ingen senere valgt virksomhet skal erstatte bindingen.
2. Etter rettighetsoppslaget: lås og les utkastet på nytt, kontroller status,
   organisasjonsnummer og konto mot bindingen, og behold nødvendig vern
   gjennom skrivingen. Låsestrategi, samtidighet og relevante Flow-effekter
   må verifiseres i scratch; det er ikke bevis for at en foreslått lås
   alene løser alle kappløp.
3. Kontroller hver fil mot pålitelig opplaster- og utkastproveniens, inkludert
   eventuelle eksisterende delinger. Klientens ID-er eller token er ikke alene
   autorisasjonsbevis.
4. For generell innsending: opprett tråd og melding, håndter gyldige
   filkoblinger og ferdigstill utkastet i én avklart servertransaksjon.
   For søknadsgrenen: kontroller også faktisk søknadstilgang og at søknaden
   tilhører opprinnelig virksomhet, opprett søknadstilknyttet tråd og koble
   godkjente filer til Thread.
5. Ved feil skal transaksjonen ikke etterlate en delvis innsendt henvendelse
   eller vise suksess. En fil som allerede er lastet opp privat i en separat
   transaksjon, kan likevel bli liggende for kontrollert opprydding.

Dette er anbefalt kontrakt, ikke bevis for at eksisterende metoder oppfyller
den. Callout/DML-rekkefølge, feil og delvis fullføring må dekkes gjennom
offentlige controllergrenser. Alternativet med separat ferdigstilling og
etterfølgende filkall avvises for den nye flyten fordi første kall kan lykkes
mens det andre feiler.

### Søknadsvalg etter organisasjonsbytte

Skjemaet henter i dag søknadslisten gjennom en eksisterende controller som
bruker `LastUsedOrganization__c`. Etter bytte kan en ny innlasting derfor
vise søknader for B, selv om utkastet fortsatt er bundet til A. Listen er
ikke bevis på at en valgt søknad kan brukes i utkastet.

L1 trenger et støtteavgrenset oppslag og en serverkontroll som respekterer
den bundne virksomheten og brukerens eksisterende søknadstilgang. Hvordan dette
kan gjøres uten å endre søknadsløsningen, må verifiseres før løsningsforslaget
godkjennes. Ingen ny søknadstilgang følger av `SUPPORT`.

Kilder: [skjemaet](../../force-app/main/default/lwc/aareg_contactSupportForm/aareg_contactSupportForm.js)
og [søknadslisten](../../force-app/externalApplication/classes/AAREG_MyApplicationsController.cls).

### Daglig opprydding og filer på Thread

Repoets aktive daglige Flow velger `Draft`-henvendelser og sletter hele
`ContentDocument` for filer som fortsatt er koblet til utkastet. Hvis en
søknadsrelatert innsending bare legger til en Thread-kobling og lar samme fil
bli koblet til et ubrukt Draft, kan den eksisterende oppryddingen senere
slette hele filen, også for Thread. Dette er utledet fra Flow-kilden, ikke
bekreftet ved runtime-test.

L1 må sikre at en innsendt fil ikke forblir utsatt for denne oppryddingen,
og teste samtidig innsending/opprydding og feil under overgang. Ikke anta at
en ekstra Thread-kobling eller en vellykket filvisning er nok. Beslutningen
om å beholde dagens daglige utkastopprydding og 24-timersgrensen for private
restfiler er to forskjellige regler.

Kilde: [daglig utkastopprydding](../../force-app/main/default/flows/AAREG_deleteDraftInquiriesANDrelatedDocuments.flow-meta.xml).

### Verifiseringsgater før implementering

- Faktisk Experience Cloud-opplasting til privat mellomlagring, eierskapsbevis
  og trygg fjerning/opprydding ved avbrudd og samtidighet.
- Viewer og effektiv lesing/nedlasting av Thread-filer, inkludert annen
  autorisert representant, feil virksomhet og tilbakekalt rettighet.
- Serverbundet søknadsvalg for A etter bytte til B, uten endring i eksisterende
  søknadsløsning.
- Usynlig batch, direkte serverkall, eldre ubundne utkast, tilbakekalling,
  sperret/feilet rettighetskilde og dobbelt innsending.
- Lokal test og org-test gjennom faktisk controller og Flow, inkludert
  Thread, Message, filkoblinger og rollback ved feil. Historiske tester med
  trådopprettelse slått av er ikke tilstrekkelig bevis.

## 8. G2 – Innsynsrettighet for meldingshandlinger

Oppdragsgiver har lukket L1s beslutning om rettighetsgrunnlag uten krav om
separat verifisering av Altinn-kontrakten. Innsynsrettigheten for aktuell
virksomhet skal kunne gi de avtalte meldingshandlingene, men ikke adgang til
å opprette eller sende nye støtteutkast. Se [beslutningsloggen](decision-log.md).

I lokal metadata har arbeidsgivers `MESSAGES` mapping til søknads- og
brukerstøtteressursene, men ikke til innsynsressursen. En ikke-permanent
valideringsdeploy mot verifisert scratch-org kjørte en syntetisk test der
Altinn-svaret var simulert som `Access/Permit` bare for innsynsressursen.
Testen forventet `MESSAGES` uten `SUPPORT`, men feilet allerede på første
kontroll: rolleavgjørelsen var `DENIED` med `no-access`. Den negative
utkastkontrollen ble derfor ikke nådd. Ingen testklasse eller testdata ble
lagret permanent.

Dette bekrefter avviket i det testede oppsettet, ikke den reelle
Altinn-ressursens tekniske kontrakt. Én ekstra mapping er ikke i seg selv
bevis på sikker tilgang til tråd, svar eller fil. Rolleavgjørelsen kan spørre
flere ressurser, og scenariokatalogen avviser ukjente kombinasjoner; en
endring må derfor også testes mot eksisterende rettigheter, tekniske feil og
scenarioer. Faktisk kildekontrakt er ikke verifisert; operasjonelle
serverkontroller og samlet implementering er fortsatt åpne.

Kilder: [rolleavgjørelsen](../../force-app/contactModel/classes/AAREG_RoleAccessService.cls),
[utkasttjenesten](../../force-app/dialog/classes/AAREG_MessageUploadService.cls) og
[scenariokatalogen](../../force-app/integration/altinn/classes/AAREG_AltinnScenarioRepository.cls).

## 9. G5 – Meldingsfelt og ekstern minimumstilgang

Tidligere scratch-avstemming fant at `Message__c.CRM_Thread_Type__c` var
lesbart, men ikke redigerbart i `AAREG_CommunityPermission` i scratch, mens
repoets permission-sett angir begge deler. Dette er en forskjell i
konfigurasjon, ikke alene bevis på effektiv brukertilgang.

En ikke-permanent valideringsdeploy mot verifisert scratch-org kjørte fem
syntetiske Apex-tester. To nye tester brukte profilen `Customer Community Plus
User`, lisensen Customer Community Plus og permission-settet
`AAREG_CommunityPermission`:

- Feltet var lesbart, men ikke redigerbart for testbrukeren.
- Brukeren fikk manuell redigeringsdeling på en syntetisk tråd og kunne
  opprette en syntetisk melding uten å skrive feltet. Meldingen og feltet
  kunne deretter leses i brukermodus.

Alle fem testene bestod, inkludert tre eksisterende fildelingskontroller.
Ingen testdata eller testklasse ble lagret permanent. Testen bruker ikke
faktisk viewer, Altinn-kontroll, støttecontrollerens innsending eller
produksjonsrettigheter. Den viser derfor ikke at den reelle brukerreisen
fungerer, at skrivetilgang aldri trengs, eller at G5 er lukket. Ingen
permission eller eksisterende søknadsløsning ble endret.

Kilder: [Community-permission](../../force-app/main/default/permissionsets/AAREG_CommunityPermission.permissionset-meta.xml),
[støttekontrolleren](../../force-app/dialog/classes/AAREG_contactSupportController.cls)
og [tidligere scratch-avstemming](verifisering.md).

## 10. Trådliste – aktuell rettighet og organisasjonskontekst

En ikke-permanent valideringsdeploy mot verifisert scratch-org kjørte fem
syntetiske tester. Fire bestod; testen som krevde avslag på trådlisten ved
simulert tilbakekalt rettighet feilet. En Community Plus-bruker hadde manuell
lesedeling på en tråd i valgt virksomhet. En separat rolleavgjørelse fikk
simulert `Deny` fra rettighetskilden og returnerte `DENIED/no-access`, men
listecontrolleren returnerte likevel tråden og gjorde ingen ny kontroll mot
den simulerte rettighetskilden.

Testen viser avviket under de angitte forutsetningene, ikke faktisk
Altinn-tilbakekalling eller at meldinger og vedlegg kan åpnes. Salesforce
`with sharing` gjelder fortsatt; testen forutsatte eksisterende tråddeling.
Ingen testklasse eller testdata ble lagret permanent.

Listecontrolleren bruker `LastUsedOrganization__c` fra bruker-ID sendt av
klienten og et cachebart svar. Den nye rolleflyten lagrer derimot valgt
organisasjon i nettleserens sesjonskontekst. Disse er ikke dokumentert som
samme verdi. Listekomponenten oppfrisker ved åpning av en tråd, men det er
ikke påvist at organisasjonsbytte eller tilbakekalling oppfrisker listen.

Den eksisterende forsiden bruker også det offentlige listekallet. En ny
L1-kontroller alene hindrer derfor ikke direkte kall til den gamle grensen.
Hvordan gammel grense og pilotbrukere skal håndteres uten uønskede endringer
i eksisterende flyt må avklares før implementering. Kontrollen må også støtte
alle tre besluttede meldingsressurser, uten å gi innsynsrettigheten
`SUPPORT`. Liste, viewer, detalj, svar og filer må verifiseres separat.

Oppdragsgiver har deretter godkjent at gammel listegrense sikres for
pilotbrukere, med uendret gammel oppførsel når L1 er av. En avgrenset
regresjonstest for avslag på det gamle kallet feilet først, og alle 11 tester
i testklassen bestod etter en midlertidig sperre i en ikke-permanent
valideringsdeploy. Sperren er ikke beholdt i produktkoden: det finnes ennå
ingen trygg erstatningsliste, og de aktuelle kontaktmodellflaggene brukes
også av eksisterende funksjoner. Sperren alene kunne stanse listen for
eksisterende brukere.

Community-permission angir dessuten at `Thread__c.CRM_Account__c` kan
redigeres. Effektiv skrivetilgang avhenger av øvrige rettigheter og sharing,
men feltet alene er ikke bevis på uforanderlig opprinnelig virksomhet.
Permission-settet angir også redigering av trådens referanse til tilhørende
post, henvendelsens status og organisasjonsfelt samt søknadens kontofelt.
Disse feltene alene dokumenterer derfor heller ikke en uforanderlig binding.
Den servereide opplastingsbatchen binder en ny henvendelse til virksomhet,
men dagens skjema bruker ikke denne opprettelsen, og en trådreferanse som
kan endres er ikke i seg selv bevis for at tråden tilhører batchen.
Før listen kan kobles på må opprinnelig scope og innsendt status kunne
verifiseres, inkludert eldre henvendelser og søknadsrelaterte henvendelser.
Innsynsressursen mangler fortsatt i `MESSAGES`-metadata. Ingen ny liste eller
pilot er aktivert; avviket er fortsatt åpent.

Kilder: [listecontrolleren](../../force-app/dialog/classes/AAREG_MyThreadsController.cls),
[listekomponenten](../../force-app/main/default/lwc/aareg_myThreads/aareg_myThreads.js),
[eksisterende forside](../../force-app/externalAccess/lwc/aareg_home/aareg_home.js),
[rollekonteksten](../../force-app/contactModel/lwc/aaregPortalContext/aaregPortalContext.js)
[rolleavgjørelsen](../../force-app/contactModel/classes/AAREG_RoleAccessService.cls)
[Community-permission](../../force-app/main/default/permissionsets/AAREG_CommunityPermission.permissionset-meta.xml),
[utkastbindingen](../../force-app/dialog/classes/AAREG_MessageUploadService.cls) og
[støtteskjemaet](../../force-app/main/default/lwc/aareg_contactSupportForm/aareg_contactSupportForm.js).
