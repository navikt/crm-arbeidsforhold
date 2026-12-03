---
adr: 0010
tittel: Synlegheit i Arbeidsforhold Admin med public groups og sharing rules, utan rollehierarki
status: Foreslått
dato: 2026-12-03
---

# ADR-0010: Synlegheit i Arbeidsforhold Admin med public groups og sharing rules, utan rollehierarki

**Status:** Foreslått
**Dato:** 2026-12-03
**Issue:** [#1347](https://github.com/navikt/crm-arbeidsforhold/issues/1347), epic [#1359](https://github.com/navikt/crm-arbeidsforhold/issues/1359)
**Spesifikasjon:** [aareg-admin-access-model](https://github.com/navikt/crm-arbeidsforhold/blob/main/.github/specs/aareg-admin-access-model.md)

## Kontekst

Arbeidsforhold Admin skal få fem løyvesettgrupper (PSG): Brukarstøtte, Superbrukar, Admin, Full admin og Team Platforce. Ingen av dei skal ha `View All`, `Modify All`, `View All Data` eller `Modify All Data`.

`Application__c`, `Agreement__c` og `Inquiry__c` har `Private` OWD. `Application_Decision__c` er `ControlledByParent`. Repoet har ingen sharing rules eller public groups. Utan `View All` ser ein admin-brukar derfor berre postar han eig eller har fått delt på anna vis.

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
