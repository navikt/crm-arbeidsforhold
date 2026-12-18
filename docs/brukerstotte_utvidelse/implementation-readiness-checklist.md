# Klargjøringssjekkliste

**Oppdatert:** 15. desember 2026. Ingen avkryssing er implementeringsgodkjenning.
Bruk [beslutningsregisteret](open-questions.md) og
[leveranseplanen](implementation-plan.md) per skive.

## Avklart utgangspunkt

- [x] Gjenbruk av eksisterende portal og tre rollesider er oppdragets retning.
- [x] Kontaktmodellen er godkjent som utgangspunkt; ACR er ikke rettighetskilde.
- [x] Privatperson krever ikke organisasjonskontekst.
- [x] Analysefasen skal ikke implementere funksjonell kode/metadata.
- [x] Oppgaven skal ikke endre eksisterende søknadsløsning; funksjonelle
      endringer avgrenses til brukerstøtte og Experience Cloud i dette repoet.
- [x] Originaldokumentene er sikret i arkiv før tekstendring.

Dette bekrefter retning, ikke at systemet er ferdig eller org-verifisert.
ADR-0002/0003 og en alternativ e-post-/ACR-modell er ikke generelle startgates.

## L0 – Evidens og konkrete beslutninger

- [x] Første utviklingsleveranse er avgrenset til L1 av oppdragsgiver 8. desember 2026. Dette er ikke implementeringsgodkjenning.
- [x] Rettighetsgrunnlag for L1 er besluttet: behold søknadsrettighet eller
      brukerstøtterettighet for aktuell virksomhet, med serverkontroll.
- [x] Nye L1-utkast og deres vedlegg er avgrenset til oppretteren med aktuell
      virksomhetsrettighet; deling og overtakelse inngår ikke.
- [x] L1s rettighetsgrunnlag, utkastseierskap, kontekstbytte og policy for gamle
      utkast er besluttet. Søknadsrelatert støtte inngår i leveransen.
- [ ] Server-/filkontrakt for begge skjema-grener og nødvendig
      minimumstilgang er konkrete.
- [ ] Relevante direkte innganger, flagg, akseptanse og rollback for L1 er
      beskrevet, og samlet løsningsforslag er uttrykkelig godkjent.
- [x] Ved utrygg tilbakerulling stoppes bare berørt handling midlertidig med
      tydelig beskjed; øvrige trygge handlinger stenges ikke uten grunn.
- [ ] Stoppmekanisme, ansvar, videre oppfølging og faktisk tilbakerulling er
      beskrevet og verifisert.
- [x] Første aktivering av L1 skal være en avgrenset pilot før bredere aktivering.
- [x] Piloten avgrenses til bestemte brukere; hver virksomhet krever fortsatt
      aktuell serverkontroll og nødvendig rettighet.
- [ ] Pilotutvelgelse, faktisk selektiv aktiveringsmekanisme, ansvar og
      godkjenning av pilotstart er avklart og verifisert.

- [x] Forventet scratch-identitet er satt i godkjent task og verifisert mot org.
- [ ] Relevante repo-/org-forskjeller er dokumentert: roller, capabilities,
      flagg, Flows, felt, permissions, sharing og publiserte ruter.
- [ ] Faktisk ekstern lisens/profil er verifisert separat fra intern Minimum Access.
- [ ] Partnerkilde og operasjoner er godkjent for L2 (G1/G2).
- [ ] Personlig Inquiry/Thread/svar/filscope og kryssroller er besluttet (G3).
- [ ] Varslingsadresse, retting og intern behandling er besluttet (G4/G5).
- [x] Atferd for en allerede startet innsending ved org-/rollebytte er besluttet
      (G6): fullfør kun i opprinnelig kontekst dersom ny serverkontroll godkjenner.
- [x] Oppretteren kan fortsette å lese/redigere nye bundne utkast i opprinnelig
      kontekst etter bytte dersom serverkontroll består.
- [x] Eldre utkast gjenbrukes bare hvis serveren kan verifisere oppretter,
      opprinnelig virksomhet, status og filscope; ellers kreves nytt utkast.
      Ingen automatisk massebinding/migrering.
- [x] «Søknad under behandling» inngår i L1, med bevart søknadskobling og samme
      serverkontroll som generell støtte.
- [x] Søknadsgrenens vedlegg skal knyttes til Thread etter servervalidering mot
      oppretterens bundne utkast.
- [x] Representanter med nødvendig meldingsrettighet for samme virksomhet skal
      kunne lese innsendte arbeidsgiverhenvendelser.
- [x] Representanter med nødvendig svarrett for samme virksomhet skal kunne
      svare i en åpen tråd etter ny serverkontroll.
- [x] Representanter med nødvendig tilgang for samme virksomhet skal kunne se
      og laste ned henvendelsens vedlegg etter innsending og serverkontroll.
- [x] Representanter med nødvendig svarrett for samme virksomhet skal kunne
      legge ved nye filer i sitt svar i en åpen tråd etter serverkontroll.
- [x] Eksterne representanter kan ikke slette allerede innsendte filer.
- [x] Eksterne representanter kan ikke endre eller erstatte innsendte filer;
      korrigert fil kan sendes i et nytt svar mens originalen beholdes.
- [ ] Navs interne håndtering og relevante arkiv- og personvernkrav er avklart.
- [ ] Filbinding og faktisk viewer-/tilgangsstøtte for nye vedlegg i svar er
      avklart og verifisert.
- [x] De tre arbeidsgiverressursene er besluttet som alternative
      rettighetsgrunnlag for de avtalte meldingshandlingene i L1.
- [x] Innsynsrettigheten alene gir ikke adgang til å opprette eller sende nye
      støtteutkast; de to tidligere rettighetsgrunnlagene beholdes.
- [x] Nye regler kan også gjelde eldre innsendte arbeidsgiverhenvendelser når
      virksomhet, rettighet, trådstatus og relevant filbinding kan verifiseres.
- [x] Ved manglende verifisering stoppes den aktuelle handlingen i ny flyt
      med tydelig beskjed om å kontakte Nav. Gammel tilgang endres ikke her.
- [x] Eksterne kan ikke redigere sendte meldinger; korrigering kan sendes som
      nytt svar i åpen tråd.
- [x] Eksterne kan ikke slette sendte meldinger selv; ved feil kan brukeren
      korrigere eller kontakte Nav.
- [ ] Navs interne håndtering, eventuelle lovpålagte slettekrav og faktisk
      viewerstøtte for meldingshistorikken er avklart og verifisert.
- [ ] Historiske data og viewer er kartlagt, og besluttet håndtering ved
      manglende verifisering er testbar og verifisert.
- [ ] Innsynsressursens faktiske kontrakt og tekniske støtte er verifisert;
      faktisk tilgang i liste og viewer samt svar- og filtilgang er verifisert.
- [ ] Søknads-ID kontrolleres mot opprinnelig virksomhet og brukerens tilgang;
      pakkeeier-/integrasjonstest bekrefter viewer- og tilgangsstøtte for
      Thread-filer, uten foreldreløst utkast.
- [ ] Kvalifiserende eldre utkast og den tekniske overgangs-/filkontrollen er
      kartlagt og testbar.
- [ ] Login/retur og pakkeviewerens kontrakt har evidens (G7).
- [ ] Selektiv aktivering/oppgradering og historikk ved rollback er avtalt (G8).
- [ ] Formell kontaktmodell-ADR-status er avstemt av eier (G9).
- [ ] Skjerming og videre bruk av eksisterende meldinger er avklart (G10).

Partnergates blokkerer ikke en ellers klar arbeidsgiverskive.

## Før hver implementeringsskive

- [ ] Søknadsløsningen endres ikke, og eventuell påvirkning fra felles
      komponenter er vurdert og dekket av relevant regresjonsverifisering.
- [ ] Etter innfletting av `main`: vurder regresjon for søknadsskjemaets
      lagring og feltvalg, intern kontaktvisning og lesetilgang til delte
      henvendelser der de berører L1. Fire fokuserte Jest-suiter besto;
      Apex-tilgang og samlet brukerreise er ikke dermed verifisert.
- [ ] Formål, observerbar atferd, scope og eksisterende kontrakt er godkjent.
- [ ] Berørte produksjonsfiler, metadata og testsøm er identifisert.
- [ ] Pakkeeier godkjenner eventuelle endringer i avhengigheter.
- [ ] På/av/mangler/permission/feil og serveraktivering er spesifisert.
- [ ] Callout/DML-rekkefølge, bulkgrenser, CRUD/FLS og sharing er eksplisitte.
- [ ] Direkte kall og negative person-/org-/filtilfeller er inkludert.
- [ ] Fokusert red-test kan kjøres, eller Apex-orgblokkeringen er dokumentert.
- [ ] Deploy-/publiseringsomfang og rollback er godkjent.
- [ ] Ingen større eller nye rødsonebeslutninger skjules i implementeringen.

## Før rolleaktivering

- [ ] Arbeidsgiver: hele serverbundne støtte-/filkjeden fra L1 er verifisert.
- [ ] Partner: godkjent kilde, capability-/operasjonsmatrise og aktuell rettighet.
- [ ] Privatperson: både innsending/varsling (L3) og liste/detalj/svar/filer (L4).
- [ ] Minimumstilgang, annen bruker/org/rolle og direkte filtilgang er testet.
- [ ] Skjermede brukere og gammel flyt fungerer som avtalt.
- [ ] Teknisk kildefeil og manglende adresse gir tydelig, sikker feilatferd.
- [ ] Faktiske flaggverdier/pilotpermissions og publisert nettsted er kontrollert.
- [ ] Ingen bred faseprofil aktiverer uferdige roller utilsiktet.
- [ ] Rollback er faktisk prøvd, inkludert direkte kall og sendte personhenvendelser.
- [ ] Test-/deploy-/publiseringsresultat har eksakt revisjon og nødvendig evidens.

## Ved metadatafjerning eller navnendring

- [ ] Egen godkjent sak og runbook med berørte API-navn, backup og rollback.
- [ ] Historiske meldinger og gammel skjermet flyt er ivaretatt.
- [ ] Scratch- og SIT2-verifisering har faktisk evidens og nødvendige approvals.
- [ ] Produksjonsarbeid er overlatt til Team Platforce; ingen agentaksess.

## Nåværende status

Tidligere lokale portal-/script-tester og 68 fokuserte Apex-tester er bestått;
de er ikke bevis for hele L1 etter siste innfletting. Rolle-/capability-/
flow-/klassemetadata er tidligere avstemt. Scratch-flagg og
Community-permission har dokumenterte avvik; komplett effektiv tilgang,
publisert login/viewer/filer og personkjede er ikke verifisert.
En isolert nettlesertest har vist syntetisk privat opplasting i scratch, men
ikke sikker filbinding til utkast eller virksomhet. Filsperren i L1 beholdes
inntil kontrakt og nødvendige kontroller er verifisert.
Se [verifiseringsrapporten](verifisering.md) for eksakte resultater og blokkering.
