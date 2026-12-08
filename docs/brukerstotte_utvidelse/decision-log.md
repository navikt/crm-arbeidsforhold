# Endrings- og beslutningslogg

## 8. desember 2026 – Første utviklingsleveranse avgrenset til L1

**Besluttet av oppdragsgiver:** L1, arbeidsgiverens organisasjonsbundne
støtteutkast, vedlegg og innsending, legges til grunn som første
utviklingsleveranse. Relevante blokkere for L1 avklares først.

**Begrunnelse:** Avgrensningen gjenbruker eksisterende rettighetskilde og
serverbinding og reduserer avhengigheten til uavklart partnerkilde og personlig
dialog. Partner og privatperson inngår ikke i første utviklingsleveranse.
Kontaktmodellen ligger fast; søknads- og avtalefunksjonalitet skal ikke utvides
som del av L1.

**Påvirkning:** Leveranseplanen prioriterer L1 etter relevante L0-avklaringer.
Jira-forslagets E1/S2/S3 dekker fortsatt omfanget; ingen nye saker opprettes.
Eksisterende L1-risikoer og testscenarioer videreføres, men detaljert
operasjonsmatrise, akseptanse og rollback er ikke godkjent gjennom dette valget.

**Fortsatt åpent:** G2/G5/G6 for arbeidsgiver, gamle ubundne utkast,
server-/filkontrakt og relevante direkte innganger, flagg, test- og
rollbackkrav. Neste avklaring er L1s rettighets- og operasjonsmatrise.
G1 og personspesifikke beslutninger blokkerer ikke L1 med mindre et konkret
avhengighetsproblem påvises.

Dette er prioritering og avgrensning, **ikke implementeringsgodkjenning**.
Ingen kode, metadata eller orgkonfigurasjon er endret. Samlet løsningsforslag
for L1 skal fortsatt godkjennes uttrykkelig før implementering.
Gjeldende originaltekst er kopiert og kontrollert før dokumentendringene.

### Samme dag – Rettighetsgrunnlag for støtte i L1

**Besluttet av oppdragsgiver:** Behold begge eksisterende rettighetsgrunnlag
for arbeidsgiverens støtteflyt. Enten
`nav_arbeidsforhold_aa-registeret-sok-tilgang` eller
`nav_arbeidsforhold_aa-registeret-brukerstotte` for den aktuelle virksomheten
gir grunnlag for `SUPPORT`. Aktuell rettighet skal kontrolleres på serveren;
rollevalg og tidligere portaltilgang er ikke nok.

**Begrunnelse:** Bevar eksisterende støtteadgang uten å kreve en ny særskilt
brukerstøtterettighet av brukere som har søknadsrettighet.

**Påvirkning:** Delbeslutning i G2 for L1, ikke godkjenning av hele
operasjonsmatrisen. Ingen endring av rollemetadata er nødvendig for selve
rettighetsmappingen. Søknads-/avtalerettigheter og partner/person endres ikke.
E1/S2/S3 i Jira-forslaget er fortsatt dekkende; ingen nye saker eller varige
agentregler er nødvendige.

**Testkrav:** Gyldig bruker med bare søknadsrettighet og gyldig bruker med
bare brukerstøtterettighet skal begge kunne bruke den godkjente støtteflyten.
Manglende, tilbakekalt eller kun annen virksomhets rettighet skal avvises.
Teknisk kildefeil skal ikke gi tilgang.

**Fortsatt åpent:** Utkasteierskap og tillatte handlinger, filscope,
kontekstbytte, gamle utkast, minimumstilgang og øvrige L1-gates.
Neste avklaring er om bare oppretteren kan redigere og sende et utkast.
Ingen implementering eller ny testkjøring er utført ved beslutningen.

### Samme dag – Personlige støtteutkast i L1

**Besluttet av oppdragsgiver:** Bare oppretteren kan åpne, redigere og sende
et uferdig støtteutkast eller håndtere utkastets vedlegg. Dette gjelder også
når andre har støtteadgang for samme virksomhet. Oppretteren må fortsatt ha
aktuell rettighet for virksomheten.

**Begrunnelse:** Bevar eksisterende brukerbinding og et tydelig ansvar for
uferdig innhold. L1 innfører ikke deling, overtakelse eller samarbeid om utkast.
Konsekvensen er at en kollega ikke kan overta utkastet hvis oppretteren blir
utilgjengelig.

**Påvirkning:** Avgrenser G2/G3 for utkast i L1, controller-/filkontrakt og
testakseptanse. Virksomhetens synlighet og svar på innsendte henvendelser er
fortsatt et separat, åpent spørsmål. Vedtaket etablerer ikke nye rettigheter
eller begrensninger for intern saksbehandling.

**Testkrav:** Oppretteren med aktuell virksomhetsrettighet kan utføre de
godkjente utkasthandlingene. En annen ekstern bruker med samme
virksomhetsrettighet kan ikke lese/redigere/sende utkastet eller håndtere
dets vedlegg, heller ikke ved direkte server- eller filkall.

E1/S2/S3 dekker fortsatt leveransen; ingen nye saker eller varige agentregler
er nødvendige. Kontekstbytte, gamle utkast, konkret filkontrakt og øvrige
L1-gates er fortsatt åpne. Ingen implementering eller ny atferdstest er kjørt.

### Samme dag – Pågående innsending ved kontekstbytte

**Besluttet av oppdragsgiver:** Hvis brukeren bytter valgt organisasjon eller
rolle etter at en innsending for organisasjon A er startet, kan den påbegynte
innsendingen fullføres for den opprinnelige organisasjonen dersom serverens
rettighets- og scopekontroller fortsatt godkjenner handlingen. Innsendingen
skal aldri flyttes eller knyttes til den nye organisasjonen.

**Begrunnelse:** Et brukergrensesnittbytte skal ikke endre konteksten til en
allerede startet handling. Samtidig gir ny serverkontroll et eksplisitt
stoppunkt dersom brukerens tilgang eller utkastets status ikke lenger tillater
fullføring.

**Avgrensning:** Beslutningen gjelder en allerede startet innsending. Den
avgjør ikke om brukeren kan fortsette å lese eller redigere et utkast etter
bytte, hvordan eldre ubundne utkast håndteres, eller hvordan serveren
identifiserer og kontrollerer innsendingens opprinnelige kontekst. Disse
forholdene og den konkrete fil-/serverkontrakten gjenstår.

**Påvirkning:** G6 er delvis lukket for den aktuelle L1-atferden.
L1-testkravene skal bevise fullføring bare i opprinnelig scope når
serverkontrollene består, avslag når de ikke består, og at ingen data eller
filer kobles til ny organisasjon. L1-plan og teknisk spesifikasjon er
oppdatert. Dette er ikke implementeringsgodkjenning; ingen kode, metadata,
orgkonfigurasjon eller tester er endret/kjørt.

### Samme dag – Videre redigering av utkast etter kontekstbytte

**Besluttet av oppdragsgiver:** Oppretteren kan fortsette å lese og redigere et
uferdig utkast i den opprinnelige organisasjonskonteksten etter å ha byttet
valgt organisasjon eller rolle, dersom serverens rettighets- og scopekontroller
fortsatt godkjenner hver handling. Utkastet blir ikke synlig under den nye
organisasjonen, og eier eller kontekst endres ikke.

**Begrunnelse:** Brukeren kan fortsette eget arbeid uten at et UI-kontekstbytte
overfører utkast eller vedlegg. Oppretterbinding og ny serverkontroll begrenser
tilgangen til opprinnelig scope.

**Avgrensning:** Dette gjelder nye L1-utkast opprettet med serverbinding.
Eldre ubundne utkast krever egen overgangsregel. Den tekniske løsningen må
støtte trygg retur til opprinnelig kontekst uten at klientlagring blir
autorisasjonsbevis.

**Påvirkning:** G6 er avklart for brukeratferd for både videre redigering og
allerede startet innsending. L1 må teste tilgang i opprinnelig scope, avslag
ved endret/tilbakekalt rettighet og manglende synlighet i ny kontekst.
Teknisk kontrakt, gamle utkast og øvrige L1-gates gjenstår. Ingen kode,
metadata, orgkonfigurasjon eller tester er endret/kjørt.

### Samme dag – Overgang for eldre ubundne støtteutkast

**Besluttet av oppdragsgiver:** Eldre, ubundne utkast kan bare brukes videre
dersom serveren pålitelig kan verifisere oppretter, opprinnelig virksomhet,
utkaststatus og vedleggenes scope. Hvis ett av disse forholdene ikke kan
verifiseres, må brukeren starte et nytt utkast.

**Begrunnelse:** Bevar brukerarbeid der eierskap og organisasjons-/filscope kan
fastslås, men ikke la historiske data omgå den nye serverbindingen.

**Avgrensning:** Ingen automatisk massebinding eller migrering av gamle utkast.
Utkast som ikke kvalifiserer, skal ikke gjenbrukes i L1. Beslutningen endrer
ikke gammel datalagring eller sletter eldre poster.

**Påvirkning:** L1 må kartlegge hvilke eldre utkast som kan verifiseres og teste
både sikker gjenopptakelse og avslag ved manglende/uklar eier, virksomhet,
status eller filbinding. Den tekniske kriterielisten og håndteringen av gamle
poster som ikke kvalifiserer, må dokumenteres før implementering. Ingen kode,
metadata, orgkonfigurasjon eller tester er endret/kjørt.

### Samme dag – Søknadsrelatert brukerstøtte inngår i L1

**Besluttet av oppdragsgiver:** L1 omfatter også støttehenvendelser av typen
«Søknad under behandling». Henvendelsen skal fortsatt knyttes til riktig
søknad, og denne grenen skal følge samme serverkontroll og ha en avklart
vedleggsflyt som den generelle støttehenvendelsen.

**Begrunnelse:** Begge brukerreisene ligger i samme eksisterende skjema.
Å la søknadsgrenen stå aktiv med egen, uavklart server-/filkontrakt ville gi
ulik beskyttelse innenfor samme L1-funksjon.

**Observert teknisk gap:** Gjeldende LWC oppretter et midlertidig Inquiry-utkast,
men ved «Søknad under behandling» går innsendingen via
`createThreadForApplication` i stedet for å ferdigstille utkastet. Den nye
`uploadedFiles`-listen sendes ikke i denne grenen. Dermed må L1 sikre at
vedlegg ikke blir liggende på et ubrukt utkast, og at tråden beholder
søknadskoblingen.

**Fortsatt åpent:** Serverkontroll av valgt søknad mot opprinnelig virksomhet
og brukerens eksisterende søknadstilgang. Oppdragsgiver besluttet at vedlegg
fra denne grenen skal knyttes til den opprettede Thread-posten, etter
servervalidering av at filene tilhører oppretterens bundne utkast. Dette er
L1-målkontrakten, men implementering blokkeres til pakkeeier-/integrasjonstest
bekrefter at viewer og tilgangsmodell støtter Thread-filer. Ingen kobling eller
lesetilgang skal antas før den er verifisert. Ingen kode, metadata,
orgkonfigurasjon eller tester er endret/kjørt.

## 7. desember 2026 – Avstemming etter merge fra main

**Besluttet av oppdragsgiver:**

- Gjenbruk godkjent kontaktmodell og eksisterende portal.
- Gjennomfør analyse/dokumentoppdatering uten funksjonell implementering.
- Relevante eksisterende dokumenter kan oppdateres med originalkopi først.
- Svar og ny/oppdatert dokumentasjon skal være på bokmål.
- Windows VS Code-task og lokal CLI 2.160.6 kan brukes til denne avgrensede,
  lesende scratch-verifiseringen. Dette er ikke et generelt CLI-/vertsunntak.

**Observert:**

- Main har allerede kontaktmodell, portal, rollemetadata, tre sider,
  utkastbinding, Experience-auto-deploy og oppdatert intern sharing.
- Støtteskjemaet bruker ennå gammel utkastopprettelse. Validering er delvis
  koblet, men personlig støtte-/dialogkjede og partnerkilde er ikke ferdige.
- Partnerens metadata er kopiert fra arbeidsgiver. Private har ingen
  tjenestecapabilities. Formell ADR-status avviker fra godkjent modellretning.
- `LastUsedOrganization__c` er fortsatt del av organisasjonsflyten også for
  arbeidsgiver/partner; det er ikke privat autorisasjon.

**Dokumentendringer:**

- Oppdatert situasjonsanalyse, gap-analyse, teknisk spesifikasjon,
  kontakt-/adressemateriale og beslutningsregister.
- Inkrementell L0–L6-plan med godkjenning, tester og rollback per leveranse.
- Jira-forslag uten issueoppretting; avklaring mot GitHub som system of record.
- Historiske analyser/skjemaer avstemmes slik at gamle antakelser ikke blir fasit.
- Originaler lagres i støtteområdets `archive/2026-12-07/` og kontaktmodellområdets
  `arkiv/2026-12-07/`.

**Ikke besluttet eller utført:**

- Partnerkilde, nye operasjonsrettigheter og persondialogens eierskap/varsling.
- Formell endring av ADR-status.
- Funksjonell kode-/metadataendring, pakke, deploy, publisering eller Jira-issue.

### Senere samme dag – Scratch-blokkering fjernet

Oppdragsgiver oppga forventet mål og ba om avstemming, Apex og dokumentoppdatering.
`AAREG_SCRATCH_ORG_ID` ble satt i godkjente Windows-task-prosesser, og
scratch-identitet/IsSandbox ble bekreftet. Ingen auth/default ble endret.

3 roller, 16 capabilities, 5 støtteflows, 9 produksjonsklasser og 8 testklasser
er avstemt. **68 Apex-tester bestått.** Metadata ble hentet i en midlertidig
sesjonsmappe, ikke produktkildene.

Alle 9 scratch-flagg er på uten pilotpermission. Community-permission har
2 avvik. Dette ble dokumentert, ikke endret eller godkjent som utrulling.
Faktisk sluttbruker-/viewer-/filtilgang og personkjede gjenstår.
Gjeldende tekst ble kopiert før denne evidensoppdateringen.

Se [beslutningsregisteret](open-questions.md) og
[verifiseringsrapporten](verifisering.md) for gjenværende gates og evidens.

## Historikk: 18. november 2026

Tidligere konsolidering samlet portal-/rollemodell, feilkontrakter og
avklaringsgates. Den var et forslag basert på daværende materiale.
Originalen er bevart i [arkivet](archive/2026-12-07/decision-log.md).

Antakelsen «LastUsedOrganization bare for virksomhetsrepresentant» og
generelle gates for ny ACR-/e-postmodell er erstattet av dagens kodegrunnlag
og den godkjente kontaktmodellen. Historikken er ikke ny produkteiergodkjenning.
