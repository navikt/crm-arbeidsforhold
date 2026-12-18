# Workflower og leveranse

Denne siden beskriver workflowene i `crm-arbeidsforhold` og begrensningene som
ble funnet ved gjennomgangen 2026-10-26. Org-operasjoner er ikke kjørt som del
av den lokale valideringen.

## Triggere og ansvar

| Workflow                        | Utløser og ansvar                                                                                                                                                                                                                           |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `[PUSH] Create Package`         | Push til `main` som endrer `force-app/**`, `sfdx-project.json` eller `.forceignore`, og manuell start. Oppretter pakke, validerer installasjon i SIT og lager release via delt workflow.                                                    |
| `[PUSH] Deploy to Dev`          | Bare manuell kildedeploy fra `main` til dev, med oppdatering av avhengigheter og `RunLocalTests`. Andre brancher hopper over deployjobben før checkout og autentisering.                                                                    |
| `[PR] Validate`                 | Lytter på PR-er til alle brancher. Selve Salesforce-ruten er avgrenset til ikke-utkast-PR-er fra samme repository mot `main` og kjører bare ved relevante endringer.                                                                        |
| `[CI] Maintain CI scratch org`  | Dagleg og manuelt frå `main`. Oppgraderer pakkeversjonar trygt i den registrerte CI-orgen, røyketestar endringar og opprettar/oppdaterer ei issue til repo-eigarteamet når manuell utskifting trengst. Opprettar eller slettar ikkje orgar. |
| `[PR] LWC tests and formatting` | Alle PR-er. Kjører Node-kontrakter, relevante rapport-/LWC-tester og formateringskontroll av endrede filer.                                                                                                                                 |
| `Salesforce validation`         | Lokal gjenbrukbar workflow kalt av PR-valideringen. Bevarer påkrevde sjekknavn og krever vellykket delt validering når den er relevant.                                                                                                     |
| `Scratch org offline`           | Relevante PR-er, alle push til `main` med behovskontroll, eller manuell start. Tester lokale skript på Windows, Linux og Mac uten Salesforce-org. Linux-Node-kontraktene kjøres bare én gang per PR, i `[PR] LWC tests and formatting`.     |
| `Copilot Setup Steps`           | Copilot-oppsett, manuell start og endringer i selve workflowfilen. Installerer Node og npm-avhengigheter.                                                                                                                                   |
| `Dokumentasjon og GitHub Pages` | PR-er bygger og kontrollerer dokumentasjonen med leserettigheter. Push til `main` eller manuell start fra `main` kan publisere etter godkjenning i `github-pages`-miljøet.                                                                  |
| `[HELPER] Quick Package Create` | Manuell rask pakkeoppretting via delt workflow.                                                                                                                                                                                             |
| `[HELPER] Promote Package`      | Manuell promotering, versjonsoppdatering og release via lokal workflow; PREPROD/UAT-installasjon bruker delt workflow.                                                                                                                      |
| `[HELPER] Deployment`           | Manuell pakkeinstallasjon i valgt sandboxmiljø via delt workflow.                                                                                                                                                                           |
| `[HELPER] Deploy to Production` | Manuell pakkeinstallasjon fra `main` via delt workflow, etter lokal godkjenningsport i `production`-miljøet.                                                                                                                                |

På PR-er kjører en lett endringskontroll alltid. Dokumentasjonsbygget kjøres
bare når Markdown, Mermaid-diagrammer, `docs/`, `docs-site/`, `mkdocs.yml`,
`requirements-docs.in`, `requirements-docs.txt` eller dokumentasjonsworkflowen er endret. Push til
`main` sammenlignes med siste vellykkede main-push-kjøring av samme workflow.
Bygget hoppes over når dokumentasjonstreet er uendret. Uten en tidligere
vellykket kjøring bygges alt; feil ved API- eller Git-kontrollen stopper kjøringen.
Manuell start bygger alltid.

Sammenligningen bruker ikke bare forrige push: hvis et dokumentasjonsbygg
kanselleres mens det venter på godkjenning, vil en senere kodepush fortsatt
bygge de upubliserte dokumentasjonsendringene. `Scratch org offline` bruker
samme prinsipp for utestede skriptendringer på `main`.

Push-utløseren gjelder også direkte push, ikke bare PR-merge.
Dokumentasjonsendringer under `force-app/**`, for eksempel README-filer,
utløser også pakkeoppretting. Den delte workflowen forsøker SIT-installasjon
etter vellykket pakkeoppretting og bruker en produksjonstilknyttet Dev Hub
for pakkeopprettingen. Agenter skal ikke selv aksessere produksjon eller
produksjonstilknyttet Dev Hub, heller ikke for å undersøke en slik kjøring.
Dokumentasjonsendringer utenfor de angitte pakkestiene utløser ikke denne
push-workflowen. Direkte dev-deploy kjører ikke automatisk parallelt ved merge.

Pages-bygg har bare lesetilgang. Publiseringsjobben trenger `pages: write` for
selve deployen, `id-token: write` for GitHub Pages sin identitetskontroll og
`contents: read` for å kontrollere at committen fortsatt er siste `main`.
Før deploy avvises en eldre kjøring hvis en nyere `main`-commit er synlig.
Teamet må fortsatt godkjenne deploy i `github-pages`.

På PR-er avbrytes en eldre kjøring av `[PR] LWC tests and formatting`,
`Dokumentasjon og GitHub Pages` og `Scratch org offline` når en nyere push til
samme PR starter en ny. Pages og offline-regresjoner bruker også «nyeste vinner»
per branch på `main`; Pages kan avbrytes mens publiseringsjobben kjører.
Manuell Pages-/offline-start deler kø med kjøringer på samme branch.

`[PR] Validate`, org-vedlikehold, pakkeoperasjoner og Salesforce-deploy
avbrytes ikke. PR-valideringen avviser utdaterte PR-revisjoner før org-arbeidet,
og kontrollerer dette på nytt etter venting på den delte org-låsen.
Review-audit beholdes for hver merge; en nyere merge erstatter ikke behovet
for å kontrollere den forrige. Alle runner-jobber har `timeout-minutes`.

Produksjonshelperen tillater bare `main`. Den lokale godkjenningsjobben bruker
det eksisterende `production`-miljøet og må lykkes før den delte deployen
kan starte. Produksjonskjøringer står i kø uten å avbryte en aktiv deploy.
Miljøinnstillinger og secrets er ikke endret. GitHub-godkjenning erstatter
ikke kravet om Team Platforce-godkjenning for produksjonsmetadataendringer.

Workflowfilene ligger i [.github/workflows/](../../.github/workflows/).
Se også [reglene for behovsstyrt PR-validering](../../scripts/README.md#behovsstyrte-ci-sjekkar).

## Rutine etter merge

Køyr Copilot-kommandoen `/post-merge <PR-nummer>` for å kontrollere merge og
CI, oppdatere berre relevante spesifikasjonar og GitHub-issues, rydde den
ferdigmerga branchen når det er trygt, og førebu neste handterbare issue.
Kommandoen held saker opne når akseptansekriterium, menneskelege avgjerder
eller org-verifisering står att. Han skal ikkje slette andre branch-ar eller
overstyre lokale endringar.

## Ekstern eier og valideringsansvar

`navikt/crm-workflows-base` eier de delte Salesforce-workflowene. Den lokale
pakke-promoteringsworkflowen kaller den delte `deployPackage.yml`-workflowen
for installasjon i PREPROD og UAT. Referansen er festet til commit
`aad6b4f48e419d71490db436da697cd7581a2c6a`. Eieren har ansvar for
implementasjonen av installasjonsworkflowen og dens org-oppsett.

Selve promoteringa, opprettinga av versjons-PR, auto-merge etter kravde
kontrollar og GitHub Release ligg lokalt i
`.github/workflows/package-promotion.yml`. Produksjonsautentisering og
Salesforce-pakkeoperasjonar skjer framleis berre når workflowen blir starta
manuelt med godkjende repository-secrets.

Lokal SHA-pinning låser ikke transitive action-referanser: den delte
implementasjonen bruker fortsatt flere muterbare tags og `@master`/`@main`.
Dette er eksterne referanser, ikke lokale branch-utløsere. Endringer må gjøres
og verifiseres hos eieren før den lokale SHA-referansen oppdateres.

## Kjente begrensninger

- `[HELPER] Create Scratch Org` er fjernet fordi den delte `createScratchOrg.yml`
  brukte utgåtte artifact-actions og ikke virket. Bruk den dokumenterte
  [lokale scratch-org-flyten](../../bin/README.md) eller den
  [gjenbrukbare CI-orgen](reusable-scratch-org-validation.md). Den gamle
  beskrivelsen ligger i [arkivet](../archive/workflows/helper_create-scratch-org.md).
- Den lokale produksjonsporten beskytter denne helperen, ikke alle andre
  kall til delte org-workflower. Godkjennere og miljøvern for øvrige
  deploy-/releaseflyter må avklares med eieren. Den delte implementasjonen
  og dens transitive referanser er ikke endret eller org-testet her.
- Pakkeoppretting installerer også i SIT. Dette er eksisterende delt atferd
  som aktiveres igjen av `main`-utløseren, ikke bare en lokal byggejobb.

## Lokal kontroll

```text
node --test scripts/tests/ci-workflows.test.cjs
```

Testene inngår også i `npm run test:node`. De sjekker triggere, CLI-kontrakt,
eksplisitte tokenrettigheter, direkte shell-interpolering og lokale SHA-referanser,
uten nye avhengigheter.
De verifiserer ikke eksterne workflower, secrets, GitHub-miljøvern eller org-tilstand.

Detaljer om enkeltworkflowene finnes i
[PR-validering](workflows/pull_request-validation.md),
[pakkeoppretting](workflows/push_create-package.md),
[dev-deploy](workflows/push_deploy-to-dev.md),
[deployment](workflows/helper_deployment.md) og
[promotering](workflows/helper_promotion.md).

## Kontraktar for støtte-workflowar

Team Arbeidsforhold eig dei lokale workflowane nedanfor. Tabellen gjeld
konfigurasjonen i dette repoet; ho dokumenterer ikkje innstillingar i GitHub
eller garanterer at ein ekstern teneste er tilgjengeleg.

| Workflow                      | Utløysar og runnerar                                                                                                                                                                                                                                                                       | Rettar og grenser                                                                                                                                                                                                           |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `docs-pages.yml`              | Alle PR-ar, push til `main` og manuell start. Endringskontroll, bygg og publisering køyrer på Ubuntu med høvesvis 5, 15 og 10 minutt timeout.                                                                                                                                              | Endringskontrollen har `contents: read` og `actions: read`; bygget har berre `contents: read`. Berre publiseringsjobben har `pages: write` og `id-token: write`, og han krev miljøet `github-pages` og siste `main`-commit. |
| `scratch-org-offline.yml`     | PR-ar med relevante filendringar, push til `main` etter endringskontroll og manuell start. Windows 2025 køyrer PowerShell/CMD og Node, Ubuntu køyrer Bash og Node utanom PR, og macOS 15 køyrer system-Bash 3.2. Timeout er høvesvis 20, 10 og 15 minutt; endringskontrollen har 5 minutt. | Berre lesetilgang til innhald; endringskontrollen har også `actions: read`. Testane bruker ikkje Salesforce-org. Node-kontraktane i PR-hurtigsjekken dekkjer Ubuntu når offline-jobben ikkje køyrer dei der.                |
| `copilot-setup-steps.yml`     | Copilot-oppsett, manuell start og push/PR som endrar workflowfila. Ubuntu-jobben har 30 minutt timeout.                                                                                                                                                                                    | `contents: read`; checkout, Node 22 og `npm ci`. Ingen org- eller deploy-steg.                                                                                                                                              |
| `post-merge-review-audit.yml` | Push til `main` og manuell start med merge-SHA. Ubuntu-jobben har 5 minutt timeout.                                                                                                                                                                                                        | `contents: read`, `pull-requests: read` og `issues: write`. Opprettar ei oppfølgingsoppgåve ved manglande review; lukking krev menneskeleg oppfølging.                                                                      |

Pages og offline-regresjonane avbryt eldre køyringar i same PR eller branch.
Review-kontrollen er gruppert etter SHA og avbryt ikkje ei aktiv køyring.
Simulerte workflow-steg i Node-testane skal ikkje skrive til runneren sitt
samandrag. Testar som krev Bash, blir hoppa over på Windows.

Lokal verifisering omfattar `node --test scripts/tests/ci-workflows.test.cjs`,
`node --test scripts/tests/ci-changes.test.cjs` og
`python3 -m unittest discover -s docs-site/tests -p test_workflow.py`.
Desse testane køyrer ikkje GitHub-workflowane og verifiserer ikkje faktiske
GitHub-rettar, miljøgodkjenningar, secrets eller eksterne tenester.
