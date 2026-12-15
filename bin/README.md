# `bin/` – små startskript

Bruk `sf-project` for Salesforce-prosjektarbeid. Startarane
`create-scratch-org` og `package-dependencies` sender argument vidare til
TypeScript-CLI-en og returnerer exitkoden frå CLI-en. Dei inneheld ikkje eigne
oppsett-, deploy- eller pakkeinstallasjonsmotorar. Mappa inneheld òg andre
støtteskript; sjå [kommandovegvisaren](COMMANDS.md).

## Kom i gang

Er du ny i prosjektet, følg [sf-project steg for steg](../docs/sf-project-kom-i-gang.md)
for installasjon og første kommandoar. Kommandoane nedanfor byggjer CLI-en
utan å opprette den globale `sf-project`-kommandoen.

Frå rotmappa i repoet:

`doctor` kan kontakte autentiserte orgar og deira Dev Hub-ar når han listar
orgar. Agentar må følgje [org-reglane](../AGENTS.md#org-safety), også for
lesande kommandoar.

```bash
npm --prefix tools/salesforce-project-cli install
npm --prefix tools/salesforce-project-cli run build:core
node tools/salesforce-project-cli/dist/cli.js doctor
```

Bygg CLI-en før du brukar ein av startarane. Node.js 22 eller nyare er naudsynt.
Salesforce-kommandoar krev dessutan Salesforce CLI og rett tilgang til målet.

## Startarar

| Plattform         | Kommando                                                   |
| ----------------- | ---------------------------------------------------------- |
| Bash, macOS/Linux | `bash bin/create-scratch-org.sh --help`                    |
| PowerShell 7      | `pwsh -NoProfile -File ./bin/create-scratch-org.ps1 -Help` |
| Windows CMD       | `bin\create-scratch-org.bat -Help`                         |
| Node              | `node bin/create-scratch-org.js --help`                    |

Scratch-org-startarane køyrer `sf-project compat scratch-org`. Det eldre
`--check-dependencies` blir omsett til `sf-project dependencies check`,
medan `--apply-dependencies` legg til `--apply` og kan endre
prosjektmanifestet etter validering. `node bin/package-dependencies.js --help`
viser den same TypeScript-kommandoen og beheld standardstiane for rapportane.

Rapportar kan veljast med `--report <fil.md>`; både Markdown og ein offline
HTML-rapport med interaktiv graf og statisk tabell blir skrivne. På macOS kan
`--keychain-service` og valfritt `--keychain-account` aktivere Keychain-oppslag.
Ein ikkje-tom konfigurert miljøvariabel har forrang. Sjå
[nøkkelkonfigurasjonen](../tools/salesforce-project-cli/docs/configuration.md#environment-variables-and-secrets).
Ukjende eller uimplementerte flagg feilar tydeleg i staden for å bli ignorerte.

## Tryggleik

- `--refresh-dependency-sources` hentar referansekjelder. Det slettar eller
  opprettar ikkje orgar, installerer ikkje pakkar og køyrer ikkje deploy.
- `org create` opprettar berre og feilar dersom aliaset alt er i bruk.
- `org replace` krev eit uttrykkeleg mål og `--yes`.
- `--dry-run` hindrar mutasjonar, men kan framleis lese Salesforce.
- Kontroller alltid målorg og `sf-project.config.json` før oppsett.

Arbeid i den verifiserte `crm-arbeidsforhold` scratch-orgen følgjer reglane i
[AGENTS.md](../AGENTS.md). Agentar skal aldri aksessere produksjon.

## Dokumentasjon og testar

- [Kort kommandovegvisar](COMMANDS.md)
- [Plattform- og testmatrise](COMPATIBILITY.md)
- [TypeScript CLI og full referanse](../tools/salesforce-project-cli/README.md)

Lokale startartestar:

```bash
node --test bin/tests/create-scratch-org-launcher.test.js
bash bin/tests/create-scratch-org.test.sh
pwsh -NoProfile -File bin/tests/create-scratch-org.Tests.ps1
```

Testane brukar ikkje Salesforce-org.
