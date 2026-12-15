# P360 i scratch-org: brukarguide frå botnen av

> Historisk gjennomgang av `P360Test`. Utsegner om kva som manglar på
> `main`, inkludert innsendingskopling og transport, er utdaterte. Sjå
> [P360-oversikta](README.md) før bruk.

Denne guiden forklarer korleis vi testar P360-arkivering utan P360-server, korleis du får tilgang til å sjå dataa, kva som er ein del av pakka og kva som berre finst i scratch, og kvifor ting er laga slik dei er.

På `main` finst scratch-mottakaren og admin-testlaben utanfor pakka.
`verify`, `test`, `regression`, `smoke` og `inspect` testar mottakaren
direkte med syntetiske data; dei sender ikkje inn ein søknad eller aktiverer
P360-transport. Admin-testlaben har eigne kommandoar i punkt 7.5.

Ende-til-ende-modusen `e2e` finst òg i kjelda på `main`. Historisk
scratch-evidens frå `P360Test` er ikkje bevis for ei ny køyring av `main`
eller for kva som er installert i orga. Les åtvaringane i
[teststega](scratch-test-steg.md) før bruk.

Guiden skil mellom tre typar påstandar:

- **Kjelde:** står i koden eller metadataen i repoet.
- **Verifisert i scratch:** køyrt og kontrollert i `crm-arbeidsforhold` scratch-org, med dato.
- **Ope:** ikkje avgjort eller ikkje laga enno.

Meir teknisk bakgrunn finn du i [scratch-kontrakttest-og-interne-val.md](scratch-kontrakttest-og-interne-val.md).
Etter føresetnadene og tilgangen held du fram med
[teststega](scratch-test-steg.md). Sjå [oversikta](scratch-brukarguide.md)
for heile leseruta.

## 1. Kort fortalt

1. På `P360Test` ber innsending om ein **arkivjobb** dersom prosesseringsporten er open. Jobboppretting kan feile utan at innsendinga blir stoppa.
2. Ein **worker** (eit Apex-program som køyrer i bakgrunnen) tek jobben, byggjer ein førespurnad i P360-formatet (SIF) og sender han vidare.
3. Kjelda inneheld ein HTTP-klient for P360. Det dokumenterer ikkje at live-transport er aktivert eller verifisert.
4. I scratch kan vi sende syntetiske førespurnader til ein **liksom-P360** som heiter `P360_ScratchRpcClient`. Han sjekkar at førespurnaden ser rett ut og lagrar han som ein post i objektet `P360ScratchCapture__c`. Vi kallar posten ei **kvittering**.
5. Ei kontrollert kvittering viser kva testmottaket fekk i den konkrete
   køyringa. Ho viser ikkje at ein ekte P360-server har motteke noko, eller at
   alle scenario og alle søknadsfelt er dekte.
6. Mottakartestane blir styrte av `scripts/p360-scratch-contract.cjs`: `npm run p360:scratch -- <modus>` på macOS, Linux og Windows.

## 2. Ord du treng

| Ord                     | Enkel forklaring                                                                                                                          |
| ----------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| Scratch-org             | Ei mellombels Salesforce-org for utvikling. Målet her er `crm-arbeidsforhold`; bruk berre syntetiske testdata.                            |
| Pakke                   | `crm-arbeidsforhold` er ei «unlocked package» med kjelde under `force-app/`. Pakkekonfigurasjon og ignore-reglar avgjer kva som blir med. |
| Deploy                  | Å sende metadata (kode, felt, oppsett) frå maskina di til ei org.                                                                         |
| Permission set          | Ein «tilgangspakke» du kan gi til ein brukar. Han seier kva objekt, felt, faner og klassar brukaren får bruke.                            |
| FLS (feltnivåtryggleik) | Tilgang til eitt felt. Effektiv handheving avheng av brukartilgang og korleis koden les eller skriv feltet.                               |
| Sharing                 | Kva _postar_ (rader) du får sjå. Det er noko anna enn felttilgang.                                                                        |
| Custom setting          | Ein innstillingstabell i orga. Vi bruker han for å slå mock av og på og velje mottakar.                                                   |
| Custom metadata (CMDT)  | Konfigurasjon som blir deployert som metadata. Vi bruker han til P360-kodeverdiar og feature-flagg.                                       |
| Feature-flagg           | Ein av/på-brytar. `P360_Archive_Processing` må vere på for at arkivjobbar skal bli laga.                                                  |
| Mock / stub             | Ein falsk mottakar som alltid svarar «OK». Han lagrar ingenting.                                                                          |
| RPC-klient              | Den delen av koden som faktisk sender førespurnaden. Vi kan byte han ut via konfigurasjon.                                                |
| SIF                     | Formatet P360 bruker. Det er beskrive i SIF-API-dokumentet frå P360-teamet.                                                               |
| Kvittering              | Ein `P360ScratchCapture__c`-post som viser kva liksom-P360 tok imot.                                                                      |

## 3. Det store bildet på `P360Test`

```mermaid
flowchart TD
    A["Arbeidsgivar sender inn søknad"] --> B["AAREG_ApplicationController lagar søknad og vedlegg"]
    B --> C{"Feature-flagg P360_Archive_Processing på?"}
    C -->|"nei"| X["Ingen arkivjobb. Ingenting skjer."]
    C -->|"ja"| D["P360_Archive_Job__c med status Pending"]
    D --> E["Worker tek jobben og byggjer SIF-førespurnad"]
    E --> F{"Kva mottakar er valt i P360_Integration_Setting__c?"}
    F -->|"Use_Mock_Transport__c = true"| G["Stub: svarar OK, lagrar ingenting"]
    F -->|"Rpc_Client_Class__c = P360_ScratchRpcClient"| H["Liksom-P360 i scratch"]
    F -->|"standard HTTP-klient"| I["P360-server, dersom konfigurert"]
    H --> J["Kvittering i P360ScratchCapture__c"]
    G --> K["Jobb Succeeded, men utan bevis"]
    J --> L["Jobb Succeeded med bevis"]
```

Testen bruker produktkoden som er installert i det aktuelle scratch-orget,
men byter ut siste mottakarledd. Ei grøn køyring beviser berre dei konkrete
stega og det innhaldet som faktisk er kontrollerte i den køyringa.
På `main` testar `verify` mottakaren direkte og lagar ikkje ein arkivjobb.

## 4. Kvifor vi valde slik

### 4.1 Kvifor ikkje berre bruke mocken som fanst frå før?

Mocken (`Use_Mock_Transport__c = true`) svarar alltid «OK» og lagrar ingenting. Då blir jobben grøn sjølv om førespurnaden er tom eller feil.

Dette skjedde faktisk på `P360Test`: det første ende-til-ende-forsøket gav jobbstatus `Succeeded`, men null kvitteringar. Mocken hadde «vunne» over den konfigurerte mottakaren. Difor:

- slår skriptet mocken av medan testen køyrer og prøver å setje innstillinga tilbake etterpå
- krev skriptet at kvitteringane finst, ikkje berre at jobben er grøn.

### 4.2 Kvifor byte ut nettopp RPC-klienten?

På `P360Test` er RPC-klienten det siste steget før nettverket. Ende-til-ende-testen kan dermed følgje
innsending, jobb, worker og oppbygging av SIF-førespurnaden. Kontroller
evidensen for kva dokumentinnhald og vedlegg det enkelte scenarioet faktisk
dekkjer.

Adapterfabrikken bruker stub når `Use_Mock_Transport__c` er `true`.
Elles vel han klienten i `Rpc_Client_Class__c`, eller standard HTTP-klient
dersom feltet er tomt. Ein ugyldig klientklasse gir konfigurasjonsfeil.

### 4.3 Kvifor er ting konfigurerbare?

Dette er interne val som må avstemmast med P360-teamet. Felta i tabellen
finst i kjelda; orgspesifikke verdiar må kontrollerast separat.

| Kva                                              | Kvar det blir endra                                   | Døme                                                 |
| ------------------------------------------------ | ----------------------------------------------------- | ---------------------------------------------------- |
| Kodeverdiar (sakstype, arkivkode, kategori o.l.) | CMDT `P360_Code_Table_Value__mdt`                     | Endre ein kode når P360-teamet stadfestar rett verdi |
| Kva system vi seier vi er                        | `External_System__c` på `P360_Integration_Setting__c` | `Scratch P360` i scratch                             |
| Kva mottakar som blir brukt                      | `Rpc_Client_Class__c` på same innstilling             | `P360_ScratchRpcClient`                              |
| Mock av eller på                                 | `Use_Mock_Transport__c`                               | `true` i scratch som standard                        |
| Arkivering i det heile                           | Feature-flagget `P360_Archive_Processing`             | `false` i kjelda                                     |

### 4.4 Kvifor ligg liksom-P360 utanfor pakka?

Liksom-P360 er eit testverktøy. Han skal aldri hamne i SIT2 eller produksjon. Difor ligg han under `scripts/scratch/p360/`, som ikkje er ein pakkemappe.

Han har i tillegg tre sperrer:

1. Han nektar å køyre om orga ikkje har eit `.scratch.my.salesforce.com`-domene og `IsSandbox = true`.
2. Han gjer ingenting før nokon har slått han på med `P360ScratchSetting__c.Enabled__c`.
3. Han gjer aldri nettverkskall (`callouts = 0` blir sjekka).

### 4.5 Kvifor les workeren på `P360Test` søknaden med `without sharing`?

Workeren køyrer som ein teknisk brukar. Den brukaren eig ikkje søknaden, og sharing gjer at han ikkje ser han.

Vi prøvde først `WITH SYSTEM_MODE`. Det hoppar over felttilgang, men ikkje sharing når klassen er `with sharing`. Resultatet var «Application archive source is unavailable».

Løysinga er ein liten privat lesar, `ArchiveSourceReader`, inne i `AAREG_ApplicationArchiveRequestBuilder`. Han:

- les berre den eine søknaden jobben peikar på, og vedlegga til han
- kan ikkje kallast frå andre klassar.

**Dagens kjelde:** På `main` er lesaren skild ut som den offentlege klassen
`AAREG_LetterSourceReader`, som blir brukt av fleire klassar. Han les i
systemmodus utan sharing, avgrensa til den oppgjevne hovudposten og tilknytte
data. Vedleggsoppslag kan bruke fleire tilknytte dokument- eller
versjons-ID-ar i same spørring. Kallaren må autorisere hovudposten før lesing;
dette er tilgangskode som krev særskild review. Kjeldekoden viser ikkje kva
som er installert eller kven som har tilgang i eit org.

Alternativet var å gi den tekniske brukaren «View All» på søknader, tilgangsførespurnader og filer. Det gir mykje breiare tilgang til persondata.

> Dette er tilgangskode (raud sone). Ho må gjennomgåast av eit menneske og ha ein tryggleiksgjennomgang før commit eller PR.

### 4.6 Kvifor eit skript, og kvifor i Node.js?

Du kunne i prinsippet skrive alle kommandoane sjølv. Skriptet finst fordi det gjer fem ting som er lette å gløyme eller gjere feil:

1. **Sjekkar målet.** Det krev ein uavhengig verifisert org-ID i `AAREG_SCRATCH_ORG_ID`, kontrollerer lokal scratch-identitet og domene, og sjekkar at orga svarar med same ID og `IsSandbox = true`. Eit alias åleine er ikkje bevis.
2. **Set saman det som berre skal til scratch.** Liksom-P360 og testklassen hans ligg på to ulike stader og skal ikkje med i pakka. Skriptet kopierer dei til ei mellombels mappe og deployar berre dei.
3. **Gjer ting Apex ikkje kan.** Deploy av metadata og tildeling av permission set blir gjort med Salesforce CLI. `e2e` slår feature-flagget på mellombels.
4. **Ryddar opp ved feil.** Mellombelse filer blir sletta til slutt. I `e2e` prøver skriptet å deployere flaggverdien `false` frå kjelda i ein `finally`-blokk. Dette er ikkje nødvendigvis den tidlegare orgverdien; sjå åtvaringa i teststega.
5. **Avgjer bestått eller ikkje.** Skriptet les JSON-svaret frå `sf` og avsluttar med feil om noko ikkje stemmer, til dømes om det manglar kvitteringar. Du slepp å tolke lange loggar sjølv.

**Kvifor Node.js og ikkje bash?** Den første versjonen var eit bash-skript (`.sh`). Det fungerer ikkje på Windows utan ekstra verktøy, og det trong `jq` og `shasum` i tillegg. Vi vurderte tre løysingar:

| Løysing                                                | Fordel                                                                                                         | Ulempe                                                       |
| ------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------ |
| Separate Bash- og PowerShell-motorar                   | Kjende språk i repoet                                                                                          | To implementasjonar må haldast like og kan gli frå kvarandre |
| Berre bash, Windows-brukarar bruker WSL eller Git Bash | Ingen ny kode                                                                                                  | Krev ekstra installasjon og `sf`-innlogging inne i WSL       |
| **Eitt Node.js-skript (valt)**                         | Same kode på alle plattformer. Node trengst allereie for `npm`, Prettier og Jest, og `sf` køyrer sjølv på Node | Litt lengre kode enn bash                                    |

Skriptet har ingen avhengnader utover Node og `sf`. Hashing, JSON-lesing og mellombelse mapper bruker Node sine innebygde modular.
`bin/create-scratch-org` bruker no òg éin felles TypeScript-motor med små
plattformstartarar; sjå [startarguiden](../../../bin/README.md).

På Windows er `sf` installert som `sf.cmd`. Node kan berre starte slike filer gjennom `cmd.exe`, så skriptet set kvart argument i hermeteikn. Då blir SOQL og filnamn med mellomrom, som layout-fila, ikkje delte opp.

Skriptet har eigne testar i `scripts/tests/p360-scratch-contract.test.cjs`. Dei bruker ein falsk `sf` og sjekkar:

- at skriptet stoppar mot feil org utan å røre ho
- at mottakartesten feilar ved manglande eller avviste kvitteringar og ved callouts
- at argumenta blir rett siterte på Windows.

Testane blir køyrde med `npm run test:node`.

## 5. Kva er i pakka, og kva er berre i scratch?

Produktkjelde ligg under `force-app/`, men pakkekonfigurasjon og ignore-reglar
avgjer kva som blir med i pakka. Scratch-verktøya ligg under
`scripts/scratch/` utanfor pakkekjelda. Testen for scratch-mottakaren ligg
der fordi han er avhengig av ein klasse som ikkje er i pakka.

```mermaid
flowchart LR
    subgraph Pakke["Pakka crm-arbeidsforhold - kan nå SIT2 og prod"]
        P1["Worker, adapter, serializer, builder"]
        P2["P360_Archive_Job__c og P360-felt"]
        P3["P360_Integration_Setting__c"]
        P4["Kodeverdiar og feature-flagg - flagget er false"]
        P5["Permission set for P360"]
    end
    subgraph Scratch["Berre scratch - deployert av skriptet"]
        S1["P360_ScratchRpcClient - liksom-P360"]
        S2["P360ScratchCapture__c - kvitteringar"]
        S3["P360ScratchSetting__c - av/på og scenario"]
        S4["P360_Scratch_Capture_Access"]
        S5["P360_ScratchRpcClientTest"]
    end
    subgraph Lokalt["Berre på maskina - aldri deployert"]
        L1["p360-scratch-contract.cjs"]
        L2["Apex-skript i scripts/apex"]
        L3["Node-test for skriptet"]
    end
    L1 -->|"deployar"| Scratch
    L1 -->|"køyrer"| L2
    S1 -->|"kan veljast via Rpc_Client_Class__c"| P3
```

### 5.1 Fullstendig liste

Tabellen er ein historisk oversikt frå `P360Test`, ikkje ei verifisert
pakkeliste for ein aktuell versjon. Kontroller pakkekonfigurasjonen og
kjelda før bruk.

| Del                                                                                              | Stad i repoet                                                                                | Med i pakka?     | Korleis han kjem til scratch                                   |
| ------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------- | ---------------- | -------------------------------------------------------------- |
| Worker, adapter, serializer, mapperar, builder                                                   | `force-app/integration/p360/classes/`                                                        | Ja               | Vanleg deploy av `force-app`                                   |
| Innsendingskroken                                                                                | `force-app/externalApplication/classes/AAREG_ApplicationController.cls`                      | Ja               | Vanleg deploy                                                  |
| Arkivjobb-objektet og P360-felta på søknad, tilgangsførespurnad, avtale og vedtak                | `force-app/integration/p360/objects/`                                                        | Ja               | Vanleg deploy                                                  |
| `P360_Integration_Setting__c` med `Rpc_Client_Class__c` og `External_System__c`                  | `force-app/integration/p360/objects/P360_Integration_Setting__c/`                            | Ja               | Vanleg deploy. Sjølve _verdiane_ er data og må setjast per org |
| Kodeverdiar (CMDT)                                                                               | `force-app/integration/p360/customMetadata/P360_Code_Table_Value.*`                          | Ja               | Vanleg deploy                                                  |
| Feature-flagg (`false`)                                                                          | `force-app/integration/p360/customMetadata/Feature_Flag.P360_Archive_Processing.md-meta.xml` | Ja               | Vanleg deploy. `e2e` på `P360Test` slår det mellombels på      |
| P360-permission set og -gruppe                                                                   | `force-app/integration/p360/permissionsets/` og `permissionsetgroups/`                       | Ja               | Vanleg deploy. _Tildeling_ er data per org                     |
| Testar for produktkoden, inkludert `P360_CapturingRpcClient`                                     | `force-app/tests/classes/integration/p360/`                                                  | Ja, som testkode | Vanleg deploy                                                  |
| Liksom-P360 (`P360_ScratchRpcClient`)                                                            | `scripts/scratch/p360/classes/`                                                              | Nei              | `npm run p360:scratch -- verify`                               |
| Kvitterings- og innstillingsobjekta, fane, layout, Lightning-side, `P360_Scratch_Capture_Access` | `scripts/scratch/p360/`                                                                      | Nei              | `verify`                                                       |
| Testen for liksom-P360                                                                           | `scripts/scratch/p360/tests/`                                                                | Nei              | `verify`                                                       |
| Apex-skript for smoke; `e2e` berre på `P360Test`                                                 | `scripts/apex/`                                                                              | Nei              | Blir køyrde som anonym Apex, ikkje lagra i orga                |
| Skriptet og testen hans                                                                          | `scripts/`                                                                                   | Nei              | Køyrer berre lokalt                                            |

### 5.2 Kvifor ligg testen for liksom-P360 under `scripts/scratch/`?

Repoet har ein regel om at Apex-testar skal ligge under `force-app/tests/classes/`. Men testen viser til `P360_ScratchRpcClient`, som ikkje finst i pakka. Om han kom med i pakka, ville pakkebygginga feile.

Ei tidlegare løysing la testen under `force-app/tests/` og stengde han ute med `.forceignore`. Det gjekk ikkje: CI-valideringa finn alle `@IsTest`-klassar under `force-app/` med `grep` og ber orga køyre dei, også dei som aldri blir deploya. Testen ligg derfor ved sida av klassen han testar, i `scripts/scratch/p360/tests/`. Skriptet hentar han derifrå.

> Ope: ein vanleg `sf project deploy start --source-dir force-app` tek ikkje med liksom-P360. Det er meininga. Køyr alltid `verify` etter at scratch-orga er ny eller oppretta på nytt.

## 6. Tilgang: korleis du ser dataa

### 6.1 Kva du har no

Verifisert i scratch 2026-11-15: CLI-brukaren i `crm-arbeidsforhold` har profilen System Administrator og desse P360-permission seta:

- `P360_Archive_Job_Processing`
- `P360_Archive_Job_Viewer`
- `P360_Code_Table_Access`
- `P360_Scratch_Capture_Access`

### 6.2 Kva du treng for kva

| Eg vil sjå …                       | Objekt eller stad                                                                                  | Du treng                                               |
| ---------------------------------- | -------------------------------------------------------------------------------------------------- | ------------------------------------------------------ |
| Kvitteringane frå liksom-P360      | Fana **P360 Scratch Captures**                                                                     | `P360_Scratch_Capture_Access` (berre scratch)          |
| Arkivjobbar, status og feilmelding | Fana **P360 Archive Jobs**                                                                         | `P360_Archive_Job_Viewer` (lesetilgang)                |
| Kodeverdiane                       | Setup → Custom Metadata Types → P360 Code Table Value → Manage Records                             | Administrator                                          |
| Feature-flagget                    | Setup → Custom Metadata Types → Feature Flag → Manage Records                                      | Administrator                                          |
| Kva mottakar som er valt           | Setup → Custom Settings → P360 Integration Setting → Manage                                        | Administrator                                          |
| Om liksom-P360 er på, og scenario  | Setup → Custom Settings → P360 Scratch Setting → Manage                                            | Administrator                                          |
| Søknaden og vedlegga               | Søknaden (`Application__c`)                                                                        | Administrator, eller permission set for saksbehandling |
| Saks- og dokumentnummer frå P360   | `P360_Case_Number__c` og `P360_Case_Id__c` på tilgangsførespurnaden, `P360_Document_*` på søknaden | Felttilgang. **Ingen har det i dag**, sjå 6.4          |

### 6.3 Steg for steg: gi deg sjølv permission set

**Med terminalen i VS Code:**

1. Opne terminalen i VS Code (`` Ctrl+` ``).
2. Skaff den uavhengig verifiserte org-ID-en og følg punkt 7.1–7.2. Før
   deploy kontrollerer skriptet den lokalt registrerte scratch-identiteten,
   domenet og orga sitt svar. Alias åleine er ikkje bevis.

    Ikkje bruk `sf org display` som ein rein lokal kontroll: Salesforce CLI
    kan spørje den tilknytte Dev Hub-en for ei scratch-org.

3. Når kontrollen har stadfesta målet, gi deg sjølv tilgangen:

    ```bash
    sf org assign permset --target-org crm-arbeidsforhold --name P360_Archive_Job_Viewer
    sf org assign permset --target-org crm-arbeidsforhold --name P360_Scratch_Capture_Access
    ```

    Får du «Duplicate PermissionSetAssignment», har du det allereie. Det er greitt.

    `P360_Scratch_Capture_Access` finst berre etter at `verify` er køyrd (sjå kapittel 7).

**I nettlesaren:**

1. `sf org open --target-org crm-arbeidsforhold`
2. Setup → Users → klikk namnet ditt.
3. Rull ned til **Permission Set Assignments** → **Edit Assignments**.
4. Flytt `P360 Archive Job Viewer` og `P360 Scratch Capture Access` til høgre → **Save**.

### 6.4 Felta for saks- og dokumentnummer

Verifisert i scratch 2026-11-15: det finst ingen felttilgang (`FieldPermissions`) for `Access_Request__c.P360_Case_Number__c`, `Access_Request__c.P360_Case_Id__c` eller `Application__c.P360_Document_Number__c`. Det gjeld òg System Administrator.

Kjelde: Felta blir heller ikkje fylte ut i dag, fordi tilbakeskriving av saks- og dokumentnummer ikkje er laga. Om du gir deg sjølv tilgang no, ser du difor berre tomme felt.

Vil du likevel sjå felta i scratch, kan du gjere det manuelt (standard Salesforce-steg, ikkje verifisert av oss):

1. Setup → Object Manager → **Access Request** → Fields & Relationships → **P360 Case Number**.
2. **Set Field-Level Security** → kryss av **Visible** for System Administrator → **Save**.
3. Gjer det same for P360 Case Id og felta du treng på **Application**.

Dette er ei manuell endring i scratch og blir ikkje lagra i repoet. Ho forsvinn når orga blir oppretta på nytt.

> Ope: kva permission set i pakka som skal gi lesetilgang til desse felta, må avgjerast saman med tilbakeskrivinga. Det er tilgang til persondata-nære saksreferansar og krev gjennomgang. Vi har med vilje ikkje lagt dette inn i pakka enno.
