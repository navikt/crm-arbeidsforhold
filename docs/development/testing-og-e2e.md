# Testing og E2E

Vel test etter kva åtferd du endra. `npm test` og Jest kan ikkje bevise
Salesforce-tilgang, Flow-runtime eller at ei ekstern teneste tok imot data.

## Vel riktig nivå

| Endring                        | Første kontroll                                  | Kva ho beviser                                                           |
| ------------------------------ | ------------------------------------------------ | ------------------------------------------------------------------------ |
| Node-/lokale utviklarskript    | `node --test <fokusert-test>`                    | Den testde skriptkontrakten i lokal Node-runtime.                        |
| LWC-komponent                  | `npm run test:unit -- -- --runInBand <testfil>`  | DOM, interaksjon, wires/Apex-mocks og feilmeldingar i Jest.              |
| Apex                           | Fokusert Apex-test i godkjend scratch-org        | Apex-åtferd i Salesforce-runtime for testa data/brukar.                  |
| Salesforce-metadata eller Flow | Deployment preview/avgrensa scratch-verifikasjon | Preview viser planlagde endringar; validering i org kan sjekke metadata. |
| Kontaktmodell i browser        | Playwright E2E i verifisert scratch-org          | Dei konkrete nettlesarreisene og testdataa som suite køyrer.             |
| Dokumentasjon/nettside         | Prettier, MkDocs test, bygg og lenkjesjekk       | Lokal dokumentasjonsstruktur og lenkjer, ikkje GitHub Pages-publisering. |

Sjå [teststrategien](../testing/aaregisteret-testdata-strategi.md) for kva kvart
nivå ikkje kan bevise. Org-operasjonar må følgje `AGENTS.md` og kan ikkje
erstattast av lokal mock eller E2E.

## Vanlege lokale kommandoar

```sh
npm run test:node
npm run test:unit -- -- --runInBand
npm test -- -- --runInBand
npm run verify:changed
npm run verify:changed -- --base origin/main
```

Utan `--base` samanliknar verifieren arbeidskopien med `HEAD`; `--base`
inkluderer i tillegg commitane på branchen sidan den git-referansen. Hent berre
oppdaterte Git-referansar når det er godkjent. Køyr helst éi Node-testfil eller éin Jest-test først. `npm test` køyrer
Node-kontraktstestane før LWC Jest; `test:dependency-report` er ei separat
Vitest-suite. `verify:changed` vel lokale kontrollar ut frå staged,
unstaged og untracked filer. Han køyrer aldri Salesforce CLI.

`verify:changed` har tre utfall:

- `0`: alle relevante lokale kontrollar køyrde og bestod.
- `1`: ein faktisk lokal test, bygg eller formateringskontroll feila.
- `2`: valideringa er ufullstendig; til dømes manglar dokumentasjonsmiljø,
  org-/E2E-test, eller filtypen manglar ei mapping.

Les alltid meldingane før du rapporterer PR-en som grøn. Org- og
browser-E2E-validering er aldri markert som bestått av dette skriptet.

## LWC Jest

Testane ligg ved komponenten i `__tests__/` under den aktuelle `lwc`-mappa
i `force-app/`. Finn rett funksjonsmappe og komponentbundle når du leitar;
enkelte bundle har fleire testfiler.

```sh
npm run test:unit -- -- --runInBand force-app/main/default/lwc/linkPanel/__tests__/linkPanel.test.js
```

Jest testar komponentåtferd med mocks. Han testar ikkje Apex-implementasjonen,
Salesforce sharing/FLS, aktiv Flow eller ekte callout.

## Node-kontraktstestar

Repoets Node-testar brukar `node:test` og fixture-repositories for Git- og
workflow-logikk:

```sh
node --test scripts/tests/verify-changed.test.cjs
node --test scripts/tests/worktree-status.test.cjs
npm run test:node
```

`npm run test:node` samlar testane i `scripts/tests/` og `bin/tests/`. Det er
offline frå Salesforce, med mindre eit eige skript uttrykkeleg dokumenterer noko
anna. Les skriptets README før du køyrer org-retta verktøy.

## Apex og metadata

Apex-testar, deployment preview og metadata som avheng av org-tilstand krev eit
godkjent org. Følg Salesforce-reglane i [`AGENTS.md`](../../AGENTS.md), bruk
godkjend verts-terminal og kontroller målorg før kvar operasjon. Eit namn eller
alias er ikkje sjølvstendig målverifikasjon.

Agentar skal ikkje køyre desse kommandoane frå sandbox-terminalen. Dei skal
aldri aksessere produksjon eller ein produksjonstilknytt Dev Hub.

## Playwright E2E for kontaktmodellen

Kontaktmodell-suiten ligg i `e2e/contact-model/` og brukar Playwright med
Chromium. Ho testar portal- og admin-UI mot ein scratch-org; dette er ikkje ei
lokal mock-suite.

Før køyring, les [testføresetnader og operatørrettleiing](../architecture/kontaktmodell/testing/README.md)
og [scratch-org-operatørrettleiinga](../architecture/kontaktmodell/testing/operatorrettleiing.md).
Du treng mellom anna:

- autentisert Salesforce CLI og verifisert `crm-arbeidsforhold` scratch-org;
- `AAREG_SCRATCH_ORG_ID` som samsvarar med den faktiske scratch-orgen;
- seed-/konfigurasjonsdata frå operatørrettleiinga;
- `npm ci` og installert Playwright Chromium;
- browser-state som global setup opprettar lokalt under `e2e/contact-model/.auth/`.

Køyring:

```sh
npx playwright install chromium
npm run e2e:contact-model
npx playwright show-report e2e/contact-model/playwright-report
```

Avgrens suite med Playwright-filter etter at du har sett på tittelen:

```sh
npm run e2e:contact-model -- --grep "<testnamn>"
```

Global setup kontrollerer at org-ID-en stemmer, hentar syntetiske record-ID-ar
og opprettar innlogga browser-state. Testane kan skrive til syntetiske
testrecords; éin profiltest lagrar ei syntetisk privatadresse. Nokre scenario
blir hoppa over når testdata ikkje er seed-a. Sjå testguiden for nøyaktig
dekning; ikkje tolk `0 skipped` eller grøne Jest-testar som prov på alle
Salesforce-reiser.

`e2e/contact-model/.auth/`, `test-results/` og Playwright-rapportar er lokal
kjøyringsstate. Del aldri autentisert browser-state eller rå CI-/testloggar.

### Kjeldene i E2E-suiten

| Fil                                                                              | Rolle                                                                        |
| -------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| [`playwright.config.ts`](../../e2e/contact-model/playwright.config.ts)           | Playwright-konfigurasjon, global setup, Chromium og rapportmappe.            |
| [`global-setup.ts`](../../e2e/contact-model/global-setup.ts)                     | Verifiserer scratch-målet, hentar kontekst og opprettar lokal browser-state. |
| [`scratch-context.cjs`](../../e2e/contact-model/scratch-context.cjs)             | Samlar syntetiske record-ID-ar som testane treng.                            |
| [`support.ts`](../../e2e/contact-model/support.ts)                               | Delte browser- og sidehjelparar.                                             |
| [`admin-access.spec.ts`](../../e2e/contact-model/admin-access.spec.ts)           | Admin-tilgangsscenario.                                                      |
| [`admin-cleanup.spec.ts`](../../e2e/contact-model/admin-cleanup.spec.ts)         | Metadataoppryddings-UI og verifikasjonsflyt.                                 |
| [`admin.spec.ts`](../../e2e/contact-model/admin.spec.ts)                         | Admin-UI og stadfestingsdialogar.                                            |
| [`entry-portal.spec.ts`](../../e2e/contact-model/entry-portal.spec.ts)           | Inngangsportal og rolleval.                                                  |
| [`portal-navigation.spec.ts`](../../e2e/contact-model/portal-navigation.spec.ts) | Navigasjon i portal.                                                         |
| [`portal-profile.spec.ts`](../../e2e/contact-model/portal-profile.spec.ts)       | Profilflyt.                                                                  |
| [`record-pages.spec.ts`](../../e2e/contact-model/record-pages.spec.ts)           | Liste- og postsider.                                                         |
| [`record-panels.spec.ts`](../../e2e/contact-model/record-panels.spec.ts)         | Kontaktmodellpanel på Salesforce-postar.                                     |
| [`reports.spec.ts`](../../e2e/contact-model/reports.spec.ts)                     | Rapportar og dashboard.                                                      |

## Dokumentasjonstestar

Frå repo-rota, med dokumentasjonsmiljøet sett opp etter
[dokumentasjonskartet](../README.md#bygg-nettsida-lokalt):

```sh
.venv-docs/bin/python -m unittest discover -s docs-site/tests
.venv-docs/bin/python docs-site/build_docs.py
.venv-docs/bin/python docs-site/check_site.py site
```

På Windows brukar du Python-binæren under `.venv-docs/Scripts/`. Lenkjesjekken
kontrollerer den genererte `site/`; ho publiserer ikkje til GitHub Pages.
