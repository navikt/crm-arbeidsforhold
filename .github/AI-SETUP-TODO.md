# AI-oppsett TODO

Dette er arbeidslista for agentisk utvikling i `crm-arbeidsforhold`. Status betyr berre at artefakten er lagt inn eller kontrollert lokalt; han betyr ikkje at ein ekstern Nav-teneste eller Salesforce-org er verifisert.

Punkta under «Ferdig» er historikk frå tidlegare oppsett og kan skildre
løysingar som seinare er endra. Til dømes finst det no agentprofilar under
`.github/agents/`. For gjeldande reglar og oppsett, sjå `AGENTS.md`,
`.github/instructions/` og [KI og agentar](../docs/development/ki-og-agentar.md).
Opne punkt under «Neste steg» er backlog, ikkje bevis på dagens kode- eller
orgtilstand.

## Ferdig

- [x] Rot-`AGENTS.md` med Salesforce-kontekst, kjeldegrenser og menneskeleg godkjenning.
- [x] `.github/copilot-instructions.md` som peikar til repo- og pakkespesifikke reglar.
- [x] `.github/instructions/agentic-development.instructions.md` med Nav-prinsipp, grøn/raud sone og TDD-gate.
- [x] `.github/skills/tdd-salesforce/SKILL.md` med Salesforce-tilpassa red-green-refactor.
- [x] `.github/skills/code-review-two-axis/SKILL.md` med separat standard- og spec-review.
- [x] Valgt lokale Salesforce-tilpassingar som vedlikehaldt fasit for Matt Pocock-praksis; originalane blir referansekjelder.
- [x] Lagt inn Platforce naming conventions, Salesforce Well-Architected og ApexDoc som standardhierarki for nye og endra Salesforce-kontraktar.
- [x] Lagt til mønstertilpassa Apex-instruks for `.cls`-filer i `.github/instructions/salesforce-apex.instructions.md`.
- [x] Lagt til mønstertilpassa LWC-instruks for `.js`, `.html` og `.css` i `.github/instructions/salesforce-lwc.instructions.md`.
- [x] Lagt til mønstertilpassa metadata-instruks for Salesforce XML, Flow og objekt-/feltmetadata i `.github/instructions/salesforce-metadata.instructions.md`.
- [x] Lagt til mønstertilpassa testinstruks for Apex `*Test.cls` og LWC `__tests__` i `.github/instructions/salesforce-testing.instructions.md`.
- [x] Korrigert selector-eksempelet i `force-app/main/default/AGENTS.md` slik at det følgjer PascalCase-regelen.
- [x] Presisert `@AuraEnabled`-feilhandtering i `force-app/main/default/AGENTS.md` slik at blanket-catch ikkje blir anbefalt.
- [x] Lagt til mønstertilpassa GitHub Actions-instruks for `.github/workflows/**/*.yml` i `.github/instructions/github-actions.instructions.md`.
- [x] Køyrt `nav-pilot doctor`: user-scope Nav-tilpassingar er installerte, `rtk` og Git er OK, og repo-scope er medvite ikkje installert fordi repoet har Salesforce-spesifikke tilpassingar.
- [x] Verifisert at `cplt` støttar repo-scope policy via `config init --repo`, review og separat `cplt trust` før aktivering.
- [x] Køyrt `nav-pilot sync --dry-run`: ingen registrert syncbar collection blei funnen; user-scope-filene er likevel validerte av `nav-pilot doctor`.
- [x] Stadfesta med `nav-pilot list --installed` at ingen collection er registrert; repoet behandlast derfor som manuelt vedlikehaldt inntil teamet vel ein collection-strategi.
- [x] Dokumentert lokal verktøybaseline: Nav Pilot `2026.07.26-074941-46bcf6b`, cplt `2026.07.14-084701-5cac7d9` og Node `v22.20.0`.
- [x] Lagt til `CONTEXT.md` med Aa-registeret-domene, arkitekturgrenser, red-zone og verifikasjonsvokabular.
- [x] Lagt til `.github/PULL_REQUEST_TEMPLATE.md` med TDD-, scope-, to-aksa review- og human-approval-sjekkliste.
- [x] Strukturvalidert lokale instructions og skills: frontmatter, `applyTo`, `name` og `description` er til stades for dei relevante filene.
- [x] Lagt til `/tdd-salesforce-slice` som ein repo-eigd skill for ein konkret Salesforce red-green-refactor-skive.
- [x] Lagt til `/review-salesforce-change` som ein repo-eigd skill for separat Standards-/Specification-review.
- [x] Starta første TDD-skive med ein isolert `linkPanel`-test for unread-badge åtferd.
- [x] Verifisert `linkPanel`-skiva grøn: 2 fokuserte Jest-testar passerer etter installasjon av `@salesforce/sfdx-lwc-jest`, `jest-canvas-mock` og `@sa11y/jest`, og lokale mocks for navigation og Community base path.
- [x] Fjerna Jest-rendercrash i `aareg_applicationInternal` ved å gjere feilmeldinga null-safe for både Apex-feil med `body.message` og enklare feilobjekt.
- [x] Verifisert at dei nye Markdown-filene har gyldig struktur og passerer isolert Prettier-sjekk.
- [x] Repoet si lokale tolking av Nav-prinsippa er kontrollert mot `AGENTS.md`, `CONTEXT.md` og agentinstruksen: små endringar, lokal validering, TDD, raud sone, human control og eksplisitt verifikasjonsstatus er dekte.
- [x] Vurdert Matt Pocock sine skills og anbefalingar: repoet brukar prinsippa gjennom Salesforce-tilpassa TDD- og review-skills, utan å kopiere inn språk- eller rammeverkspesifikke antakingar.
- [x] Lagt inn ein lokal, Salesforce-tilpassa kjerne av Matt Pocock-inspirerte skills: `setup-matt-pocock-skills`, `grill-with-docs`, `to-spec`, `to-tickets`, `implement` og `diagnosing-bugs`, i tillegg til `tdd-salesforce` og `code-review-two-axis`.
- [x] Lage ein liten, reell LWC-endring gjennom TDD-flyten: `aareg_applicationInternal` viser Apex-feil utan å krasje når `error.body` manglar; regresjonstest og brei Jest-validering er grøne.
- [x] TDD-pilot: fokuserte testar og brei Jest-validering er grøne; 3 suites og 4 testar passerer gjennom `npm test`.
- [x] Vurdert behovet for `.github/agents/`: ikkje nødvendig no, fordi repoet har Salesforce-spesifikke instruksar, skills og prompts som dekkjer den dokumenterte arbeidsflyten.
- [x] Vedtatt hybrid forvaltning av AI-oppsettet: Nav sine generelle reglar kan forvaltast i user-scope/collection, medan Salesforce-, Aa-registeret- og repo-spesifikke reglar skal liggje i repoet. Bygg og test skal ikkje vere avhengig av ekstern collection.
- [x] Vedtatt dokumentasjonsstruktur: GitHub Issues for arbeidsoppgåver, `.github/specs/` for korte feature-spesifikasjonar, `docs/adr/` for arkitekturvedtak og `CONTEXT.md` for stabil domene- og arkitekturkontekst.
- [x] Human-approved Nav AI-policy gate: Copilot Business gjennom Nav-organisasjonen, isolerte agentar med `cplt` eller tilsvarande, godkjende MCP-serverar, avgrensa coding-agent-oppgåver med menneskeleg PR-godkjenning, og utviklaransvar for forståing, testing, review og sikkerheit.
- [x] Aktivert og verifisert cplt-sandbox i user-scope med `sandbox.agent = "copilot"`: configen validerer, standard restrictive sandbox-defaults er aktive, og repoet har ingen ekstra trust-permisjonar.
- [x] Vedtatt at repoet ikkje treng ein repo-lokal `.cplt.toml`: einaste kandidaten (`sandbox.allow_lifecycle_scripts` for husky sitt `prepare`-script) er ein supply-chain-risiko som ikkje er nødvendig for agentens vanlege arbeid (Jest, Prettier, filendringar i `force-app/`). Salesforce-autentisering, deploy og scratch-org er alt klassifisert som menneskelege handlingar i `AGENTS.md` og køyrer ikkje inni sandboxen.
- [x] Vurdert `nav-pilot doctor`-varselet «Agent not pinned to nav-pilot» (`cplt config set copilot.agent_name nav-pilot`): stadfesta på nytt etter at cplt auto-oppdaterte til `2026.08.17-062831-1008a92` — `copilot.agent_name` finst framleis ikkje som gyldig nøkkel. Dette er ein feil i `nav-pilot doctor`, ikkje eit repo-problem. Vi forfølgjer det ikkje vidare; varselet blokkerer ikkje agent-readiness.

- [x] Korrigert tidlegare 404-funn: rett domene for `mcp-onboarding` er `https://mcp-onboarding.intern.nav.no`, ikkje `mcp-onboarding.nav.no`. `GET /health` svarer `{"status":"healthy"}`. Dette var eit domenenamn-avvik, ikkje eit tilgangs- eller driftsproblem.
- [x] Køyrt `check_agent_readiness` for `navikt/crm-arbeidsforhold` via MCP-serveren `io.github.navikt/mcp-onboarding`. Resultat: **Basic (2/14)**, 0/8 customizations funne (ingen `AGENTS.md`, `copilot-instructions.md`, `.github/instructions/`, `.github/skills/`, `.github/prompts/`, `.github/workflows/copilot-setup-steps.yml`). Årsak stadfesta: verktøyet les GitHub sin default branch (`main`), som er 32 commits bak. Alt arbeidet i denne oppsett-økta ligg berre på `origin/KlargjørForAgentiskKoding` og er ikkje merga. Dette er forventa, ikkje ein feil i repo-oppsettet.
- [x] `KlargjørForAgentiskKoding` merga til `main` (PR #964). `check_agent_readiness` køyrd på nytt mot `main`: **Intermediate (7/14)**, 5/8 customizations (`copilot-instructions.md`, `.github/instructions/`, `.github/prompts/`, `.github/skills/`, `AGENTS.md`). Verktøyet rapporterer framleis manglande «Test configuration» og «Linter configuration»; dette ser ut som falske negativ sidan repoet har `jest.config.js` og Prettier-oppsett — truleg gjenkjenner ikkje verktøyet `sfdx-lwc-jest`/Prettier-mønsteret. Attståande reelle gap: `.github/agents/`, `.github/workflows/copilot-setup-steps.yml`, `.github/hooks/copilot-hooks.json`, `.github/dependabot.yml`.
- [x] Lagt til `.github/workflows/copilot-setup-steps.yml` for Copilot coding agent. Forslaget frå `generate_setup_steps`-verktøyet hadde feil jobbnamn (`setup`); korrigert til påkravd `copilot-setup-steps` og lagt til `push`/`pull_request`-triggerar per GitHub sin dokumentasjon, slik at oppsettet blir validert i PR før det blir teke i bruk av agenten.
- [x] Lagt til `.github/dependabot.yml` med `npm`- og `github-actions`-økosystem, veke-intervall og `open-pull-requests-limit: 5`. Dekkjer ikkje Salesforce Unlocked Package-avhengigheiter (`sfdx-project.json`), sidan Dependabot ikkje støttar det økosystemet.
- [x] Vedtatt: TDD-/reviewkrav skal handhevast lokalt i dette repoet (ikkje i den delte `navikt/crm-workflows-base`-workflowen). Lagt til `.github/workflows/pull_request-lwc-validation.yml` som køyrer `npm ci`, `npm test` og `npm run prettier:check` på alle PR-ar, som eit uavhengig sjekkpunkt ved sidan av `Validate PR`-sjekken. Dette handhevar at testar passerer og formattering er korrekt, ikkje at TDD-prosessen (raud→grøn) faktisk blei følgd — det er framleis eit menneskeleg review-punkt. «Required status check» i branch protection må aktiverast separat på GitHub for at sjekken skal blokkere merge.
- [x] Vurdert lokal secret scanning med Gitleaks: stadfesta at GitHub sin native secret scanning og push protection alt er aktivert for repoet. Push protection stoppar hemmelegheiter før dei blir pusha, som er sterkare enn ein CI-tids Gitleaks-skanning. Vilkåret for å innføre Gitleaks («dersom CI ikkje allereie dekkjer behovet») er difor ikkje oppfylt; ikkje lagt til no.
- [x] Gjennomført naming-/ApexDoc-kartlegging av `force-app/` (les-only). Korrigert og utvida det tidlegare funnet: den historiske kartlegginga fann 186 `test`-prefikserte metodar i 21 testklassar; etter sletting av ein redundant testklasse og dei åtferdsbaserte renamingsskivene viser live-søket no 4 attståande metodar. Fann i tillegg 13 offentlege produksjonsklassar utan ApexDoc og 6 klassar som bryt PascalCase-etter-prefiks-konvensjonen. Full liste er i «Første kartleggingsfunn» under.
- [x] Lagt til ApexDoc på alle 14 produksjonsklassane frå kartlegginga (`AAREG_HomeController`, `AAREG_CodeBaseListController`, `AAREG_MyThreadsController`, `AAREG_MyApplicationsController`, `DecisionController`, `AAREG_DistributionAccessMock`, `AAREG_AccessRequestTasksController`, `AAREG_ApplicationInternal`, `AAREG_ApplicationInternalController`, `AAREG_BasisCodesInternal`, `AAREG_RelatedContactInternal`, `AAREG_createContentVersionForAgreement`, `AAREG_DeactivateAccessOnDeletedOrgsBatch`, `AAREG_TestDataFactory`), etter den offisielle Salesforce ApexDoc-standarden. `@author`/`@since` er henta frå verifisert `git log --follow`-historikk (original forfattar først, deretter topp-3 etter commit-tal i kronologisk rekkefølgje), aldri gjetta. Retta eit format-avvik i `AAREG_MyApplicationsController` der ApexDoc stod etter i staden for før `@AuraEnabled`-annotasjonen, og fjerna ein feilplassert ApexDoc-liknande kommentar inni ein metodekropp. Fjerna blanket `@SuppressWarnings('PMD')` frå 5 filer der det fanst. Dette avdekte reell, aktiv PMD/Code Analyzer-diagnostikk i editoren, inkludert fleire Sev2 CRUD/FLS-tryggingsfunn i `AAREG_HomeController` som tidlegare var skjulte; desse er reelle kodekvalitetsfunn utanfor ApexDoc-oppgåva og er ikkje retta her. Ingen rename er gjort; namnekonvensjonsbrota og legacy-testnamna står framleis att som eiga oppgåve.
- [x] Lagt til ApexDoc på alle 28 testklassane i `force-app/`. Kvar klasse har verifiserte `@author`, `@since` og `@group`-taggar, og kvar testmetode har `@since` for å synleggjere når testen blei introdusert. Forfattarar og datoar blei henta frå full `git log --follow -p`-historikk, med original forfattar først og utan gjetting. Alle endra filer er validerte med `get_errors` og `npx prettier --write`; attståande funn er eksisterande org-avhengige/PMD-diagnosar, ikkje ApexDoc-feil.
- [x] Renamde 181 legacy-testmetodar i dei redigerbare testklassane til åtferdsbaserte namn. Live-søket viser no berre dei 2 read-only-metodane i `force-app/unpackagable/`. Prettier passerer, og ingen `test`-prefiks står att i dei rydda klassane. Editorvalidering er framleis org-avhengig på grunn av manglande Salesforce-/custom-object-typar. `force-app/unpackagable/` er ikkje endra.

## Neste steg

- [x] Pinna repo-workflows til immutable commit-SHA: `actions/checkout` bruker `3d3c42e5aac5ba805825da76410c181273ba90b1`, og `navikt/crm-workflows-base` bruker `aad6b4f48e419d71490db436da697cd7581a2c6a`. Den gamle `installSFDX`-stien blei korrigert til upstream sin eksisterande `installSF`-action. Den separate workflowen under `tools/` blei ikkje endra.
- [ ] Attståande naming-/kodekvalitetsoppgåver: (1) avklare produksjonsnamnet `AAREG_checkObjectTypeNameche`, (2) vurdere dei nyleg avdekte CRUD/FLS-funna i `AAREG_HomeController` og andre klassar der blanket-PMD-undertrykking tidlegare skjulte reelle funn. Alle redigerbare legacy-testmetodar er no renamde; dei to attståande `test`-prefiksa ligg i read-only `force-app/unpackagable/` og skal ikkje endrast utan eksplisitt godkjenning. Kvar attståande oppgåve skal takast som eiga, avgrensa TDD-/review-skive.

### Utanfor P360- og P360-integrasjonsarbeidet

- [ ] CRUD/FLS-review av `AAREG_HomeController`: gjer direkte User-, Agreement__c- og RelatedContact__c-operasjonar meir synlege og dokumenter den tilsikta system-mode-/sharing-grensa utan å endre tilgangane i denne P360-arbeidsperioden.
	- Avgrens scope til `AAREG_HomeController`, næraste testklasse og relevante permission sets.
	- Ikkje endre `without sharing`, permission sets, Flow-kontraktar eller community-tilgang i denne oppgåva.
	- Køyr Code Analyzer før/etter, og lag fokuserte testar for lesing, oppdatering og oppretting av sharing records.
	- Bruk berre default scratch org `crm-arbeidsforhold` for org-validering. Andre orgar krev eksplisitt godkjenning.
	- Krev review frå tilgangseigar/security før merge, fordi `WITH USER_MODE`, CRUD/FLS-sjekkar eller `stripInaccessible` kan endre ekstern brukaråtferd.
- [ ] Avklare og eventuelt migrere produksjonsnamnet `AAREG_checkObjectTypeNameche` i ei separat metadata-/Flow-plan. Ikkje rename produksjonsklassen utan dependency-kartlegging og godkjend migrering.

Code Analyzer-validering 2026-09-14 (`sfdx-scanner 4.12.0`) mot `AAREG_HomeController.cls` fann 28 PMD-funn, inkludert 4 CRUD/FLS-funn ved User-, Agreement__c- og RelatedContact__c-operasjonar. Funna er dokumenterte, men ikkje automatisk retta: controlleren er `without sharing`, han opprettar Apex sharing records for community-brukarar, og val av `WITH USER_MODE`/CRUD-FLS-sjekk kan endre den tilsikta tilgangsmodellen. Neste skive krev autentisert org-test, tilgangseigar og eksplisitt review av security-/Well-Architected-konsekvensane.

Dokumentasjonsskive 2026-09-15 la til `@description` på HomeController-kontraktene og dokumenterte den tilsikta `without sharing`-grensa. Code Analyzer gjekk då frå 28 til 17 funn. Dei 17 attståande er CRUD/FLS, kompleksitet, debug og test-hook/unused-variable-funn; ingen tilgangsmodell eller runtime-åtferd blei endra.

`AAREG_HomeControllerTest` fekk ein lokal testoppsett-fiks som legg `Altinn3IntegrationSetting__c`-inserten i `System.runAs` for å skilje setup- og non-setup-DML. Før deployment av denne testendringa til SIT2 stoppa den eksisterande org-versjonen framleis i `MIXED_DML_OPERATION`; fokustesten må køyrast på nytt etter godkjend deployment. Ingen produksjonscontroller er endra.

### Første kartleggingsfunn

- Namnekonvensjonsbrot (skal vere PascalCase rett etter `AAREG_`-prefikset): `AAREG_accountSelector`, `AAREG_contactSupportController`, `AAREG_distributionAccessController`, `AAREG_distributionAccessRequest`, `AAREG_createContentVersionForAgreement`, `AAREG_checkObjectTypeNameche`. Sistnemnde har eit moglegvis feilstava suffiks. Den redundante testklassen `AAREG_CheckObjectTypeNamingTest` blei fjerna etter dependency-kontroll; produksjonsklassen og den bevarte testen er uendra.
- Repo-søket viser ApexDoc på fleire sentrale klasser, men dette er ikkje nok til å konkludere om komplett ApexDoc-dekning for alle offentlege kontraktar.
- `force-app/unpackagable/` og dei eksterne pakke-eigde mappene skal ikkje takast med i denne oppryddinga utan eksplisitt godkjenning.
- Repoet har ingen lokal Salesforce Code Analyzer-konfigurasjon eller npm-script; PR-valideringa brukar `navikt/crm-workflows-base`. Vurder Code Analyzer gjennom eksisterande Nav-workflow før ny lokal dependency eller CI blir introdusert.
- Read-only review fann at fleire workflows brukar mutable `@master`-referansar. Dette er eit Trusted-/supply-chain-funn, men pinning til immutable commit-SHA krev eksplisitt godkjenning fordi det endrar CI/auth-konfigurasjon.
- Read-only review fann at `force-app/main/default/AGENTS.md` har eldre eller motstridande døme i prosjektstruktur og selector-naming. Dette bør ryddast i ei separat dokumentasjonsskive før naming-opprydding i Apex.
- Spec-axis i code review er avgrensa så lenge issue tracker og lagringsstad for specs/tickets ikkje er valt.
- Upstream-kjelde for dei tilpassa engineering-skillsa: https://github.com/mattpocock/skills. Repoet held ved like Salesforce-adapterar lokalt i staden for å vere avhengig av upstream-filer eller ekstern collection.

## Vedtak

Vi kopierer ikkje inn heile Matt Pocock-biblioteket. `tdd-salesforce` og
`code-review-two-axis` er repo-spesifikke tilpassingar basert på prinsippa i
originalane. Det reduserer vedlikehald, unngår TypeScript/Vitest-antakingar i
Apex/LWC, og gjer Salesforce-org-avhengige testgrenser eksplisitte.

Nav sine krav har prioritet over generelle agentpraksisar. Ved konflikt skal
teamet stoppe og avklare kva som er gjeldande Nav-policy før reglane blir endra.

## Kjelder

- Nav Copilot: https://github.com/navikt/copilot
- Nav agent-readiness: https://mcp-onboarding.nav.no/
- Matt Pocock sine skills: https://github.com/mattpocock/skills
- AI Hero skills: https://www.aihero.dev/skills
- TDD-prinsippet: https://github.com/mattpocock/skills/blob/main/skills/engineering/tdd/SKILL.md
- To-aksa code review: https://github.com/mattpocock/skills/blob/main/skills/engineering/code-review/SKILL.md
- Bevisst AI-bruk frå Nav: https://github.com/navikt/copilot/blob/main/instructions/deliberate-ai-use.instructions.md
- Nav Platforce naming conventions: https://navikt.github.io/platforce-doc/reference/naming-conventions/
- Nav Salesforce Code Analyzer: https://navikt.github.io/platforce-doc/reference/linting/salesforce-code-analyzer/
- Salesforce Architecture Center: https://architect.salesforce.com/
- Salesforce Well-Architected Framework: https://architect.salesforce.com/docs/architect/well-architected/guide/overview
- Salesforce ApexDoc: https://developer.salesforce.com/docs/atlas.en-us.apexcode.meta/apexcode/apex_doc_intro.htm
