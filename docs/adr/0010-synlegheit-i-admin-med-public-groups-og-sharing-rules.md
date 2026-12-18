---
adr: 0010
tittel: Synlegheit i Arbeidsforhold Admin med public groups og sharing rules, utan rollehierarki
status: Vedteken
dato: 2026-12-03
---

# ADR-0010: Synlegheit i Arbeidsforhold Admin med public groups og sharing rules, utan rollehierarki

**Status:** Vedteken
**Dato:** 2026-12-03
**Issue:** [#1347](https://github.com/navikt/crm-arbeidsforhold/issues/1347), epic [#1359](https://github.com/navikt/crm-arbeidsforhold/issues/1359)
**Spesifikasjon:** [aareg-admin-access-model](https://github.com/navikt/crm-arbeidsforhold/blob/main/.github/specs/aareg-admin-access-model.md)

## Kontekst

Arbeidsforhold Admin skal få fem løyvesettgrupper (PSG): Brukarstøtte, Superbrukar, Admin, Full admin og Team Platforce. Ingen av dei skal ha `View All`, `Modify All`, `View All Data` eller `Modify All Data`.

`Application__c`, `Agreement__c` og `Inquiry__c` har `Private` OWD. `Application_Decision__c` er `ControlledByParent`. På avgjerdstidspunktet hadde repoet ingen sharing rules eller public groups for denne løysinga. Utan `View All` ser ein admin-brukar derfor berre postar han eig eller har fått delt på anna vis.

Vi vurderte to alternativ:

1. Sharing rules til public groups.
2. Lesetenester i Apex som køyrer `without sharing` etter sjekk av custom permission.

## Avgjerd

1. Synlegheit blir gitt med **public groups og sharing rules**. Lesetenester i system mode blir ikkje brukte for å omgå sharing.
2. **Rollehierarkiet blir ikkje brukt:**
    - alle nye grupper har `doesIncludeBosses=false`;
    - ingen ny sharing rule deler til `role`, `roleAndSubordinates` eller `roleAndSubordinatesInternal`;
    - tilgang blir ikkje utleidd frå rolla til brukaren.
3. Gruppene er metadata i hovudpakka:

    | Gruppe             | Medlemmer                                   | Tilgang                                                                          |
    | ------------------ | ------------------------------------------- | -------------------------------------------------------------------------------- |
    | `AAREG_Admin_Read` | Alle fem PSG-ane                            | Read på `Application__c`, `Agreement__c` og `Inquiry__c`                         |
    | `AAREG_Admin_Edit` | Superbrukar, Admin, Full admin og Platforce | Read/Write på `Application__c` (byte saksbehandlar) og `Agreement__c` (revisjon) |

4. Reglane er **kriteriebaserte** og skal dekkje alle postar på objektet. Kva felt og kriterium som dekkjer 100 %, blir verifisert i scratch ved å samanlikne talet på postar ein testbrukar i gruppa ser, med det totale talet i system mode.
5. Gruppemedlemskap (`GroupMember`) er data, ikkje metadata. Medlemskapet følgjer PSG-tildelinga:
    - tenesta i [#1348](https://github.com/navikt/crm-arbeidsforhold/issues/1348) oppdaterer PSG og gruppe saman;
    - ein avstemmingskontroll i Arbeidsforhold Admin viser avvik mellom PSG-tildeling og gruppemedlemskap, til dømes etter manuell tildeling i Setup;
    - Full admin kan rette avvik frå appen.
6. Ein CI-test feilar dersom ei `AAREG_*`-gruppe har `doesIncludeBosses=true` eller ein sharing rule i hovudpakka deler til ei rolle.

## Konsekvensar

- **Positivt:**
    - Synlegheit blir styrt av plattforma.
    - Apex med `with sharing`, rapportar, listevisingar og postsider gir same svar.
    - Tilgang kan sporast til gruppemedlemskap.
- **Kostnad:**
    - Sharing-rekalkulering ved deploy av nye reglar.
    - I produksjon skal deploy skje utanfor arbeidstid, etter godkjenning frå Team Platforce.
- **Drift:**
    - Brukarar som får PSG manuelt i Setup, må også leggjast i gruppa.
    - Avstemmingskontrollen fangar opp avvik.
- **Rollehierarkiet:**
    - Eksisterande tilgang via «Grant Access Using Hierarchies» på dei tilpassa objekta blir ikkje endra av denne ADR-en.
    - Om innstillinga skal slåast av, er ei eiga avgjerd som krev konsekvensanalyse for saksbehandlarar.
- **Skjerming:**
    - Reglane gjeld berre Aa-registeret-objekta over.
    - Synlegheit for Account, Contact og personpostar er framleis styrt av `crm-platform-access-control`.
    - Før reglane blir deploya, må det stadfestast i [#1234](https://github.com/navikt/crm-arbeidsforhold/issues/1234) at søknader, avtalar og henvendingar ikkje eksponerer skjerma personopplysningar for gruppene.
- **Mixed DML:** `PermissionSetAssignment` og `GroupMember` er begge setup-objekt og kan endrast i same transaksjon. Revisjonsposten (eit vanleg objekt) blir skriven asynkront.

## Alternativ som ikkje vart valde

- **`View All` eller `Modify All` i løyvesetta:** i strid med kravet.
- **Rollehierarki:** organisasjonen bruker ikkje rollar til dette, og hierarkiet gir tilgang som er vanskeleg å revidere.
- **Lesetenester i system mode:** visinga ville vore avgjord av kode i staden for sharing, og standard listevisingar og rapportar ville ikkje vist det same.

## Tillegg 2026-12-08: Sharing rules blir leverte utanfor den opplåste pakka

Salesforce støttar ikkje `SharingRules` (`SharingCriteriaRule` og `SharingOwnerRule`) i opplåste pakker (2GP). Pakkebygginga feila derfor med `These entities are not supported: [SharingCriteriaRule]`, sjå [#1370](https://github.com/navikt/crm-arbeidsforhold/issues/1370).

- Reglane ligg i `force-app/unpackagable-with-auto-deploy/sharingRules/`, éi fil per objekt (`Agreement__c`, `Application__c` og `Inquiry__c`). Flyttinga vart gjord i [#1371](https://github.com/navikt/crm-arbeidsforhold/pull/1371) utan endring i innhaldet i reglane.
- Pakkebyggaren slettar heile `unpackagable-with-auto-deploy` før pakka blir laga.
- Gruppene `AAREG_Admin_Read` og `AAREG_Admin_Edit` ligg framleis i hovudpakka (`force-app/internalAdmin/groups/`). Dei finst derfor i orgen før reglane blir deploya.
- `deployPackage.yml` i `navikt/crm-workflows-base` installerer først pakka og deployar deretter `unpackagable-with-auto-deploy` som kjeldekode. Dette gjeld både sandkasseinstallasjon (`package-install.yml`, `helper_deployment1.yml`) og produksjon (`helper_deploy_to_production.yml`, bak godkjenning i miljøet `production`).
- Jobben `validate-in-sit` i `[PUSH] Create Package` bruker òg `deployPackage.yml` med `unpackagable-with-auto-deploy`. Reglane blir derfor deploya til SIT automatisk etter at pakka er installert. Ein vellukka deploy viser at reglane er gyldige. Han viser ikkje at synlegheita er rett. Synlegheita i SIT2 må verifiserast av eit menneske, og det krev eksplisitt godkjenning av mål og handling.
- Punkt 6 over gjeld òg reglane i `unpackagable-with-auto-deploy`. Testen `scripts/tests/aareg-admin-access-model.test.cjs` søkjer gjennom heile `force-app`.
