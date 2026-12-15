# Runbook: utrulling av kontaktmodellen (første versjon etter 0.318.0)

**Historisk leveranseplan:** Dette er ikkje bevis på at stega er utførte eller ei
oppdatert rettleiing for seinare utrullingar. Samanlikn særleg stega for
Experience-sidene med [gjeldande nettstaddokumentasjon](../surfaces/aaregisteret-nettstad.md)
og lag ein godkjend runbook for den aktuelle leveransen.

Denne planen skildrar den opphavlege ni-flaggversjonen. Etterfølgjande arbeid la
til felles masterport og `ApplicationBasis`, slik at kjeldekoden no har elleve
kontaktmodellflagg. Bruk den
[gjeldande utrullingsrunbooken](../architecture/kontaktmodell/utrulling.md)
for flaggprofilane og samspel med P360; innhaldet nedanfor skal lesast som
historisk leveranseplan.

Denne runbooken gjeld leveransen frå `v0.318.0` til `main` med
[#1238](https://github.com/navikt/crm-arbeidsforhold/pull/1238) og
[#1310](https://github.com/navikt/crm-arbeidsforhold/pull/1310). Kontaktmodellen, inngangsportalen og
Arbeidsforhold Admin blir leverte med alle brytarar av. Fasar og brytarprofilar står i [utrulling](../architecture/kontaktmodell/utrulling.md),
og risikoane R1–R16 i [produksjonsisolering](../architecture/kontaktmodell/produksjonsisolering.md).

Agenten utfører berre stega i scratch-orgen. Steg i SIT2 krev eksplisitt godkjenning av mål og handling.
Steg i produksjon blir utførte av eit menneske med godkjenning frå Team Platforce.

## Kva pakka tek med

- Apex, LWC, objekt og felt for kontaktmodellen, Arbeidsforhold Admin og utkastbindinga
  (`AAREG_MessageUploadBatch__c`).
- Appen `AAREG_Contact_Model`, faner, flexipages, layoutar, rapport- og dashboardmapper.
- Løyvesetta `AAREG_ContactModel_Admin`, `AAREG_ContactModel_Pilot` og `AAREG_Admin_Access_Overview`, og
  endringar i `AAREG_Admin_Viewer`, `AAREG_Arbeidsforhold_Saksbehandling` og `AAREG_CommunityPermission`.
- Custom Metadata, mellom anna dei ni `Feature_Flag__mdt`-postane for kontaktmodellen (alle av).
- Endra flytar: `AAREG_Decision_Completed`, `AAREG_createContactSendConfirmation` og
  `AAREG_populateApplicationFieldAfterSubmit`.

Ingen metadata blir sletta eller omdøypt, så det trengst ingen opprydding etter
[metadata-runbooken](salesforce-metadata-cleanup-runbook.md).

## Kva pakka ikkje tek med

| Endring                                                                                  | Korleis                                                                            | Kven                |
| ---------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------- | ------------------- |
| Experience-sidene i `force-app/unpackagable-with-auto-deploy/experiences/Aa_registeret1` | Patch og publisering, sjå [Experience-sidene](#experience-sidene).                 | Menneske, per org   |
| Tildeling av `AAREG_ContactModel_Pilot` og `AAREG_ContactModel_Admin`                    | Først i fasen som krev det. Ikkje ved installasjon.                                | Forvaltning         |
| Verdiar i `Feature_Flag__mdt`                                                            | Postane ligg i pakka. Ei oppgradering skriv over verdiar sette i Setup (R1).       | Leveranse via pakka |
| Contacts to Multiple Accounts (`enableRelateContactToMultipleAccounts`)                  | Org-innstilling som må vere på (R11).                                              | Menneske, per org   |
| Grensa for feltsporing på objekta                                                        | Kontroller at nye sporingsfelt ikkje sprengjer grensa.                             | Menneske, per org   |
| GitHub-oppsett for gjenbrukbar scratch-org (secrets og vars)                             | Gjeld berre CI. Sjå [gjenbrukbar scratch-org](reusable-scratch-org-validation.md). | Repoeigar           |

## Status i SIT2 før installasjon

Kontrollert med berre lesing før merge:

- Orgen er stadfesta som sandkasse: `Organization.IsSandbox = true` og domenet er `*.sandbox.my.salesforce.com`.
  Org-ID-en vart kontrollert før vidare spørjingar, men er ikkje lagra her.
- Tildelingar av løyvesett: `AAREG_CommunityPermission` 28, `AAREG_Arbeidsforhold_Saksbehandling` 7 og
  `AAREG_Admin_Viewer` 1. Ingen `AAREG_ContactModel_*`-løyvesett finst, så dei har ingen tildelingar.
- `crm-arbeidsforhold` 0.318.0.1 er installert. Brytaren `P360_Archive_Processing` er av.
- Ingen `AAREG_ContactModel_*`-brytarar og ingen av dei tre nye løyvesetta finst enno. Dei kjem med pakka.
- Contacts to Multiple Accounts er på (R11 er oppfylt).
- Dei fleste avhengigheitene har lik eller høgare versjon enn i `sfdx-project.json`. Unnatak:
  `platform-data-model`, `custom-metadata-dao` og `custom-permission-helper` viser 0.1.33 (krav 0.1.49),
  og `feature-toggle` viser 0.1.48 (krav 0.1.50). Dette var òg tilstanden då 0.318 vart installert. Avklar med
  Team Platforce om versjonane er reelle avvik før produksjon.
- `Aa_registret1` i SIT2 er sett opp annleis enn repoet: `c:decoratorHeader` og `c:decoratorFooter` i staden for
  `c:globalCommunityHeader` og `c:globalCommunityFooter`, eigne ID-ar og andre rutenamn. Visningane frå `main`
  kan derfor ikkje deployast direkte. Bruk patchskriptet.

## Rekkjefølgje

### 1. Merge og pakkebygg

1. Merge [#1312](https://github.com/navikt/crm-arbeidsforhold/pull/1312) først. Utan han feilar
   `[PUSH] Create Package` på `AAREG_AdminMonitorControllerTest`.
2. Merge [#1310](https://github.com/navikt/crm-arbeidsforhold/pull/1310).
3. Kontroller at `[PUSH] Create Package` er grøn. Han byggjer betaversjonen, installerer han i SIT og lagar
   ein GitHub-release. Noter versjonsnummeret.

### 2. SIT2

1. Køyr kontrollen som berre les på nytt. Forvent ny versjon, ni `AAREG_ContactModel_*`-brytarar som er av,
   og dei tre nye løyvesetta utan tildelingar.
2. Regresjonstest som ekstern brukar med brytarane av: ny søknad, innsending og stadfesting, kontaktskjema,
   meldingar med vedlegg, «Mine søknader», «Mine avtaler» og «Mine meldingar».
3. Saksbehandlarar: opne søknad og avtale, gjer vedtak, og kontroller at P360-arkiveringa oppfører seg som før.
4. Dashbordet `Aa-registeret Kontaktmodell` køyrer som fast brukar (`SpecifiedUser`). Kontroller kven som er
   køyrebrukar etter installasjonen, og at mappa `Aa-registeret Kontaktmodell` berre er delt med admin- og
   saksbehandlargruppene som skal sjå samla tal.
5. Patch og publiser Experience-sidene etter [stega under](#experience-sidene), med godkjenning.

### 3. Produksjon (menneske, godkjenning frå Team Platforce)

Før installasjon:

- [ ] Les verdien av `P360_Archive_Processing` og dei andre brytarane i `Feature_Flag__mdt` (R2). Verdiar som er
      endra i Setup, blir skrivne over av pakka.
- [ ] Kontroller at Contacts to Multiple Accounts er på (R11).
- [ ] Samanlikn installerte versjonar av avhengigheitene med `sfdx-project.json`.
- [ ] Hent backup av `Aa_registeret1` og sjekk upubliserte utkast i Experience Builder.

Installasjon og etterkontroll:

- [ ] Promoter versjonen med `package-promotion.yml` og installer.
- [ ] Set tilbake brytarverdiar som vart skrivne over, dersom nokon var endra.
- [ ] Røyktest i fase 1 «Mørk»: same flyt som i SIT2. Ingen nye faner eller sider skal vere synlege for
      brukarar utan dei nye løyvesetta.
- [ ] Kontroller køyrebrukaren for dashbordet `Aa-registeret Kontaktmodell` og at mappa berre er delt med
      grupper som skal sjå samla tal for kontaktmodellen.
- [ ] Ikkje tildel `AAREG_ContactModel_Pilot` eller `AAREG_ContactModel_Admin` før fasen krev det.
- [ ] Patch og publiser Experience-sidene i eit avtalt vindauge.

## Experience-sidene

Stega utvidar [R14](../architecture/kontaktmodell/produksjonsisolering.md#r14-experience-sidene-steg-for-steg).
Installer pakka først. Sidene viser til komponentar som kjem med pakka.

1. Hent backup til ei eiga mappe og lagre ho i saka:

    ```bash
    sf project retrieve start --metadata ExperienceBundle:Aa_registeret1 \
      --target-metadata-dir backup-<org> --unzip --target-org <org>
    ```

2. Lag ein patcha kopi. Skriptet rører ikkje backupen, behald header og footer frå orgen, og stoppar viss ei
   ny rute kolliderer med ein eksisterande URL:

    ```bash
    node scripts/experience-patch.cjs \
      --target backup-<org>/unpackaged/experiences/Aa_registeret1 --out patch-<org>
    ```

    Endringane:
    - `home`: `c:aareg_home` blir bytt ut med `c:aaregEntryPortal`, som viser den gamle forsida når portalen er av.
    - `c:aaregPortalNav` blir sett inn før første innhaldskomponent i `mineSøknader`, `mineAvtaler`,
      `mineMeldinger`, `nyMelding`, `nySøknadAaRegistret`, `applicationDetailFlex`, `agreementDetailFlex` og
      `threadDetailFlex`. Komponenten er skjult når portalen er av.
    - Fire nye ruter: `/arbeidsgiver`, `/min-profil`, `/privatperson` og `/samarbeidspartner`.

3. Kontroller diffen mellom backup og patch (`git diff --no-index`) før deploy.
4. Deploy kopien i metadataformat. Legg `package.xml` frå backupen i mappa ved behov:

    ```bash
    sf project deploy start --metadata-dir <mappe med patch-<org> og package.xml> --target-org <org> --wait 30
    ```

5. Publiser i eit avtalt vindauge: `sf community publish --name "Aa-registeret" --target-org <org>`.
6. Røyktest som ekstern brukar. Sidene skal sjå ut som før. Dei nye rutene skal ikkje vise noko nytt så lenge
   brytarane er av.
7. Tilbakerulling: deploy den urørde backupen og publiser på nytt. Pakka treng ikkje rullast tilbake.

## Tilbakerulling

- Pakka: alle nye funksjonar er bak brytarar som er av. Feil i eksisterande flyt blir retta med ny
  pakkeversjon. Det finst ingen datamigrering å rulle tilbake.
- Experience-sidene: backupen frå steg 1.
- Brytarar: sjå [utrulling](../architecture/kontaktmodell/utrulling.md).

## Opne følgjesaker

- [#1305](https://github.com/navikt/crm-arbeidsforhold/issues/1305): krav før utkastbindinga blir aktivert,
  mellom anna punkta frå Copilot-reviewen av #1310.
- [#1302](https://github.com/navikt/crm-arbeidsforhold/issues/1302) og
  [#1304](https://github.com/navikt/crm-arbeidsforhold/issues/1304).
- Avgjerd om R1: korleis brytarverdiar blir haldne ved like over pakkeoppgraderingar.
