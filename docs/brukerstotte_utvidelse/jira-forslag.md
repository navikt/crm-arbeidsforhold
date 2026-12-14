# Forslag til Jira-organisering

**Oppdatert:** 7. desember 2026. **Status:** Forslag, ingen Jira-issues opprettet.

Kodene E1/S1/T1 nedenfor er lokale referanser i forslaget, ikke ekte Jira-nøkler.
Repositoryet bruker GitHub Issues som arbeidsoppgavenes system of record.
Avklar om Jira skal være planleggingsvisning med lenket GitHub-sak, eller om
arbeidsflyten skal endres. Ikke opprett to uavhengige sannhetskilder.

## Prioritering besluttet 8. desember 2026

L1 er valgt som første utviklingsleveranse. E1/S2/S3 prioriteres etter
relevante L0-avklaringer i S1; partner- og personbeslutninger trenger ikke
være ferdige for dette. Eksisterende nedbrytning dekker fortsatt omfanget.
Akseptansekriterier og testkrav er forslag inntil L1s konkrete
løsningsforslag er godkjent. Ingen oppgaver er opprettet, og valget er ikke
implementeringsgodkjenning. Se [beslutningsloggen](decision-log.md).

## Epics

| Epic | Tittel og formål                                  | Omfang                                                                 | Akseptansekriterier                                              | Avhengighet                                                          | Leveranser | Testkrav                                                             |
| ---- | ------------------------------------------------- | ---------------------------------------------------------------------- | ---------------------------------------------------------------- | -------------------------------------------------------------------- | ---------- | -------------------------------------------------------------------- |
| E1   | Verifisert fundament og trygg organisasjonsstøtte | Baseline, operasjonsgrenser og serverbundet organisasjonsutkast        | Verifisert baseline og arbeidsgiverens støtteflyt uten regresjon | Godkjent tilgang til riktig scratch og relevante produktbeslutninger | L0–L1      | Portalregresjon, direkte kall, org-/brukergrenser og filer           |
| E2   | Samarbeidspartner med godkjente rettigheter       | Partnerkilde, capabilities og gjenbrukte tjenester                     | Bare godkjent representasjon og tjenester, selektiv aktivering   | G1/G2, E1 for støttekjeden                                           | L0/L2/L5   | Aktiv/tilbakekalt representasjon, kildefeil og flere organisasjoner  |
| E3   | Personlig brukerstøtte og dialog                  | Innsending, adresse, eierskap, liste, detalj, svar og filer            | Komplett egen-scope uten virksomhetsarv                          | G2–G5/G7/G10                                                         | L3–L5      | To personer, flere roller, filtilgang, varsling og intern behandling |
| E4   | Kontrollert utrulling og reversibilitet           | Selektiv pilot, dokumentasjon, rollback og eventuell senere opprydding | Faktisk verifisert aktivering/rollback per rolle                 | Ferdige skiver for den aktuelle rollen                               | L5–L6      | On/off/mangler/feil, login/direktelenker og regresjon                |

## Stories og Tasks

Tasks arver formål, omfang, akseptansekriterier og testkrav fra sin angitte
Story. Tasklinjen presiserer egen leveranse, avhengighet og ferdigkriterium;
ingen Task er en selvstendig godkjenning av mer omfang.

### S1 – Avstem beslutninger og scratch-baseline

- **Epic/leveranse:** E1, L0.
- **Formål:** Skille besluttet kontaktmodell, observert kode og faktisk org-status.
- **Omfang:** Rolle-/operasjonsmatrise, metadata-/tilgangsavstemming,
  publiserte ruter, adresse-/Flow-avhengigheter og formell ADR-status.
- **Akseptanse:** G1–G10 har faktisk status og ansvar; repo-/org-forskjeller har
  evidens eller konkret blokkering. Ingen kode implementeres.
- **Avhengighet:** Uavhengig verifisert scratch-identitet og godkjent terminal.
- **Testkrav:** Eksisterende portal-Jest og fokuserte orgkontroller; ingen live
  eksterne integrasjoner.
- **Tasks:** T1.1: repo-/metadataavstemming; T1.2: ekstern lisens og effektiv
  CRUD/FLS/sharing; T1.3: avhengighetsviewerens detalj-/svar-/filkontrakt.
  Alle tilhører L0, avhenger bare av sine faktiske kilder og godkjennes med
  dokumentert funn/resultat, ikke bare utført lesing.

### S2 – Opprett organisasjonsbundet støtteutkast fra skjemaet

- **Epic/leveranse:** E1, L1.
- **Formål:** Koble eksisterende serverbinding til faktisk brukerflyt.
- **Omfang:** Avgrenset controllerendpoint rundt `beginDraft`, skjemakobling,
  kontekstvisning, autorisasjon og gamle kall med flagg av. Ta med både generell
  støtte og «Søknad under behandling», og bevar valgt søknadskobling.
- **Akseptanse:** Skjemaet starter serverbundet utkast for godkjent organisasjon.
  Ukjent bruker/org eller teknisk rettighetsfeil gir ikke utkast/opplasting.
  Søknadsgrenen tillater bare en søknad i opprinnelig virksomhet som brukeren
  allerede har tilgang til; den oppretter ikke søknadstilgang via `SUPPORT`.
  Innsynsrettigheten alene gir ikke adgang til å opprette eller sende nye
  støtteutkast; søknads- eller brukerstøtterettigheten kreves.
  Gammel flyt fungerer som avtalt med ny rollevei av.
- **Avhengighet:** S1/G2/G5/G6 for arbeidsgiver.
- **Testkrav:** Fokusert LWC/Apex red–green, minimumstilgang, annen bruker/org
  og avslag på nytt utkast ved bare innsynsrettighet.
- **Tasks:** T2.1: controller-/servicegrense; T2.2: LWC og tilgjengelig
  kontekst-/feilvisning. T2.2 avhenger av avtalt T2.1-kontrakt; ferdig når
  DOM/Apex-samspill og faktisk binding er verifisert.

### S3 – Ferdigstill bundet støtte med sikre filhandlinger

- **Epic/leveranse:** E1, L1.
- **Formål:** Fullføre hele utkast → fil → innsendingskjeden.
- **Omfang:** Oppdatering, ferdigstilling, allowlist for skjemafelt, filberikelse/
  sletting og revalidering av lagret kontekst. Knytt søknadsrelaterte vedlegg
  til Thread etter servervalidering; bekreft viewer-/tilgangsstøtte før binding.
- **Akseptanse:** Ingen kontekst kan flyttes fra klientmetadata; ingen fil
  kobles/slettes utenfor scope. Eldre utkast gjenbrukes bare når oppretter,
  opprinnelig virksomhet, status og filscope kan verifiseres; ellers startes
  nytt utkast. Ingen massebinding/migrering. Representanter med nødvendig
  meldingsrettighet for samme virksomhet kan lese innsendt henvendelse;
  rettighetsgrunnlag og effektiv liste-/viewertilgang må avklares og verifiseres.
  Representanter med nødvendig svarrett for samme virksomhet kan svare i åpen
  tråd etter ny serverkontroll; rettighetsgrunnlag og viewerstøtte må avklares
  og verifiseres. Representanter med nødvendig tilgang kan se og laste ned
  henvendelsens vedlegg etter serverkontroll; faktisk tilgang må verifiseres.
  Representanter med nødvendig svarrett kan legge ved nye filer i sitt svar i
  en åpen tråd etter serverkontroll; filbinding og viewerstøtte må verifiseres.
  Eksterne representanter kan ikke slette, endre eller erstatte innsendte filer;
  korrigert fil kan sendes i et nytt svar. Navs interne håndtering og relevante
  arkiv- og personvernkrav er ikke avgjort. Avslag/kildefeil er tydelige.
- **Avhengighet:** S2 og godkjent behandling av kontekstbytte G6.
- **Meldingsrettigheter:** Hver av søknadsrettigheten, brukerstøtterettigheten
  og `nav_arbeidsforhold_aa-registeret-innsyn-arbeidsgiver` for aktuell
  virksomhet skal kunne gi de avtalte meldingshandlingene. Innsynsressursens
  faktiske kontrakt og tekniske støtte må verifiseres.
- **Eldre henvendelser:** De nye reglene kan også gjelde eldre innsendte
  arbeidsgiverhenvendelser når virksomhet, aktuell rettighet, trådstatus og
  relevant filbinding kan verifiseres. Ved manglende nødvendig verifisering
  stoppes handlingen i ny flyt med beskjed om å kontakte Nav. Gammel tilgang
  endres ikke gjennom vedtaket. Kartlegging gjenstår; ingen automatisk
  migrering eller sletting er besluttet.
- **Sendte meldinger:** Eksterne kan ikke redigere dem; korrigering kan sendes
  som nytt svar i åpen tråd. Eksterne kan heller ikke slette dem selv; ved feil
  kan brukeren korrigere eller kontakte Nav. Intern håndtering, eventuelle
  lovpålagte slettekrav og viewerstøtte er fortsatt åpne.
- **Tilbakerulling:** Hvis en handling ikke kan tilbakerulles med dokumentert
  sikkerhet, stoppes bare denne midlertidig med tydelig beskjed. Stoppmekanisme,
  ansvar, videre oppfølging og faktisk tilbakerulling må beskrives og verifiseres.
- **Første aktivering:** L1 starter med en avgrenset pilot før bredere
  aktivering. Piloten avgrenses til bestemte brukere, for virksomheter de har
  nødvendig rettighet til; pilotdeltakelse gir ikke datarettighet. Utvelgelse,
  faktisk selektiv mekanisme, ansvar og godkjenning av pilotstart må avklares
  og verifiseres.
- **Testkrav:** Direkte controllerkall, orgbytte under innsending,
  tilbakekalling, vedlegg utenfor scope, verifiserbare/ikke-verifiserbare eldre
  utkast, søknads-ID fra annen virksomhet, filer som ellers ville blitt liggende
  på ubrukt utkast, lesing etter innsending for annen representant med rettighet,
  svar fra annen representant med svarrett, avslag ved annen virksomhet,
  manglende eller tilbakekalt rettighet eller lukket tråd og eksisterende
  støtteregresjon. Test vedleggsvisning og -nedlasting for autorisert
  representant, nye vedlegg i svar fra autorisert representant og avslag for
  filer utenfor henvendelsen eller ved ugyldig rettighet, virksomhet eller
  trådstatus. Test avslag på ekstern sletting av innsendte filer, også ved
  direkte filkall, avslag på endring eller erstatning av innsendte filer,
  korrigert fil i nytt svar og godkjent filhåndtering i oppretterens uferdige
  utkast. Test hver av de tre meldingsressursene separat samt avslag ved
  manglende eller tilbakekalt rettighet og teknisk kildefeil. Test
  verifiserbare eldre innsendte henvendelser og avslag med tydelig beskjed
  når en nødvendig kontroll ikke kan bekreftes. Test avslag på ekstern
  meldingsredigering og sletting, også ved direkte serverkall, og korrigering
  som nytt svar. Test trygg stopp og at øvrige trygge handlinger fortsatt virker
  ved tilbakerulling uten dokumentert sikkerhet. Test selektiv pilotaktivering
  og avslag utenfor piloten, samt en pilotbruker med flere virksomheter og ulike
  rettighetsutfall.
- **Task:** T3.1: utkast-/filscope gjennom ferdigstillingsgrensen, L1; avhenger
  av S2 og er ferdig først når både vedvarende data og negative handlinger er testet.

### S4 – Godkjenn partnerkilde og operasjonsmatrise

- **Epic/leveranse:** E2, L0.
- **Formål:** Erstatte antakelsen om arbeidsgiverrettigheter med faktisk vedtak.
- **Omfang:** Representasjon, aktuell rettighet, kildeprioritet, tilbakekalling,
  capabilities og lese-/skrivenivå.
- **Akseptanse:** G1/G2 har produkt-, kilde- og tilgangseiergodkjenning; ACR
  er ikke brukt som implisitt autorisasjon.
- **Avhengighet:** Relevant kildeeier, ikke S2/S3.
- **Testkrav:** Godkjente positive, negative og tekniske eksempelutfall for senere mocks.
- **Task:** T4.1: dokumenter kildekonflikt og tilbakekalling, L0; ferdig når
  forventede utfall og krav til ferskhet er besluttet.

### S5 – Håndhev partnerpolicy i eksisterende rolleflyt

- **Epic/leveranse:** E2, L2.
- **Formål:** Gi partner bare godkjente handlinger.
- **Omfang:** Rolle-/capabilitymetadata, eksisterende RoleAccessService og
  målrettet kildeadapter bare hvis S4 krever det.
- **Akseptanse:** Portal og operative kall gir samme godkjente scope.
  Ingen automatisk avtale-/søknadstilgang fra rollen.
- **Avhengighet:** S4; S3 før partnerstøtte aktiveres. Ny/live ekstern
  integrasjon krever separat godkjenning.
- **Testkrav:** Aktiv/tilbakekalt/utløpt representasjon, kildefeil,
  flere organisasjoner, direkte kall, flagg av og arbeidsgiverregresjon.
- **Task:** T5.1: metadata/policy med mocks, L2; ferdig når godkjent
  operasjonsmatrise er testet på samme kontrakt klienten bruker.

### S6 – Avklar personlig dialog, adresser og intern behandling

- **Epic/leveranse:** E3, L0.
- **Formål:** Fryse eierskap og datagrense uten ny kontaktmodell.
- **Omfang:** Inquiry/Thread/svar/filer, kryssrolle-synlighet, privat
  kontaktpunkt, varslingsadresse og intern kø/eier/svarrett.
- **Akseptanse:** G3–G5/G7/G10 har konkrete vedtak, minste permissions
  og godkjent håndtering av skjerming og manglende adresse.
- **Avhengighet:** S1 sin relevante lisens-/pakkeevidens.
- **Testkrav:** To personer, to roller, tidligere organisasjon og
  saksbehandlersvar inngår som godkjente forventninger.
- **Task:** T6.1: eierskaps-/varslingsmatrise, L0; ferdig når faktisk
  person-/filbinding og mottakerregel er godkjent.

### S7 – Send personlig henvendelse uten virksomhetskontekst

- **Epic/leveranse:** E3, L3.
- **Formål:** Verifiserbar personlig innsending, deployert mørkt.
- **Omfang:** Serverbundet personutkast, nødvendige additive kontekstfelt,
  kontaktpunkt, skjema uten organisasjonssøknader og nødvendige Flow-grener.
- **Akseptanse:** Riktig personbinding/adresse, ingen gammel virksomhet på
  henvendelse/tråd, sikker filbinding og korrekt intern behandling.
  Rollen holdes av for ordinære brukere frem til komplett dialog.
- **Avhengighet:** S6; S2 kan gi gjenbrukbar klientkobling, men skal ikke
  brukes som begrunnelse for en ny generell abstraksjon.
- **Testkrav:** Innsending med tidligere organisasjon, manglende privatadresse,
  skjerming, feilbinding, direkte kall og gammel flyt.
- **Tasks:** T7.1: personutkast/kontekst; T7.2: Flow/kontaktpunkt/varsling;
  T7.3: skjema/feilvisning. Alle tilhører L3. T7.2 og T7.3 bruker T7.1 sin
  avtalte kontrakt og verifiseres gjennom offentlig innsending og lagrede data.

### S8 – Vis bare personlig godkjente tråder

- **Epic/leveranse:** E3, L4.
- **Formål:** Gjenbruk trådlisten med egen-scope.
- **Omfang:** MyThreadsController og LWC med godkjent rolle-/personfilter,
  tom-/feiltilstand og cacheoppfrisking.
- **Akseptanse:** Ingen organisasjon eller annen person/rolle kommer inn
  via filteret; liste og direkte serverkall håndhever samme scope.
- **Avhengighet:** S7 og eierskapsvedtak S6.
- **Testkrav:** To personer, flere roller, tom liste, teknisk feil og
  stale wiredata etter kontekstbytte.
- **Task:** T8.1: controller-/LWC-filter, L4; ferdig når atferd og negativ
  dataavgrensning er testet, ikke bare antall returnerte rader.

### S9 – Sikre personlig detalj, svar og filtilgang

- **Epic/leveranse:** E3, L4.
- **Formål:** Fullføre oppfølgingen av personlig henvendelse.
- **Omfang:** Eksisterende viewer-kontrakt, direkte trådsider, svar,
  filopplasting/nedlasting og intern lukking.
- **Akseptanse:** Tråd- og fil-ID utenfor scope gir ingen innhold/skriving;
  godkjent bruker og saksbehandler kan utveksle svar.
- **Avhengighet:** S7/S6 og T1.3; S8 før komplett brukerpilot.
  Separat pakkeeiergodkjenning hvis viewer må endres.
- **Testkrav:** Direkte record-/fillenke, annen person/rolle, lukket tråd,
  tilbakekalling, vedlegg og faktisk ekstern minimumstilgang.
- **Task:** T9.1: pakke-/orgkontrakt gjennom nettsted, L4; ferdig når
  detalj, svar og filhandlinger er verifisert separat fra trådlisten.

### S10 – Pilot og tilbakerulling for én ferdig rolle

- **Epic/leveranse:** E4, L5. Opprett én konkret story per godkjent rolle.
- **Formål:** Selektiv aktivering uten å vente på alle grupper.
- **Omfang:** Flaggeier, førverdier, pilotpermission, publisering ved behov,
  oppgraderingskontroll og håndtering av eksisterende henvendelser ved rollback.
- **Akseptanse:** Bare avtalt rolle aktiveres; on/off/mangler/feil er testet;
  rollback er utført og bevist på riktig revisjon i godkjent ikke-produksjonsorg.
- **Avhengighet:** Arbeidsgiver: S3. Partner: S3/S5. Privatperson: S7/S8/S9.
  Alle: G8 og relevant org-/tilgangsevidens.
- **Testkrav:** Portal/direktelenker/login, to faner, flaggpermission,
  saksbehandlersvar og gammel flyt etter deaktivering.
- **Tasks:** T10.1: selektiv konfigurasjons-/oppgraderingskontroll; T10.2:
  aktivering/rollback-evidens. Begge L5; T10.2 avhenger av godkjent T10.1.

### S11 – Vurder fjerning av dokumentert overflødig overgang

- **Epic/leveranse:** E4, L6; ikke klar for implementering nå.
- **Formål:** Kontrollert senere opprydding.
- **Omfang:** Bare dokumenterte gamle kontrakter/brytere; egen runbook.
- **Akseptanse:** Historiske data og skjermet gammel flyt bevares;
  API-navn, backup, rollback og miljøverifisering er dokumentert.
- **Avhengighet:** S10, stabil driftsperiode og særskilt godkjenning.
- **Testkrav:** Regresjon og faktisk slettings-/navneverifisering; SIT2 etter
  approval, produksjon bare ved Team Platforce.
- **Task:** T11.1: avhengighets-/fjerningsanalyse, L6; ingen sletting før
  konkrete kandidater og runbook er godkjent.

## Felles ferdigkriterium

Storyen har godkjent scope, observerbar atferd og testseam; relevante lokale og
org-avhengige kontroller har faktisk resultat; dokumentasjon og rollback er
oppdatert. Blokkerte kontroller oppgis med eksakt nødvendig forutsetning.
Godkjenn bare den neste avtalte leveransen, ikke hele Epic-en implisitt.
