# Utviklarhandbok

Dette er inngangen for utviklarar som er nye i `crm-arbeidsforhold`. Ho viser
rekkjefølgja du vanlegvis treng, og peikar til fasiten for kvar oppgåve. Ho
erstattar ikkje Salesforce-reglane i `AGENTS.md` eller detaljdokumentasjonen.

## Vel oppgåve

| Eg skal …                                       | Start her                                                                                                                                       |
| ----------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| Setje opp Mac, Linux eller Windows              | [Kom i gang](../kom-i-gang.md)                                                                                                                  |
| Installere og prøve sf-project                  | [sf-project steg for steg](../sf-project-kom-i-gang.md) og [kommandoreferansen](../../tools/salesforce-project-cli/docs/cli-reference.md)       |
| Setje opp ein scratch-org frå starten           | [Scratch-org: steg for steg](../scratch-org-steg-for-steg.md)                                                                                   |
| Forstå kva eg kan endre og kven som eig pakkane | [Repositorystruktur](../architecture/repositorystruktur.md) og [utviklingsstandardar](../utviklingsstandarder.md)                               |
| Finne kommandoen for ei lokal oppgåve           | [Kommandooversikta](../operations/kommandoar.md)                                                                                                |
| Finne ut kva testar eg skal køyre               | [Testing og E2E](testing-og-e2e.md)                                                                                                             |
| Endre Apex, LWC eller Salesforce-metadata       | [Filspesifikke instruksar](../utviklingsstandarder.md#finn-detaljreglene) og `force-app/main/default/AGENTS.md`                                 |
| Bruke Copilot, prompts eller skills             | [KI og agentar](ki-og-agentar.md) og [Copilot-handboka](copilot-handbok.md)                                                                     |
| Feilsøkje scratch-org-skript                    | [Scratch-org-guiden](../../bin/README.md), [kommandoreferansen](../../bin/COMMANDS.md) og [kompatibilitetsmatrisen](../../bin/COMPATIBILITY.md) |
| Køyre nettlesartestar for kontaktmodellen       | [Kontaktmodellens E2E-føresetnader](../architecture/kontaktmodell/testing/README.md)                                                            |
| Forstå PR-validering eller utrulling            | [Workflowoversikta](../operations/workflows.md)                                                                                                 |

## Vanleg arbeidsflyt

1. Finn eller opprett ei GitHub Issue med testbare akseptansekriterium. Bruk ei
   repo-eigd feature-spesifikasjon når Issue-teksten ikkje er nok.
2. Les `AGENTS.md`, `CONTEXT.md` og instruksane som gjeld filene du skal endre.
   Kontroller `git status` og bevar alle eksisterande endringar.
3. Arbeid på ei eiga branch eller i ei eiga worktree. Ikkje start frå ei
   skitten arbeidskopi når ho inneheld anna arbeid.
4. Ved åtferdsendring: skriv ein fokusert test først og køyr han før og etter
   minste implementasjon. Skil mellom lokale Jest-/Node-testar og org-avhengig
   Apex-/metadata-verifisering.
5. Køyr `npm run verify:changed` for staged/unstaged/untracked endringar, eller
   `npm run verify:changed -- --base origin/main` når du vil ta med commits på
   branchen. Les resultatet: exitkode `2` tyder at org-, E2E-,
   dokumentasjonsmiljø- eller ukjent filvalidering står att.
6. Gjer to-aksa review: både repo-standard og den opphavlege spesifikasjonen.
   PR-en skal vise kva som faktisk blei køyrt og kva som er blokkert.
7. Etter merge: bruk `/post-merge <PR>` og fjern berre den konkrete, verifiserte
   worktreen. Sjå [trygg worktree-opprydding](../operations/kommandoar.md#git-worktrees).

## Før du køyrer noko mot Salesforce

Vanlege Node-, Jest- og dokumentasjonssjekkar treng ikkje Salesforce-org. Org-
kommandoar kan lese eller endre data, metadata, tilgangar eller konfigurasjon.
Følg alltid `AGENTS.md`: verifiser det eksplisitte målet, bruk godkjend
verts-terminal og skil scratch-org frå andre miljø. Agentar skal aldri aksessere
produksjon.

Scratch-org-oppsett kan opprette ein org og køyre fleire ettersteg. Erstatting
krev ei eiga, uttrykkeleg stadfesting. Les
[førsteoppsett og tryggleik](../../bin/README.md#tryggleik) og
[kommandoreferansen](../../bin/COMMANDS.md#vanlege-oppgåver) før du køyrer det.

## Hald dokumentasjonen ryddig

- Finn den eksisterande eigarsida før du lagar ei ny side.
- Oppdater dokumentasjonen i same PR som endrar ein dokumentert kontrakt eller
  arbeidsflyt.
- Legg nye publiserte sider inn i `mkdocs.yml`.
- Bruk [dokumentasjonskartet](../README.md) for produkt- og arkitekturinnhald,
  og [driftsdokumentasjonen](../operations/workflows.md) for operasjonelle
  arbeidsflytar.
- Ikkje publiser secrets, credentials, persondata eller ukontrollerte
  Actions-/Salesforce-loggar.
