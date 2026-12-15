# Kommandoar

Bruk `sf-project` direkte for nye kommandoar. Dei eldre `create-scratch-org`-
og `package-dependencies`-startarane er for bakoverkompatibilitet og
videresender til TypeScript-CLI-en. Mappa inneheld òg andre støtteskript.

## Vanlege oppgåver

```bash
# Diagnose; kan kontakte autentiserte orgar og tilknytte Dev Hub-ar
sf-project doctor

# Sjå først kva ei oppdatering av lokale referansekjelder vil gjere
sf-project dependencies refresh --project-dir . --target-org crm-arbeidsforhold --dry-run

# Oppdater deretter referansekjeldene dersom planen er rett
sf-project dependencies refresh --project-dir . --target-org crm-arbeidsforhold

# Sjå kva eit pakkeoppsett vil gjere
sf-project workflow run scratch-setup --project-dir . --dry-run

# Opprett scratch-org, utan å slette ein eksisterande org
sf-project org create --project-dir . --alias my-scratch

# Slett og opprett på nytt: krev eksplisitt org og stadfesting
sf-project org replace --project-dir . --target-org my-scratch --yes

# Konfigurer ein eksisterande scratch-org etter prosjektinnstillingane
sf-project project configure --project-dir . --target-org my-scratch
```

`sf-project.config.json` er kjelda for prosjektspesifikke standardverdiar:
standard org-alias, scratch-definition, varigheit, post-steg, pakkekonfigurasjon
og valfrie innstillingar. Flagg kan overstyre desse verdiane for éi køyring.
Sjå [konfigurasjonsreferansen](../tools/salesforce-project-cli/docs/configuration.md).

## Eldre startarar

Desse kommandoane finst for eksisterande skript og utviklarvanar:

```bash
bash bin/create-scratch-org.sh --help
bash bin/create-scratch-org.sh --refresh-dependency-sources
```

```powershell
pwsh -NoProfile -File ./bin/create-scratch-org.ps1 -Help
pwsh -NoProfile -File ./bin/create-scratch-org.ps1 -RefreshDependencySources
```

Dei gamle flaggnamna blir omsette til kanoniske `sf-project`-argument. Ukjende
flagg skal feile tydeleg; ikkje anta at eit historisk flagg framleis er støtta.
Køyr `--help` for gjeldande kommandoar.

## Viktige tryggleiksreglar

- `org create` slettar aldri ein eksisterande org.
- `org replace` krev eit uttrykkeleg mål og `--yes`.
- `dependencies refresh` køyrer ikkje org-livssyklus, pakkeinstallasjon eller
  deploy. Han hentar referansekjelder og kan overskrive lokale endringar i
  avhengnadsmappene.
- `project configure` og oppsettsarbeidsflytar kan køyre eigne `customPostSteps`.
  Desse kommandoane får ikkje mål automatisk og kan påverke andre ressursar;
  kontroller kommando og argument før køyring.
- `--dry-run` er ikkje nødvendigvis offline; ein kommando kan lese org- eller
  pakkedata medan han planlegg.
- Ikkje legg installasjonsnøklar i argument, konfigurasjon eller loggar.

Sjå [TypeScript CLI-referansen](../tools/salesforce-project-cli/docs/cli-reference.md)
for fullstendige flagg og [sikkerheitsdokumentasjonen](../tools/salesforce-project-cli/SECURITY.md)
for operasjonelle grenser.
