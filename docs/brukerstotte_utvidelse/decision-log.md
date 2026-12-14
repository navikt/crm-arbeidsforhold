# Endrings- og beslutningslogg

## 9. desember 2026 – Pålogging fra direkte støttelenke i L1

**Besluttet av oppdragsgiver:** En bruker som åpner en direkte intern
støttelenke uten å være innlogget, skal etter pålogging kunne fortsette til
den opprinnelige siden når lenken er gyldig. Før innhold vises må serveren
kontrollere aktuell virksomhet og nødvendig rettighet. Ved avslag eller
ugyldig retur skal brukeren få en trygg beskjed. Vilkårlige eksterne
returadresser tillates ikke.

**Avgrensning:** Dette gjelder L1s brukerstøtte og endrer ikke
søknadsløsningen. En lenke eller returadresse gir ikke datarettighet.

**Teknisk status:** Produktregelen er besluttet, men faktisk pålogging,
publisert retur, operativ tilgangskontroll og håndtering av ugyldig retur er
ikke ende-til-ende-verifisert. To lokale portal- og rollesidetestsuiter
bestod med 34 tester; de simulerer serverresultater og beviser ikke
påloggingsreisen. G7 er fortsatt teknisk åpen. Beslutningen aktiverer ikke
pilot og er ikke godkjenning av kode- eller konfigurasjonsendringer.

## 9. desember 2026 – Praktisk overgang for eldre utkast

**Bekreftet av oppdragsgiver:** I den nye L1-flyten må brukeren starte et nytt
utkast når oppretter, opprinnelig virksomhet, status eller filscope ikke kan
dokumenteres sikkert. Ingen virksomhet eller filtilhørighet skal gjettes, og
vedlegg skal ikke kopieres automatisk. Eksisterende gammel flyt endres ikke
gjennom denne beslutningen.

**Opprydding:** Selve overgangen skal ikke starte ekstra sletting.
Oppdragsgiver har bekreftet at eksisterende daglig opprydding beholdes
uendret. Flowen i repoet velger Draft-poster og sletter tilknyttede hele
dokumenter og utkastet; beslutningen garanterer derfor ikke at gamle utkast
bevares. Ingen sletting eller Flow-endring er utført som del av avklaringen.

**Teknisk status:** Sikker verifisering, brukerbeskjed og tester gjenstår.
Dette er ikke implementeringsgodkjenning.

## 9. desember 2026 – Pilottillatelse for L1

**Besluttet av oppdragsgiver:** L1 skal gjenbruke eksisterende
kontaktmodell-pilottillatelse fremfor å innføre en separat L1-pilottillatelse.

**Avgrensning:** Pilottillatelsen gir ikke datarettighet; aktuell
virksomhetsrettighet og øvrige serverkontroller gjelder fortsatt. Tillatelsen
brukes også av andre kontaktmodellfunksjoner, blant annet synlighet for et
panel på søknadssider. Eksisterende tildelinger og virkninger må derfor
kartlegges før pilotstart. Søknadsløsningen skal ikke endres.

**Teknisk status:** Valget beviser ikke at L1-handlinger er avgrenset til
piloten eller kan stoppes enkeltvis. Flaggkonfigurasjon, direkte kall,
opprydding, stoppmekanisme og rollback må fortsatt avklares og testes.
Ingen tildeling, implementering eller pilotaktivering er godkjent her.

## 9. desember 2026 – G2-rettighetsgrunnlag for L1

**Besluttet av oppdragsgiver:** Lukk G2s beslutning om rettighetsgrunnlag for
arbeidsgiver i L1 ut fra oppdragsgivers bekreftelse, uten å kreve dokumentasjon
eller separat verifisering av Altinn-kontrakten for innsynsressursen som
forutsetning for å lukke beslutningen. Tidligere besluttede meldings- og
utkastrettigheter gjelder fortsatt.

Oppdragsgiver bekrefter innsynsressursen
`nav_arbeidsforhold_aa-registeret-innsyn-arbeidsgiver` for arbeidsgiver og
oppgir `nav_arbeidsforhold_aa-registeret-oppslag-samarbeidspartnere` for
samarbeidspartnere i brukerstøtte. Partnerens operasjoner og implementering
avklares i L2; bekreftelsen aktiverer ikke partnertilgang i L1.

**Teknisk status:** Den faktiske Altinn-kontrakten er ikke verifisert.
En simulert scratch-test viser at bare innsynsrettighet foreløpig gir avslag i
rolleavgjørelsen. Implementering, serverkontroller og testing er fortsatt
åpne. Denne beslutningen godkjenner verken implementering, live integrasjoner
eller pilotaktivering, og endrer ikke sikkerhets- og leveransegatene.

## 9. desember 2026 – Eldre vedlegg uten sikker meldingskobling

**Besluttet av oppdragsgiver:** Eldre vedlegg i brukerstøtte som tilhører en
tråd, men ikke kan knyttes sikkert til en melding, skal vises separat som
«Eldre vedlegg – melding ukjent».

**Avgrensning:** Visning forutsetter at sikker tilgang og filproveniens kan
verifiseres. Vedlegg skal ikke knyttes til en melding ved gjetning. Denne
beslutningen godkjenner verken en teknisk tilgangsmodell eller pilotaktivering.

## 9. desember 2026 – Visning av vedlegg ved meldingen

**Besluttet av oppdragsgiver:** Vedlegg skal vises ved meldingen de tilhører.

**Avgrensning:** Beslutningen endrer ikke kravet om sikker tilgang, den
tidligere beslutningen om Thread som vedleggsforelder eller grensen mot
eksisterende søknadsløsning og andre repoer. Det må finnes en pålitelig
kobling mellom fil og melding. Eldre filer uten verifiserbar meldingskobling
håndteres etter den separate beslutningen over.

**Påvirkning:** Undersøk meldings-/filmodellen og muligheten for å vise
vedlegg ved riktig melding uten å endre en pakkeeid komponent. Test effektiv
filtilgang og meldingskobling før løsningen godkjennes. Dette er ikke
implementerings- eller pilotgodkjenning.

## 8. desember 2026 – Grense mot søknadsløsningen

**Besluttet av oppdragsgiver:** Denne oppgaven skal ikke endre den eksisterende
søknadsløsningen. Funksjonelle endringer avgrenses til brukerstøtteløsningen
og Experience Cloud-løsningen i `crm-arbeidsforhold`.

**Begrunnelse:** Søknadsprosessen kan undersøkes som referanse uten at arbeid
med brukerstøtte utvider oppgaven til å endre søknader.

**Påvirkning:** L1s løsningsforslag og tester skal bevare eksisterende
søknadsatferd, også når felles komponenter berøres. Funn i søknadsløsningen
registreres separat og endres ikke gjennom denne oppgaven. Dersom ønsket
brukerstøtte ikke kan realiseres uten endringer i søknadsløsningen, stoppes
arbeidet og avklares med oppdragsgiver. Beslutningen er ikke
implementeringsgodkjenning.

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

### Samme dag – Lesetilgang til innsendte arbeidsgiverhenvendelser

**Besluttet av oppdragsgiver:** Representanter med nødvendig meldingsrettighet
for samme virksomhet skal kunne lese innsendte arbeidsgiverhenvendelser, med
serverkontroll og nødvendige delingsregler.

**Begrunnelse:** Virksomheten kan følge opp en innsendt henvendelse også når
innsenderen er fraværende. Dette innebærer at flere enn innsenderen kan lese
innholdet.

**Avgrensning:** Uferdige utkast er fortsatt bare tilgjengelige for oppretteren.
Beslutningen gjelder lesing av innsendte henvendelser; svarrett og filtilgang
er ikke avgjort. Nødvendig meldingsrettighet og faktisk tilgang gjennom liste
og viewer må avklares og verifiseres. Konto i trådlisten alene er ikke bevis på
effektiv tilgang.

**Påvirkning:** L1s løsningsforslag, testkrav og Jira-forslag må omfatte
autorisert lesing i samme virksomhet og avslag ved annen virksomhet eller
manglende rettighet. Samlet implementeringsgodkjenning gjenstår.

### Samme dag – Svarrett på innsendte arbeidsgiverhenvendelser

**Besluttet av oppdragsgiver:** Representanter med nødvendig svarrett for samme
virksomhet skal kunne svare i en åpen tråd for en innsendt
arbeidsgiverhenvendelse, etter ny serverkontroll.

**Begrunnelse:** Virksomheten kan følge opp dialogen ved innsenderens fravær.
Flere enn innsenderen kan dermed skrive på virksomhetens vegne.

**Avgrensning:** Dette endrer ikke regelen om at bare oppretteren kan bruke et
uferdig utkast. Filtilgang er fortsatt uavklart. Eksakt rettighetsgrunnlag,
trådstatus og faktisk støtte i viewer og tilgangsmodell må avklares og
verifiseres før løsningen kan godkjennes.

**Påvirkning:** L1s løsningsforslag og testkrav må dekke godkjent svar fra en
annen representant og avslag ved feil virksomhet, manglende eller tilbakekalt
rettighet og lukket tråd. Jira-forslaget er oppdatert. Dette er ikke
implementeringsgodkjenning.

### Samme dag – Lesetilgang til vedlegg etter innsending

**Besluttet av oppdragsgiver:** Representanter med nødvendig tilgang for samme
virksomhet skal kunne se og laste ned vedlegg som hører til en innsendt
arbeidsgiverhenvendelse, etter serverkontroll.

**Begrunnelse:** En representant kan følge opp hele henvendelsen ved
innsenderens fravær. Flere kan dermed lese innholdet i vedleggene.

**Avgrensning:** Beslutningen gir ikke automatisk tilgang til andre filer på en
tilknyttet søknad eller til uferdige utkast. Opplasting og sletting etter
innsending er ikke avgjort. Nødvendige rettigheter, faktisk fildeling og
viewerstøtte må avklares og verifiseres.

**Påvirkning:** L1s løsningsforslag og testkrav må dekke tilgang for en annen
autorisert representant og avslag ved annen virksomhet, manglende eller
tilbakekalt rettighet og filer utenfor henvendelsen. Dette er ikke
implementeringsgodkjenning.

### Samme dag – Nye vedlegg ved svar i åpen arbeidsgivertråd

**Besluttet av oppdragsgiver:** Representanter med nødvendig svarrett for samme
virksomhet skal kunne legge ved nye filer i sitt svar i en åpen tråd, etter
serverkontroll.

**Begrunnelse:** En kollega kan sende etterspurt dokumentasjon som del av
oppfølgingen. Vedleggene kan inneholde sensitiv informasjon og må beskyttes
som øvrige vedlegg i henvendelsen.

**Avgrensning:** Beslutningen gjelder ikke sletting eller endring av allerede
innsendte filer. Bare oppretteren kan bruke et uferdig støtteutkast og dets
vedlegg. Nødvendig rettighetsgrunnlag, filbinding og faktisk viewer- og
tilgangsstøtte må avklares og verifiseres.

**Påvirkning:** L1s løsningsforslag og testkrav må dekke vedlegg i svar fra en
autorisert representant og avslag ved feil virksomhet, manglende eller
tilbakekalt rettighet og lukket tråd. Dette er ikke
implementeringsgodkjenning.

### Samme dag – Sletting av innsendte vedlegg

**Besluttet av oppdragsgiver:** Eksterne representanter skal ikke kunne
slette vedlegg som allerede er sendt inn. Feil håndteres gjennom Navs
gjeldende rutiner.

**Begrunnelse:** Hindre at selvbetjent sletting endrer dokumentasjonen av en
innsendt henvendelse. Feilretting kan dermed kreve kontakt med Nav.

**Avgrensning:** Oppretteren kan fortsatt håndtere vedlegg i sitt eget
uferdige utkast. Beslutningen avgjør ikke endring av innsendte filer eller
interne sletteprosesser, og fastslår ikke hvilke arkiv- eller
personvernregler som gjelder.

**Påvirkning:** L1s løsningsforslag og testkrav må avvise eksterne
sletteforsøk etter innsending, også ved direkte filkall, uten å hindre
godkjent håndtering i eget utkast. Dette er ikke implementeringsgodkjenning.

### Samme dag – Endring av innsendte vedlegg

**Besluttet av oppdragsgiver:** Eksterne representanter skal ikke kunne endre
eller erstatte en fil som allerede er sendt inn. En korrigert fil kan sendes
i et nytt svar, mens den opprinnelige filen beholdes.

**Begrunnelse:** Bevar historikk og sporbarhet; saksbehandleren kan måtte
forholde seg til flere filer.

**Avgrensning:** Beslutningen gjelder ikke filer i uferdige utkast eller Navs
interne håndtering. Interne prosesser og eventuelle arkiv- og personvernkrav
er ikke avgjort her.

**Påvirkning:** L1s løsningsforslag og testkrav må avvise ekstern endring og
erstatning av innsendte filer, også ved direkte filkall, og teste at en
autorisert representant kan sende en ny fil i et svar i en åpen tråd. Dette er
ikke implementeringsgodkjenning.

### Samme dag – Rettighetsgrunnlag for meldingshandlinger i L1

**Besluttet av oppdragsgiver:** For arbeidsgiver skal hver av følgende
rettigheter for aktuell virksomhet kunne gi grunnlag for de avtalte
meldingshandlingene i L1: lesing av henvendelse og vedlegg, svar i åpen tråd
og nye vedlegg i svar:

- `nav_arbeidsforhold_aa-registeret-sok-tilgang`
- `nav_arbeidsforhold_aa-registeret-brukerstotte`
- `nav_arbeidsforhold_aa-registeret-innsyn-arbeidsgiver`

Serveren skal fortsatt kontrollere aktuell rettighet, virksomhet, trådstatus
og filscope. Ingen av rettighetene gir gjennom denne beslutningen automatisk
tilgang til andre søknadsfiler eller endrer beslutningen om rettighetsgrunnlag
for opprettelse av støtteutkast.

**Grunnlag og avgrensning:** Dagens lokale `MESSAGES`-metadata inneholder de
to første ressursene. Innsynsressursen er oppgitt av oppdragsgiver, men er ikke
funnet i den undersøkte lokale koden. Faktisk ressurskontrakt og teknisk
integrasjon er ikke verifisert. Den senere beslutningen lukker L1s
rettighetsgrunnlag uten krav om separat kontraktverifisering. Beslutningen er
ikke implementeringsgodkjenning.

Oppdragsgiver oppga også
`nav_arbeidsforhold_aa-registeret-oppslag-samarbeidspartnere` for
samarbeidspartnere i brukerstøtte. Operasjoner og teknisk kildekontrakt er
ikke avklart her; partneravklaringen ligger fortsatt i L2.

**Påfølgende kildegrunnlag:** Oppdragsgiver har sitert seksjonen
«Brukerstøtteløsningen» fra et
[SharePoint-dokument](https://navno.sharepoint.com/:w:/r/sites/DistribusjonslsningAaregisteret/_layouts/15/Doc.aspx?action=edit&sourcedoc=%7B9de495d0-c4bc-4772-86a0-515047781f92%7D&wdExp=TEAMS-TREATMENT&web=1).
Utdraget knytter innsynsressursen til arbeidsgiverhenvendelser og
oppslagsressursen til brukerstøtte for samarbeidspartnere. Dokumentet er ikke
lest direkte fordi det krever pålogging. Utdraget beskriver ikke tillatte operasjoner eller den tekniske
rettighetskontrakten. En senere beslutning lukker L1s rettighetsgrunnlag uten
å kreve separat kontraktverifisering for beslutningen. Partnerens operasjoner
avklares fortsatt for L2.

### Samme dag – Innsynsrettighet og nye støtteutkast

**Besluttet av oppdragsgiver:** For å opprette og sende nye støtteutkast i L1
beholdes de to tidligere rettighetsgrunnlagene: søknadsrettigheten eller
brukerstøtterettigheten for aktuell virksomhet. Innsynsrettigheten alene gir
ikke adgang til å starte eller sende nye støtteutkast.

**Begrunnelse:** Bevar den eksisterende grensen for nye støttehenvendelser.
Brukere med bare innsynsrettigheten kan etter den foregående beslutningen
utføre de avtalte meldingshandlingene når serverkontrollene består.

**Påvirkning:** Test innsynsrettigheten alene negativt for opprettelse og
innsending av nytt støtteutkast, samtidig som de avtalte meldingshandlingene
testes positivt når vilkårene er oppfylt. Dette er ikke
implementeringsgodkjenning.

### Samme dag – Eldre innsendte arbeidsgiverhenvendelser

**Besluttet av oppdragsgiver:** De nye reglene for lesing, svar og vedlegg kan
også gjelde eldre innsendte arbeidsgiverhenvendelser når serveren kan
verifisere riktig virksomhet, aktuell rettighet, trådstatus og relevant
filbinding.

**Begrunnelse:** Virksomheten kan følge opp eksisterende dialog uten å ha to
unødvendig forskjellige brukeropplevelser, samtidig som tilgang ikke bygger
på ubekreftet scope.

**Avgrensning:** Beslutningen innebærer ikke automatisk migrering eller
sletting. Hvilke eldre henvendelser som kan verifiseres, og hvordan eksisterende
tilgang håndteres når kontrollene ikke kan bekreftes, er fortsatt åpent.

**Påvirkning:** Kartlegg historiske data og viewerens kontrakt; test
verifiserbare eldre henvendelser og håndtering av uavklarte tilfeller når
denne håndteringen er besluttet. Dette er ikke implementeringsgodkjenning.

### Samme dag – Eldre henvendelse uten verifiserbar kontroll

**Besluttet av oppdragsgiver:** Hvis en nødvendig kontroll for en handling på
en eldre innsendt henvendelse ikke kan bekreftes, stoppes den aktuelle
handlingen i den nye flyten. Brukeren får en tydelig beskjed om å kontakte Nav.

**Begrunnelse:** Ubekreftet virksomhet, rettighet, trådstatus eller relevant
filbinding skal ikke gi tilgang. Enkelte eldre henvendelser kan dermed bli
utilgjengelige i den nye flyten.

**Avgrensning:** Ingen data slettes eller migreres gjennom beslutningen.
Eksisterende tilgang i gammel flyt endres ikke gjennom dette vedtaket;
eventuelle endringer der må vurderes separat.

**Påvirkning:** L1s løsningsforslag og testkrav må dekke hver nødvendig
kontroll, tydelig beskjed og avslag på den aktuelle handlingen ved manglende
verifisering. Faktisk historisk datagrunnlag og viewerstøtte må kartlegges.
Dette er ikke implementeringsgodkjenning.

### Samme dag – Redigering av sendte meldinger

**Besluttet av oppdragsgiver:** Eksterne representanter skal ikke kunne
redigere en melding etter at den er sendt. Korrigering kan sendes som et nytt
svar når tråden er åpen og serverkontrollene består.

**Begrunnelse:** Bevar samtalehistorikken. Små skrivefeil kan dermed ikke
rettes direkte i den sendte meldingen.

**Avgrensning:** Sletting av meldinger og Navs interne håndtering er ikke
avgjort gjennom beslutningen.

**Påvirkning:** L1s løsningsforslag og testkrav må avvise ekstern redigering
av sendte meldinger og teste korrigering som nytt svar for en autorisert
representant. Viewerens faktiske kontrakt må verifiseres. Dette er ikke
implementeringsgodkjenning.

### Samme dag – Sletting av sendte meldinger

**Besluttet av oppdragsgiver:** Eksterne representanter skal ikke kunne slette
sendte meldinger selv. Ved feil kan brukeren sende en korrigering eller
kontakte Nav.

**Begrunnelse:** Bevar samtalehistorikken. Brukeren kan ikke fjerne feil
innhold umiddelbart gjennom selvbetjent sletting.

**Avgrensning:** Beslutningen avgjør ikke Navs interne håndtering eller
eventuelle lovpålagte slettekrav.

**Påvirkning:** L1s løsningsforslag og testkrav må avvise eksterne
sletteforsøk på sendte meldinger, også ved direkte serverkall. Viewerens
faktiske kontrakt må verifiseres. Dette er ikke implementeringsgodkjenning.

### Samme dag – Tilbakerulling uten dokumentert sikkerhet

**Besluttet av oppdragsgiver:** Hvis en L1-handling ikke kan tilbakerulles med
dokumentert sikkerhet, stoppes bare den berørte handlingen midlertidig, og
brukeren får en tydelig beskjed. Øvrige trygge handlinger stenges ikke uten
grunn.

**Begrunnelse:** Ikke åpne en gammel vei med ukjente eller svakere kontroller
for å opprettholde tilgjengelighet. Den berørte handlingen kan bli
midlertidig utilgjengelig.

**Avgrensning:** Dette er en beredskapsregel, ikke en beslutning om å slå av
noe nå eller en godkjenning av endringer i eksisterende gammel tilgang.
Praktisk stoppmekanisme, ansvar, videre oppfølging og faktisk tilbakerulling
må fortsatt beskrives og verifiseres.

**Påvirkning:** L1s løsningsforslag, testkrav og Jira-forslag må omfatte trygg
stopp, tydelig beskjed og fortsatt tilgang til øvrige trygge handlinger.
Dette er ikke implementeringsgodkjenning.

### Samme dag – Første aktivering av L1

**Besluttet av oppdragsgiver:** L1 skal først aktiveres for en avgrenset
pilotgruppe før bredere aktivering.

**Begrunnelse:** En avgrenset pilot reduserer konsekvensene dersom problemer
oppdages. Den krever koordinering, og ikke alle får funksjonen samtidig.

**Avgrensning:** Beslutningen gjelder utrullingsretning, ikke aktivering nå.
Utvelgelse av pilotgruppe, faktisk aktiveringsmekanisme, ansvar og godkjenning
av pilotstart må fortsatt avklares og verifiseres.

**Påvirkning:** L1- og pilotplanen, testkrav og Jira-forslaget må dekke
selektiv aktivering og avslag utenfor piloten. Beslutningen er ikke
implementerings- eller aktiveringsgodkjenning.

### Samme dag – Avgrensning av L1-piloten

**Besluttet av oppdragsgiver:** L1-piloten avgrenses til bestemte brukere.
En pilotbruker kan bruke L1 for virksomheter vedkommende har nødvendige
rettigheter til, også når brukeren representerer flere virksomheter.

**Begrunnelse:** Eksisterende pilotmekanisme i repoet kontrollerer en
tillatelse på brukeren. Det gir enklere avgrensning enn en ny kontroll per
bruker–virksomhet-kombinasjon.

**Avgrensning:** Pilotdeltakelse gir ingen datarettighet i seg selv og
erstatter ikke serverens kontroll av aktuell virksomhet og rettighet.
Utvelgelse, faktisk flagg-/permissionkonfigurasjon og godkjenning av
pilotstart må fortsatt avklares og verifiseres. Ingen tildeling eller
aktivering er besluttet her.

**Påvirkning:** Test en pilotbruker med flere virksomheter og ulike
rettighetsutfall, samt bruker uten pilottilgang. Dette er ikke
implementerings- eller aktiveringsgodkjenning.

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
