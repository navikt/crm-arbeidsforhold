# Beslutningsregister og implementeringsgates

**Oppdatert:** 8. desember 2026.
«Besluttet», «Observert» og «Anbefalt» er forskjellige statuser.
Ingen tom godkjenningsrubrikk regnes som en faktisk beslutning.

## Besluttet utgangspunkt

| ID  | Beslutning                                                            | Grunnlag                                                 |
| --- | --------------------------------------------------------------------- | -------------------------------------------------------- |
| B1  | Gjenbruk eksisterende portal og tre rollesider                        | Oppdraget og eksisterende implementasjon                 |
| B2  | Kontaktmodell med domenekontakt, ACR, deltakelse og eget kontaktpunkt | Oppdragsgivers godkjenning; kontaktmodellspesifikasjonen |
| B3  | Ingen organisasjon kreves for privatperson                            | Oppdrag og personpolicy i dagens service                 |
| B4  | Rolle/URL er ikke autorisasjon; operative kall skal kontrolleres      | Oppdrag og eksisterende standarder                       |
| B5  | Bevar eksisterende brukerflyt og rollback; ingen kode i analysefasen  | Oppdraget                                                |

B2 betyr ikke at ACR er godkjent kilde for partnerrettighet.
Portalrollen og søknadens deltakelsesrolle er forskjellige begreper.

## Gjenstående beslutninger

### Prioritering besluttet 8. desember 2026

**B6:** Oppdragsgiver har valgt L1, arbeidsgiverens organisasjonsbundne
støtteutkast, vedlegg og innsending, som første utviklingsleveranse.
Dette lukker spørsmålet om første leveranses avgrensning, ikke dens
implementeringsgates. Se [beslutningsloggen](decision-log.md).

G2s L1-rettighetsgrunnlag er lukket som beslutning, og G6-brukeratferd er
besluttet. G2s implementering og tekniske tester er fortsatt åpne. Policy for eldre
ubundne utkast er også besluttet, men hvilke poster som faktisk kvalifiserer
må verifiseres. L1 omfatter nå også søknadsrelaterte støttehenvendelser.
Gjenstående L1-arbeid er server-/filkontrakten for begge skjema-grenene,
ekstern minimumstilgang, relevante G7/G8-gates og konkrete test-/rollbackkrav.
Fullført runtime-verifisering er en leveransegate; testkrav og gjennomførbar
testsøm må foreligge ved implementeringsstart.

G1, partnerens øvrige rettigheter og personspesifikke deler av G3–G5/G10
utsettes til sine leveranser. Ingen av disse spørsmålene er lukket.
G3 vurderes for L1 dersom utkast eller filer skal deles mellom representanter.
Søknads- og avtalerettigheter utvides ikke i L1.

### G2 – Delbeslutning for L1, 8. desember 2026

Oppdragsgiver har besluttet å bevare begge eksisterende rettighetsgrunnlag:
enten `nav_arbeidsforhold_aa-registeret-sok-tilgang` eller
`nav_arbeidsforhold_aa-registeret-brukerstotte` for aktuell virksomhet gir
grunnlag for `SUPPORT`, med aktuell serverkontroll.
Dette lukker bare spørsmålet om rettighetskilde for arbeidsgiverens støtteflyt.
Utkasteierskap er avklart i neste delbeslutning; konkrete server-/filgrenser
er fortsatt åpne. Søknads-/avtale- og partner-/personrettigheter er ikke
godkjent gjennom dette vedtaket.
Se [operasjonsmatrisen](Endelig%20rolle-%20og%20capability-matrise%20er%20godkjent.md).

### G2/G3 – Utkasteierskap i L1, 8. desember 2026

Bare oppretteren kan åpne, redigere og sende et uferdig støtteutkast eller
håndtere dets vedlegg, fortsatt med aktuell virksomhetsrettighet. Andre
representanter for samme virksomhet får ikke tilgang til utkastet gjennom L1.
Ingen deling eller overtakelse innføres.

Dette lukker eierskapsspørsmålet for nye L1-utkast, ikke G3 for innsendte
henvendelser eller intern behandling. Overgangsregel for gamle ubundne utkast,
G6 og konkret server-/filkontrakt gjenstår.

### G6 – Delvis beslutning for L1, 8. desember 2026

En innsending som allerede er startet for organisasjon A, kan fullføres i
opprinnelig kontekst etter organisasjons- eller rollebytte, dersom serverens
rettighets- og scopekontroller fortsatt godkjenner fullføringen. Den skal aldri
flyttes til ny organisasjon. Dette lukker bare brukerregelen for en pågående
innsending.

Oppdragsgiver besluttet senere samme dag at oppretteren kan fortsette å lese og
redigere et nytt, serverbundet utkast i opprinnelig kontekst etter bytte dersom
serverkontrollene fortsatt består. Utkastet vises ikke i ny kontekst og
overføres ikke.

G6 er dermed avklart for brukeratferden for nye L1-utkast og innsendinger.
Oppdragsgiver besluttet også at eldre ubundne utkast bare kan brukes videre
når serveren pålitelig kan verifisere oppretter, opprinnelig virksomhet,
status og filscope; ellers må et nytt utkast startes. Ingen automatisk
massebinding eller migrering. Den konkrete server-/filmekanismen og kartlegging
av hvilke historiske utkast som kvalifiserer, gjenstår. Se
[beslutningsloggen](decision-log.md) og
[meldingseierskapsskjemaet](Meldings-eierskap%20og%20filtermodell%20er%20avklart.md).

**Praktisk overgang 9. desember:** Når nødvendig bevis mangler, skal brukeren
starte nytt utkast i L1, uten automatisk vedleggskopiering eller ekstra sletting.
Eksisterende daglig opprydding beholdes. Verifiserbarhet, brukerbeskjed og
implementering er fortsatt åpne.

### L1 – Søknadsrelatert støtte, beslutning 8. desember 2026

L1 omfatter «Søknad under behandling» i tillegg til generell
støttehenvendelse. Henvendelsen skal beholde koblingen til riktig søknad og
få samme serverkontroll og avklart vedleggsflyt.

Gjeldende LWC har en separat innsending via `createThreadForApplication`;
den sender ikke `uploadedFiles` og ferdigstiller ikke det opprettede
Inquiry-utkastet. Oppdragsgiver har valgt Thread-posten som mål for vedlegg,
etter servervalidering av at filene tilhører oppretterens bundne utkast.
Før løsningsforslaget kan godkjennes må det fortsatt verifiseres at viewer-/
pakkegrensen og tilgangsmodellen støtter Thread-filer, og at valgt søknad
tilhører opprinnelig virksomhet og er tilgjengelig for brukeren. Se
[beslutningsloggen](decision-log.md) og oversikten over
[L1-tekniske avvik og verifiseringsgater](l1-tekniske-avvik-og-gates.md).

### G3 – Lesing av innsendte arbeidsgiverhenvendelser, 8. desember 2026

Oppdragsgiver har besluttet at representanter med nødvendig meldingsrettighet
for samme virksomhet skal kunne lese innsendte arbeidsgiverhenvendelser.
Serverkontroll og nødvendige delingsregler gjelder fortsatt. Dette endrer ikke
eierskapet til uferdige utkast og avgjør ikke svarrett eller filtilgang.
Eksakt rettighetsgrunnlag og faktisk tilgang i liste og viewer gjenstår å
avklare og verifisere. Øvrige deler av G3 er fortsatt åpne.

### G3 – Svar på innsendte arbeidsgiverhenvendelser, 8. desember 2026

Oppdragsgiver har også besluttet at representanter med nødvendig svarrett for
samme virksomhet skal kunne svare i en åpen tråd etter ny serverkontroll.
Eksakt rettighetsgrunnlag og faktisk viewer-/tilgangsstøtte gjenstår å avklare
og verifisere. Filtilgang og øvrige deler av G3 er fortsatt åpne.

### G3 – Lesing av vedlegg etter innsending, 8. desember 2026

Oppdragsgiver har besluttet at representanter med nødvendig tilgang for samme
virksomhet skal kunne se og laste ned vedlegg som hører til innsendte
arbeidsgiverhenvendelser, etter serverkontroll. Beslutningen gir ikke
automatisk tilgang til andre søknadsfiler eller uferdige utkast. Opplasting og
sletting etter innsending er fortsatt åpne, og rettigheter samt faktisk
viewer-/filtilgang må avklares og verifiseres.

### G3 – Nye vedlegg ved svar, 8. desember 2026

Oppdragsgiver har besluttet at representanter med nødvendig svarrett for samme
virksomhet skal kunne legge ved nye filer i sitt svar i en åpen tråd, etter
serverkontroll. Sletting og endring av allerede innsendte filer er fortsatt
åpne. Nødvendig rettighetsgrunnlag, filbinding og faktisk viewer- og
tilgangsstøtte må avklares og verifiseres.

### G3 – Sletting av innsendte vedlegg, 8. desember 2026

Oppdragsgiver har besluttet at eksterne representanter ikke selv kan slette
vedlegg som allerede er sendt inn. Feil håndteres gjennom Navs gjeldende
rutiner. Oppretteren kan fortsatt håndtere vedlegg i sitt uferdige utkast.
Endring av innsendte filer og interne sletteprosesser er fortsatt åpne.

### G3 – Endring av innsendte vedlegg, 8. desember 2026

Oppdragsgiver har besluttet at eksterne representanter ikke kan endre eller
erstatte en innsendt fil. En korrigert fil kan sendes i et nytt svar, mens
originalen beholdes. Dette gjelder ikke filer i uferdige utkast eller Navs
interne håndtering. Interne prosesser og relevante arkiv- og personvernkrav
er fortsatt åpne.

### G2 – Meldingsrettigheter for arbeidsgiver i L1, 8. desember 2026

Oppdragsgiver har besluttet at hver av søknadsrettigheten
`nav_arbeidsforhold_aa-registeret-sok-tilgang`, brukerstøtterettigheten
`nav_arbeidsforhold_aa-registeret-brukerstotte` og innsynsrettigheten
`nav_arbeidsforhold_aa-registeret-innsyn-arbeidsgiver` for aktuell virksomhet
skal kunne gi de avtalte meldingshandlingene: lese henvendelse og vedlegg,
svare i åpen tråd og legge ved nye filer i svar. Serverkontroll, trådstatus og
filscope gjelder fortsatt. Rettighetsgrunnlaget for støtteutkast endres ikke
av denne beslutningen.

De to første finnes i lokal `MESSAGES`-metadata. Oppdragsgiver har lukket
L1-beslutningen uten separat verifisering av innsynsressursens Altinn-kontrakt.
Faktisk kontrakt er ikke verifisert, og teknisk støtte gjenstår.
Partnerressursen `nav_arbeidsforhold_aa-registeret-oppslag-samarbeidspartnere`
er oppgitt for partneres brukerstøtte; partneroperasjoner avklares før L2.

Oppdragsgiver bekreftet deretter at innsynsrettigheten alene ikke gir adgang
til å opprette eller sende nye støtteutkast. For dette beholdes de to tidligere
rettighetsgrunnlagene: søknadsrettigheten eller brukerstøtterettigheten for
aktuell virksomhet.

**Senere kildegrunnlag:** Et utdrag oppgitt av oppdragsgiver knytter
innsynsressursen til arbeidsgiverhenvendelser og partnerressursen til
brukerstøtte for samarbeidspartnere. Se [beslutningsloggen](decision-log.md)
for kilde og begrensninger. Utdraget bekrefter ikke teknisk rettighetskontrakt;
faktisk integrasjon er ikke verifisert. Partnerens operasjoner avklares for L2.

### G3 – Eldre innsendte arbeidsgiverhenvendelser, 8. desember 2026

De nye reglene for lesing, svar og vedlegg kan også gjelde eldre innsendte
arbeidsgiverhenvendelser når serveren kan verifisere riktig virksomhet,
aktuell rettighet, trådstatus og relevant filbinding. Ingen automatisk
migrering eller sletting er besluttet. Kartlegging av eldre data og viewerens
kontrakt gjenstår, samt beslutning om eksisterende tilgang når kontrollene
ikke kan bekreftes.

Oppdragsgiver besluttet deretter at den aktuelle handlingen stoppes i den nye
flyten når en nødvendig kontroll ikke kan bekreftes, med tydelig beskjed om
å kontakte Nav. Ingen data slettes eller migreres. Eksisterende tilgang i gammel
flyt endres ikke gjennom dette vedtaket; endringer der vurderes separat.

### G3 – Redigering av sendte meldinger, 8. desember 2026

Eksterne representanter skal ikke kunne redigere en sendt melding. Korrigering
kan sendes som nytt svar i åpen tråd når serverkontrollene består. Sletting av
meldinger, Navs interne håndtering og faktisk viewerstøtte er fortsatt åpne.

### G3 – Sletting av sendte meldinger, 8. desember 2026

Eksterne representanter skal ikke kunne slette sendte meldinger selv. Ved feil
kan brukeren sende en korrigering eller kontakte Nav. Navs interne håndtering,
eventuelle lovpålagte slettekrav og faktisk viewerstøtte er fortsatt åpne.

### G7 – Pålogging fra direkte støttelenke i L1, 9. desember 2026

Oppdragsgiver har besluttet at brukeren etter pålogging kan fortsette til
den opprinnelige interne støttesiden når lenken er gyldig, med ny
serverkontroll av aktuell virksomhet og nødvendig rettighet før innhold vises.
Avslag eller ugyldig retur gir en trygg beskjed; vilkårlige eksterne
returadresser tillates ikke. Faktisk publisert pålogging og retur,
operative kontroller og ende-til-ende-test er fortsatt åpne.
Se [beslutningsloggen](decision-log.md).

### G8 – Utrygg tilbakerulling i L1, 8. desember 2026

Hvis en L1-handling ikke kan tilbakerulles med dokumentert sikkerhet, stoppes
bare den berørte handlingen midlertidig med tydelig beskjed til brukeren.
Øvrige trygge handlinger stenges ikke uten grunn. Praktisk stoppmekanisme,
ansvar, videre oppfølging og faktisk tilbakerulling må fortsatt beskrives og
verifiseres. Beslutningen godkjenner ikke endringer i gammel tilgang.

### G8 – Første aktivering av L1, 8. desember 2026

Oppdragsgiver har besluttet at L1 først aktiveres for en avgrenset pilotgruppe
før bredere aktivering. Utvelgelse, faktisk aktiveringsmekanisme, ansvar og
godkjenning av pilotstart må fortsatt avklares og verifiseres. Ingen
aktivering er godkjent gjennom beslutningen.

Oppdragsgiver besluttet deretter at piloten avgrenses til bestemte brukere.
En pilotbruker kan bruke L1 for virksomheter vedkommende har nødvendige
rettigheter til. Pilotdeltakelse gir ikke datarettighet og erstatter ikke
serverkontroll. Utvelgelse, faktisk flagg-/permissionkonfigurasjon og
godkjenning av pilotstart gjenstår.

**Påfølgende beslutning 9. desember:** L1 skal gjenbruke eksisterende
kontaktmodell-pilottillatelse, ikke innføre en separat L1-pilottillatelse.
Tillatelsen brukes også av andre kontaktmodellfunksjoner og synlighet på
søknadssider. Eksisterende tildelinger og virkninger må kartlegges før
pilotstart. Valget gir ikke datarettighet eller dokumenterer at L1-handlinger
er beskyttet; flagg, direkte kall og trygg stopp gjenstår. Ingen tildeling
eller pilotstart er godkjent.

| ID  | Spørsmål / nødvendig beslutning                                                                                                | Status og observasjon                                                                                                                                                                                                                                                                     | Ansvar                               | Blokkerer                                                             |
| --- | ------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------ | --------------------------------------------------------------------- |
| G1  | Hvilken autoritativ kilde gir partner representasjon og operativ rettighet? Hvordan håndteres tilbakekalling og kildekonflikt? | Åpen. Dagens partner kopierer arbeidsgivers Altinn-ressurser                                                                                                                                                                                                                              | Produkt-/domeneeier og kildeeier     | L2-aktivering                                                         |
| G2  | Eksakt capability- og operasjonsmatrise, særlig avtale-lesing kontra endring og personens tjenester                            | Åpen. Repoets metadata gir arbeidsgiver/partner avtaler også med bare støtte; privat har ingen tjenestecapabilities                                                                                                                                                                       | Produkt og tilgangsansvarlig         | Nye operative grenser og aktivering                                   |
| G3  | Inquiry/Thread/svar/fil-eierskap og synlighet mellom personer, roller og representanter                                        | Åpen. Gamle tråder er organisasjonsfiltrert                                                                                                                                                                                                                                               | Domeneeier, personvern og dialogeier | L3–L4                                                                 |
| G4  | Mottaker ved senere støttevarsling: innsendt øyeblikksbilde eller aktuell kontekstadresse? Hvem kan rette den?                 | Åpen. E-postkø bruker Inquiry-kontakt, ikke automatisk kontaktpunkt                                                                                                                                                                                                                       | Produkt, kommunikasjon og personvern | L3-aktivering                                                         |
| G5  | Faktisk ekstern lisens/profil, minimale permissions og sharing; intern kø/eier og svarrett for personhenvendelser              | Delvis avstemt: Community Plus-profil, Private OWD og permission-avvik. Full effektiv bruker-/filtilgang gjenstår                                                                                                                                                                         | Salesforce-/tilgangsansvarlig        | L0, L3–L5                                                             |
| G6  | Hvordan håndteres org-/rollebytte under pågående utkast/innsending?                                                            | Brukeratferd besluttet 8. desember for nye L1-utkast/innsendinger: oppretteren kan fortsette i opprinnelig kontekst hvis ny serverkontroll består; aldri flytt eller vis i ny org. Eldre utkast krever verifisert eier/org/status/filscope; ellers nytt utkast. Teknisk kontrakt gjenstår | Produkt og teknisk ansvarlig         | Teknisk kontekst-/filbinding og kvalifisering av gamle utkast i L1/L3 |
| G7  | Login/retur, publiserte ruter, direkte tjenestelenker og avhengighetsviewerens fil-/svargrenser                                | Scratch-rutemetadata samsvarer. Publisert login og viewer/svar/filer er ikke ende-til-ende-testet                                                                                                                                                                                         | Nettsteds- og pakkeeier              | L0/L4/L5                                                              |
| G8  | Selektiv utrulling, flaggeier, oppgraderingers påvirkning på miljøverdier og persondata ved rollback                           | Åpen. Alle 9 scratch-flagg er på uten pilotpermission; selektiv aktivering/oppgradering/rollback er ikke verifisert                                                                                                                                                                       | Drift, produkt og teknisk ansvarlig  | L5                                                                    |
| G9  | Formell ADR-/dokumentstatus for allerede godkjent kontaktmodell                                                                | Avvik: oppdrag/spesifikasjon besluttet, ADR-filer «Foreslått»                                                                                                                                                                                                                             | ADR-eier                             | Konsistent beslutningsgrunnlag, ikke ny modell                        |
| G10 | Skjermede brukere og støtteinnsending etter ny modell; etterfølgende skjerming av eksisterende data                            | Eksisterende ekskludering skal bevares; personstøtte må ikke åpnes uten separat avklaring                                                                                                                                                                                                 | Personvern-/tilgangsansvarlig        | L3–L5-aktivering                                                      |

## Detaljerte skjemaer

- [Rolle- og capability-matrise](Endelig%20rolle-%20og%20capability-matrise%20er%20godkjent.md): G2.
- [Datakilder](Datakilder%20for%20partner-%20og%20privatpersonroller%20er%20avklart.md): G1 og relevant personbinding.
- [Meldingseierskap](Meldings-eierskap%20og%20filtermodell%20er%20avklart.md): G3 og G6.
- [Direkte lenker](Direkte%20lenke-%2C%20portal-%20og%20feilkontrakt%20er%20godkjent.md): G7.
- [Servergrense og minimumstilgang](Server-side%20tilgangskontroll%20og%20minimumsaksesscenario%20er%20avklart.md): G5.

Skjemaene er ikke godkjent ut fra filnavnet. Når en beslutning foreligger,
registrer faktisk status, teamrolle, dato og ikke-sensitiv saksreferanse.
Ikke fyll inn navn, identiteter eller orgdetaljer i offentlig dokumentasjon.

## Godkjenning per leveranse

Lukk bare gates som gjelder den aktuelle skiven. Partnerens kilde trenger ikke
blokkere arbeidsgivers støttebinding. Kontaktmodellens gamle ADR-0002/0003-spørsmål
skal ikke gjenåpnes som generelle forutsetninger for hele prosjektet.

Oppdragsgiver skal før hver leveranse godkjenne atferd, scope, berørte filer,
brytere, testseam, deploy/rollback og risiko. Godkjent analyse er ikke godkjent kode.
Se [planen](implementation-plan.md) og [klargjøringssjekklisten](implementation-readiness-checklist.md).
