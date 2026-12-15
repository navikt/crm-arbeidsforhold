# Scratch-org: steg for steg

Denne guida forklarer føresetnader og testoppsett for ein scratch-org.
Start med [sf-project steg for steg](sf-project-kom-i-gang.md) for å installere
CLI-en og opprette orgen. Gå deretter til [steg 5](#steg-5-kople-testverktøya-til-orgen-din-kvar-gong-du-opnar-ny-terminal)
her for testoppsettet. Når alle aktuelle steg er fullførte, har du:

- alle verktøya du treng på maskina di
- din eigen Salesforce-testorg (ein _scratch-org_) med Aa-registeret installert
- testdata og testbrukarar
- den kontaktmodellfasen du har valt
- resultat frå dei testane du faktisk har køyrt

Rekn med ein heil arbeidsdag første gongen. Mykje av tida går til venting
medan skripta køyrer.

## Ord du må kunne

| Ord                   | Kva det betyr                                                                                                      |
| --------------------- | ------------------------------------------------------------------------------------------------------------------ |
| **Scratch-org**       | Ein mellombels Salesforce-org med avgrensa levetid. Prosjektet har 14 dagar som standard; sjekk utløpsdatoen.      |
| **Dev Hub**           | Salesforce-orgen som lagar scratch-orgar. Du loggar inn på han éin gong.                                           |
| **Alias**             | Eit kallenamn på ein org. Vår scratch-org skal alltid heite `crm-arbeidsforhold`.                                  |
| **Deploy**            | Å sende koden frå maskina di til orgen.                                                                            |
| **Permission set**    | Ein pakke med rettar du gir ein brukar. Utan rett permission set ser du ikkje sidene eller dataa.                  |
| **Feature-flagg**     | Ein brytar som slår ny funksjonalitet av eller på utan ny deploy. Ligg i Salesforce som `Feature_Flag__mdt`.       |
| **Seed / testdata**   | Falske, syntetiske data som skripta legg inn, slik at du har noko å teste på. Aldri ekte persondata.               |
| **Portalbrukar**      | Ein falsk ekstern brukar (arbeidsgjevar) som loggar inn på nettstaden Aa-registeret.                               |
| **Jest / Apex / E2E** | Tre typar testar: Jest testar skjermkomponentar lokalt, Apex testar serverkode i orgen, E2E klikkar i nettlesaren. |

## Kva er automatisk, og kva må du gjere sjølv?

| Steg                                   | Automatisk eller manuelt                  | Kommando eller handling                                                     |
| -------------------------------------- | ----------------------------------------- | --------------------------------------------------------------------------- |
| 1. Installer verktøy                   | Manuelt, éin gong per maskin              | Sjå steg 1                                                                  |
| 2. Få tilgang                          | Manuelt, éin gong. Tech Lead hjelper deg. | Sjå steg 2                                                                  |
| 3. Hent koden                          | Manuelt, men berre tre kommandoar         | `git clone`, `npm ci`                                                       |
| 4. Lag scratch-org med grunndata       | **Automatisk** med arbeidsflyt            | Sjå [sf-project-guiden](sf-project-kom-i-gang.md#4-set-opp-ein-scratch-org) |
| 5. Kople testverktøya til orgen        | Manuelt, éin kommando per terminal        | Set `AAREG_SCRATCH_ORG_ID`                                                  |
| 6. Ny funksjonalitet og kontaktdata    | **Automatisk** med skript                 | `npm run contact-model -- ...`                                              |
| 7. Gi deg sjølv admin-rettar           | Halvautomatisk, éin kommando              | `sf org assign permset ...`                                                 |
| 8. Meldingstråd for E2E                | **Manuelt**, berre i ny org               | Send ei henvendelse som portalbrukar                                        |
| 9. Køyr alle testane                   | **Automatisk**                            | `npm run test:node`, `test:unit`, `e2e`                                     |
| 10. P360- og Admin-testdata (valfritt) | **Automatisk**                            | `npm run p360:scratch`, `admin:scratch`                                     |

## Før du startar: tre reglar

1. **Køyr éin kommando om gongen.** Vent til han er ferdig. Les det som står
   til slutt. Står det `FAIL`, `ERROR` eller `STOP`, stopp og spør.
2. **Køyr alt frå prosjektmappa** `crm-arbeidsforhold`, med mindre noko anna står.
3. **Ikkje del hemmelegheiter.** Installasjonsnøklar, passord og
   innloggingslenkjer skal aldri inn i kommandoar, Slack, Git eller PR-ar.

---

## Steg 1: Installer verktøy (éin gong per maskin)

Du treng desse verktøya:

| Verktøy                             | Kva det brukast til                                    |
| ----------------------------------- | ------------------------------------------------------ |
| Git                                 | Hente og lagre kode                                    |
| Node.js **22** (minst 22.22.1)      | Køyre skripta og testane våre                          |
| Salesforce CLI **2.158.7** (`sf`)   | Snakke med Salesforce frå terminalen                   |
| VS Code + Salesforce Extension Pack | Skrive kode                                            |
| Java (JDK 21)                       | Gjer at VS Code forstår Apex-kode                      |
| Mac/Linux: Bash                     | Brukast av den valfrie Bash-startaren                  |
| Windows: PowerShell 7               | Trengst for PowerShell-startaren og PowerShell-testane |

Scratch-org-startarane bruker alle den same Node-/TypeScript-CLI-en. `jq` er
ikkje nødvendig for desse startarane; Windows CMD- og npm-startarane treng ikkje
PowerShell.

Nav-maskiner kan vere låste. Får du ikkje lov til å installere, bruk Nav sitt
programvaresenter eller spør IT. Ikkje prøv å omgå sperrer.

### Mac

Installer [Homebrew](https://brew.sh/) om du ikkje har det. Opne **Terminal**
og køyr:

```bash
brew install git node@22
brew install --cask visual-studio-code temurin@21
export PATH="$(brew --prefix node@22)/bin:$PATH"
npm install --global @salesforce/cli@2.158.7
```

`PATH`-endringa gjeld berre den aktuelle terminalen. Bruk godkjend lokal
oppsettsmetode dersom du vil gjere ho permanent; kommandoane over overskriv
ikkje eksisterande Homebrew-lenkjer.

### Windows 11

Opne **Terminal** som vanleg brukar og køyr:

```powershell
winget install --id Git.Git -e
winget install --id Microsoft.PowerShell -e
winget install --id Microsoft.VisualStudioCode -e
winget install --id EclipseAdoptium.Temurin.21.JDK -e
```

Installer Node.js **22 LTS** frå [nodejs.org](https://nodejs.org/en/download).
Vel versjon 22, ikkje nyaste.

**Lukk terminalen.** Opne ein ny fane med **PowerShell 7** (ikon med svart
bakgrunn, heiter «PowerShell», ikkje «Windows PowerShell»). Køyr:

```powershell
npm install --global @salesforce/cli@2.158.7
```

Bruk alltid PowerShell 7 for kommandoane i denne guida.

### Linux (Ubuntu/Debian)

```bash
sudo apt update
sudo apt install -y git openjdk-21-jdk
```

Installer Node.js 22 med [nvm](https://github.com/nvm-sh/nvm) eller
[NodeSource](https://github.com/nodesource/distributions). Deretter:

```bash
npm install --global @salesforce/cli@2.158.7
```

Installer VS Code frå [code.visualstudio.com](https://code.visualstudio.com/).

### Alle: VS Code-utvidinga og kontroll

```text
code --install-extension salesforce.salesforcedx-vscode
```

Lukk og opne terminalen på nytt. Sjekk at alt er på plass:

```text
git --version
node --version
sf --version
java -version
```

**Du skal sjå:** Node-versjonen er `v22.22.1` eller nyare innan versjon 22,
og `sf` viser `@salesforce/cli/2.158.7`.
På Windows skal `$PSVersionTable.PSVersion` vise 7.x når du brukar PowerShell-startaren.

---

## Steg 2: Få tilgang (éin gong, Tech Lead hjelper deg)

Be Tech Lead om dette:

1. **GitHub:** medlemskap i teamet `@navikt/crm-arbeidsforhold`.
2. **Salesforce Dev Hub:** ein brukar som kan lage scratch-orgar, og aliaset
   teamet brukar for Dev Hub.
3. **Installasjonsnøkkel:** nøkkelen som trengst for å installere pakkane vi
   er avhengige av. Du får han gjennom ein trygg kanal, til dømes ein
   passordhandsamar. Aldri på Slack eller e-post.

Logg deretter inn på Dev Hub. Det opnar nettlesaren, der du loggar inn som
vanleg:

```text
sf org login web --set-default-dev-hub --alias "SETT_INN_DEVHUB_ALIAS"
```

Byt `SETT_INN_DEVHUB_ALIAS` med aliaset du fekk av Tech Lead.

**Kva skjer:** CLI-en hugsar innlogginga på maskina di. Du treng ikkje gjere
dette på nytt før innlogginga går ut.

> **Merk:** Du loggar inn sjølv. Agentar skal aldri bruke produksjon eller ein
> produksjonstilknytt Dev Hub. For ein annan Dev Hub gjeld godkjenning av
> eksakt mål og handling før kvar kommando, sjå
> [miljøreglane](../AGENTS.md#org-safety).

---

## Steg 3: Hent koden (éin gong)

Opne terminalen i mappa der du vil ha koden, og køyr:

```text
git clone https://github.com/navikt/crm-arbeidsforhold.git
cd crm-arbeidsforhold
npm ci
npm --prefix tools/salesforce-project-cli ci
npm --prefix tools/salesforce-project-cli run build:core
npx playwright install chromium
npm run test:node
```

**Kva skjer:**

- `git clone` lastar ned koden.
- `npm ci` installerer JavaScript-verktøya prosjektet treng.
- Dei to `--prefix`-kommandoane installerer og byggjer CLI-en som startaren bruker.
- `npx playwright install chromium` lastar ned nettlesaren som E2E-testane
  og eitt av oppsettskripta bruker. På Linux: legg til `--with-deps`.
- `npm run test:node` sjekkar at verktøya virkar. **Du skal sjå** at alle
  testane står som `pass`.

Opne prosjektet i VS Code: **File → Open Folder** og vel `crm-arbeidsforhold`.

---

## Steg 4: Lag scratch-orgen (automatisk)

Følg [sf-project-guiden for scratch-oppsett](sf-project-kom-i-gang.md#4-set-opp-ein-scratch-org).
Arbeidsflyten opprettar ein org og konfigurerer han etter
`sf-project.config.json`. Standardoppsettet omfattar pakkeinstallasjon,
deploy, rettar, testdata og publisering av nettstaden. Les dry-run-planen:
lokal konfigurasjon kan ha andre ettersteg.

> **Viktig:** Har du alt ein org med aliaset `crm-arbeidsforhold`, feilar
> opprettinga utan å slette han. Erstatting er ein eigen, eksplisitt
> `sf-project org replace`-operasjon som krev mål og `--yes`.

### 4a. Legg installasjonsnøkkelen i terminalen

Sjå [nøkkelsteget i sf-project-guiden](sf-project-kom-i-gang.md#4-set-opp-ein-scratch-org)
for Mac, Linux og Windows.

### 4b. Prøvekøyr og køyr

Køyr først dry-run og deretter sjølve arbeidsflyten slik det er vist i
[sf-project-guiden](sf-project-kom-i-gang.md#4-set-opp-ein-scratch-org).
Dry-run endrar ikkje org eller filer, men kan gjere lesande Salesforce-kall.
Les planen før du køyrer vidare.

**Du skal sjå:** ei oppsummering av arbeidsflyten og etterstega, med status,
åtvaringar og eventuelle feil. Kontroller at dei valde etterstega er utførte.
Eit `FAILED`, `SKIPPED` eller `WARNING` krev oppfølging; sjå
[terminaleksempla](../tools/salesforce-project-cli/docs/terminal-output.md).
Ikkje del skjermbilete som inneheld org-ID-ar, brukarnamn eller hemmelegheiter.

**Viktig om aliaset:** Denne rettleiinga bruker `crm-arbeidsforhold`.
Scratch-skripta for kontaktmodellen, P360 og Admin krev dette aliaset og
kontrollerer i tillegg den eksplisitte org-identiteten.

---

## Steg 5: Kople testverktøya til orgen din (kvar gong du opnar ny terminal)

Første gong må du installere testverktøya frå prosjektrota. Har du allereie
køyrt desse kommandoane i steg 3, treng du ikkje gjenta dei:

```shell
npm ci
npx playwright install chromium
npm run test:node
```

På Linux kan Chromium-installasjonen krevje `--with-deps`, som òg installerer
systempakkar. Kommandoane opprettar ikkje ein org.

Testverktøya må vite nøyaktig kva org dei får endre. Det hindrar at du ved
eit uhell endrar feil org. Du gir dei org-ID-en.

Finn ID-en:

```text
sf org display --target-org crm-arbeidsforhold
```

Kontroller òg orgen med `sf-project org info crm-arbeidsforhold` og samanlikn
med den forventa scratch-orgen din:

- Orgtypen skal vere `scratch`, og org-ID-en skal stemme med det forventa målet.
- **Instance Url** skal ha eit scratch-domene. Domenet eller aliaset åleine
  er ikkje nok til å fastslå identiteten.

Set ID-en i terminalen. Byt ut `00D...` med din ID:

**Mac/Linux:**

```bash
export AAREG_SCRATCH_ORG_ID='00D...'
```

**Windows (PowerShell 7):**

```powershell
$env:AAREG_SCRATCH_ORG_ID = '00D...'
```

**Hugs:** Dette må gjerast på nytt i kvar ny terminalfane. Lagar du ein ny
scratch-org, får han ny ID.

---

## Steg 6: Slå på ny funksjonalitet og legg inn kontaktdata (automatisk)

Ny funksjonalitet, til dømes ny inngangsportal, rollesider, organisasjonsval,
profil og ny kontaktmodell, ligg **avslått** i koden. Her slår vi alt på i
_din_ org, og legg inn testdata for det.

Køyr desse åtte kommandoane i rekkjefølgje i same terminal som i steg 5.
Kommandoane er like på Mac, Windows og Linux:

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

**Kva gjer kvar kommando?**

| Kommando       | Kva skjer                                                                                                           |
| -------------- | ------------------------------------------------------------------------------------------------------------------- |
| `setup`        | Tildeler kontaktmodellrettar og opprettar ved behov standardkontakt, org-innstilling og teknisk primærkonto.        |
| `seed`         | Endrar ei Setup-innstilling, deployar og tildeler eit seed-permission-set og lagar syntetiske testdata.             |
| `phase shadow` | Slår på at nye data blir skrivne i bakgrunnen. Brukarane ser ingen endring enno.                                    |
| `plan`         | Klassifiserer søknader utan å endre dei, men lagrar ei migreringskøyring og resultatpostar i orgen.                 |
| `apply`        | Koplar eksisterande kontaktdata til den nye modellen.                                                               |
| `verify`       | Kontrollerer at koplinga vart rett.                                                                                 |
| `phase switch` | Slår på masterporten og alle ti underflagga for alle brukarar, inkludert `ApplicationBasis` og `LegacyMatchingOff`. |
| `status`       | Viser kva flagg som er på.                                                                                          |

`seed` opnar Chromium for å endre Setup-innstillinga.

**Du skal sjå:** etter `verify` står det `failed=0` og `deviations=0`.
Etter `status` står alle elleve kontaktmodellflagga som `all`. Dette gjeld
ikkje P360-flagga; P360-arkivering er med vilje framleis av. `phase switch`
er ein sluttfase for kontaktmodellen, ikkje ei aktivering av P360.
Kontaktmodell-`APPLY` kan endre `RelatedContact__c`-data som P360 les når
historiske brev blir genererte. Følg [samspelsrettleiinga](architecture/kontaktmodell/utrulling.md#kontaktmodellmigrering-og-p360)
før du planlegg begge migreringane.

---

## Steg 7: Gi deg sjølv admin-rettar og opne orgen

```text
sf org assign permset --target-org crm-arbeidsforhold --name AAREG_Admin_Viewer --name AAREG_Admin_Access_Overview --name P360_Archive_Job_Viewer
sf org open --target-org crm-arbeidsforhold
```

**Kva skjer:** Du får tilgang til admin-appen og P360-oversikta. Deretter
opnar orgen seg i nettlesaren.

Prøv dette i orgen:

1. Opne **App Launcher** (ni prikkar øvst til venstre).
2. Opne **Arbeidsforhold Admin**. Du skal sjå startsida til admin-appen.
3. Opne **Aa-registeret Kontaktmodell**.

### Logg inn som portalbrukar (ekstern arbeidsgjevar)

1. Søk opp kontakten til portalbrukaren. Brukarnamnet startar med
   `aareg.community.test.` og sluttar på `@example.invalid`.
2. Opne kontakten og vel **Log in to Experience as User**.
3. Du er no inne på nettstaden Aa-registeret som arbeidsgjevar.

Nav-dekoratøren (topp- og botntekst, Nav-fontar og CSS) blir ikkje lasta når du
loggar inn på denne måten, fordi dekoratøren stoppar kall frå scratch-domene.
Køyr `npm run portal:scratch` i terminalen frå steg 5 for å sjå nettstaden med
dekoratøren. Sjå [nettstaden Aa-registeret](surfaces/aaregisteret-nettstad.md#lokal-utvikling-og-cors).

### Kven treng kva rettar?

Skripta gir deg det du treng. Tabellen er til når du lagar nye testbrukarar
eller lurer på kvifor nokon ikkje ser noko:

| Rolle                          | Permission set                                                           |
| ------------------------------ | ------------------------------------------------------------------------ |
| Saksbehandlar                  | `AAREG_Arbeidsforhold_Saksbehandling`                                    |
| Brukarstøtte                   | `AAREG_Arbeidsforhold_Support` (lesetilgang: `..._Support_Read_Only`)    |
| Ekstern portalbrukar           | Customer Community Plus-lisens og `AAREG_CommunityPermission`            |
| Simulert Altinn                | `AAREG_AltinnScenarioUser` og ein aktiv `AAREG_AltinnScenarioSetting__c` |
| Kontaktmodell-admin            | `AAREG_ContactModel_Admin`                                               |
| Pilotbrukar for ny funksjon    | `AAREG_ContactModel_Pilot` (gir berre tilgang til flagg, ikkje til data) |
| Admin-appen                    | `AAREG_Admin_Viewer` og `AAREG_Admin_Access_Overview`                    |
| Sjå P360-jobbar                | `P360_Archive_Job_Viewer`                                                |
| Køyre eller frigje P360-jobbar | `P360_Archive_Job_Processing` / `P360_Archive_Release`                   |

**Test som rett rolle**, ikkje berre som System Administrator. Admin ser
alt, så feil i rettar blir usynlege.

---

## Steg 8: Lag meldingstråden for E2E (manuelt, berre i ny org)

Éin E2E-test treng ei melding mellom portalbrukaren og Nav. Ingen skript lagar
henne, så du lagar henne sjølv éin gong:

1. Logg inn som portalbrukaren (sjå steg 7).
2. Vel organisasjon `111111111`.
3. Gå til **Ny melding** (sida `ny-melding`). Skjemaet har overskrifta
   «Ny henvendelse vedrørende Aa-registeret». Send ei kort melding, til dømes «Test».
4. Gå tilbake til terminalen og køyr:

```text
npm run contact-model -- seed
```

**Kva skjer:** `seed` finn den nye meldinga og gir portalbrukaren tilgang
til henne. Det er trygt å køyre `seed` fleire gonger.

---

## Steg 9: Køyr testane

| Test          | Når brukar du han?                           | Kommando (Mac/Linux)                                                                                          |
| ------------- | -------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| Skript-testar | Når du endrar noko i `scripts/` eller `bin/` | `npm run test:node`                                                                                           |
| LWC Jest      | Kvar gong du endrar skjermkomponentar        | `npm run test:unit -- -- --runInBand`                                                                         |
| Apex          | Kvar gong du endrar Apex, før PR             | `sf apex run test --target-org crm-arbeidsforhold --test-level RunLocalTests --wait 60 --result-format human` |
| Browser-E2E   | Før PR som endrar sider brukarane ser        | `npm run e2e:contact-model -- --grep-invert "metadata og opprydding"`                                         |

**På Windows** må `--` stå i hermeteikn når det kjem fleire `--`-val etter:

```powershell
npm run test:unit '--' '--' --runInBand
npm run e2e:contact-model '--' --grep-invert "metadata og opprydding"
```

**Om testane:**

- **Jest** køyrer berre på maskina di. Han treng ingen org.
- **Apex** køyrer i orgen. Testane lagar sine eigne data og ryddar sjølv.
  Tek lang tid. Slutta CLI-en å vente, hent svaret med kommandoen han skriv
  ut (`sf apex get test ...`). Ikkje start testen på nytt.
- **E2E** opnar Chromium og klikkar seg gjennom portalen og admin-appen.
  Han endrar testdata, til dømes adressa i profilen til portalbrukaren.
  Rapporten ligg i `e2e/contact-model/playwright-report/`. Ikkje commit
  rapportar, skjermbilete eller `.auth`-filer. Dei kan innehalde innloggingar.

**Kvifor `--grep-invert "metadata og opprydding"`?** Den testen krev gammal
kode som berre finst i eldre orgar. I ein ny scratch-org feilar han alltid.
Ikkje prøv å «fikse» det ved å deploye gammal kode.

### Når er E2E grøn?

Først når resultatet viser **0 failed og 0 skipped**. Ein test som er hoppa
over (`skipped`), er ikkje testa. Skip-meldinga seier kva som manglar:

| Skip-melding seier …                    | Gjer dette                                                                                                                  |
| --------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| Portalbrukaren eller nettstaden manglar | Kontroller oppsummeringa frå steg 4 og om deploy og ettersteg lukkast.                                                      |
| Køyr `contact-model -- apply` først     | Køyr steg 6 på nytt.                                                                                                        |
| Ingen delt Aa-registeret-melding        | Gjer steg 8.                                                                                                                |
| Rapport eller dashboard manglar         | Deployen i steg 4 er ufullstendig. Spør Tech Lead.                                                                          |
| Altinn svarar ikkje i scratch           | Køyr `sf apex run --target-org crm-arbeidsforhold --file bin/verify-altinn-test-user.apex` og vis resultatet til Tech Lead. |

E2E dekkjer ikkje alle søknads-, vedtaks- og avtalereiser. Test resten for
hand med [scenario-testplanen](testing/aaregisteret-scenario-testplan.md).

---

## Steg 10 (valfritt): P360 og Admin-testdata

Gjer dette når du skal jobbe med arkivering til P360 eller admin-appen.

### P360-arkivering, simulert

Avklar først at scratch-orgen er isolert frå ordinær arkivbehandling og
live P360. Skriptet slår på eit felles prosesseringsflagg før testkoden
kontrollerer køen og set den simulerte klienten. Ein annan scheduler eller
worker kan dermed bli påverka. Stopp dersom kø, samtidige jobbar eller
tilkoplingar ikkje er avklarte.

```text
npm run p360:scratch -- verify
npm run p360:scratch -- e2e
```

**Kva skjer:** Skriptet brukar ein simulert P360-adapter, slår P360-flagget
på ei kort stund og prøver å gjenopprette flagget frå kjelda etterpå.
Kontroller resultatet og eventuelle åtvaringar: dersom gjenopprettinga feilar,
må flagget gjenopprettast manuelt før du held fram. Testen er laga for å køyre
utan kall til ekte P360, men dette beviser ikkje at andre samtidige jobbar
ikkje kan gjere kall.

**Du skal sjå:** `jobStatus=Succeeded`, `filesVerified=2` og `callouts=0`.

Ikkje slå P360-flagget permanent på. Då kan det starte arkivering av all
anna testdata i orgen.

### Testdata for admin-appen

```text
npm run admin:scratch -- testlab
npm run admin:scratch -- seed p360-feila
npm run admin:scratch -- inspect
```

**Kva skjer:** `testlab` installerer eit lite testverktøy. `seed` lagar ein
tenkt tilstand, her ein feila P360-jobb. Andre val er `soknad-ny`,
`p360-arkivert`, `p360-manuell` og `p360-utgatt-lease`. `inspect` viser
synlege søknader på kontoar med testlab-prefiks, ikkje heile slettescope.
Ikkje køyr `reset`: han kan slette postar som ikkje er laga av testlaben.
Les [åtvaringa om sletting](surfaces/aareg-admin-app.md#slik-brukar-du-testlaben)
og følg [oppgåva om trygg reset](https://github.com/navikt/crm-arbeidsforhold/issues/1307).

---

## Sjekkliste: er alt 100 % sett opp?

- [ ] `node`, `sf`, `git` og `java` svarar med rett versjon; PowerShell 7 er tilgjengeleg om du brukar PowerShell
- [ ] `npm run test:node` er grøn
- [ ] Oppsummeringa frå `sf-project workflow run scratch-setup` viser at alle valde steg er utførte utan feil eller uavklarte åtvaringar
- [ ] `sf org display --target-org crm-arbeidsforhold` viser ein scratch-org
- [ ] `verify` gav `failed=0` og `deviations=0`
- [ ] `status` viser alle kontaktmodell-flagga som `all`
- [ ] Du ser **Arbeidsforhold Admin** i App Launcher
- [ ] Du kjem inn på nettstaden som portalbrukar
- [ ] Meldingstråden finst (steg 8)
- [ ] Jest, Apex og E2E er grøne, og E2E har 0 skipped

---

## Kvardagen: ting som er lette å gløyme

| Situasjon                      | Gjer dette                                                                                                                                                                           |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Ny terminalfane                | Set `AAREG_SCRATCH_ORG_ID` på nytt (steg 5).                                                                                                                                         |
| Du har deploya flaggmetadata   | Kontroller flagga med `npm run contact-model -- status`. Vel fase på nytt dersom deployen endra dei.                                                                                 |
| Deploy av berre din endring    | `sf project deploy start --source-dir force-app --target-org crm-arbeidsforhold`                                                                                                     |
| Orgen er utløpt                | Kontroller utløpsdatoen med `sf-project org info crm-arbeidsforhold`. Start på nytt frå steg 4 ved behov.                                                                            |
| Endringar i Experience Builder | Hent dei inn i Git før neste deploy, elles blir dei overskrivne. Sjå [nettstadguiden](surfaces/aaregisteret-nettstad.md).                                                            |
| Vil køyre `dummy-data` på nytt | Ikkje køyr blindt på nytt: det kan gi duplikat. Undersøk eksisterande data og [rettleiinga](../dummy-data/README.md) først. Ikkje erstatt orgen utan at det er ønskjeleg og avklart. |

---

## Når du vidareutviklar

<a id="1-ny-funksjonalitet-skal-alltid-bak-eit-feature-flagg"></a>

### 1. Bruk feature-flagg for uferdig funksjonalitet

Flagga er Custom Metadata (`Feature_Flag__mdt`) frå pakka `feature-toggle`.
Eit døme er [AAREG_ContactModelGate.cls](../force-app/contactModel/classes/AAREG_ContactModelGate.cls),
som sjekkar om eit flagg er på for brukaren som køyrer koden.

Reglar:

- **Lever flagget som av** i Git. Då kan koden gå i produksjon før funksjonen
  er klar, når funksjonaliteten skal leverast før ho er ferdig.
- **Gammal løysing skal virke** når flagget er av.
- **Test både av og på.** Test også med og utan pilot-permission set.
- **Ikkje commit eit flagg som er på**, sjølv om det er lettvint.
- Eit flagg som blir slått av, slettar ingen data.

Kontaktmodellen har fem ferdige fasar. Du vel fase, ikkje enkeltflagg:

| Fase     | Kva skjer                                                     |
| -------- | ------------------------------------------------------------- |
| `dark`   | Alle kontaktmodellflagga er av.                               |
| `shadow` | Data blir skrivne i bakgrunnen. Brukarane ser ingenting nytt. |
| `pilot`  | Ny skjerm berre for brukarar med `AAREG_ContactModel_Pilot`.  |
| `broad`  | Ny skjerm for alle, men gammal kontaktkopling.                |
| `switch` | Alt på, også ny kontaktkopling.                               |

Byt fase med `npm run contact-model -- phase <fase>`. Les meir i
[utrullingsplanen](architecture/kontaktmodell/utrulling.md).

### 2. Testdata på rett nivå

- **Apex-testar** lagar sine eigne data i testen. Bruk eksisterande
  testdatafabrikkar, `System.runAs` med ein brukar med minst mogleg tilgang,
  `System.Assert` og mock av eksterne kall. Bruk aldri data som tilfeldigvis
  ligg i orgen.
- **Jest-testar** mockar Apex. Dei treng ingen org.
- **E2E-testar** treng faste testdata i orgen. Treng testen din nye data,
  legg dei inn i eit seed-skript i `scripts/scratch/`, ikkje for hand.
  Testen skal hoppe over med ei tydeleg melding om dataa manglar.

### 3. Hald orden på mappene

- Produktkode: `force-app/`
- Apex-testar: `force-app/tests/classes/<område>/`
- Scratch-skript: `scripts/scratch/`
- Mapper som `crm-platform-base` og `feature-toggle` eigast av andre team.
  Ikkje endre dei utan avtale.

### 4. Før du lagar PR

1. Køyr Jest for komponentane du har endra.
2. Køyr Apex-testane, og E2E om du har endra sider.
3. Skriv i PR-en kva du køyrde og kva resultatet vart. Skriv også kva du
   _ikkje_ fekk testa. Ikkje ta med passord, nøklar eller persondata.

---

## Når noko går gale

| Problem                                          | Løysing                                                                                 |
| ------------------------------------------------ | --------------------------------------------------------------------------------------- |
| `sf`, `node` eller `pwsh` blir ikkje funne       | Lukk og opne terminalen og VS Code på nytt. Sjekk installasjonen.                       |
| Windows: skriptet klagar på PowerShell           | Du brukar «Windows PowerShell». Opne «PowerShell» (versjon 7).                          |
| `sf-project is not built`                        | Følg [installasjonen av sf-project](sf-project-kom-i-gang.md#2-installer-sf-project).   |
| `STOP: Set AAREG_SCRATCH_ORG_ID`                 | Gjer steg 5 i denne terminalen.                                                         |
| `STOP: ... not a locally identified scratch org` | Aliaset peikar ikkje på ein scratch-org, eller du brukar feil alias. Sjekk steg 4 og 5. |
| Pakkeinstallasjon feilar på nøkkel               | Gjer steg 4a på nytt i same terminal som du køyrer skriptet i.                          |
| Noko anna                                        | Ta skjermbilete av feilmeldinga, utan nøklar og passord, og spør i teamkanalen.         |

## Vil du vite meir?

- [Kom i gang](kom-i-gang.md): meir om verktøy og plattformar
- [Kommandoreferanse for oppsettskriptet](../bin/COMMANDS.md)
- [Testdatastrategi](testing/aaregisteret-testdata-strategi.md)
- [Utviklingsstandardar](utviklingsstandarder.md)
