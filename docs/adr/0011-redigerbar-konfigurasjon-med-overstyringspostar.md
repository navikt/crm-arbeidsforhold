---
adr: 0011
tittel: Redigerbar konfigurasjon i Arbeidsforhold Admin med overstyringspostar, ikkje Metadata API frå Apex
status: Foreslått
dato: 2026-12-08
---

# ADR-0011: Redigerbar konfigurasjon i Arbeidsforhold Admin med overstyringspostar, ikkje Metadata API frå Apex

**Status:** Foreslått
**Dato:** 2026-12-08
**Issue:** [AK0 Spike](https://github.com/navikt/crm-arbeidsforhold/issues/1346). Påverkar [AK5](https://github.com/navikt/crm-arbeidsforhold/issues/1351) og [AK6](https://github.com/navikt/crm-arbeidsforhold/issues/1352).
**Spesifikasjon:** [aareg-admin-editable-configuration](https://github.com/navikt/crm-arbeidsforhold/blob/main/.github/specs/aareg-admin-editable-configuration.md)

## Kontekst

Arbeidsforhold Admin skal la superbrukarar og administratorar endre brevtekstar (`AAREG_Letter_Element__mdt`), kodetabellar (`P360_Code_Table_Value__mdt`), terskelverdiar (`AAREG_Admin_Setting__mdt`) og feature-flagg (`Feature_Flag__mdt`) frå appen. Desse er i dag Custom Metadata (CMDT). CMDT-postar kan ikkje endrast med DML. Den einaste måten å endre dei frå Apex på er `Metadata.Operations.enqueueDeployment`.

Spesifikasjonen krev at vi veit kva org-innstilling og kva brukarløyve dette krev, og om ei pakkeoppgradering overskriv endringa. `Customize Application` til superbrukarar er ikkje akseptabelt.

Spiken vart køyrd i scratch-orgen `crm-arbeidsforhold` 2026-12-08 med Salesforce CLI 2.158.7 og API 68.0. Org-ID, brukarnamn, brukar-ID-ar og deploy-ID-ar er fjerna frå evidensen under.

### Oppsett i spiken

Alt mellombels oppsett vart lagt utanfor `force-app/`, deploya med `sf project deploy start -d`, og sletta etterpå. Ingenting av det er committa.

- Ein testpost `AAREG_Letter_Element.AK0_Spike` med `Is_Active__c = false` og ein brevtype som ikkje finst. Posten kunne derfor ikkje påverke brev.
- Klassen `AK0_SpikeDeployer` byggjer ein `Metadata.CustomMetadata` og kallar `Metadata.Operations.enqueueDeployment`. Klassen `AK0_SpikeCallback` implementerer `Metadata.DeployCallback` og skriv resultatet til `Application_Log__c`.
- For å køyre koden som ein bestemt brukar utan å logge inn som brukaren, vart ein plattformhending (`AK0_Spike__e`) med Apex-trigger og `PlatformEventSubscriberConfig` brukt. Trigger-en køyrer då som brukaren i konfigurasjonen. Utan konfigurasjon køyrer han som `Automated Process`.

### Evidens frå scratch

Org-innstillinga **Deploy Metadata from Non-Certified Package Versions via Apex** (`ApexSettings.enableNonCertifiedApexMdCrud`) var `false` i heile spiken. Ho vart henta med `sf project retrieve start -m "Settings:Apex"`.

| #   | Køyrande brukar                                                                      | Resultat                                                                                                                 |
| --- | ------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------ |
| 1   | Systemadministrator (anonym Apex)                                                    | `Succeeded`. Callback kom om lag 1 sekund etter kallet.                                                                  |
| 2   | `Standard Platform User`-lisens utan ekstra løyve                                    | `System.NoAccessException: Not allowed to install or modify metadata via Apex`                                           |
| 3   | Same brukar med PSG-en `AAREG_Admin_Super_User`                                      | Same `NoAccessException`. PSG-en har verken `Customize Application`, `Modify Metadata` eller `Modify All Data`.          |
| 4   | Same brukar, forsøk på å tildele løyvesett med `ModifyMetadata`                      | Avvist: `The user license doesn't allow the permission: ModifyMetadata`                                                  |
| 5   | `Salesforce Integration`-lisens, forsøk på å tildele same løyvesett                  | Avvist: `The user license doesn't allow the permission: ViewSetup`                                                       |
| 6   | `Standard User` med `Salesforce`-lisens og support-løyvesett, utan ekstra løyve      | `NoAccessException`                                                                                                      |
| 7   | Same brukar med eit løyvesett med berre `ModifyMetadata`, `ViewSetup` og `ViewRoles` | `Succeeded`. Brukaren hadde ikkje `Customize Application` eller `Modify All Data`.                                       |
| 8   | Same brukar etter at løyvesettet vart fjerna                                         | `NoAccessException`                                                                                                      |
| 9   | `Automated Process` (plattformhendingstrigger utan `PlatformEventSubscriberConfig`)  | `Succeeded`. `DeployRequest.CreatedBy` og Setup Audit Trail viser «Automated Process».                                   |
| 10  | Systemadministrator, ugyldig picklist-verdi i `Action__c`                            | Callback med `status=Failed`, `numberComponentErrors=1` og `bad value for restricted picklist field`. Posten var uendra. |

Andre observasjonar:

- **Krav ved tildeling:** `ModifyMetadata` krev `ViewSetup` og `ViewRoles`. Deploy av løyvesettet feila først med `Permission ModifyMetadata depends on permission(s): ViewRoles, ViewSetup`.
- **Mixed DML:** `enqueueDeployment` tel som DML på eit setup-objekt (`DeployRequest`). Ein vanleg DML i same transaksjon feila med `MIXED_DML_OPERATION ... Application_Log__c, original object: DeployRequest`. Endringsposten må derfor skrivast i ein annan transaksjon, til dømes i callback eller i ein Queueable.
- **Delvis oppdatering:** ein deploy som berre sende `Text__c` endra berre `Text__c`. `Sort_Order__c` og dei andre felta beheldt verdiane sine. Det same galdt ein kjeldedeploy med `sf project deploy start` der eitt felt mangla i fila.
- **Callback:** `handleResult` køyrer som same brukar som kalla `enqueueDeployment`. `Metadata.DeployResult` gir `status`, `success`, `numberComponentsDeployed`, `numberComponentErrors`, `id` (DeployRequest) og `details.componentFailures` med feltnamn og feiltekst. `DeployCallbackContext.getCallbackJobId()` gir ID-en til callback-jobben. Resultatet kan òg lesast med `SELECT Status FROM DeployRequest` i Tooling API.
- **Revisjon:** Setup Audit Trail logga kvar endring som `setupEntityObjectFieldUpdated` med gammal og ny verdi, til dømes «AK0 Spike: Text has changed from … to …», og med køyrande brukar som aktør.
- **Overskriving ved kjeldedeploy:** etter ei Apex-endring sette ein vanleg kjeldedeploy av same post verdien tilbake til den som låg i fila.
- **Opprydding:** verdien vart sett tilbake til originalen frå Apex. Etter det vart testposten, klassane, trigger-en, hendinga, løyvesettet og loggpostane sletta. Dei to mellombelse testbrukarane vart deaktiverte, sidan brukarar ikkje kan slettast. Persona-brukaren som fekk løyvesettet mellombels, har same løyvesett som før spiken.

### Pakkeoppgradering

Dette punktet kunne ikkje testast i scratch utan å lage ein pakkeversjon. Det er utanfor det agentar har lov til. Konklusjonen byggjer derfor på dokumentasjon og på repoet:

- **Feltforvaltning:** Salesforce skriv at «Subscriber-controlled» felt ikkje blir overskrivne av oppgraderingar av managed packages, «however, second-generation unlocked packages do overwrite the value» ([Custom Metadata Type Fields](https://help.salesforce.com/s/articleView?id=sf.custommetadatatypes_fields.htm&type=5)). Alle elleve felta på `AAREG_Letter_Element__mdt` er `DeveloperControlled`. I ei unlocked package gir verken `DeveloperControlled` eller `SubscriberControlled` vern mot overskriving.
- **`protected`:** «Protected custom metadata types behave like public custom metadata types when they're outside of a managed package» ([Access Rules When Packaging Custom Metadata Types and Records](https://help.salesforce.com/s/articleView?id=platform.custommetadatatypes_package_access.htm&type=5)). `crm-arbeidsforhold` har ikkje namnerom, så `protected` gir verken vern eller hindring. Typen er dessutan `Public` i repoet.
- **Oppgradering:** ein komponent i ny pakkeversjon med same API-namn som ein komponent i orgen blir overskriven ([Upgrade a Version of an Unlocked Package](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_dev_unlocked_pkg_install_pkg_upgrade.htm)).
- **Postar i pakka i dag:** `Feature_Flag` (13), `P360_Code_Table_Value` (18) og `AAREG_Admin_Setting` (1). Ei endring av desse frå appen blir overskriven ved neste installasjon av `crm-arbeidsforhold`. `AAREG_Letter_Element__mdt` har ingen postar i pakka. Nye postar oppretta i produksjon blir derfor ståande, men berre til ein utviklar legg ein post med same namn i pakka.
- **`Feature_Flag__mdt`:** typen er eigd av pakka `feature-toggle`, og postane ligg i `crm-arbeidsforhold`.

## Avgjerd

1. **Vi vel reserveløysinga.** Redigerbar konfigurasjon blir lagra som overstyringspostar i eit eige custom object, `AAREG_Config_Override__c`. Metadata API frå Apex blir ikkje brukt til å endre konfigurasjon frå Arbeidsforhold Admin.
2. Rekkjefølgja for å lese ein verdi blir: **godkjend overstyringspost → CMDT-post → standardverdi i Apex**. Brevmotoren les allereie standardverdiar i Apex med CMDT-overstyring, så reserveløysinga legg til eitt lag øvst.
3. Ein overstyringspost har nøkkel (type, postnamn og felt), verdi, status og versjon. Berre postar med godkjend status blir lesne. Endringar går gjennom `AAREG_Config_Change__c` slik spesifikasjonen skildrar, med firauge-prinsipp for brev.
4. CMDT og Apex er framleis kjelde for standardoppsettet. Dei blir endra berre med kode, pull request og pakkeversjon.
5. Tilgang blir styrt med custom permissions, objekt- og felttilgang (CRUD og FLS) og sharing på overstyrings- og endringsobjekta. Ingen superbrukar får `Customize Application`, `Modify Metadata` eller `Modify All Data`.

Hovudgrunnen er at Metadata API frå Apex berre fungerer på to måtar, og ingen av dei er akseptable:

- **Som brukaren sjølv:** brukaren må ha `Modify Metadata Through Metadata API Functions` (sjå rad 7). Det løyvet gir rett til å deploye vilkårleg metadata, også Apex, via Metadata API ([Metadata API Edit Access](https://developer.salesforce.com/docs/atlas.en-us.api_meta.meta/api_meta/meta_metadata_perm.htm)). Risikoen er derfor på line med `Customize Application`. I tillegg avviser lisensane `Salesforce Platform` og `Salesforce Integration` løyvet (rad 4 og 5).
- **Som `Automated Process`:** deployen fungerer utan løyve til brukaren (rad 9). Men all kode som kan publisere hendinga, kan då endre metadata i produksjon. Endringa skjer utanfor pakke- og godkjenningsløpet til Team Platforce, og blir overskriven ved neste pakkeoppgradering for postar som ligg i pakka.

## Alternativ vurderte

### A. Metadata API frå Apex med superbrukaren som køyrande brukar

- **Trusted:** ikkje akseptabelt. Krev `Modify Metadata` med `ViewSetup` og `ViewRoles`, som gir same opning for privilegieeskalering som `Customize Application`.
- **Easy:** dei same verktøya som ved utvikling, og Setup Audit Trail logga endringa automatisk.
- **Adaptable:** endringar av postar som ligg i pakka, blir overskrivne ved oppgradering. Fungerer berre med `Salesforce`-lisens.

### B. Metadata API frå Apex køyrd som `Automated Process` eller ein teknisk brukar

- **Trusted:** ingen ekstra løyve til superbrukarar, men deployen skjer med ein identitet som ikkje er den som tok avgjerda. Revisjon må leggjast i eigne postar. At `Automated Process` får deploye metadata, er observert åtferd, ikkje dokumentert kontrakt. Ein teknisk brukar treng `Salesforce`-lisens og `Modify Metadata`.
- **Easy:** asynkront med callback. Mixed DML krev ein ekstra transaksjon. Spiken testa ikkje om Apex-testar kan køyre deployen; callback-en kan uansett testast for seg.
- **Adaptable:** same overskrivingsproblem som A. Metadata i produksjon avvik frå Git, og det bryt med at metadata går gjennom pakkeversjon og Team Platforce.

### C. Overstyringspostar i custom object (valt)

- **Trusted:** vanleg data med custom permissions, CRUD, FLS, sharing og feltsporing. Ingen setup-løyve til superbrukarar. Ingen org-innstilling krevst.
- **Easy:** synkron lagring og vanleg DML i same transaksjon som endringsposten. Kan testast fullt ut i Apex-testar.
- **Adaptable:** blir ikkje overskriven av pakkeoppgradering. Kan rullast tilbake ved å deaktivere overstyringa.
- **Kostnad:** eitt lag til i oppslaget. Overstyringar er data og følgjer ikkje med frå SIT2 til produksjon. Dei må leggjast inn i kvart miljø eller flyttast med eit eksplisitt eksportsteg.

## Konsekvensar

- **AK5 (brev):**
    - Brevmotoren må lese godkjende `AAREG_Config_Override__c`-postar øvst, med cache per transaksjon.
    - Forhandsvisinga skal vise om verdien kjem frå overstyring, CMDT eller Apex.
    - Godkjenning skriv overstyringsposten synkront i same transaksjon som `AAREG_Config_Change__c`. «Deployresultatet» i spesifikasjonen blir derfor resultatet av lagringa, ikkje av ein deploy.
    - Tilbakerulling er ein ny endringsførespurnad som deaktiverer eller erstattar overstyringa.
- **AK6 (innstillingar):**
    - `P360_Integration_Setting__c` er ein custom setting og kan endrast med vanleg DML. Han treng ikkje overstyringslaget.
    - `AAREG_Admin_Setting__mdt` og `P360_Code_Table_Value__mdt` blir redigerte med overstyringspostar, sidan postane ligg i pakka og elles ville blitt overskrivne.
    - `Feature_Flag__mdt` blir lesen av `FeatureToggleBase` i pakka `feature-toggle`, som vi ikkje skal endre. Ei overstyring av flagg må derfor lesast i våre eigne gate-klassar, til dømes `AAREG_AdminJourneyGate`, før `FeatureToggleBase`. Om dette er ønskt, må avgjerast i AK6.
- **Datamodell:** to nye objekt i hovudpakka (`AAREG_Config_Override__c` og `AAREG_Config_Change__c`), med løyve i `AAREG_Admin_*`-løyvesetta. Ingen org-innstilling og ingen setup-løyve.
- **Team Platforce:** reserveløysinga krev ikkje meir enn vanleg godkjenning av pakkeversjonen. Ingen spesialløyve eller org-innstilling i produksjon.
- **Drift:** ein overstyring kan skjule ein ny standardverdi frå ein pakkeversjon. Admin-appen må vise aktive overstyringar og når dei sist vart endra.

## Oppfølging

- AK5 og AK6 blir planlagde med overstyringspostar etter denne ADR-en.
- Dersom Metadata API frå Apex blir aktuelt seinare, må Team Platforce godkjenne:
    - at metadata i produksjon blir endra frå appen, utanfor pakkeløpet;
    - kva identitet som deployar (`Automated Process` eller ein teknisk brukar med `Modify Metadata` og `Salesforce`-lisens);
    - at pakkeoppgraderingar kan overskrive endringane.
- Det er ikkje verifisert om kode som er installert i ei unlocked package utan namnerom, krev innstillinga «Deploy Metadata from Non-Certified Package Versions via Apex». I scratch var koden deploya som kjelde. Dette må testast i SIT2, der pakka er installert, og krev eksplisitt godkjenning av mål og handling.
- Om pakkeoppgradering overskriv ei endring, er dokumentert, ikkje testa. Ein test krev ein pakkeversjon og ei installasjonsorg. Det krev menneskeleg godkjenning.
