# Kom i gang med sf-project

Her installerer du `sf-project`, prøver kommandoane og kan deretter setje opp
ein scratch-org. Dei tre første stega er lokale og treng ikkje
Salesforce-innlogging. Steg 4 er valfritt og opprettar og konfigurerer ein org.

## 1. Gjer klar prosjektet

Du treng Git, Node.js 22 (minst 22.22.1) og npm. Sjekk i terminalen:

```shell
git --version
node --version
npm --version
```

Mangler du noko, følg [installasjon av utviklarverktøy](kom-i-gang.md#1-installer-verktøy).
For seinare Salesforce-oppgåver treng du òg Salesforce CLI og godkjend tilgang.

Har du ikkje koden frå før, hent han og gå inn i prosjektmappa:

```shell
git clone https://github.com/navikt/crm-arbeidsforhold.git
cd crm-arbeidsforhold
```

Har du allereie koden, opne ein terminal i `crm-arbeidsforhold`. Prosjektrota
inneheld `sfdx-project.json`.

## 2. Installer sf-project

Frå prosjektrota, køyr desse kommandoane éin om gongen:

```shell
cd tools/salesforce-project-cli
npm run setup
cd ../..
sf-project --help
```

Vent til `npm run setup` er ferdig før du går vidare. Oppsettet:

1. Installerer CLI-avhengnader og byggjer CLI og webgrensesnitt lokalt.
2. Spør om prosjektinnstillingar og skriv `sf-project.config.json` i
   prosjektrota. Finst fila frå før, blir eksisterande verdiar viste; trykk
   Enter for å behalde dei.
3. Køyrer `npm link` slik at `sf-project` kan kallast frå terminalen.

Oppsettet opprettar ikkje ein org og installerer ikkje Salesforce-pakkar. Det
kan hente pakkar frå npm og endre CLI-en si lockfil, den lokale
konfigurasjonsfila og npm-miljøet. Kontroller `git status` etterpå. Ikkje
skriv passord eller installasjonsnøklar i konfigurasjonsfila.

Når du køyrer `sf-project --help`, skal du sjå ei liste over kommandoar.
Får du «command not found», opne ein ny terminal og prøv igjen. Dersom
`npm link` manglar tilgang, bruk Nav sine godkjende installasjonskanalar;
ikkje omgå tilgangssperrer. Sjå elles
[feilsøking](../tools/salesforce-project-cli/docs/operations-and-troubleshooting.md).

## 3. Prøv trygge kommandoar

Stå i prosjektrota når du køyrer desse kommandoane:

```shell
sf-project workflow list
sf-project org info crm-arbeidsforhold --mock
```

Den første viser arbeidsflytane som er konfigurerte lokalt. Den andre viser
**eksempeldata**, ikkje informasjon om din org. Ingen av dei to treng
Salesforce-innlogging.

Bruk `sf-project <kommando> --help` for hjelp til ei gruppe eller ein
kommando, til dømes `sf-project org --help`.

## 4. Set opp ein scratch-org

Dette steget er for deg som skal arbeide mot Salesforce. Du treng Salesforce
CLI 2.158.7, godkjend Dev Hub-tilgang og installasjonsnøkkelen for pakkane.
Be Tech Lead om tilgang, aliaset for Dev Hub og nøkkelen gjennom godkjend kanal.

1. Logg inn på Dev Hub i nettlesaren. Byt ut `SETT_INN_DEVHUB_ALIAS` med aliaset du
   fekk frå teamet. Kommandoen set denne Dev Hub-en som standard lokalt.

    ```shell
    sf org login web --set-default-dev-hub --alias "SETT_INN_DEVHUB_ALIAS"
    ```

    Dette er ei menneskeleg innlogging. For agentar gjeld
    [miljøreglane](../AGENTS.md#org-safety): tilgang til ein ikkje-produksjons-
    Dev Hub krev godkjenning for mål og handling før kvar kommando;
    produksjonstilknytt Dev Hub skal aldri brukast av agentar. Agentar skal
    ikkje endre Salesforce-innlogging eller autentiseringstilstand.

2. Legg installasjonsnøkkelen i terminalen utan å skrive han i kommandoen.
   Lim han inn når du blir beden om det.

    På Mac/Linux:

    ```bash
    read -rs PACKAGE_INSTALL_KEY && export PACKAGE_INSTALL_KEY
    ```

    På Windows med PowerShell 7:

    ```powershell
    $env:PACKAGE_INSTALL_KEY = Read-Host 'Installasjonsnøkkel' -MaskInput
    ```

    Nøkkelen gjeld denne terminaløkta. Døma bruker standardnamnet
    `PACKAGE_INSTALL_KEY`; har prosjektet eit anna namn i
    `packageInstallKeyEnvironmentVariable`, må du bruke det namnet i staden.
    Ikkje legg nøkkelen i Git eller `sf-project.config.json`.

3. Sjå kva den konfigurerte arbeidsflyten inneheld:

    ```shell
    sf-project workflow list
    sf-project workflow run scratch-setup --target-org crm-arbeidsforhold --dry-run
    ```

    I standardkonfigurasjonen opprettar `scratch-setup` ein org og køyrer
    `project.configure` etterpå, med pakkeinstallasjon og konfigurerte
    ettersteg. `--dry-run` endrar ikkje org eller filer, men kan gjere
    lesande Salesforce-kall. Les planen og stopp dersom han ikkje svarer til
    det du vil gjere. Har konfigurasjonen `customPostSteps`, kontroller kvar
    kommando og mål særskilt: målvalet for arbeidsflyten blir ikkje automatisk
    lagt til eller handheva inni eigendefinerte kommandoar.

4. Når planen er rett, køyr den same arbeidsflyten utan `--dry-run`:

    ```shell
    sf-project workflow run scratch-setup --target-org crm-arbeidsforhold
    ```

    Vent til han er ferdig. Om eit steg feilar, les feilen før du prøver
    igjen: tidlegare steg kan allereie ha endra orgen. Om aliaset er i bruk,
    feilar opprettinga utan å slette den eksisterande orgen.

5. Kontroller resultatet og målet:

    ```shell
    sf-project org info crm-arbeidsforhold
    ```

    Dette er ei lesande Salesforce-operasjon som òg kan kontakte den tilknytte
    Dev Hub-en. Sjå [scratch-org: steg for steg](scratch-org-steg-for-steg.md)
    for testdata, testing og vidare oppsett.

`sf-project org create` opprettar ein scratch-org, men installerer ikkje pakkar.
`sf-project org replace` er ei eiga handling som kan slette og erstatte ein org.
Kontroller alltid mål og operasjon før du køyrer ein Salesforce-kommando.

## 5. Oppdater berre referansekjeldene

Har du ein org og vil oppdatere dei lokale avhengnadsreferansane, køyr:

```shell
sf-project dependencies refresh --target-org crm-arbeidsforhold --dry-run
sf-project dependencies refresh --target-org crm-arbeidsforhold
```

Les planen først. Den andre kommandoen tømer og hentar
avhengnadsmappene på nytt frå orgen. Han kan dermed overskrive lokale
endringar der utan å spørje om stadfesting. Ta vare på slike endringar før
du startar: dersom henting feilar etter tøminga, kan referansekjeldene vere
ufullstendige. Planen listar ikkje kvar einskild fil som blir fjerna.
Kommandoen opprettar eller slettar ikkje org, installerer ikkje pakkar og
køyrer ikkje org-oppsett. Sjå
[kommandoreferansen](../tools/salesforce-project-cli/docs/cli-reference.md#dependencies-refresh)
for detaljar.

## Finn meir

- [Alle kommandoar og alternativ](../tools/salesforce-project-cli/docs/cli-reference.md)
- [Konfigurasjon i sf-project.config.json](../tools/salesforce-project-cli/docs/configuration.md)
- [Set saman arbeidsflytar](../tools/salesforce-project-cli/docs/workflows.md)
- [Feilsøking og drift](../tools/salesforce-project-cli/docs/operations-and-troubleshooting.md)
