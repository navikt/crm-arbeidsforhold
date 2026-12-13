# Kommandoar for utviklarar

Dette er søkesida for kommandoar i repoet, ikkje ein liste over berre dei
vanlegaste. Ho skil mellom lokale testar, dokumentasjon, browser E2E og
Salesforce-operasjonar. Start med [utviklarhandboka](../development/README.md)
om du er ny.

Køyr `npm run` frå repo-rota for scripts som faktisk er installerte i denne
checkouten. Lifecycle-scripta `prepare` og Git-hooken blir normalt kalla av npm
eller Git, ikkje manuelt.

## Copilot-kommandoar

Slash-kommandoane i Copilot Agent Host ligg som `SKILL.md` under
`.github/skills/` og blir kalla manuelt i Copilot Chat. Bruk `/create-skill`
for å leggje til nye kommandoar. Sjå [KI og agentar](../development/ki-og-agentar.md)
og [den komplette Copilot-handboka](../development/copilot-handbok.md) for
repo-eigde skills, instruksar, aktiveringsmåtar og tryggleiksgrenser.

| Kommando                             | Føremål                                                                                                     |
| ------------------------------------ | ----------------------------------------------------------------------------------------------------------- |
| `/start-issue <issue>`               | Les, implementer, test, committ og lever ei avgrensa issue som PR når ho ikkje er blokkert.                 |
| `/update-issue <issue>`              | Oppdater issue og spec berre når verifisert evidens støttar statusen.                                       |
| `/next-issue`                        | Vel ei klar issue, implementer og lever ho som PR; ikkje utfør blokkert eller godkjenningskrevjande arbeid. |
| `/review-pr <PR>`                    | Read-only review mot repo-standard og opphavleg spesifikasjon.                                              |
| `/aareg-address-pr-comments`         | Handsam opne reviewkommentarar og verifiser fokuserte rettingar.                                            |
| `/create-pr`                         | Bruk PR-malen og krev commit, push og valideringsevidens før PR.                                            |
| `/triage-ci <run>`                   | Read-only analyse av første reelle feil i ein Actions-run.                                                  |
| `/fix-ci <run eller PR>`             | Diagnostiser og rett ein stadfesta feil i repoet; ikkje rerun/deploy utan godkjenning.                      |
| `/post-merge <PR>`                   | Kontroller merge, CI, relaterte issues/specs og trygg opprydding.                                           |
| `/cleanup-merged-worktrees`          | Gå gjennom potensielle kandidatar; krev stadfesting for kvar eksakte worktree.                              |
| `/metadata-cleanup-check <manifest>` | Read-only preflight mot manifest og metadataoppryddingskrav.                                                |
| `/aareg-security-review <scope>`     | Defensiv, read-only sikkerheitsreview.                                                                      |
| `/aareg-apex-development`            | Utvikle eller feilsøkje Apex etter repoets mønster og org-grenser.                                          |
| `/aareg-lwc-development`             | Utvikle LWC med tilgjengelegheit, fokusert Jest og lokale mønster.                                          |
| `/aareg-flow-development`            | Utvikle Flow med eksplisitt entry criteria, fault paths og valideringsgrenser.                              |
| `/aareg-data-model-change`           | Endre Salesforce-objekt, felt, relasjonar eller custom metadata.                                            |
| `/aareg-access-change`               | Endre løyve eller sharing med krav om minste tilgang og menneskeleg review.                                 |
| `/aareg-metadata-development`        | Endre annan Salesforce-metadata innanfor repo- og pakkegrensene.                                            |
| `/aareg-integration-development`     | Utvikle Salesforce-integrasjonar med eksplisitte kontraktar og feilhandsaming.                              |
| `/aareg-org-operations`              | Verifisere mål og gjennomføre godkjende Salesforce CLI-operasjonar.                                         |
| `/aareg-legacy-ui-development`       | Endre Aura eller Visualforce utan utilsikta migrering eller kontraktbrot.                                   |
| `/create-skill`                      | Lag eller utvid ein repo-eigd skill eller slash-kommando.                                                   |

Ein skill kan ikkje overstyre godkjenningar eller org-grenser. Sjå
[arbeidsflyten etter merge](workflows.md#rutine-etter-merge).

Under eit arbeidsgrep skal Copilot gi tydeleg framgangsstatus:
`Tenkt` før ei ny fase, `Utført` med evidens etter fasegrensa, og `Neste` eller
ein eksakt blokkering ved handoff. Når du skriv `neste` eller `next`, skal
agenten fortsette frå den valde issue-/PR-fasen utan å gjenta tidlegare
oppgåvesøk.

## Rask lokal validering

| Kommando                                             | Bruk                                                                                                                                     |
| ---------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `npm run verify:changed`                             | Finn staged, unstaged og untracked filer mot `HEAD`, vel lokale kontroller og viser org-/E2E-/miljøblokkar. Køyrer aldri Salesforce CLI. |
| `npm run verify:changed -- --base origin/main`       | Som over, og tek med commits sidan vald git-ref. Ref-en må finnast lokalt.                                                               |
| `npm run test:node`                                  | Alle repoets Node-kontraktstestar frå `scripts/tests/` og `bin/tests/`.                                                                  |
| `npm run test:unit -- -- --runInBand <sti-til-test>` | Fokusert LWC Jest-suite. Utan teststi køyrer Jest alle LWC-testar.                                                                       |
| `npm run test:dependency-report`                     | Separat Jest/jsdom-suite for avhengigheitsrapporten.                                                                                     |
| `npm test -- -- --runInBand`                         | Node-kontraktstestar, deretter LWC Jest.                                                                                                 |
| `npm run test:scratch-org:powershell`                | Offline PowerShell-regresjonstestar; sjå OS-/PowerShell-krava i [bin-dokumentasjonen](../../bin/README.md#offline-tests).                |

`verify:changed` returnerer `0` når alle relevante lokale kontroller bestod,
`1` ved test-/formatfeil og `2` når valideringa er ufullstendig. Exitkode `2`
kan tyde på at Apex/metadata, browser E2E, MkDocs-miljø eller ukjend filtype
framleis må validerast. Ved vellukka Node- og Jest-køyringar viser skriptet
berre testoppsummeringa; ved feil blir full testoutput vist.

### Formatering og Git-hook

| Kommando                                            | Verknad                                                                     |
| --------------------------------------------------- | --------------------------------------------------------------------------- |
| `npm run prettier:check`                            | Kontrollerer repoet etter gjeldande Prettier-glob.                          |
| `npm run prettier:write`                            | Formaterer mange filer i arbeidskopien; les diffen etterpå.                 |
| `npm run precommit` / `npm run lint-staged`         | Same staged-file hook; køyrer pakkemappe-policy og formaterer staged filer. |
| `node scripts/prettier-staged.cjs --check <fil...>` | Kontrollerer utvalde filer utan å formatere dei.                            |

Git-hooken køyrer `scripts/pre-commit.cjs` ved commit. Han kan blokkere
pakkeeigde mapper; ikkje omgå policy utan eit eksplisitt godkjent unntak.
Detaljar ligg i [scripts-guiden](../../scripts/README.md#pre-commit-og-formatering).

## Dokumentasjon lokalt

Følg [dokumentasjonskartet](../README.md#bygg-nettsida-lokalt) for hash-låst
Python-miljø. Etter oppsett:

```sh
.venv-docs/bin/python -m unittest discover -s docs-site/tests
.venv-docs/bin/python docs-site/build_docs.py
.venv-docs/bin/python docs-site/check_site.py site
```

Bygg og lenkjesjekk er lokale; dei publiserer ikkje GitHub Pages.

## Git worktrees

```sh
npm run worktree:status
npm run worktree:status -- --base origin/main
```

`worktree:status` er read-only. Han viser alle worktrees, om dei er skitne,
om committen finst i vald base, og peikar ut moglege oppryddingskandidatar.
Ein kandidat er ikkje automatisk trygg å slette: stadfest merge/PR, eigar og
føremål først. `/cleanup-merged-worktrees` krev eksplisitt stadfesting for
kvar eksakt worktree før han fjernar noko. Branch-sletting krev separat
stadfesting.

## LWC, Apex og metadata

### LWC Jest

```sh
npm run test:unit -- -- --runInBand force-app/main/default/lwc/linkPanel/__tests__/linkPanel.test.js
```

Jest testar komponentåtferd med mocka Salesforce-grenser; han beviser ikkje
Apex, tilgang, Flow eller produksjonsorg-åtferd. Sjå
[teststrategien](../development/testing-og-e2e.md).

### Org-avhengige Salesforce-kontrollar

| Inngang                                                                                                     | Kva ho gjer                                            | Viktig grense                                                                     |
| ----------------------------------------------------------------------------------------------------------- | ------------------------------------------------------ | --------------------------------------------------------------------------------- |
| `sf project deploy preview --source-dir force-app --target-org crm-arbeidsforhold`                          | Metadata-preview mot den verifiserte scratch-orgen.    | Authentisert Salesforce CLI skal køyrast gjennom godkjend VS Code-verts-terminal. |
| `sf project deploy start --source-dir force-app --target-org crm-arbeidsforhold --test-level RunLocalTests` | Deploy og Apex-testar i den verifiserte scratch-orgen. | Endrar org; aldri bruk produksjon.                                                |
| `sf apex run test --target-org crm-arbeidsforhold --class-names <klasse> --wait 20`                         | Fokusert Apex-testkøyring.                             | Org-avhengig; bruk godkjend verts-terminal og kontroller målet.                   |

Andre ikkje-produksjonsorgar enn den autoriserte scratch-orgen krev fersk
stadfesting av eksakt mål og handling. Agentar skal aldri aksessere
produksjon eller ein produksjonstilknytt Dev Hub.

## Root npm-scripts: full oversikt

| Script                        | Føremål / merknad                                                                                                                                                  |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `test`                        | `test:node` før LWC Jest.                                                                                                                                          |
| `test:node`                   | Node-testar for repo-skript og kontraktar.                                                                                                                         |
| `test:unit`                   | LWC Jest.                                                                                                                                                          |
| `test:unit:watch`             | Jest i watch-modus.                                                                                                                                                |
| `test:unit:debug`             | Jest i debug-modus.                                                                                                                                                |
| `test:unit:coverage`          | Jest med dekning.                                                                                                                                                  |
| `test:dependency-report`      | Separat Jest-suite for rapporten.                                                                                                                                  |
| `test:scratch-org:powershell` | PowerShell-regresjonstestar.                                                                                                                                       |
| `verify:changed`              | Vel og køyrer lokale kontroller basert på endra filer.                                                                                                             |
| `worktree:status`             | Read-only rapport over Git worktrees.                                                                                                                              |
| `prettier:check`              | Formateringssjekk.                                                                                                                                                 |
| `prettier:write`              | Endrar formatering i repoet.                                                                                                                                       |
| `precommit`, `lint-staged`    | Staged-file pre-commit-kontroll.                                                                                                                                   |
| `metadata:inventory`          | Genererer metadata-inventar; sjå [metadataoppryddings-runbook](salesforce-metadata-cleanup-runbook.md).                                                            |
| `metadata:verify`             | Registrerer verifikasjon frå eksport etter metadataopprydding; krev runbook og evidens.                                                                            |
| `scratch-org`                 | Scratch-org-oppsett/installasjon. Hjelp er offline; setup og enkelte preflight-modusar kan kontakte org og endre tilstand.                                         |
| `ci-org:replace`              | Admin-flyten kan opprette scratch-org og endre CI-registrering; krev eksplisitt førebuing/godkjenning.                                                             |
| `p360:scratch`                | P360-kontrakttest i scratch; enkelte modusar endrar syntetiske data eller innstillingar.                                                                           |
| `test:p360:mock`              | Fast scratch-org-alias, opprettar data og slår på mock-transport; kan bli ståande aktiv. Ikkje køyr som vanleg lokal test.                                         |
| `admin:scratch`               | Admin-testlab i scratch-org; `reset` slettar labdata.                                                                                                              |
| `contact-model`               | Kontaktmodellens status/setup/seed/flags/phase/plan/apply/verify/rollback; les [operatørrettleiinga](../architecture/kontaktmodell/testing/operatorrettleiing.md). |
| `portal:scratch`              | Opnar scratch Experience Cloud via lokal nettlesarproxy.                                                                                                           |
| `e2e:contact-model`           | Playwright-suite mot scratch-org; krev seed-data og browser-state.                                                                                                 |

For presis argumentdialekt, plattformvariantar, miljøvariablar og
sideeffektar, bruk [bin README](../../bin/README.md),
[kommandoreferansen](../../bin/COMMANDS.md),
[kompatibilitetsmatrisen](../../bin/COMPATIBILITY.md) og
[scripts README](../../scripts/README.md). Ikkje anta at `--dry-run` er offline.

## Scripts og E2E

- [`scripts/README.md`](../../scripts/README.md) dokumenterer alle støtta
  scripts, CI-hjelparar, metadata-verktøy, scratch-kommandar, testfiler og
  kjende sideeffektar.
- [`bin/README.md`](../../bin/README.md) og
  [`bin/COMMANDS.md`](../../bin/COMMANDS.md) er fasit for scratch-org-
  installasjon og dei støttande `bin/`-verktøya.
- [Testing og E2E](../development/testing-og-e2e.md) forklarer kva
  Playwright-suiten krev og kva ho faktisk beviser. Den
  [kontaktmodell-testguiden](../architecture/kontaktmodell/testing/README.md)
  har setup-føresetnader og dokumentert scenariooversikt.
- `node scripts/ci-changes.cjs <base-ref> <head-ref>` skriv GitHub-output og
  krev `GITHUB_OUTPUT`; han er ikkje ein generell testsamlar.
