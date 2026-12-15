# Utrulling og tilbakerulling av kontaktmodellen

Runbook for [K10 #1235](https://github.com/navikt/crm-arbeidsforhold/issues/1235). Krava står i
[spesifikasjonen](../../../.github/specs/aareg-contact-model.md#9-utrulling), og skjerminga i
[ADR-0008](../../adr/0008-skjerming-i-kontaktmodellen.md).

## Implementert flagg- og datatilgang

Kontaktmodellen har elleve `Feature_Flag__mdt`-postar: ei felles masterport, ni opphavlege kontaktmodellflagg og
`AAREG_ContactModel_ApplicationBasis` for dei utvida picklist-tilstandane i søknadsskjemaet. Alle postane er av i
kjeldekoden. Ein underfunksjon er berre aktiv når masterporten og hennar eige flagg er på, og brukaren oppfyller
eventuelt pilotkravet. Manglande flagg eller feil gir av.

`AAREG_ContactModelGate` brukar `FeatureToggleBase` frå avhengigheita `feature-toggle` til å lese flaggpostane.
Porten kombinerer sjølv master, `Is_Enabled__c` og `FeatureManagement.checkPermission`, slik at admin-API-et også kan
vise skilnaden mellom konfigurert status og effektiv status for brukaren. Han brukar `getFeatureFlag()`, men ikkje
`FeatureToggleBase.isFeatureEnabled()`.

`FeatureToggleBase` lastar flagga gjennom `CustomMetadataDAO` frå avhengigheita `custom-metadata-dao`. I
produksjonskoden er DAO-en dermed brukt gjennom Feature Toggle-rammeverket; testfabrikken
`AAREG_ContactModelTestDataFactory` fyller i tillegg DAO-ens testkart direkte. Begge rammeverka er altså i bruk,
men DAO-en blir ikkje kalla direkte av produksjonsporten.

## Ansvar og godkjenning

| Miljø                        | Kven utfører          | Godkjenning                                                   |
| ---------------------------- | --------------------- | ------------------------------------------------------------- |
| Scratch `crm-arbeidsforhold` | Utviklar eller agent  | Ingen ny godkjenning. Verifiser org-ID-en først.              |
| SIT2                         | Utviklar              | Eksplisitt godkjenning av mål og handling før kvar operasjon. |
| Produksjon                   | Menneske, aldri agent | Team Platforce godkjenner metadataendringar og verifiserer.   |
| Fase 2 i produksjon (skugge) | Team Arbeidsforhold   | Tryggleiksansvarleg har godkjent ADR-0008.                    |

## Fasar

Kvar fase har ein fast profil. `Master` må vere på før noko underflagg kan vere aktivt. `User-flagg` omfattar
`OrgSelector`, `Profile`, `ContextAddress`, inngangsportalen og rollene, i tillegg til `ApplicationBasis`.
`phase`-profilane i skriptet set desse verdiane:

| Fase         | `Master` | `ShadowWrite` | User-flagg, inkl. `ApplicationBasis` | `LegacyMatchingOff` | Kommando i scratch        |
| ------------ | -------- | ------------- | ------------------------------------ | ------------------- | ------------------------- |
| 1 Mørk       | av       | av            | av                                   | av                  | `phase dark`              |
| 2 Skugge     | alle     | alle          | av                                   | av                  | `phase shadow`            |
| 3 Migrering  | alle     | alle          | av                                   | av                  | `plan`, `apply`, `verify` |
| 4 Pilot      | alle     | alle          | pilot                                | av                  | `phase pilot`             |
| 5 Brei       | alle     | alle          | alle                                 | av                  | `phase broad`             |
| 6 Skifte     | alle     | alle          | alle                                 | alle                | `phase switch`            |
| 7 Opprydding | Eiga sak | Eiga sak      | Eiga sak                             | Eiga sak            | Ingen                     |

`phase shadow` gjer skuggeskriving global, men viser ikkje den nye portal- eller picklist-åtferda.
`phase pilot` gjer brukarfunksjonane, inkludert `ApplicationBasis`, tilgjengelege for pilotløyvet.
`phase broad` gjer dei globale. `phase switch` slår i tillegg på `LegacyMatchingOff`.

`flags off|pilot|all` set alle elleve postar til same omfang. Det er ikkje det same som ein utrullingsfase:
til dømes set `flags pilot` også masterporten og `ShadowWrite` til pilot, medan `phase pilot` held desse to globale.
Bruk `phase` når du vil teste den dokumenterte utrullingsrekkjefølgja.

Funksjonell tilbakerulling betyr å setje runtime-profilen til førre fase; data som alt er skrivne, blir ikkje
automatisk rulla tilbake. Admin-status og migreringsoperasjonar er ikkje styrte av masterporten. Dei krev eigne
admin-/migreringsløyve, slik at ein kan kontrollere og handsame data medan runtime-funksjonane er av.

Kommandoane blir køyrde med `npm run contact-model -- <kommando>` og
`AAREG_SCRATCH_ORG_ID=<verifisert org-ID>`. Skriptet stoppar på alle andre org-ar. I SIT2 og produksjon blir
`Feature_Flag__mdt`-postane endra i Setup eller med ein godkjend deploy av dei elleve aktuelle postane, med same
verdiar som i tabellen. «Pilot» betyr `Required_Custom_Permission__c = AAREG_ContactModelPilot`, som blir gitt med
permission set `AAREG_ContactModel_Pilot`.

Brytarane for inngangsportalen (`EntryPortal`, `RoleEmployer`, `RolePartner` og `RolePrivate`) følgjer kolonna
`OrgSelector`, `Profile`, `ContextAddress`. Sjå [inngangsportal.md](inngangsportal.md).

## Før kvar fase

- [ ] `npm run contact-model -- status` (eller dashboardet «Aa-registeret Kontaktmodell») er lagra som evidens.
- [ ] Førre fase har gått minst éi veke utan nye feil frå `AAREG_ContactModel*`-klassane i applikasjonsloggen.
- [ ] Tilbakerullingssteget for fasen er lese og forstått.
- [ ] Brukarstøtta er orientert om fasar som endrar portalen (4, 5 og 6).

## 1 Mørk

1. Deploy pakka. Alle brytarar er av i repoet.
2. Kontroller at søknad, innsending og stadfesting fungerer som før.

Tilbake: ingen endring er gjord i data.

## 2 Skugge

1. Set profilen `shadow`.
2. Følg dashboardet: domenekontaktar, ACR og deltakingar aukar ved innsending.
3. Kontroller at skjerma personar ikkje får data (testskript 8).

Tilbake: set `dark`. Data som er skriven, blir verande og påverkar ikkje gammal modell.

## 3 Migrering

1. Køyr `plan` og les fordelinga på klasse A–E i rapporten «Migreringsrader per klasse».
2. Ta stilling til klasse B, C og E i rapporten «Søknader til manuell vurdering». Ingen av dei blir endra automatisk.
3. Køyr `apply`. Backup av gamle verdiar blir lagra per rad før endring.
4. Køyr `verify`. Avvik skal vere 0.

Tilbake: Dagens `rollback` er ikkje verifisert som trygg. Han kontrollerer
ikkje resultata frå alle delvise DML-operasjonar, så like `rolledBack`- og
`linked`-tal beviser ikkje at data er gjenoppretta. Avklar og rett
[det registrerte funnet](https://github.com/navikt/crm-arbeidsforhold/issues/1229#issuecomment-7732687009)
før APPLY eller tilbakerulling når gjenoppretting er nødvendig.

Kontaktmodellmigreringa les innsendte `Application__c`-postar (`Casehandler_Status__c != NULL`) og koplar berre
klasse A. Ho opprettar eller gjenbrukar domenekontakt, ACR, kontaktpunkt frå søknadens e-post og
`Submitter`-deltaking. Klasse B–E blir ikkje endra. Gamle kontaktar og historiske postar blir ikkje sletta.
Migreringa er ei eiga admin-operasjon og krev `AAREG_ContactModelMigrate`; ho er ikkje slått av med `Master`.

## Kontaktmodellmigrering og P360

P360 har ei separat migrering med eiga `Migration_Cutoff__c`, `Migration_Completed__c` og
`P360_Archive_Processing`-brytar. Kontaktmodellfasane endrar ikkje desse verdiane, og
`AAREG_ContactMigrationBatch` køyrer ikkje P360-migreringa.

Migreringane deler likevel datagrunnlag. Kontaktmodell-`APPLY` kallar `AAREG_ContactModelService.recordSubmissions`,
som opprettar eller oppdaterer `RelatedContact__c` med innsendarrolle og e-posten frå søknaden. P360 byggjer
arkivbrev frå gjeldande søknad og `RelatedContact__c` når arkivjobben blir prosessert; kølegging av P360-jobben
frys ikkje dette innhaldet. Difor kan kontaktmodell-`APPLY` før P360-arbeidaren køyrer endre kontaktopplysningane i
eit historisk P360-brev. Kontroller og godkjenn rekkjefølgja og brevinnhaldet før ei kombinert migrering.

Ei P360-arkivering som alt er stadfesta i P360 blir ikkje endra når kontaktmodellflagga blir slått av eller
kontaktmodellmigreringa blir køyrd. P360-rollback og kontaktmodell-`ROLLBACK` er to ulike handlingar; ingen av dei
skal reknast som trygg utan den relevante, verifiserte rollback-planen. Sjå [P360-migreringsrettleiinga](../../integrations/p360/migrering.md)
for cutoff, køjobbane, ekstern effekt og eigne kontrollar.

## 4 Pilot

1. Tildel permission set `AAREG_ContactModel_Pilot` til utvalde portalbrukarar.
2. Set profilen `pilot`.
3. Pilotbrukarane vel rolle og organisasjon før søknaden, har «Min profil» og får stadfesting til adressa for
   organisasjonen.

Tilbake: set `shadow`. Pilotbrukarane får den gamle flyten att ved neste sidelasting.

## 5 Brei

1. Set profilen `broad`.
2. Følg talet på førespurnader til brukarstøtta om organisasjonsval og adresser.

Tilbake: set `pilot` eller `shadow`.

## 6 Skifte

1. Set profilen `switch`. Innsending koplar no domenekontakten og opprettar ikkje lenger ein kontakt per e-post.
2. Skjerma personar følgjer framleis den gamle koplinga (ADR-0008).

Tilbake: set `broad`. Den gamle koplinga per e-post er straks i bruk igjen.

## 7 Opprydding

Eiga sak med eigen runbook. Ho skal liste alle API-namn som blir sletta eller endra, gamle og nye namn,
godkjenningar, skript, tilbakerulling og verifisering. Rekkjefølgja er:

1. Scratch: utfør og verifiser.
2. SIT2: etter eksplisitt godkjenning, verifiser slettinga.
3. Produksjon: Team Platforce godkjenner, utfører og verifiserer.

Den gamle koplinga kan berre avgrensast til skjerma personar, ikkje fjernast (ADR-0008).

## Kjende opne punkt

- `AAREG_createSupportContact` (førespurnader til brukarstøtta) brukar framleis den gamle kontaktkoplinga. Eiga
  oppfølging.
- Rolla frå start-steget (arbeidsgivar eller samarbeidspartnar) blir ikkje lagra. Det finst ikkje noko felt for
  henne på søknaden. Domeneavgjerd står att.
