# KI og agentar i repoet

Denne sida forklarer kva som faktisk er versjonsstyrt i repoet, kva rolle kvar
filtype har, og korleis ein utviklar skal bruke oppsettet. Ho er ei
nykommarrettleiing; dei operative instruksane i `AGENTS.md` og fila ho lenkjer
til, er framleis fasit.

For ein komplett katalog med bruksområde, aktiveringsmåte og lenkjer til alle
skills og instruksar, sjå [Copilot-handboka](copilot-handbok.md).

## Kort forklart

| Del                           | Plassering                                                                                     | Kva ho gjer                                                                                                                |
| ----------------------------- | ---------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| Prosjektreglar                | [`AGENTS.md`](../../AGENTS.md)                                                                 | Overordna eigarskap, Salesforce-tryggleik, kjeldegrenser og arbeidsmåte.                                                   |
| Copilot-inngang               | [`.github/copilot-instructions.md`](../../.github/copilot-instructions.md)                     | Peikar Copilot til repo- og filspesifikke reglar.                                                                          |
| Arbeidsinstruksar             | [`.github/instructions/`](../../.github/instructions/)                                         | Reglar som gjeld bestemte filtypar og oppgåver, som Apex, LWC, metadata, testar og Actions.                                |
| Skills                        | [`.github/skills/`](../../.github/skills/)                                                     | Gjenbrukbare, repo-eigde arbeidsmetodar som Copilot kan aktivere når oppgåva passar.                                       |
| Slash-kommandoar              | [`.github/skills/`](../../.github/skills/)                                                     | Skills for manuell bruk; skriv `/namn` i Copilot Chat.                                                                     |
| Agentprofilar                 | [`.github/agents/`](../../.github/agents/)                                                     | Åtte manuelt valde roller for mellom anna utvikling, QA, tryggleik, dokumentasjon og issue-arbeid.                         |
| Domene- og testkontekst       | [`CONTEXT.md`](../../CONTEXT.md)                                                               | Stabilt fagspråk, arkitekturgrenser og kva ulike verifikasjonar faktisk beviser.                                           |
| Agentmiljø for GitHub Copilot | [`.github/workflows/copilot-setup-steps.yml`](../../.github/workflows/copilot-setup-steps.yml) | Installerer Node 22 og npm-avhengigheiter for Copilot coding agent. Det autentiserer ikkje Salesforce eller køyrer deploy. |

Agentprofilane er manuelle roller; skills er gjenbrukbare arbeidsflytar som
profilen kan følgje. Sjå [Copilot-handboka](copilot-handbok.md) for
profiloversikta og når du bør velje kvar av dei.

## Kva bør eg bruke?

| Behov                                        | Bruk                                                                                              |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| Ny Salesforce-åtferd eller feilretting       | `tdd-salesforce` eller `tdd-salesforce-slice`; følg raud–grøn-flyten.                             |
| Lage eller endre Apex                        | `/aareg-apex-development`; bruk TDD-skillet for åtferdsendringar.                                 |
| Lage eller endre LWC                         | `/aareg-lwc-development`; køyr fokusert Jest-test.                                                |
| Lage eller endre Flow                        | `/aareg-flow-development`; valider Flow-åtferd og fault paths.                                    |
| Endre objekt, felt eller relasjon            | `/aareg-data-model-change`; kontroller eigarskap, avhengigheiter og migrasjonskrav.               |
| Endre løyve, FLS eller record sharing        | `/aareg-access-change`; raud sone med krav om menneskeleg review.                                 |
| Endre annan Salesforce-metadata              | `/aareg-metadata-development`; følg eigarskap, Metadata API-mønster og avhengigheiter.            |
| Endre Salesforce-integrasjon                 | `/aareg-integration-development`; følg kontrakt, tryggleik og feilhandsaming.                     |
| Køyr Salesforce CLI mot ein org              | `/aareg-org-operations`; verifiser scratch-målet før kvar org-operasjon.                          |
| Endre Aura eller Visualforce                 | `/aareg-legacy-ui-development`; bevar eksisterande kontraktar og åtferd.                          |
| Starte frå ei GitHub-sak                     | `/start-issue <issue>`; les, implementer, test, committ og lever som PR når ho ikkje er blokkert. |
| Forma eit uklart behov som spec              | `to-spec`, eventuelt `grill-with-docs` for avklaringar.                                           |
| Dele ei godkjend spec i arbeid               | `to-tickets`.                                                                                     |
| Implementere godkjend spec/arbeidspakke      | `implement`.                                                                                      |
| Feilsøkje ein konkret Salesforce/LWC-feil    | `diagnosing-bugs`.                                                                                |
| Review før PR eller merge                    | `/review-pr <PR>` eller `code-review-two-axis`; hald standard- og spec-vurderinga separate.       |
| Handsame reviewkommentarar                   | `/aareg-address-pr-comments`.                                                                     |
| Undersøkje ein Actions-run utan å endre noko | `/triage-ci <run>`.                                                                               |
| Rette ein stadfesta repo-feil i CI           | `/fix-ci <run eller PR>`.                                                                         |
| Finne neste handterbare issue                | `/next-issue`; vel ei klar sak og fullfør leveransen til PR.                                      |
| Vurdere metadataopprydding                   | `/metadata-cleanup-check <manifest>`; dette gir ikkje løyve til sletting.                         |

### Repo-eigde skills

| Skill                           | Føremål                                                            |
| ------------------------------- | ------------------------------------------------------------------ |
| `tdd-salesforce`                | Red–green-refactor for Apex og LWC, inkludert org-avgrensingar.    |
| `tdd-salesforce-slice`          | Start éi avgrensa Salesforce-åtferdsskive.                         |
| `code-review-two-axis`          | Review mot både repo-standard og opphavleg spesifikasjon.          |
| `review-salesforce-change`      | Nav-, Platforce-, Well-Architected- og spec-review.                |
| `diagnosing-bugs`               | Reproduserbar, hypotesestyrt feilsøking før produksjonsendring.    |
| `implement`                     | Implementer godkjend spec/ticket med fokuserte testar.             |
| `to-spec`                       | Lag ei kort, repo-eigd feature-spesifikasjon.                      |
| `to-tickets`                    | Del ei godkjend spec i issues med eksplisitte avhengigheiter.      |
| `grill-with-docs`               | Avklar uklare krav i avhengigheitsrekkjefølgje.                    |
| `codebase-design`               | Samanlikn små designval for modulgrenser og testseam.              |
| `aareg-apex-development`        | Repo-tilpassa Apex-utvikling og valideringsgrenser.                |
| `aareg-lwc-development`         | LWC-åtferd, tilgjengelegheit og fokusert Jest-validering.          |
| `aareg-flow-development`        | Trygg utvikling og validering av Salesforce Flow.                  |
| `aareg-data-model-change`       | Objekt-, felt-, relasjons- og custom metadata-endringar.           |
| `aareg-access-change`           | Løyve, FLS, public groups, sharing og menneskeleg review.          |
| `aareg-metadata-development`    | Anna Salesforce-metadata utanfor dei spesialiserte arbeidsflytane. |
| `aareg-integration-development` | Salesforce-integrasjonar, kontraktar, transport og tryggleik.      |
| `aareg-org-operations`          | Målverifisering og trygge Salesforce CLI-operasjonar.              |
| `aareg-legacy-ui-development`   | Aura- og Visualforce-endringar med kontraktbevaring.               |
| `retro`                         | Gjer retrospektiv på agentarbeid og forbetringar.                  |
| `setup-matt-pocock-skills`      | Kontroller repo-tilpassinga av engineering-skills.                 |

Detaljane og utløysarane ligg i kvar `SKILL.md` under
[`.github/skills/`](../../.github/skills/); ikkje kopier dei hit som ein ny
fasit.

### Repo-eigde slash-kommandoar

| Kommando                             | Føremål                                                                        |
| ------------------------------------ | ------------------------------------------------------------------------------ |
| `/start-issue <issue>`               | Kartlegg, implementer, test og lever ei issue som PR når ho ikkje er blokkert. |
| `/update-issue <issue>`              | Oppdater issue/spec berre mot verifisert evidens.                              |
| `/next-issue`                        | Vis kandidatar, vel ei klar sak og lever implementasjonen som PR.              |
| `/review-pr <PR>`                    | To-aksa, read-only PR-review.                                                  |
| `/aareg-address-pr-comments`         | Handsam opne reviewkommentarar med fokuserte endringar.                        |
| `/create-pr`                         | Bruk PR-malen og krev faktisk test-/commit-evidens.                            |
| `/fix-ci <run eller PR>`             | Diagnostiser og rett ein stadfesta feil, avgrensa til repoet.                  |
| `/triage-ci <run>`                   | Read-only diagnose av første reelle Actions-feil.                              |
| `/post-merge <PR>`                   | Kontroller merge, relaterte statusar og trygg opprydding.                      |
| `/cleanup-merged-worktrees`          | Gå gjennom potensielle worktrees; krev eigen stadfesting før kvar sletting.    |
| `/metadata-cleanup-check <manifest>` | Read-only preflight mot manifest og oppryddingskrav.                           |
| `/aareg-security-review <scope>`     | Defensiv, read-only sikkerheitsreview.                                         |
| `/create-skill`                      | Lag eller utvid ein repo-eigd skill eller slash-kommando.                      |

Copilot Agent Host lastar kommandoane frå `SKILL.md` under `.github/skills/`,
ikkje frå `.prompt.md`-filer. Dei to kommandoane med `aareg-`-prefiks har eigne namn
for å skilje dei frå dei installerte skills dei brukar. Bruk `/create-skill` for nye
Copilot-kommandoar, ikkje lag nye `.prompt.md`-filer. Sjå
[kommandooversikta](../operations/kommandoar.md) for lokale npm- og Git-kommandoar.

Under lengre oppgåver skal agenten vise `Tenkt`, `Utført` og `Neste` ved
fasegrenser. Dersom du skriv `neste` eller `next`, fortset agenten den valde
issue- eller PR-fasen frå gjeldande stad utan å gjenta kandidatsøk eller
allereie utført arbeid.

## Instruksar som gjeld koden

- [Agentisk utvikling](../../.github/instructions/agentic-development.instructions.md)
  beskriv TDD, raud/ grøn sone, menneskeleg kontroll og verifikasjonskrav.
- `salesforce-apex.instructions.md`, `salesforce-lwc.instructions.md`,
  `salesforce-metadata.instructions.md` og
  `salesforce-testing.instructions.md` gjeld filtypane dei nemner.
- `salesforce-development.instructions.md` gjeld alle Salesforce-kjelder i
  `force-app/` og samlar Well-Architected-, DORA-, anti-pattern- og
  evidenskrav.
- `github-actions.instructions.md` gjeld workflow-filer.
- Hovudpakken har dessutan eigne reglar i
  [`force-app/main/default/AGENTS.md`](../../force-app/main/default/AGENTS.md).

Når reglar overlappar, følg det mest spesifikke Salesforce-kravet og
standardhierarkiet i repoets rot-`AGENTS.md`.

## Tryggleik og grenser

- Ein agent må lese `git status` og bevare eksisterande endringar. Han skal
  ikkje opprette ny branch/worktree dersom det kan blande arbeid.
- Salesforce-kommandoar må aldri rettast mot produksjon. Verifiser det
  eksplisitte målet; eit aliasnamn åleine er ikkje bevis.
- I dette repoet skal autentiserte Salesforce CLI-operasjonar køyrast gjennom
  den godkjende VS Code-verts-terminalen, ikkje frå sandboxen.
- Andre ikkje-produksjonsorgar enn den autoriserte
  `crm-arbeidsforhold`-scratch-orgen krev fersk stadfesting av mål og handling.
- Ikkje legg secrets, installasjonsnøklar, tokens, auth-URL-ar, persondata eller
  session-/browser-state i kode, loggar, dokumentasjon eller fixtures.
- Ein lokal test er ikkje prov på deploy, Apex-kompilering, org-tilgang eller
  ekstern levering. Rapporter blokkert validering tydeleg.
- Menneskeleg review står ved lag. Copilot-godkjenning erstattar ikkje
  produkteigarskap, tilgangseigar eller Team Platforce sine godkjenningar.

`AI-SETUP-TODO.md` er oppsettshistorikk/backlog. Den gjeldande konfigurasjonen
er filene som finst i repoet no; les dei direkte før du endrar oppsettet.

## Repo-scope og brukar-scope

Denne rettleiinga dekkjer berre det som er versjonsstyrt i repoet. Ein
utviklar kan òg ha personlege Copilot-extensions, MCP-serverar, agentprofilar
eller skills i VS Code-brukarprofilen. Dei blir ikkje installerte av `npm ci`,
er ikkje ein føresetnad for bygg/test, og kan ikkje reknast som tilgjengelege
for alle i teamet.

I oppsettshistorikken er Nav sine generelle verktøy og sandbox omtala som
brukar-scope. Repoet held Salesforce-/Aa-registeret-reglane lokalt slik at
arbeidsflyten ikkje er avhengig av ei ekstern collection. Ikkje kopier lokale
tokens, auth-state eller brukarinnstillingar inn i repoet.
