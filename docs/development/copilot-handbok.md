# Copilot, agentar og skills

Denne handboka er inngangen til dei Copilot-reglane og arbeidsflytane som er
versjonsstyrte i `crm-arbeidsforhold`. Ho forklarer kva delane gjer, når dei
skal brukast, og korleis dei blir kalla. Dei lenkja `SKILL.md`- og
instruksfilene er framleis den fullstendige og autoritative arbeidsrettleiinga.

## Kortversjonen

| Du vil …                                    | Gjer dette                                                                                |
| ------------------------------------------- | ----------------------------------------------------------------------------------------- |
| Be Copilot om vanleg utviklingsarbeid       | Skildre målet, avgrensingane og kva som skal telje som ferdig i Copilot Chat.             |
| Sikre at ein bestemt arbeidsflyt blir brukt | Skriv `/skill-namn`, til dømes `/aareg-apex-development`.                                 |
| Forstå kva reglar som gjeld for ei fil      | Sjå `applyTo`-mønsteret i den aktuelle instruksfila og les `AGENTS.md` for området.       |
| Sjå kva eit skill faktisk gjer              | Opne den lenkja `SKILL.md`-fila; katalogen nedanfor er ei kort forklaring og eit vegkart. |
| Finne lokale test- og terminalkommandoar    | Bruk [kommandooversikta](../operations/kommandoar.md).                                    |

### Slik verkar aktivering

- **Instruksar** er ikkje slash-kommandoar. `AGENTS.md` gir prosjektreglar;
  instruksar med `applyTo` blir knytte til filer som passar mønsteret.
- **Skills** er gjenbrukbare arbeidsflytar under
  [`.github/skills/`](../../.github/skills/). Copilot kan velje skills som
  ikkje er merkte manuelle når oppgåva passar beskrivinga. Du kan òg kalle
  dei eksplisitt med `/skill-namn`.
- **Manuelle skills** har `disable-model-invocation: true`. Dei blir ikkje
  automatisk valde; skriv slash-kommandoen sjølv. Denne grensa hindrar
  utilsikta arbeidsflytstart, men gir ikkje godkjenning til handlingar.
- Når ein kommando viser `<issue>`, `<PR>`, `<run>` eller liknande, byt ut
  teksten i vinkelparentes med den faktiske verdien. For fritekstbaserte
  skills skriv du førespurnaden eller legg ved spesifikasjonen i same melding.
- Ein skill opprettar ikkje ein ny agent eller eit nytt tilgangsnivå. Han gir
  arbeidsinstruksar til Copilot-agenten som allereie er vald.

## Fullstendig katalog over repo-eigde skills

Katalogen dekkjer alle `SKILL.md`-filene som ligg under `.github/skills/`.
«Automatisk + slash» tyder at Copilot kan velje skillen ut frå beskrivinga,
men at du òg kan skrive slash-kommandoen direkte. «Manuell» tyder at du må
starte han eksplisitt. Følg alltid lenkja for føresetnader, avgrensingar og
full arbeidsflyt.

### Salesforce-utvikling, design og kvalitet

| Skill                                                                                        | Når du bør bruke han                                                                                                                                                                                       | Aktivering                                                                       |
| -------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------- |
| [aareg-access-change](../../.github/skills/aareg-access-change/SKILL.md)                     | Endre eller vurdere permission sets, objekt-/felttilgang, sharing rules, public groups, record visibility eller Experience Cloud-tilgang. Tilgangsendringar krev minste privilegium og menneskeleg review. | Automatisk + `/aareg-access-change`                                              |
| [aareg-apex-development](../../.github/skills/aareg-apex-development/SKILL.md)               | Opprette, refaktorere eller feilsøkje Apex-klasser og triggers. Kombiner med TDD-skillen ved åtferdsendring.                                                                                               | Automatisk + `/aareg-apex-development`                                           |
| [aareg-data-model-change](../../.github/skills/aareg-data-model-change/SKILL.md)             | Endre Salesforce-objekt, felt, relasjonar, valideringsreglar eller custom metadata-definisjonar.                                                                                                           | Automatisk + `/aareg-data-model-change`                                          |
| [aareg-flow-development](../../.github/skills/aareg-flow-development/SKILL.md)               | Opprette, endre eller feilsøkje Salesforce Flow-metadata og åtferd.                                                                                                                                        | Automatisk + `/aareg-flow-development`                                           |
| [aareg-integration-development](../../.github/skills/aareg-integration-development/SKILL.md) | Utforme eller endre Salesforce-integrasjonar, til dømes callouts, Named/External Credentials, Platform Events, CDC eller eksterne kontraktar.                                                              | Automatisk + `/aareg-integration-development`                                    |
| [aareg-legacy-ui-development](../../.github/skills/aareg-legacy-ui-development/SKILL.md)     | Endre eldre Aura-komponentar eller Visualforce utan utilsikta migrering eller kontraktbrot.                                                                                                                | Automatisk + `/aareg-legacy-ui-development`                                      |
| [aareg-lwc-development](../../.github/skills/aareg-lwc-development/SKILL.md)                 | Opprette, endre eller feilsøkje Lightning Web Components, tilhøyrande Jest-testar og Salesforce-grenseåtferd.                                                                                              | Automatisk + `/aareg-lwc-development`                                            |
| [aareg-metadata-development](../../.github/skills/aareg-metadata-development/SKILL.md)       | Endre Salesforce-metadata som ikkje primært er Apex, LWC, Flow, datamodell eller tilgang; til dømes appar, tabs, sider, labels, rapportar og layoutar.                                                     | Automatisk + `/aareg-metadata-development`                                       |
| [aareg-org-operations](../../.github/skills/aareg-org-operations/SKILL.md)                   | Alltid når oppgåva krev autentisert Salesforce CLI, org-inspeksjon, metadatahenting/-deploy eller Apex-testar. Skillen opphevar ikkje org-grensene.                                                        | Automatisk + `/aareg-org-operations`                                             |
| [codebase-design](../../.github/skills/codebase-design/SKILL.md)                             | Utforme eller forenkle Salesforce-grensesnitt, modulansvar, adapterar, fabrikkar, pakkeskilje eller testseam. Samanlikn små alternativ før du legg til abstraksjonar.                                      | Automatisk + `/codebase-design`                                                  |
| [code-review-two-axis](../../.github/skills/code-review-two-axis/SKILL.md)                   | Reviewe endringar separat mot repo-standardane og den opphavlege spesifikasjonen, før commit eller PR.                                                                                                     | Automatisk + `/code-review-two-axis`                                             |
| [diagnosing-bugs](../../.github/skills/diagnosing-bugs/SKILL.md)                             | Undersøkje ein Salesforce- eller LWC-feil med reproduserbar, hypotesestyrt feilsøking før produksjonskode blir endra.                                                                                      | Automatisk + `/diagnosing-bugs`                                                  |
| [review-salesforce-change](../../.github/skills/review-salesforce-change/SKILL.md)           | Manuelt be om ei Salesforce-gjennomgang mot Nav-/Platforce-standardar, Well-Architected og opphavleg spesifikasjon.                                                                                        | Manuell: `/review-salesforce-change` + oppgi endringa og samanlikningsgrunnlaget |
| [tdd-salesforce](../../.github/skills/tdd-salesforce/SKILL.md)                               | Ny åtferd, feilretting eller regresjonstest i Apex/LWC. Bruk red–green–refactor og skil lokale testar frå org-avhengig Apex-validering.                                                                    | Automatisk + `/tdd-salesforce`                                                   |
| [tdd-salesforce-slice](../../.github/skills/tdd-salesforce-slice/SKILL.md)                   | Starte éi avgrensa Salesforce-åtferdsskive med repoets Nav-først TDD-flyt.                                                                                                                                 | Manuell: `/tdd-salesforce-slice`                                                 |
| [aareg-security-review](../../.github/skills/aareg-security-review/SKILL.md)                 | Be om ei defensiv, read-only tryggleiksgjennomgang av eit spesifisert repo-område. Dette gir ikkje løyve til å endre tilgang eller deploye.                                                                | Manuell: `/aareg-security-review <scope>`                                        |

### Krav, spesifikasjon og implementering

| Skill                                                            | Når du bør bruke han                                                                                                                | Aktivering                                               |
| ---------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------- |
| [grill-with-docs](../../.github/skills/grill-with-docs/SKILL.md) | Når du ber om kritiske avklaringsspørsmål om ein Salesforce-funksjon eller design, og avgjerder må takast i avhengnadsrekkjefølgje. | Manuell: `/grill-with-docs` + feature- eller designbehov |
| [implement](../../.github/skills/implement/SKILL.md)             | Implementere ei godkjend Salesforce-spesifikasjon eller ei avgrensa mengd tickets med TDD-skiver og avsluttande to-aksa review.     | Manuell: `/implement` + godkjend spec eller ticket-sett  |
| [to-spec](../../.github/skills/to-spec/SKILL.md)                 | Gjere eit avklart Salesforce-featurebehov om til ei kort, repo-eigd spesifikasjon.                                                  | Manuell: `/to-spec` + feature-ønsket                     |
| [to-tickets](../../.github/skills/to-tickets/SKILL.md)           | Dele ei godkjend featurespesifikasjon i små GitHub Issues med eksplisitte avhengigheiter.                                           | Manuell: `/to-tickets` + godkjend spesifikasjon          |

### GitHub Issues, pull requests og CI

| Skill                                                                                | Når du bør bruke han                                                                                                                        | Aktivering                                                |
| ------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- |
| [aareg-address-pr-comments](../../.github/skills/aareg-address-pr-comments/SKILL.md) | Handsame konkrete, opne reviewkommentarar på aktiv PR med fokuserte rettingar og verifikasjon.                                              | Manuell: `/aareg-address-pr-comments`                     |
| [create-pr](../../.github/skills/create-pr/SKILL.md)                                 | Klargjere og opprette PR med repoets mal, branch-/commit-evidens og faktisk valideringsresultat.                                            | Manuell: `/create-pr`                                     |
| [fix-ci](../../.github/skills/fix-ci/SKILL.md)                                       | Diagnostisere og rette ein stadfesta GitHub Actions-feil når årsaka ligg innanfor repoet.                                                   | Manuell: `/fix-ci <run eller PR>`                         |
| [metadata-cleanup-check](../../.github/skills/metadata-cleanup-check/SKILL.md)       | Lage ei read-only førehandsvurdering og runbook-sjekkliste frå eit eksplisitt manifest eller ei foreslått liste. Det gir ikkje sletteløyve. | Manuell: `/metadata-cleanup-check <manifest eller liste>` |
| [next-issue](../../.github/skills/next-issue/SKILL.md)                               | Finne neste handterbare issue ved å vurdere akseptansekriterium, blokkeringar, avhengigheiter og eigarskap.                                 | Manuell: `/next-issue`                                    |
| [post-merge](../../.github/skills/post-merge/SKILL.md)                               | Fullføre trygg opprydding etter merge, oppdatere relaterte issues/specs og finne neste arbeid.                                              | Manuell: `/post-merge <PR>`                               |
| [review-pr](../../.github/skills/review-pr/SKILL.md)                                 | Gjere ei read-only PR-gjennomgang mot repo-standardar og den opphavlege spesifikasjonen.                                                    | Manuell: `/review-pr <PR>`                                |
| [start-issue](../../.github/skills/start-issue/SKILL.md)                             | Forstå og implementere ei issue med tilhøyrande spesifikasjon, testar og trygg Git-arbeidsflyt.                                             | Manuell: `/start-issue <issue>`                           |
| [triage-ci](../../.github/skills/triage-ci/SKILL.md)                                 | Finne første reelle, handterbare feil i ein GitHub Actions-run utan å endre repoet eller starte workflowen på nytt.                         | Manuell: `/triage-ci <run>`                               |
| [update-issue](../../.github/skills/update-issue/SKILL.md)                           | Synkronisere éi GitHub Issue og spesifikasjonen hennar med verifisert implementerings- og test-evidens.                                     | Manuell: `/update-issue <issue>`                          |
| [cleanup-merged-worktrees](../../.github/skills/cleanup-merged-worktrees/SKILL.md)   | Vurdere worktrees og berre fjerne ei konkret, rein og merged worktree etter eksplisitt stadfesting.                                         | Manuell: `/cleanup-merged-worktrees`                      |

### Forvalting av skills og læring

| Skill                                                                              | Når du bør bruke han                                                                                                  | Aktivering                                      |
| ---------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------- |
| [create-skill](../../.github/skills/create-skill/SKILL.md)                         | Lage eller utvide ein repo-eigd Copilot-skill når teamet treng ein gjenbrukbar arbeidsflyt eller slash-kommando.      | Manuell: `/create-skill` + skildring av behovet |
| [retro](../../.github/skills/retro/SKILL.md)                                       | Be om retrospektiv på agentøkt, gløymde skills, gjentekne feil, unødig utforsking eller forbetringar i arbeidsflyten. | Manuell: `/retro`                               |
| [setup-matt-pocock-skills](../../.github/skills/setup-matt-pocock-skills/SKILL.md) | Kontrollere eller vedlikehalde repo-tilpassinga av engineering-skills som er baserte på dette oppsettet.              | Manuell: `/setup-matt-pocock-skills`            |

## Instruksar og andre kjelder til fasit

Instruksar blir ikkje starta med `/`. Bruk `applyTo`-mønsteret til å finne
filspesifikke reglar, og følg alltid både dei generelle og dei mest spesifikke
reglane som gjeld. Når kjelder kolliderer, er eigarskaps- og
Salesforce-grensene i `AGENTS.md` styrande.

| Fil                                                                                                                                | Omfang / når ho gjeld                                                 | Kva ho styrer                                                                                             |
| ---------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| [`AGENTS.md`](../../AGENTS.md)                                                                                                     | Heile repoet.                                                         | Overordna eigarskap, kjeldegrenser, org-tryggleik og arbeidsmåte. Start her.                              |
| [`force-app/main/default/AGENTS.md`](../../force-app/main/default/AGENTS.md)                                                       | Salesforce-hovudpakken.                                               | Apex-, metadata-, tryggleiks- og arkitekturreglar for hovudpakken.                                        |
| [`.github/copilot-instructions.md`](../../.github/copilot-instructions.md)                                                         | Copilot-inngang for repoet.                                           | Peikar til gjeldande reglar, test-først-arbeidsflyt og org-grenser.                                       |
| [`.github/instructions/agentic-development.instructions.md`](../../.github/instructions/agentic-development.instructions.md)       | `applyTo: "**"`                                                       | TDD-gate, raud-/grønsone, menneskeleg kontroll, evidens og framdriftskommunikasjon.                       |
| [`.github/instructions/salesforce-development.instructions.md`](../../.github/instructions/salesforce-development.instructions.md) | `applyTo: "force-app/**"`                                             | Felles Salesforce-kvalitetskrav, Well-Architected, DORA-måltal, anti-patterns og valideringsevidens.      |
| [`.github/instructions/salesforce-apex.instructions.md`](../../.github/instructions/salesforce-apex.instructions.md)               | `applyTo: "force-app/**/*.cls"`                                       | Apex-design, sharing, bulktryggleik, ApexDoc og testkrav.                                                 |
| [`.github/instructions/salesforce-lwc.instructions.md`](../../.github/instructions/salesforce-lwc.instructions.md)                 | `applyTo: "force-app/**/*.js,force-app/**/*.html,force-app/**/*.css"` | LWC-struktur, tilgjengelegheit, eksplisitte tilstandar og Jest-testkrav.                                  |
| [`.github/instructions/salesforce-metadata.instructions.md`](../../.github/instructions/salesforce-metadata.instructions.md)       | `applyTo` for XML, Flow-, objekt- og feltmetadata under `force-app/`. | Eigarskap, API-namn, Flow-fault paths, tilgangsreview, deploy-grenser og metadata-validering.             |
| [`.github/instructions/salesforce-testing.instructions.md`](../../.github/instructions/salesforce-testing.instructions.md)         | Apex-testklasser og LWC `__tests__`-filer under `force-app/`.         | Red–green-testarbeid, scenarioorienterte testar, isolasjon og kva org-avhengige testar beviser.           |
| [`.github/instructions/github-actions.instructions.md`](../../.github/instructions/github-actions.instructions.md)                 | `applyTo: ".github/workflows/**/*.yml"`                               | SHA-pinning, minste rettar, godkjenningsgrenser, synleg validering og trygg handtering av loggar/secrets. |
| [`.copilot/reference-only.instructions.md`](../../.copilot/reference-only.instructions.md)                                         | Repoet.                                                               | Peikar ut pakkeeigde/referansemapper som agentar ikkje skal endre utan eksplisitt godkjenning.            |
| [`CONTEXT.md`](../../CONTEXT.md)                                                                                                   | Domene- og testkontekst for repoarbeid.                               | Stabilt fagspråk, arkitekturgrenser og kva ulike verifikasjonar faktisk beviser.                          |

## Agentprofilar, promptar og arbeidsmiljø

Repoet har åtte manuelt valde agentprofilar under
[`.github/agents/`](../../.github/agents/). Vel profilen i Copilot-agentveljaren
når du startar oppgåva; bruk naturleg språk for sjølve førespurnaden. Sjå
[den offisielle konfigurasjonsrettleiinga for Copilot-agentar](https://docs.github.com/copilot/reference/custom-agents-configuration)
for støtta profilformat og verktøygrenser.

| Agentprofil                                                                                   | Bruk han når …                                                                                                                                                                          | Verktøy og grenser                                                                                                                                  |
| --------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| [AAREG Salesforce Engineer](../../.github/agents/aareg-salesforce-engineer.agent.md)          | du vil implementere ei avgrensa Salesforce-endring med testar. Profilen brukar dei spesialiserte skillsa for Apex, LWC, Flow, datamodell, tilgang, metadata, integrasjonar og eldre UI. | Kan lese, søkje, endre filer og køyre kommandoar. Org-operasjonar krev at oppgåva faktisk treng dei og følgjer org-reglane.                         |
| [AAREG Salesforce Architect](../../.github/agents/aareg-salesforce-architect.agent.md)        | du vil utforske løysingsval, modulgrenser eller arkitektur før implementering.                                                                                                          | Read-only: les og søkjer; gir evidensbaserte alternativ og tradeoffs.                                                                               |
| [AAREG Salesforce Reviewer](../../.github/agents/aareg-salesforce-reviewer.agent.md)          | du vil ha ei read-only gjennomgang mot repo-standardar og opphavleg spesifikasjon.                                                                                                      | Read-only: les og søkjer; legg ved PR-diffen dersom vertsmiljøet ikkje gjer han tilgjengeleg.                                                       |
| [AAREG Salesforce Org Operator](../../.github/agents/aareg-salesforce-org-operator.agent.md)  | du eksplisitt ber om Salesforce CLI- eller org-arbeid.                                                                                                                                  | Kan lese, søkje og køyre kommandoar, men har ikkje filredigeringsverktøy; shell skal ikkje brukast til repoendringar. Produksjon er alltid forbode. |
| [AAREG Salesforce QA](../../.github/agents/aareg-salesforce-qa.agent.md)                      | du treng testdesign, fokuserte testar eller ei evidensbasert vurdering av akseptansekriterium.                                                                                          | Kan endre testar og køyre kontrollar; org-reglane gjeld for org-avhengig validering.                                                                |
| [AAREG Salesforce Security Reviewer](../../.github/agents/aareg-salesforce-security.agent.md) | du treng ei defensiv vurdering av tilgang, personvern eller integrasjonsgrenser.                                                                                                        | Les og søkjer utan kommando- eller org-verktøy; kan delegere til kravd security-review-agent. Delegert verktøytilgang må vurderast i vertsmiljøet.  |
| [AAREG Documentation](../../.github/agents/aareg-documentation.agent.md)                      | du vil dokumentere ei endring, eit system eller ein GitHub Issue for utviklarar og andre lesarar.                                                                                       | Kan oppdatere repo-dokumentasjon og køyre lokale kontrollar; Confluence-eigde kjelder og eksisterande tekst har eigne grenser.                      |
| [AAREG Issue Coordinator](../../.github/agents/aareg-issue-coordinator.agent.md)              | du vil følgje ei vald GitHub Issue frå avklaring og implementering til review og PR.                                                                                                    | Kan lese, søkje, endre filer og køyre kommandoar; følgjer issue-skills, godkjenningar og blokkeringsreglar.                                         |

Alle profilane må veljast eksplisitt; dei startar ikkje automatisk. Agentprofilar
definerer rolle og verktøytilgang, medan skills definerer den konkrete
arbeidsflyten. Vi har ikkje ein agent per Salesforce-filtype fordi dei
eksisterande skillsa dekkjer desse oppgåvene utan å duplisere rollene. Å velje
ein profil gir ikkje i seg sjølv org-tilgang eller godkjenning.
Verktøytilgang varierer mellom vertsmiljø, og instruksar åleine er ikkje ei
teknisk tilgangssperre. Kontroller agentens verktøy og aktivitet før bruk.

- Repoet har ikkje eigne `.prompt.md`-kommandoar. Repo-eigde slash-kommandoar
  kjem frå `SKILL.md` under `.github/skills/`; bruk
  [`create-skill`](../../.github/skills/create-skill/SKILL.md) når du vil lage
  ein ny.
- [Copilot coding agent-oppsettet](../../.github/workflows/copilot-setup-steps.yml)
  installerer Node og npm-avhengigheiter for GitHub-hosted coding agent. Det
  autentiserer ikkje Salesforce eller køyrer deploy.
- Personlege VS Code-skills, MCP-serverar og agentprofilar er brukar-scope.
  Dei er ikkje versjonsstyrte krav til teamet og kan ikkje føresetjast å vere
  installerte hos andre.
- Lokale npm-, Git-, Salesforce CLI- og dokumentasjonskommandoar er ikkje
  Copilot-slash-kommandoar. Finn dei i
  [kommandooversikta](../operations/kommandoar.md).

Ein skill eller ein instruks gir aldri i seg sjølv tilgang eller godkjenning.
Følg alltid gjeldande org-, pakke-, tilgangs- og menneskelege reviewgrenser.
