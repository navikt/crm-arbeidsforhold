# Scratch-org: steg for steg

Bruk denne guiden for utvikling og testing frå `main`. Køyr éin kommando om
gongen frå prosjektrota, og stopp ved feil. Du treng ikkje ekte Altinn- eller
P360-tilgang for dei simulerte testane.

**Viktig:** Apex- og Jest-testar lagar eigne testdata. Dataa vi lastar inn her,
er for manuell testing og browser-E2E. Steg 3, 5 og 6 lastar inn alt som
finst av automatiske seed-data. To E2E-fixtures må du lage eller avgrense
sjølv; dei står i [steg 6b](#6b-fullfør-e2e-testdata-som-ikkje-blir-seeda).

## 1. Skaff verktøy og tilgang

- Git, VS Code med Salesforce Extension Pack og kompatibel Java.
- Node.js 22 LTS, minst 22.22.1, og Salesforce CLI 2.158.7.
- Mac/Linux: Bash og `jq`. Windows: PowerShell 7 LTS og Git for Windows.
- Godkjend tilgang til Dev Hub for scratch-oppretting, kapasitet til ein ny
  scratch-org og sikker tilgang til pakkeinstallasjonsnøkkelen.
- Ein scratch-admin som kan deploye metadata, køyre Apex, tildele permission
  sets, endre Setup og bruke **Log in to Experience as User**.

Få hjelp frå Team Arbeidsforhold/Team Platforce dersom tilgang manglar.
Dev Hub-tilgang og Salesforce-rettar er ikkje det same som GitHub-tilgang.
Ikkje legg nøklar, passord eller auth-URL-ar i kommandoar eller Git.
Bruk godkjend secret-løysing for `PACKAGE_INSTALL_KEY`.

For plattformdetaljar: [installer verktøy](kom-i-gang.md#1-installer-verktøy).

## 2. Hent `main` og installer lokale avhengigheiter

I ei **ny lokal mappe**:

```text
git clone --branch main https://github.com/navikt/crm-arbeidsforhold.git
cd crm-arbeidsforhold
npm ci
npx playwright install chromium
```

Chromium trengst også av kontaktmodell-seeden, som endrar ei Setup-innstilling
via nettlesaren. Du treng ikkje starte ein lokal webserver.

Har du alt ei arbeidsmappe, ta vare på eigne endringar før du oppdaterer frå
`main`. Ikkje køyr kloning/oppsett oppå arbeid du vil behalde.

## 3. Opprett scratch-orgen

**Dette steget er for utviklaren.** Oppsettet kan slette og erstatte orgen på
valt alias. Avklar Dev Hub, oppretting og eventuell erstatting først.
Ein agent skal aldri bruke ein produksjonstilknytt Dev Hub eller produksjon;
avtal menneskeleg utføring dersom Dev Hub krev det.

Kontroller [oppsettsfila](../sf-project.config.json) før køyring:

| Innstilling       | Venta i `main`                                                     |
| ----------------- | ------------------------------------------------------------------ |
| `defaultOrgAlias` | `crm-arbeidsforhold`                                               |
| `pool.use`        | `false` (`sfp` er då ikkje nødvendig)                              |
| `communityName`   | `Aa-registeret`                                                    |
| `dummyDataPlan`   | `dummy-data/Plan.json`                                             |
| `postSteps`       | `deploy`, `permsets`, `data`, `community`, `altinn-scenario-users` |

Bruk alltid eksplisitt alias `crm-arbeidsforhold`, også om di lokale
oppsettsfil har eit anna standardalias (til dømes `crm-arbeidsforhold-3`).
Testverktøya for kontaktmodell, Admin, P360 og E2E er hardkoda til dette
aliaset (`scripts/scratch-target.cjs`) og stoppar mot alle andre alias.
Peikar aliaset alt på ein org du vil behalde, avklar erstatting før du køyrer.
Kontroller at CLI-en er autentisert til den avklarte Dev Hub-en; ikkje stol på
eit ukjent standardmål.
Avklar også isolering av e-post, SMS og eksterne integrasjonar før dataimport.
Ein scratch-org er ikkje automatisk sperra for slike sideeffektar.

**Mac/Linux:**

```bash
npm run scratch-org -- --help
npm run scratch-org -- --alias crm-arbeidsforhold --dry-run
npm run scratch-org -- --alias crm-arbeidsforhold
```

**Windows, PowerShell 7:**

```powershell
npm run scratch-org '--' -Help
npm run scratch-org '--' -OrgAlias crm-arbeidsforhold -DryRun
npm run scratch-org '--' -OrgAlias crm-arbeidsforhold
```

Berre hjelp er offline. Dry-run kan kontakte Salesforce. Fullt oppsett
kontrollerer og installerer pakkeavhengigheiter, deployar produktet, tildeler
grunnrettar, importerer grunndata og interne testbrukarar, publiserer nettstaden
og opprettar éin syntetisk Community Plus-brukar med Altinn-scenario S01.
Kontroller sluttstatusen: eit hoppa-over-steg er ikkje utført.

Skriptet deployar Experience-bundlen **etter** resten av kjelda. I ein ny org
kan Network og ExperienceBundle ikkje opprettast i same deploy. Gamle orgar
med andre nettstadnamn må handterast etter
[nettstadguiden](surfaces/aaregisteret-nettstad.md), ikkje med tilfeldige omdøypingar.

## 4. Bind testverktøya til rett scratch-org

Finn org-ID-en frå det stadfesta opprettingsresultatet eller godkjend
scratch-oversikt. Samanlikn med lokal alias-/auth-oversikt:

```text
sf alias list
sf org list auth
```

Aliaset `crm-arbeidsforhold` må peike til same brukar og org-ID. Målet må vere
ein ikkje-utgått scratch-org, ikkje ein Dev Hub, med
`*.scratch.my.salesforce.com`-domene. Aliasnamnet åleine er ikkje bevis.
Ikkje kopier auth-oversikta til PR eller offentlege loggar.

Set den **uavhengig verifiserte** ID-en i terminalen. Byt ut plasshaldaren:

```bash
export AAREG_SCRATCH_ORG_ID='<verifisert scratch-org-ID>'
```

I PowerShell:

```powershell
$env:AAREG_SCRATCH_ORG_ID = '<verifisert scratch-org-ID>'
```

Testverktøya kontrollerer ID, scratch-type, domene og `IsSandbox=true` før
arbeid. Dei støttar berre aliaset `crm-arbeidsforhold`. Set variabelen på nytt
i ein ny terminal, og verifiser ny ID etter at orgen er erstatta.

## 5. Last inn kontaktmodell-data og slå på ny funksjonalitet

Køyr etter at steg 3 er fullført:

```text
npm run contact-model -- setup
npm run contact-model -- seed
npm run contact-model -- phase shadow
npm run contact-model -- plan
npm run contact-model -- apply
npm run contact-model -- verify
npm run contact-model -- phase switch
npm run contact-model -- status
```

Dette gir primærkonto, kontaktmodell-rettar, syntetiske kontakt-/søknadsvariantar,
migreringskøyring og kontaktpunkt for UI-testane. `seed` krev den generiske
portalbrukaren frå steg 3 og ledige High Volume Customer Portal-lisensar.
Han aktiverer audit-felt og tildeler scratch-only `CreateAuditFields`-tilgang.
`apply` endrar data: les `plan` først. Berre klasse A blir kopla automatisk.
Kontroller fullført køyring, `failed=0` og `deviations=0` etter `verify`;
exitkode 0 åleine er ikkje nok.

`phase switch` slår på **alle ni kontaktmodell-brytarane** for alle brukarar
i denne scratch-orgen, inkludert inngangsportal, dei tre rollesidene,
organisasjonsval, profil, kontekstadresser og ny kontaktkopling. P360 har ein
eigen brytar; sjå steg 7.

Gi CLI-/utviklarbrukaren tilgang til Admin-visingane og P360-jobbane:

```text
sf org assign permset --target-org crm-arbeidsforhold --name AAREG_Admin_Viewer --name AAREG_Admin_Access_Overview --name P360_Archive_Job_Viewer
sf apex run --target-org crm-arbeidsforhold --file bin/verify-altinn-test-user.apex
sf org open --target-org crm-arbeidsforhold
```

Opne **Arbeidsforhold Admin** og **Aa-registeret Kontaktmodell** i App Launcher.
For portaltest: finn den syntetiske Community-testbrukaren og bruk
**Log in to Experience as User** frå kontakten. Seed set ikkje passord og
konfigurerer ikkje ID-porten. Ein ny NetworkId kan krevje eiga oppfølging i
den pakkeeigde innloggingsløysinga; sjå [nettstadguiden](surfaces/aaregisteret-nettstad.md).

### Kven skal ha kva permissions?

| Brukar/føremål                         | Permission sets / føresetnad                                                                                                  |
| -------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| Intern saksbehandlar                   | `AAREG_Arbeidsforhold_Saksbehandling`                                                                                         |
| Brukarstøtte                           | `AAREG_Arbeidsforhold_Support`; vurder `AAREG_Arbeidsforhold_Support_Read_Only` for leserolla                                 |
| Ekstern testbrukar                     | Customer Community Plus-profil/lisens, nettstadmedlemskap og `AAREG_CommunityPermission`                                      |
| Syntetisk Altinn-scenario              | `AAREG_AltinnScenarioUser` **og** eksplisitt aktiv `AAREG_AltinnScenarioSetting__c` på brukaren; steg 3 set S01 / `subject-a` |
| Kontaktmodell-admin/migrering          | `AAREG_ContactModel_Admin`; `setup` tildeler dette til CLI-brukaren                                                           |
| Kontaktmodell-pilot                    | `AAREG_ContactModel_Pilot`; `setup` tildeler til CLI-brukaren, ikkje automatisk alle portalbrukarar                           |
| Admin-app og tilgangsoversikt          | `AAREG_Admin_Viewer` + `AAREG_Admin_Access_Overview` for oversikta over andre interne brukarar                                |
| Sjå P360-jobbar / scratch-kvitteringar | `P360_Archive_Job_Viewer` / `P360_Scratch_Capture_Access`                                                                     |
| Køyre/frigje P360-jobbar               | `P360_Archive_Job_Processing` / `P360_Archive_Release`, berre for aktørar som skal utføre desse handlingane                   |

Grunnoppsettet tildeler saksbehandling, support og community til CLI-brukaren
og rollebestemte sett til dei interne testbrukarane. Det er eit utviklaroppsett,
ikkje ein mal for minste produksjonstilgang. Pilotløyvet gir **ikkje** datatilgang.
Profiler/lisensar, CRUD/FLS, eigarskap og sharing må også stemme.
Test derfor som reell testrolle, ikkje berre som System Administrator.

## 6. Køyr testane

Køyr kvar kommando separat og noter resultatet:

| Test                   | Kommando                                                                                                      | Kva trengst?                                                                                  |
| ---------------------- | ------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| Node-/skriptkontraktar | `npm run test:node`                                                                                           | Lokale avhengigheiter; ingen org/testdata                                                     |
| LWC Jest               | `npm run test:unit -- -- --runInBand`                                                                         | Lokale mocks; ingen org/testdata                                                              |
| Apex                   | `sf apex run test --target-org crm-arbeidsforhold --test-level RunLocalTests --wait 60 --result-format human` | Deploya kode og pakkeavhengigheiter; testane lagar eigne records                              |
| Browser-E2E            | Sjå [steg 6c](#6c-køyr-browser-e2e-og-les-resultatet)                                                         | Steg 1–5 og [6b](#6b-fullfør-e2e-testdata-som-ikkje-blir-seeda), Chromium og publisert portal |

For ein fokusert LWC-test:
`npm run test:unit -- -- --runInBand <sti-til-testfil>`.
Har Apex-køyringa ikkje fullført innan ventetida, hent resultatet med
`sf apex get test --target-org crm-arbeidsforhold --test-run-id <test-run-id> --result-format human`.
Ikkje start same køyring på nytt berre fordi CLI-en slutta å vente.

Browser-suiten testar kontaktmodell, Admin, rapportar og delar av portalen.
Han endrar mellom anna syntetisk profiladresse; han er ikkje read-only.
Sjå både feil og **skipped** i resultatet. Rapport, skjermbilete og
`.auth`-filer under [E2E-mappa](../e2e/contact-model/) kan innehalde
sesjonar, org-detaljar og data. Ikkje commit eller del dei usanitert.

## 6b. Fullfør E2E-testdata som ikkje blir seeda

Gjer dette **før** første fulle E2E-køyring i ein ny org.

**1. Meldingstråd for portaltesten.** `seed` deler berre ein eksisterande
Aa-registeret-tråd for organisasjon `111111111` med portalbrukaren. Ingen seed
lagar tråden. Sjekk om han finst:

```text
sf data query --target-org crm-arbeidsforhold --query "SELECT Id FROM Thread__c WHERE CRM_Thread_Type__c LIKE 'AAREG%' AND CRM_Account__r.INT_OrganizationNumber__c = '111111111' LIMIT 1"
```

Får du 0 rader: logg inn som portalbrukaren (**Log in to Experience as User**,
sjå steg 5), vel organisasjon `111111111` og send ein kort, syntetisk
henvendelse via **Kontakt oss**. Avklar e-post-/SMS-isolering først. Køyr
spørjinga på nytt, og deretter:

```text
npm run contact-model -- seed
```

`seed` er idempotent og deler no tråden med portalbrukaren.

**2. Metadata-opprydding.** [admin-cleanup.spec.ts](../e2e/contact-model/admin-cleanup.spec.ts)
krev gammal metadata som berre finst i eldre orgar, og feilar derfor i ein
heilt ny scratch-org. Ikkje deploy gamle klassar eller slett metadata for å få
grønt. Køyr resten av suiten i ny org (steg 6c), og køyr denne fila berre i
ein org som faktisk har den eldre metadataen.

## 6c. Køyr browser-E2E og les resultatet

Ny scratch-org (utan metadata-oppryddingstesten):

```text
npm run e2e:contact-model -- --grep-invert "metadata og opprydding"
```

Org med eldre metadata (heile suiten):

```text
npm run e2e:contact-model
```

Resultatet er berre full E2E-verifikasjon når det er **0 failed og 0 skipped**.
Les skip-meldinga, og rett årsaka før ny køyring:

| Skip-melding                                | Årsak og retting                                                            |
| ------------------------------------------- | --------------------------------------------------------------------------- |
| «Portalbrukaren eller nettstaden manglar»   | Steg 3 er ikkje fullført (`community`/`altinn-scenario-users`). Køyr om.    |
| «Køyr npm run contact-model -- apply først» | Steg 5 manglar `plan`/`apply`/`verify`.                                     |
| «Ingen delt Aa-registeret-melding»          | Steg 6b punkt 1.                                                            |
| «… manglar i orgen» (rapport/dashboard)     | Deployen i steg 3 er ufullstendig. Sjekk deploy-loggen.                     |
| «Altinn svarar ikkje i scratch»             | Altinn-scenarioet er ikkje aktivt. Køyr `bin/verify-altinn-test-user.apex`. |

Browser-suiten dekkjer ikkje alle søknads-, vedtaks-, avtale- og
integrasjonsreiser. Bruk også [scenario-testplanen](testing/aaregisteret-scenario-testplan.md).

## 7. Test P360 og ekstra Admin-scenario trygt

**I eit eige testvindauge**, etter at sideeffektar er avklarte:

```text
npm run p360:scratch -- verify
npm run p360:scratch -- e2e
```

`verify` deployar scratch-mottakaren, køyrer mottakartest og lagar/les to
syntetiske kvitteringar. `e2e` testar innsending med søknad og vedlegg gjennom
produktkoden mot denne mottakaren. Begge modusane er implementerte i `main`;
du skal ikkje byte til `P360Test` slik eldre dokumentasjon seier.

Forvent `simulationOnly=true`, `jobStatus=Succeeded`, `claimedJobs=1`,
`filesVerified=2`, to `Accepted`-kvitteringar og `callouts=0` frå `e2e`.
Det er **ikkje** bevis på mottak i ekte P360. Skriptet tildeler
`P360_Scratch_Capture_Access` og `P360_Code_Table_Access`, slår
`P360_Archive_Processing` mellombels på og set flagget tilbake til **false**
frå kjelda til slutt. Kontroller meldinga om tilbakeføring. Andre Pending/
In Progress-jobbar eller feil mottakarscenario skal stoppe testen.

Ikkje slå P360 permanent på saman med «alle funksjonar». Det kan starte
jobbar for andre testdata. Ein mock som berre svarar OK, er heller ikkje
den same som scratch-mottakaren med kvitteringar.

Valfrie data for Admin-monitoren, i same verifiserte scratch-org:

```text
npm run admin:scratch -- testlab
npm run admin:scratch -- seed p360-feila
npm run admin:scratch -- inspect
```

`testlab` må først deploye og bestå sin Apex-test. Stopp om han feilar.
Andre scenario er `soknad-ny`, `p360-arkivert`, `p360-manuell` og
`p360-utgatt-lease`. Desse lagar syntetiske tilstandar, ikkje ekstern
arkivering. `npm run admin:scratch -- reset` fjernar berre merkte
testlab-data, ikkje alle seed-data i orgen.

## Når du vidareutviklar

1. **Test av og på.** Ny funksjonalitet skal leverast av i kjelda. Bevar
   gammal flyt når flagget er av. Test også pilot utan/med løyve, direkte
   URL/API og tilgang til ei anna verksemd sine data.
2. **Vel rett brytarprofil.** `phase dark` slår av alle ni kontaktmodell-flagg.
   `phase broad` viser ny UI, men beheld gammal kontaktmatching.
   `phase switch` aktiverer også ny matching. `phase pilot` avgrensar
   UI-flagg til `AAREG_ContactModelPilot`, men har skuggeskriving på for alle.
   Flagg av slettar ikkje data. [Fasane](architecture/kontaktmodell/utrulling.md)
   er ikkje ni uavhengige tilfeldige av/på-val.
3. **Deploy kan nullstille flagg.** Kjeldepostane er av. Etter deploy eller
   pakkeoppgradering: les `status` og bruk vald scratch-fase på nytt.
   Ikkje commit påslåtte flagg for å sleppe dette.
4. **Ikkje slå av scenario for å «fikse» Altinn.** Då kan vanleg integrasjon
   bli vald. Verifiser scenario og brukar eksplisitt. P360-flagg og
   Altinn-scenario sperrar ikkje e-post, SMS eller distribusjonskall.
   Avklar isolering før manuell innsending/vedtak.
5. **Hald testdata på rett nivå.** Apex lagar eigne data med eksisterande
   fabrikkar, `System.runAs`, `System.Assert` og callout mocks. Jest mockar
   Apex. E2E treng varige syntetiske fixtures, read-back og eigd opprydding.
   Ikkje bruk org-data som avhengigheit i unit-testar.
6. **Ikkje importer alt om att ukritisk.** `data`-steget brukar tree import,
   ikkje generell upsert. Gjenteken import kan gi duplikat/feil. Fullt
   scratch-oppsett kan slette orgen. Avtal erstatting, og ikkje slett delte
   data som «cleanup».
7. **Hald produkt og testverktøy skilde.** Produkt i `force-app/`, nye
   Apex-testar i `force-app/tests/classes/<område>/`, scratch-verktøy i
   `scripts/scratch/`. Pakkeeigde referansemapper krev særskilt godkjenning.
   Experience Builder-endringar må hentast inn i Git før neste deploy.
8. **Registrer faktisk evidens.** Noter commit, testrolle, kommando, resultat,
   hopp/blokkeringar og tilbakeføring utan credentials eller persondata.
   Lokal Jest, Apex, browser-E2E og ekte integrasjonstest er ulike bevis.

Meir detaljar: [testdatastrategi](testing/aaregisteret-testdata-strategi.md),
[utviklingsstandardar](utviklingsstandarder.md) og
[scratch-kommandoreferanse](../bin/COMMANDS.md).
