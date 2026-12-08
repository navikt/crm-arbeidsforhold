# Situasjonsanalyse etter merge fra main

**Analysert:** 7. desember 2026. **Kilderevisjon:** `26333e50`.
**Sammenligningspunkt:** lokal `main`, `3c5dd145`, som også er merge-base.
**Tidligere spesifikasjonsgrunnlag:** dokumentoppdateringen `0404dfde`.

Dette er en statisk gjennomgang av samlet løsning etter merge, supplert med lokale
tester. Scratch-status må dokumenteres separat i [verifiseringen](verifisering.md).
Et kodefunn er ikke bevis på deploy, publisering, effektiv tilgang eller aktivert funksjon.

## 1. Relevante endringer fra main

| Kilderevisjon      | Levert i repoet                                                                       | Betydning for oppgaven                                                        |
| ------------------ | ------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| `7ff4e9b8` (#1309) | Identitetskontroller i HomeController; delingshjelperen er ikke lenger `@AuraEnabled` | Den gamle sikkerhetsbeskrivelsen kan ikke gjenbrukes som en uendret funnliste |
| `2d398a04` (#1238) | Kontaktmodell, inngangsportal, rollesider og adminfunksjoner bak avslåtte brytere     | Tidligere planlagte portal-, modell- og gatefundamenter finnes allerede       |
| `da552b9e` (#1310) | Serverbundet opplastingsbatch og utkastvalidering                                     | Delvis støttefundament; ikke ferdig klientkobling eller personstøtte          |
| `51a2fc39` (#1319) | ExperienceBundle i automatisk deploy-område og dekoratøroppsett                       | Ny portal skal bruke denne bundlen, ikke en parallell eller eldre bundle      |
| `8be34257` (#1367) | Aksel v8 i portalkomponentene                                                         | Gjenbruk eksisterende tilgjengelige byggesteiner                              |
| `b650d60e` (#1371) | Sharing rules utenfor 2GP, i auto-deploy-området                                      | Ekstern scope må ikke forveksles med interne admin-delingsregler              |
| `ef11978e` (#1326) | P360-transport og endringer i søknads-/avtaleflater                                   | Nye tilgangsgrep må bevare innsending, arkivering og brevkopier               |

Ikke alle disse endringene kom i siste merge. Kontaktmodell, portal og dialogbinding
kom inn gjennom tidligere main-merger. Siste merge tilfører særlig P360-relaterte
endringer i søknads- og avtalekontrollerne. Branch-diffen mot main for dialogområdet
er tom; utvidelsens særskilte branchinnhold er dokumentasjon.

## 2. Kontaktmodellen

Kilde: [kontaktmodellspesifikasjonen](../../.github/specs/aareg-contact-model.md),
[modellens README](../architecture/kontaktmodell/README.md) og
[ContactModelService](../../force-app/contactModel/classes/AAREG_ContactModelService.cls).

- Én domenekontakt per portalbruker gjennom unik `AAREG_Identity_Key__c`.
- Teknisk primærkonto kommer fra
  `AAREG_Default_Settings__c.Contact_Model_Account_Id__c`.
- ACR har `AAREG_Managed__c` og `AAREG_Altinn_Verified_At__c`; standard `Roles`
  brukes ikke av kontaktmodellen.
- Adresser lagres i `AAREG_Contact_Point__c`, med Private intern og ekstern deling,
  Lookup til Contact og unik `Context_Key__c`.
- `RelatedContact__c` har `Contact__c`, `Role__c`, `Participation_Key__c` og
  `Contact_Point__c`. `Email__c` er et transaksjonsøyeblikksbilde.
- Søknadsinnsending kaller `AAREG_ContactModelShadowWriteJob.enqueueForCurrentUser`.
  Kontaktmodellen arbeider på `Application__c`; `Access_Request__c` er et annet,
  relatert objekt, ikke synonym for søknaden.
- Profilkontrolleren finner egen domenekontakt og eget kontaktpunkt på serveren.
  Organisasjonsadresse krever Altinn-kontroll. Privatadresse avledes ikke fra
  en virksomhetsadresse.
- Skjermingsregelen ligger i `AAREG_ContactModelShielding`. Skjermede brukere
  holdes utenfor den nye modellen og portalen.

**Dokumentasjonsavvik:** Kontaktmodellens gamle README sier e-post på ACR, mens
spesifikasjon, ADR-0007, metadata og service bruker eget kontaktpunktobjekt.
Oppdragsgiver bekrefter godkjent modell; ADR-ene står fortsatt som «Foreslått».
Formell ADR-status må avstemmes av eier, ikke endres automatisk i denne oppgaven.

## 3. Portal, navigasjon og faktisk rolletilgang

Kilder: [EntryPortalController](../../force-app/contactModel/classes/AAREG_EntryPortalController.cls),
[RoleAccessService](../../force-app/contactModel/classes/AAREG_RoleAccessService.cls),
[inngangsportalen](../architecture/kontaktmodell/inngangsportal.md).

| Del                         | Observert ansvar                                                                              |
| --------------------------- | --------------------------------------------------------------------------------------------- |
| `aaregEntryPortal`          | Viser serverens tilgjengelige rollevalg; ellers `aareg_home`                                  |
| `aaregRolePage`             | Bruker sidens `roleKey`, organisasjonsvelger, serveravgjørelse og capability-paneler          |
| `AAREG_PortalRole__mdt`     | `Employer` og `Partner`: Organization; `Private`: Person; sidereferanse og rollebryter        |
| `AAREG_RoleCapability__mdt` | Arbeidsgiver og partner har samme to Altinn-ressurser; ingen privat-capabilityposter          |
| `AAREG_RoleAccessService`   | `decide` og `require`, aktive brytere, skjerming, konteksttype og rettighetsoppslag           |
| `aaregPortalContext`        | Rolle, organisasjonsnummer og eventuelt organisasjonsnavn i `sessionStorage`; bare navigasjon |
| `aaregPortalNav`            | Brødsmulesti og kontekstlinje; eksisterende undersider bruker fortsatt siste organisasjon     |

`sok-tilgang` gir `APPLICATION`, `MY_APPLICATIONS`, `AGREEMENTS`, `SUPPORT` og
`MESSAGES`. Bare `brukerstotte` gir `AGREEMENTS`, `SUPPORT` og `MESSAGES`.
Dette er observert metadata og testatferd, ikke godkjenning av partnerens rettigheter
eller av alle lese-/skriveoperasjoner under `AGREEMENTS`.

Personrolla kontrollerer at organisasjon ikke sendes og at eksisterende personidentitet
finnes. Den returnerer `GRANTED` med tom capabilityliste i dagens repo.
Profilpanelet vises på privatrollesiden også uten en separat profilinnstillingssjekk
der; profilserveren håndhever `Profile`-bryteren.

Portalens `decide` skriver `LastUsedOrganization__c` etter godkjent organisasjonsavgjørelse
og deler avtaler når `AGREEMENTS` er gitt. Dette er en overgang med sideeffekter,
ikke en rent lesende autorisasjonsoperasjon. Personavgjørelsen tømmer ikke brukerfeltet.

## 4. Brukerstøtte, meldinger og filer

Kilder: [støttekontrolleren](../../force-app/dialog/classes/AAREG_contactSupportController.cls),
[trådlisten](../../force-app/dialog/classes/AAREG_MyThreadsController.cls),
[opplastingstjenesten](../../force-app/dialog/classes/AAREG_MessageUploadService.cls),
[skjemaet](../../force-app/main/default/lwc/aareg_contactSupportForm/aareg_contactSupportForm.js).

- Skjemaet bruker fortsatt `initDraftRecord({ userId })`, ikke `beginDraft`.
  Det laster organisasjonens søknader som mulige koblinger og bruker `lightning-file-upload`.
- `AAREG_MessageUploadService` binder uploader, rolle, organisasjon og eventuelt utkast.
  Den krever `SUPPORT` og at organisasjonen fortsatt stemmer med brukerfeltet.
  `beginBatch` og `beginDraft` har bare testkall i undersøkt produktkilde.
- Eksisterende støtteoppdatering, ferdigstilling og Inquiry-filberikelse kaller
  `validateDraftForUpdate`. Utkast uten serverbinding følger fortsatt eldre vei.
  Derfor er «ingen require-kobling» for kategorisk, men «alle serverkall er sikret»
  er også feil.
- Trådlisten filtrerer på kontoen til `LastUsedOrganization__c`, ikke domenekontakt
  eller privatperson. Den er `cacheable=true`.
- Tråddetaljen bruker `c:crmMessagingCommunityThreadViewer`, en avhengighetskomponent.
  Lokalmappen har ikke implementasjonen. Svar, nedlasting og faktisk effektiv
  filtilgang kan derfor ikke sertifiseres fra dette repoet alene.

### Automatisering som påvirker nye roller

| Flow                                       | Observert avhengighet                                           | Konsekvens                                                     |
| ------------------------------------------ | --------------------------------------------------------------- | -------------------------------------------------------------- |
| `AAREG_createSupportContact`               | Matcher Contact på Account og e-post ved opprettelse av Inquiry | Må ikke bli ny personidentitets- eller adresse-master          |
| `AAREG_SupportThreadUpdateAccountId`       | Finner konto fra Inquiry-organisasjonsnummer                    | Personlig tråd kan ikke arve en tilfeldig tidligere virksomhet |
| `AAREG_afterInsertUpdateThreadOwnerId`     | Leser Inquiry/Application og setter trådens konto/eier          | Må vurderes sammen med personlig eierskap og intern behandling |
| `AAREG_SupportSendNotificationToUser`      | `EmailQueue__c.TargetObjectId__c` fra `Inquiry.ContactId__c`    | Kontaktpunktets adresse brukes ikke automatisk som mottaker    |
| `AAREG_setThreadToInactiveOnInquiryClosed` | Lukking av Inquiry påvirker trådstatus                          | Må inngå i test av personlig svar- og lukkeflyt                |

## 5. Søknader, avtaler og tilgangsgrenser

[HomeController](../../force-app/externalAccess/classes/AAREG_HomeController.cls)
har nå kontroll av at mottatt bruker er innlogget bruker. Avtaledelingshjelperen
er offentlig Apex, men ikke lenger klienteksponert. Den gamle påstanden om
direkte eksponert delingsmetode er erstattet.

Søknads- og avtalelistene bruker fortsatt siste organisasjon. Søknadsinnsending
har felt-/statuskontroll, lagring, snapshot, P360-arkivering, brevkopi og skyggejobb.
Dette er ikke det samme som operasjonsspesifikk rolle-/Altinn-autorisasjon.
Eksisterende grenser må avstemmes før de deles med partner eller personflyten.
Funnene beskrives uten fremgangsmåter for misbruk.

## 6. Metadata og konfigurasjon

- `AAREG_CommunityPermission` gir tilgang til portal- og profilkontroller og
  nødvendige eksisterende Inquiry/Thread-felt. Den inneholder ikke en ferdig
  personlig record-scope-modell.
- `AAREG_ContactModel_Pilot` gir custom permissionen `AAREG_ContactModelPilot`.
  `AAREG_ContactModel_Admin` er administrativ, ikke ekstern brukerrettighet.
- `Inquiry__c` og kontaktpunkt har Private OWD i repoet. Effektiv tilgang må også
  undersøke profiller, permission sets, sharing og avhengigheter i org.
- `Thread__c.AAREG_Thread` er eksisterende record type. Ingen separat personlig
  Inquiry-record type eller meldingskontekstmodell er funnet i undersøkt metadata.
- `AAREG_MessageUploadBatch__c` lagrer organisasjonsbinding og tokendigest,
  ikke en ferdig personlig samtalemodell.
- Interne admin-delingsregler bruker public groups og omfatter Inquiry, Application
  og Agreement. De skal ikke gjenbrukes som ekstern autorisasjon.
- Feature flags ligger i `force-app/contactModel/customMetadata`; alle ni er av
  i repoet. `AAREG_ContactModelGate` bruker `FeatureToggleBase`.
  Avhengighetsmappen inneholder bare README, så pakkens interne kontrakt er ikke
  fullstendig lokalt tilgjengelig.
- ExperienceBundle er
  `force-app/unpackagable-with-auto-deploy/experiences/Aa_registeret1`,
  med rolle-ruter og `pageAccess: UseParent`. Bundlen er unntatt fra ignore-regelen.
- Prosjektets `sourceApiVersion` er nå `68.0`. Eldre versjonsomtale må ikke brukes
  som dokumentasjon på gjeldende Apex execution mode.

## 7. Konklusjon

Etter den lokale analysen ble det eksisterende scratch-målet verifisert og
avstemt. De 3 rollene, 16 capabilities, 5 støtteflows og 9 relevante
produksjonsklasser samsvarer med repoet. 68 Apex-tester er bestått.
Scratch har alle 9 flagg på uten pilotpermission og 2 avvik i
Community-permission; effektiv sluttbrukertilgang er ikke ferdig verifisert.
Detaljer og avgrensning står i [rapporten](verifisering.md).

Fundamentet kan gjenbrukes. Gjenstående arbeid ligger primært i operative
servergrenser, partnerens kilde og personlige henvendelser/tråder med tilhørende
filer og varsling. Portalens UI alene er ikke ferdig støtte for nye brukergrupper.
Se [gap-analysen](gap-analysis.md) og [verifiseringsrapporten](verifisering.md).
