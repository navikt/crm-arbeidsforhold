# Inkrementell implementerings- og leveranseplan

**Oppdatert:** 15. desember 2026. **Status:** L1 er under utvikling; samlet
løsning og pilot er ikke godkjent. Tidligere planstatus er bevart i den
verifiserte kopien fra før denne oppdateringen.

Jira-sakene CRMAAREG-348–351 følger opp vedleggsarbeidet under CRMAAREG-329.
GitHub er systemet for arbeidsoppgaver; organisasjonsbytte følges blant annet
opp i [#1305](https://github.com/navikt/crm-arbeidsforhold/issues/1305).
[Jira-forslaget](jira-forslag.md) er historisk og må ikke alene brukes som
gjeldende oversikt over opprettede saker.

## Avgrensning besluttet 8. desember 2026

Oppdragsgiver har valgt **L1 som første utviklingsleveranse**, etter relevante
L0-avklaringer. Valget gjelder arbeidsgiverens støtteutkast, vedlegg og
innsending; partner/person og utvidelse av søknads-/avtalefunksjonalitet inngår
ikke. Rekkefølgen for senere leveranser er fortsatt et forslag.

Flere produktkrav for rettigheter, kontekstbytte og eldre utkast er senere
avklart. Teknisk håndheving, minimumstilgang, akseptanse og aktivering/rollback
har fortsatt åpne gater. Tekstbaserte deler av L1 er implementert, men
vedleggene er sperret, og samlet løsning og pilot er ikke godkjent.
Se [beslutningsloggen](decision-log.md), [vedleggsspesifikasjonen](../../.github/specs/aareg-l1-vedlegg.md)
og [åpne gates](open-questions.md).

### Baseline etter innfletting av main

`main` ble flettet inn uten konflikter. Søknadsskjemaets lagring og feltvalg,
intern kontaktvisning og lesetilgang til delte henvendelser krever relevante
regresjonskontroller for L1. Fire fokuserte Jest-suiter for søknad og
kontaktvisning besto etter innflettingen; Apex og samlet brukerreise ble ikke
verifisert av disse testene. Søknadsløsningen skal fortsatt ikke endres som
del av L1 uten egen avklaring.

### Grense mot eksisterende søknadsløsning

Oppgaven skal ikke endre eksisterende søknadsløsning. Funksjonelle endringer
avgrenses til brukerstøtte og Experience Cloud i `crm-arbeidsforhold`.
Søknadsprosessen kan brukes som referanse, og eksisterende søknadsatferd skal
bevares også ved endringer i felles komponenter. Registrer eventuelle funn
separat; stopp og avklar med oppdragsgiver hvis en løsning krever endring i
søknadsløsningen. Dette omfatter ikke godkjenning av implementering.

## Rekkefølge

```mermaid
flowchart LR
    L0[L0: beslutninger og baseline] --> L1[L1: organisasjonsbundet støtte]
    L0 --> L2[L2: godkjent partnerpolicy]
    L0 --> L3[L3: personlig innsending mørkt]
    L3 --> L4[L4: personlig dialog]
    L1 --> L5[L5: selektiv pilot]
    L2 --> L5
    L4 --> L5
    L5 --> L6[L6: eventuell opprydding]
```

L1, L2 og L3 kan utvikles uavhengig når deres egne gates er lukket. Ikke krev at
hele partneravklaringen er ferdig før arbeidsgiverbinding kan verifiseres.
Hver skive har eksplisitt godkjenning, fokusert red–green–refactor der testmiljøet
tillater det, review og faktisk deploy-/testresultat før neste avhengige skive.

## Felles deploy- og verifiseringskontrakt

Dette er planlagte kommandoer, ikke utførte deployer:

```text
sf project deploy preview --source-dir <avtalte-kildemapper> --target-org <verifisert-scratch-mål>
sf project deploy start --source-dir <avtalte-kildemapper> --target-org <verifisert-scratch-mål> --test-level RunSpecifiedTests --tests <berørte-Apex-testklasser>
sf apex run test --target-org <verifisert-scratch-mål> --class-names <berørte-Apex-testklasser> --wait 20
```

Verifiser lokal scratch-identitet og deretter `Organization.IsSandbox` før
orgoperasjoner. Bruk godkjent vertsterminal og native approvals.
Ved første oppsett av nettsted må Network/Site finnes før ExperienceBundle
deployeres. Publisering av `Aa-registeret1` gjøres bare ved avtalt sideendring og
etter kontroll av hva som er ventende i Builder. Ikke deploy hele nettstedet
for en ren Apex-skive.

I andre ikke-produksjonsmiljøer kreves fersk bekreftelse av eksakt mål og handling
før hver kommando. Agenter bruker aldri produksjon eller produksjonsbasert Dev Hub.
Pakkeoppretting/promotering, CI/auth og nye/live eksterne integrasjoner er egne
godkjenningshandlinger, ikke implisitt del av planen.

## L0 – Beslutninger og målbar baseline

1. **Formål/resultat:** Et verifiserbart utgangspunkt og godkjente beslutninger
   for hver kommende skive.
2. **Omfang:** Avstem G1–G10 i [beslutningsregisteret](open-questions.md);
   sammenlign relevant metadata og effektiv tilgang med scratch.
3. **Berørte deler:** Eksisterende portal, rolle-/capabilitymetadata, profile,
   Inquiry/Thread/filer, Flows, permissions og ExperienceBundle. Bare lesing
   og dokumentasjon.
4. **Avhengighet:** Godkjent terminal, uavhengig forventet scratch-ID og
   nødvendige produkteier-/pakkeeierbeslutninger.
5. **Toggles:** Registrer faktisk verdi og pilotpermission; ikke endre dem.
6. **Deploy:** Ingen. Lesende metadata-/schema-/tilgangskontroller.
7. **Test:** Eksisterende portal-Jest, relevante lokale Node-tester; deretter
   fokuserte Apex-/nettstedskontroller uten live Altinn.
8. **Akseptanse:** Repo-/org-forskjeller registrert per type; ingen ukjent
   rettighetskilde er merket godkjent. Hver neste story har egen testseam.
9. **Risiko:** Manglende org-/pakkeevidens. Marker den som blokkert, ikke som likt.
10. **Rollback:** Ingen systemendring; dokumentoriginalene er arkivert.

## L1 – Organisasjonsbundet støtte som vertikal skive

1. **Formål/resultat:** Arbeidsgiverens skjema oppretter et serverbundet utkast og
   sender bare i validert, opprinnelig organisasjonskontekst.
2. **Omfang:** Koble eksisterende `beginDraft` til begge relevante
   skjema-grener: generell henvendelse og «Søknad under behandling». Bevar
   søknadskoblingen, sikre tillatte felt, ferdigstilling og vedlegg. For
   søknadsgrenen er Thread-posten besluttet som vedleggsforelder, etter
   servervalidering mot det bundne utkastet. Verifiser viewer-/pakke- og
   tilgangsstøtte før implementering; ingen fil skal bli liggende på et ubrukt
   utkast. Bevar gammel flyt med flagg av.
3. **Berørte deler:** `AAREG_contactSupportController`,
   `AAREG_MessageUploadService`, `aareg_contactSupportForm`, eksisterende batch,
   `createThreadForApplication`, dialog-/LWC-tester og bare nødvendige
   permission-endringer.
4. **Avhengighet:** L0/G2, G5 og G6 for arbeidsgiver. Ikke partnerkilde.
   G2s rettighetsgrunnlag er besluttet 8. desember 2026: behold `SUPPORT`
   ved enten søknads- eller brukerstøtterettighet for aktuell virksomhet.
   Senere samme dag ble utkast avgrenset til oppretteren: ingen andre eksterne
   representanter kan åpne, redigere, sende eller håndtere utkastets vedlegg.
   En allerede startet innsending kan fullføres i opprinnelig virksomhet
   etter bytte hvis ny serverkontroll godkjenner det; den flyttes aldri.
   Oppretteren kan også fortsette å lese/redigere et nytt, serverbundet utkast
   i opprinnelig kontekst etter bytte dersom ny serverkontroll består; det
   vises ikke i ny kontekst. Eldre ubundne utkast kan bare gjenbrukes dersom
   serveren verifiserer oppretter, opprinnelig virksomhet, status og filscope;
   ellers kreves nytt utkast. Ingen massebinding. Kvalifisering og konkrete
   server-/filgrenser må fortsatt spesifiseres. L1 omfatter også
   «Søknad under behandling»; valider valgt søknad mot opprinnelig virksomhet
   og eksisterende tilgang, og bevar koblingen i innsendt tråd.
   Representanter med nødvendig meldingsrettighet for samme virksomhet skal
   kunne lese innsendte arbeidsgiverhenvendelser; eksakt rettighetsgrunnlag og
   effektiv liste-/viewertilgang må avklares og verifiseres. Representanter med
   nødvendig svarrett for samme virksomhet skal også kunne svare i en åpen
   tråd etter ny serverkontroll. Eksakt svarrett og viewerstøtte må avklares og
   verifiseres. Representanter med nødvendig tilgang skal kunne se og laste ned
   henvendelsens vedlegg etter innsending; faktisk filtilgang må verifiseres.
   Dette gir ikke automatisk tilgang til andre søknadsfiler. Representanter med
   nødvendig svarrett skal kunne legge ved nye filer i sitt svar i en åpen tråd
   etter serverkontroll. Filbinding og viewer-/tilgangsstøtte må verifiseres;
   eksterne kan ikke slette, endre eller erstatte innsendte filer. En korrigert
   fil kan sendes i et nytt svar mens originalen beholdes. Navs interne
   håndtering og relevante arkiv- og personvernkrav er ikke avgjort.
   For de avtalte meldingshandlingene skal hver av søknadsrettigheten,
   brukerstøtterettigheten og
   `nav_arbeidsforhold_aa-registeret-innsyn-arbeidsgiver` for aktuell
   virksomhet kunne gi tilgang. Den sistnevnte ressursens faktiske kontrakt
   og tekniske støtte må verifiseres. Innsynsrettigheten alene gir ikke adgang
   til å opprette eller sende nye støtteutkast; de to tidligere
   utkastrettighetene beholdes. De nye reglene for innsendte henvendelser kan
   også gjelde eldre henvendelser når riktig virksomhet, aktuell rettighet,
   trådstatus og relevant filbinding kan verifiseres. Ingen automatisk
   migrering eller sletting. Når en nødvendig kontroll ikke kan bekreftes,
   stoppes den aktuelle handlingen i ny flyt med beskjed om å kontakte Nav.
   Eksisterende tilgang i gammel flyt endres ikke gjennom dette vedtaket.
   Eksterne kan ikke redigere sendte meldinger; korrigering kan sendes som
   nytt svar i en åpen tråd. Eksterne kan heller ikke slette sendte meldinger
   selv; ved feil kan brukeren korrigere eller kontakte Nav. Navs interne
   håndtering og eventuelle lovpålagte slettekrav er ikke avgjort.
5. **Toggles:** Eksisterende EntryPortal og RoleEmployer; både UI og ny
   operativ grense sjekker aktivering. Ingen ny flaggmekanisme er besluttet.
   Første aktivering skal være en pilot avgrenset til bestemte brukere, for
   virksomheter de har nødvendig rettighet til. Pilotdeltakelse gir ikke
   datarettighet. Utvelgelse og faktisk selektiv aktiveringsmekanisme må
   avklares og verifiseres.
6. **Deploy:** Felles deploykontrakt for berørt Apex, LWC og eventuelle
   rettigheter. Ingen ny Experience-side er nødvendig.
7. **Test:** Utkast → redigering → fil → innsending, annen bruker/org,
   tilbakekalt rettighet, org-/rollebytte etter start av innsending,
   direkte serverkall og gammel flyt av. Verifiser at fullføring bare skjer
   i opprinnelig scope når ny serverkontroll består; ellers avslag uten
   feilregistrering eller filkobling til valgt ny organisasjon.
   Test begge rettighetsgrunnlag hver for seg og avvis manglende/annen
   virksomhets rettighet og teknisk kildefeil.
   En annen ekstern bruker med rettighet for samme virksomhet skal heller
   ikke kunne lese/redigere/sende utkastet eller håndtere dets vedlegg.
   Kontekstbytte endrer ikke bindingen til en påbegynt innsending.
   Test også at oppretteren kan gjenoppta et nytt bundet utkast kun i
   opprinnelig scope etter bytte hvis serverkontroll består; annen bruker,
   ny kontekst eller tilbakekalt rettighet skal ikke gi tilgang.
   For eldre utkast, test gjenopptakelse når eier/org/status/filscope kan
   verifiseres og avslag/nytt utkast når noe av dette er ukjent eller avviker.
   Test også søknadsrelatert gren: gyldig søknad i opprinnelig org, ugyldig
   eller annen-org søknads-ID, tråd fortsatt knyttet til søknad, alle filer
   tilgjengelige på riktig forelder og ingen fil på et foreldreløst utkast.
   Test lesing av innsendt henvendelse for en annen representant med nødvendig
   meldingsrettighet i samme virksomhet, og avslag ved annen virksomhet eller
   manglende rettighet. Test faktisk liste og viewer, ikke bare orgfilteret.
   Test svar fra en annen representant med nødvendig svarrett, og avslag ved
   annen virksomhet, manglende eller tilbakekalt rettighet og lukket tråd.
   Test visning og nedlasting av henvendelsens vedlegg for en annen autorisert
   representant, og avslag ved annen virksomhet, manglende eller tilbakekalt
   rettighet og filer utenfor henvendelsen.
   Test nye vedlegg i svar fra en annen representant med nødvendig svarrett,
   og avslag ved annen virksomhet, manglende eller tilbakekalt rettighet og
   lukket tråd. Verifiser filbinding og faktisk viewer-/tilgangsstøtte.
   Test avslag på ekstern sletting etter innsending, også ved direkte filkall,
   og at oppretteren kan håndtere vedlegg i sitt eget uferdige utkast.
   Test avslag på ekstern endring eller erstatning etter innsending, inkludert
   direkte filkall, og at en autorisert representant kan sende en korrigert
   fil i et nytt svar uten at originalen endres.
   Test de avtalte meldingshandlingene med hver av de tre ressursene separat,
   samt avslag ved feil virksomhet, tilbakekalling og teknisk kildefeil.
   Test at innsynsrettigheten alene ikke gir adgang til å opprette eller sende
   nytt støtteutkast.
   Test de avtalte handlingene for verifiserbare eldre henvendelser. Test
   avslag på den aktuelle handlingen og tydelig beskjed når en nødvendig
   kontroll ikke kan bekreftes.
   Test avslag på ekstern redigering av en sendt melding og korrigering som
   nytt svar for en autorisert representant i åpen tråd.
   Test avslag på ekstern sletting av en sendt melding, også ved direkte
   serverkall.
   Test selektiv pilotaktivering, avslag utenfor piloten og fortsatt trygg
   eksisterende brukerflyt der den er godkjent.
   Test en pilotbruker med flere virksomheter og ulike rettighetsutfall;
   pilotdeltakelse alene skal ikke gi tilgang til en virksomhet.
8. **Akseptanse:** Skjemaet bruker faktisk serverbinding; feil stopper
   innsending uten feil org-stempling; ingen filer kan kobles utenfor scope.
9. **Risiko:** Callout/DML-rekkefølge og gamle ubundne utkast.
   Avgrens migrerings-/kompatibilitetsatferd; ikke masseendre gamle data.
10. **Rollback:** Slå av RoleEmployer/ny portalvei etter godkjent plan.
    Bevar bundne utkast og sikkerhetskontroller; tilbakeføring skal ikke
    oppheve record-/filvern. Hvis en handling ikke kan tilbakerulles med
    dokumentert sikkerhet, stoppes bare denne midlertidig med tydelig beskjed.
    Øvrige trygge handlinger stenges ikke uten grunn. Stoppmekanisme, ansvar,
    videre oppfølging og faktisk tilbakerulling må fortsatt verifiseres.

## L2 – Partnerens godkjente rettighet og gjenbrukte org-flyt

1. **Formål/resultat:** Partnerrollen gir bare eksplisitt godkjente tjenester
   for den representasjonen brukeren har nå.
2. **Omfang:** Avstem metadata mot G1/G2. Bruk dagens Altinn-policy hvis den
   godkjennes; ellers en målrettet kildegrense etter separat integrasjonsavklaring.
3. **Berørte deler:** RoleAccessService, PortalRole/RoleCapability-records,
   relevante tester og eventuell eksisterende kildeadapter. L1-komponenter
   gjenbrukes når partnerens støtte skal aktiveres.
4. **Avhengighet:** L0/G1/G2/G7. Partnerpolicy kan testes før L1; partnerstøtte
   aktiveres først når L1-kjeden er verifisert.
5. **Toggles:** RolePartner med pilotpermission og EntryPortal.
6. **Deploy:** Rollemetadata og bare nødvendige Apex-/testendringer.
   Ingen ny partnerportal. Ingen live kildekall i automatiske tester.
7. **Test:** Aktiv/tilbakekalt/utløpt representasjon, kildekonflikt,
   rettighetsfeil, to organisasjoner, direkte kall og arbeidsgiverregresjon.
8. **Akseptanse:** Ingen rettighet antas ut fra ACR eller rolleknapp.
   Effektive capabilities og lese-/skrivegrenser samsvarer med godkjent matrise.
9. **Risiko:** Kopiert arbeidsgiverpolicy kan være feil for partner.
   Hold rollen av til kilde og operasjoner er verifisert.
10. **Rollback:** Slå av RolePartner, behold arbeidsgiverflyten.
    Tilgang til allerede innsendte partnerhenvendelser følger godkjent driftsregel.

## L3 – Personlig støtteinnsending og riktig adresse, deployert mørkt

1. **Formål/resultat:** Teknisk verifiserbar personlig henvendelse uten
   organisasjonskrav eller lekkasje fra tidligere virksomhet.
2. **Omfang:** Egen personbinding og lagret meldingskontekst, privat utkast/filer,
   ferdigstilling, korrekt kontaktpunkt og avgrensede Flow-/varslingsgrener.
3. **Berørte deler:** Støttekontroller og skjema, MessageUploadService/batch,
   Inquiry-kontekstfelt ved behov, de kartlagte støtte-/trådflowene,
   permissions og fokuserte tester. Kontaktmodellen gjenbrukes.
4. **Avhengighet:** L0/G2–G5/G10 og verifisert kontrakt for dialogpakken.
   Ingen ny kontaktmodell eller KRR-endring.
5. **Toggles:** RolePrivate og nødvendige eksisterende profil-/adressegates.
   Nye capabilities legges ikke ut med brukertilgang før sikker kjede er klar.
6. **Deploy:** Additive felt først/sammen med kompatibel Apex og Flow.
   RolePrivate holdes av for ordinære brukere; kun kontrollert syntetisk test.
7. **Test:** Utkast/innsending/fil/varsling uten org; tidligere valgt org skal
   ikke brukes. Manglende adresse, manglende personbinding, skjerming,
   ugyldig input og gammel arbeidsgiverflyt.
8. **Akseptanse:** Ingen ny personlig Inquiry/tråd får tidligere virksomhet.
   Riktig privat adresse og intern mottakerflyt er testet; avslag/teknisk
   feil gir ingen feilaktig opprettelse.
9. **Risiko:** Flow og e-postkø kan overstyre binding/mottaker.
   Test vedvarende data gjennom faktisk automatisering, ikke bare mocket controller.
10. **Rollback:** Hold RolePrivate av. Bevar tekniske testdata etter godkjent
    datarutine; ingen automatisk sletting eller tilbakeføring til org-listen.

## L4 – Personlig dialog: liste, detalj, svar og filer

1. **Formål/resultat:** En privatperson kan følge opp egen henvendelse gjennom
   en komplett og avgrenset dialog.
2. **Omfang:** Egen-scope i trådliste, detalj, svar og filhandlinger; refresh ved
   kontekstbytte; intern behandling og lukking. Deles i liste-story og
   detalj/svar/fil-story, med samme godkjente ownershipkontrakt.
3. **Berørte deler:** MyThreadsController, `aareg_myThreads`, metadata for
   Inquiry/Thread/filer, eksisterende nettstedsbinding og viewer-kontrakt.
4. **Avhengighet:** L3 og G3/G5/G7. Pakkeeier godkjenner separat dersom
   avhengighetsviewer faktisk må endres.
5. **Toggles:** RolePrivate + EntryPortal; `SUPPORT`/`MESSAGES` blir tilgjengelig
   først i avtalt pilot, etter komplett verifisering.
6. **Deploy:** Controller/LWC og minimumsmetadata; ExperienceBundle bare hvis
   konkret viewerbinding endres. Ikke endre referansepakke uten approval.
7. **Test:** Annen person/rolle/org, tom liste, direkte record-lenke, svar i
   lukket tråd, tilbakekalling, direkte filnedlasting og cache/refresh.
8. **Akseptanse:** Brukeren leser/svarer bare i godkjent egen-scope; vedlegg følger
   samme scope. Intern saksbehandler kan svare og lukke etter godkjente rettigheter.
9. **Risiko:** Pakkekomponent kan ha andre person-/filkontrakter enn lokal liste.
   Ikke lukk storyen med bare en grønn liste-test.
10. **Rollback:** Slå av RolePrivate og behold lagrede meldinger.
    Dokumenter alternativ oppfølging for sendte henvendelser uten å vise dem i
    gammel organisasjonsflyt.

## L5 – Selektiv pilot og verifisert tilbakerulling

1. **Formål/resultat:** Kontrollert aktivering av hver ferdige brukergruppe.
2. **Omfang:** Faktisk flagg-/permissionkonfigurasjon, end-to-end-ruter,
   minimumstilgang, drift og gjenoppretting av tidligere opplevelse.
3. **Berørte deler:** Eksisterende Feature_Flag-records, pilotpermission,
   publisert nettsted, testdata og godkjent operativ runbook.
4. **Avhengighet:** Bare den aktuelle rollens fullførte skiver og G5/G7/G8/G10.
   Arbeidsgiverpilot trenger ikke vente på partner/person.
5. **Toggles:** Aktiver bare avtalte flagg per rolle. Ikke bruk de brede
   faseprofilene ukritisk; de aktiverer alle brukerflagg.
6. **Deploy:** Verifiser mørk kilde først; konfigurasjonsaktivering følger
   separat godkjent handling. Andre org-er har egne ferske approvals.
7. **Test:** Portal/direkte lenker/login, riktig og manglende tilgang,
   flagg av/på/mangler/permission/feil, to nettleserfaner og faktisk rollback.
8. **Akseptanse:** Verifiseringsevidens per rolle og revisjon; ingen utilsiktet
   rolle aktiveres. Oppgraderings-/flaggatferd og videre dialog ved rollback er kjent.
9. **Risiko:** Uventet Builder-publisering, flaggoverstyring og gamle cachedata.
   Registrer førverdier, ventende endringer, stoppkriterier og etterverdier.
10. **Rollback:** Avtalt rollebryter av; eventuelt EntryPortal av.
    Verifiser ny sidelasting og direkte serverkall, ikke bare skjult UI.

## L6 – Eventuell opprydding som egen senere sak

1. **Formål/resultat:** Fjern bare dokumentert overflødig overgang.
2. **Omfang:** Legacy-kontrakter/brytere som faktisk kan fjernes.
3. **Berørte deler:** Bestemmes fra bruks- og avhengighetsevidens; ikke fastsatt nå.
4. **Avhengighet:** L5, avtalt stabil driftsperiode og tilgang til historiske data.
5. **Toggles:** Fjernes først når rollback ikke trenger dem.
6. **Deploy:** Egen runbook med alle gamle/nye API-navn og godkjent destruktiv plan.
7. **Test:** Regresjon, historiske henvendelser og skjermet gammel flyt.
8. **Akseptanse:** Sletting verifisert i scratch og SIT2 etter nødvendig approval;
   produksjon verifiseres bare av Team Platforce.
9. **Risiko:** Tap av gammel flyt eller historikk. Ingen opprydding uten konkrete bevis.
10. **Rollback:** Forhåndsverifisert kode-/metadatabackup og dokumentert datarutine.

## Godkjenning før neste skive

Presentér forslag, nødvendighet, påvirkning på eksisterende funksjon, eksakte
filer/metadata, bryterbruk, testseam, deploy/rollback og risiko. Vent på eksplisitt
godkjenning av akkurat den leveransen. Oppdaget tilleggsomfang krever ny godkjenning.
Ingen datoer eller varighetsestimater erstatter avhengighets- og kvalitetsgates.
