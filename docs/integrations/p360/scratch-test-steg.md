# P360 i scratch-org: køyr og kontroller testen

> Desse stega gjeld ei eldre `P360Test`-grein. Kontroller kommandoar,
> føresetnader og mål mot aktuell kjelde før du køyrer noko. Sjå
> [P360-oversikta](README.md).

Start med [føresetnader og tilgang](scratch-bakgrunn.md). Etter testen kan du
prøve fleire [scenario og opprydding](scratch-testscenario.md).

## 7. Steg for steg: køyr testen

### 7.1 Før du byrjar (ein gong)

1. Du har Salesforce CLI 2.158.7 og Node.js 22, minst 22.22.1. Sjekk med `sf --version` og `node --version`. Køyr `npm ci` éin gong i prosjektrota. Stega bruker terminalen i VS Code på macOS og Windows (PowerShell).
2. Kontroller den eksisterande `crm-arbeidsforhold` scratch-orga mot ein uavhengig verifisert org-ID, som i 6.3. Set ID-en i miljøet før du køyrer skripta:

    ```bash
    export AAREG_SCRATCH_ORG_ID="<uavhengig-verifisert-scratch-org-ID>"
    ```

    I PowerShell bruker du:

    ```powershell
    $env:AAREG_SCRATCH_ORG_ID = "<uavhengig-verifisert-scratch-org-ID>"
    ```

    Alias åleine er ikkje nok. Ikkje bruk produksjon, ein Dev Hub eller ei anna org.
    Målkontrollen bruker `sf org list auth`, som les lokalt lagra
    autorisasjonar for fleire orgar og kan utløyse Keychain-førespurnader.
    Stopp dersom slik lokal lesing ikkje er tillaten.

3. Produktkoden er deployert til den verifiserte scratch-orga:

    ```bash
    sf project deploy start --source-dir force-app --target-org crm-arbeidsforhold --test-level NoTestRun
    ```

    Dette sender berre det som er i pakka. Liksom-P360 kjem i neste steg.

### 7.2 Køyr `verify`

```bash
npm run p360:scratch -- verify
```

Dette skjer, i rekkjefølgje:

1. Målet blir kontrollert (scratch, domene, `IsSandbox`).
2. Liksom-P360 blir deployert, først som prøve (dry run), så på ekte.
3. `P360_ScratchRpcClientTest` og `AAREG_CustomerLetterCopyPortalTest` blir køyrde, og skriptet krev at testane består.
4. Du får `P360_Scratch_Capture_Access`.
5. Første gong blir `P360ScratchSetting__c` laga med `Enabled = true`, `Scenario = Success` og `MaxFileBytes = 1024`.
6. Eit lite smoke-skript sender éi syntetisk sak og eitt syntetisk dokument rett til liksom-P360.
7. Skriptet les kvitteringane og kontrollerer at begge filene kom fram uendra.

Forventa slutt: ei JSON-oppsummering med `persistentReceipts: 2`, og exit-kode 0. Ein jobb i pakka blir _ikkje_ laga i dette steget.

### 7.3 Køyr `e2e` på `P360Test`

Denne modusen finst på `main`. Han krev ein verifisert
`crm-arbeidsforhold` scratch-org med tilhøyrande produktkode deployert.
Dei historiske testresultata under gjeld den dåverande `P360Test`-greina,
ikkje ei ny køyring av `main`.

**Viktig:** Skriptet slår på det felles prosesseringsflagget før Apex-skriptet
kontrollerer køen og set testmottakar. Andre schedulerar eller workerar kan
dermed bli påverka og kan sende kall. Avklar og isoler samtidig prosessering
før testen. `callouts: 0` gjeld testkøyringa, ikkje andre jobbar i orgen.
Til slutt deployerer skriptet flaggverdien frå kjelda (`false`), ikkje den
tidlegare orgverdien. Apex-skriptet prøver å setje integrasjonsfelta tilbake,
men kan opprette ein org-standard dersom han mangla; tomme boolske verdiar
blir sette til `false`. Kontroller tilstanden og følg åtvaringa dersom
gjenopprettinga feilar.

```bash
npm run p360:scratch -- e2e
```

Dette er den ekte prøva frå innsending til «P360»:

```mermaid
flowchart TD
    A["Kontroller målet"] --> B["Gi P360_Scratch_Capture_Access og P360_Code_Table_Access"]
    B --> C["Slå feature-flagget på mellombels"]
    C --> D["Apex-skript: lagre gjeldande innstillingar"]
    D --> E["Set mottakar til P360_ScratchRpcClient og slå mock av"]
    E --> F["Lag syntetisk organisasjon og send inn søknad med vedlegg"]
    F --> G["Worker tek jobben og sender CreateCase og CreateDocument"]
    G --> H["Rekn ut forventa kvitteringar og les dei"]
    H --> I["Set innstillingane tilbake"]
    I --> J["Slå feature-flagget av igjen frå kjelda"]
    J --> K{"Alt stemmer?"}
    K -->|"ja"| OK["Exit 0"]
    K -->|"nei"| FEIL["Exit med feil"]
```

Forventa resultat i JSON-utskrifta:

| Felt             | Forventa                 | Kva det betyr                                  |
| ---------------- | ------------------------ | ---------------------------------------------- |
| `simulationOnly` | `true`                   | Testen brukar ein simulert P360-mottakar       |
| `claimedJobs`    | `1`                      | Nøyaktig éin jobb blei teken                   |
| `jobStatus`      | `Succeeded`              | Workeren fullførte                             |
| `receipts`       | 2 stk., begge `Accepted` | CreateCase og CreateDocument kom fram          |
| `filesVerified`  | `2`                      | Søknadsdokumentet og vedlegget kom fram uendra |
| `callouts`       | `0`                      | Ingen callouts i den kontrollerte testkøyringa |

Siste linje skal vere `Archive-processing flag restored from source (Is_Enabled__c=false).`

Historisk verifisert i scratch på `P360Test`: `e2e` bestod med søknad `a0jPw00000rIk4HIAS`, kvitteringane `SCRATCH-000036` (CreateCase) og `SCRATCH-000037` (CreateDocument), `filesVerified = 2` og `callouts = 0`. Etterpå var mock på igjen, mottakarfelta tomme og flagget `false`. Same resultat med Node-skriptet: søknad `a0jPw00000rIlTNIA0`, kvitteringane `SCRATCH-000044` og `SCRATCH-000045`, `filesVerified = 2`, `callouts = 0`, og innstillingane og flagget sette tilbake. Dette er ikkje verifikasjon av utskiljinga på `main`.

### 7.4 Dei andre modusane

| Modus        | Kva han gjer                                                  | Skriv data?                                                                    |
| ------------ | ------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| `verify`     | Deploy, test, tilgang, smoke og kontroll                      | Ja: liksom-P360 og to syntetiske kvitteringar                                  |
| `test`       | Køyrer mottakartesten og `AAREG_CustomerLetterCopyPortalTest` | Nei, Apex-testar rullar tilbake                                                |
| `regression` | Køyrer testen til liksom-P360 og tre relevante produkttestar  | Nei                                                                            |
| `smoke`      | Tilgang, smoke og kontroll, utan deploy                       | Ja: dei to syntetiske kvitteringane første gong, elles berre fleire `Attempts` |
| `inspect`    | Les kvitteringane frå smoke og kontrollerer dei               | Nei                                                                            |
| `e2e`        | Heile vegen frå innsending, sjå 7.3                           | Ja: syntetisk organisasjon, søknad, jobb og kvitteringar                       |
| `backfill`   | Fyller ut eldre kvitteringar manuelt, sjå nedanfor            | Ja: lesbare felt og filer på eksisterande syntetiske kvitteringar              |

Liksom-P360 gjenkjenner same førespurnad med ein nøkkel (SHA-256 av operasjon, system og identitet). Difor lagar ny køyring av `smoke` ikkje nye kvitteringar. I staden aukar `Attempts`.

Kjem same identitet tilbake med _anna_ innhald, avviser liksom-P360 førespurnaden. Det er med vilje: P360 skal ikkje få to ulike dokument med same identitet.

#### Manuell tilbakefylling av eldre kvitteringar

Tilbakefylling er ikkje ein del av `verify` eller andre automatiske modus. Før
du startar:

1. Kontroller målet som i 7.1. Den oppdaterte scratch-mottakaren må vere
   deployert, og `P360ScratchSetting__c` må vere aktiv og gyldig.
2. Sørg for at brukaren kan sjå og endre alle kvitteringane som skal
   behandlast, og kan lese og opprette filer. Sharing avgrensar kva kommandoen
   ser; kommandoen kan ikkje bevise at brukaren ser alle postane i orga.
3. Kontroller manuelt at alle aktuelle førespurnader, svar og filer er
   syntetiske. Markøren `Scratch P360` og kontrollsummen åleine er ikkje
   bevis for at innhaldet er syntetisk.
4. Stopp anna oppretting og endring av scratch-kvitteringar og tilhøyrande
   filer til kommandoen er ferdig. Kvitteringslåsane hindrar ikkje alle
   samtidige filendringar eller nye postar.

Deretter kan du starte den særskilde kommandoen:

```bash
npm run p360:scratch -- backfill --confirm-synthetic
```

Han deployerer ikkje metadata, tildeler ikkje tilgangar og gjer ingen P360-kall.
Ved ulesbare eller delvis behandla kvitteringar stoppar køyringa utan å lagre
delvise endringar og viser kva som må undersøkast. Ei ny køyring skal ikkje
opprette doble filer. Salesforce sine transaksjonsgrenser kan stoppe store
datamengder; kommandoen deler ikkje arbeidet opp automatisk.

### 7.5 Admin-testlab

**Ikkje køyr `seed` enno.** Ein eksisterande Flow kan fjerne koplinga
mellom søknaden og den syntetiske kontoen. Ein Apex-regresjonstest er lagd
til, men må køyrast og feilen rettast før testlaben kan brukast trygt.

Etter kontrollen i 7.1 kan du køyre admin-verktøya frå `main`:

```bash
npm run admin:scratch -- verify
npm run admin:scratch -- testlab
```

`verify` prøver og deployerer eksisterande admin-metadata, tildeler
`AAREG_Admin_Viewer` og køyrer dei fem admin-testklassane på `main`.
`testlab` prøver og deployerer scratch-metadata for testlaben og køyrer
Apex-testane hans, utan å opprette varige scenario-data.
Når feilen er retta og testane er verifiserte, vil `seed` deployere
testlaben utanfor pakka, køyre testane hans og lage merkte, syntetiske
data. Scenarioa er `soknad-ny`, `p360-arkivert`, `p360-feila`,
`p360-manuell` og `p360-utgatt-lease`. Etter dagens claim-regel skal desse
jobbane ikkje veljast av workeren.

**Ikkje køyr `reset`** før verna i
[oppgåva om trygg testlab-reset](https://github.com/navikt/crm-arbeidsforhold/issues/1307)
er på plass. Postar som ikkje er laga av testlaben, kan bli sletta.

`inspect` viser synlege søknader på kontoar med testlab-prefiks, men ikkje
heile utvalet som `reset` kan slette. `reset` vel P360-jobbar etter
idempotensnøkkel og kontoar etter namn; søknader og relaterte postar blir
vurderte ut frå dei valde kontoane. Prefiksa garanterer ikkje at postane er
syntetiske. Sjå [detaljane](../../surfaces/aareg-admin-app.md#slik-brukar-du-testlaben).

Bruk aldri persondata eller live P360/Altinn i testlaben.

## 8. Sjå resultatet sjølv

### 8.1 I nettlesaren

1. `sf org open --target-org crm-arbeidsforhold`
2. App Launcher (rutenettet øvst til venstre) → søk etter **P360 Scratch Captures**.
3. Vel ei listevising i nedtrekksmenyen øvst til venstre:

    | Listevising          | Viser                                                    |
    | -------------------- | -------------------------------------------------------- |
    | All Scratch Captures | Alle kvitteringar                                        |
    | Created Cases        | Berre `CaseService/CreateCase`                           |
    | Created Documents    | Berre `DocumentService/CreateDocument`                   |
    | Not Accepted         | Kvitteringar der `Simulated Outcome` ikkje er `Accepted` |

    Alle listevisingane er synlege for alle interne brukarar i scratch. Dei ligg i `scripts/scratch/p360/objects/P360ScratchCapture__c.object` og blir deployerte av `verify`.

4. Opne nyaste post. `Operation` viser CreateCase eller CreateDocument, og `Simulated Outcome` skal vere `Accepted`.
5. Fana **Details** har seks seksjonar:

    | Seksjon                  | Felt                                                                                                                 | Kva du ser                                                                                                                                 |
    | ------------------------ | -------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
    | Summary                  | Operation, Title, Source Record, Simulated Outcome, Simulated P360 Number, Parent Case, Parent Case Number, Attempts | Kva som blei sendt, lenkje med tittel til søknaden eller tilgangsførespurnaden, nummeret liksom-P360 svarte med, og lenkje til saka        |
    | Everything sent to P360  | Everything Sent to P360                                                                                              | **Kvart einaste felt** som blei sendt, éi linje kvar: arkivkode, tilgangskode, tilgangsgruppe, status, kategori, dato, filnamn og storleik |
    | Files                    | File Count, File Details                                                                                             | Kvar fil med format og storleik. Tekstfiler er dekoda, så du kan lese innhaldet                                                            |
    | Identity                 | External System, External Id, Source Record Id, Request Key, Payload SHA256                                          | Identiteten P360 skal kjenne att saka eller dokumentet på                                                                                  |
    | Raw request and response | Synthetic Request Body, Simulated Response Body                                                                      | Rå SIF-JSON, med filene som Base64                                                                                                         |
    | System Information       | Created By, Owner, Last Modified By                                                                                  | Standardfelt                                                                                                                               |

    Øvst på Lightning-sida på datamaskin står ei forklaring som er tilpassa om du ser på ei sakskvittering eller ei dokumentkvittering.

    **Slik heng det saman:**

    ```text
    Sakskvittering → dokumentkvittering → filer
    ```

    - **Sakskvitteringa** viser førespurnaden om å opprette ei liksom-sak og det simulerte svaret.
    - **Dokumentkvitteringa** viser førespurnaden om å legge eit dokument i saka. Ho er ei kvittering, ikkje sjølve fila. Éi dokumentkvittering kan ha fleire filer.
    - **Files** inneheld dei opnbare filene som høyrer til kvitteringa, til dømes søknadsdokumentet og vedlegga.

    **Frå sak til fil:**

    1. Opne ei sakskvittering frå listevisinga **Created Cases**.
    2. Vel **Related** → **Document receipts in this case** og opne ei dokumentkvittering.
    3. Vel **Related** → **Files**. Klikk på ei fil for å opne eller laste ho ned.

    **Files (0)** på sakskvitteringa viser at du ikkje ser nokon filer festa direkte til saka. Dokumentkvitteringane kan likevel ha filer.

    **Frå dokument til sak:** Opne dokumentkvitteringa, vel **Details**, og klikk på **Parent Case**. Dersom feltet er tomt, er kvitteringa ikkje knytt til ei lagra sakskvittering; samanlikn då med **Parent Case Number** og kontroller om saka finst.

    På denne Lightning-sida blir dokumentlista berre vist på ei sakskvittering. Ho blir ikkje vist på dokumentkvitteringar, som ikkje er saker.

    Eldre kvitteringar blir ikkje fylte ut automatisk. Den særskilde
    `backfill`-kommandoen og føresetnadene er beskrivne i 7.4.

    > **Ser du ikkje dei nye seksjonane?** Lightning lagrar layouten i nettlesaren. Etter ein deploy kan sida difor vise den gamle layouten sjølv om du lastar ho på nytt. Logg ut og inn att (eller køyr `sf org open --target-org crm-arbeidsforhold` i eit nytt privat vindauge). Då hentar Lightning layouten på nytt.

6. Etter `e2e`: App Launcher → **P360 Archive Jobs** for å sjå jobben, status og eventuell feilmelding.
7. Etter `e2e` finn du søknaden via kontoen som heiter **Syntetisk P360 scratch-organisasjon** og eit tal. `verify` lagar ikkje ein slik søknad.

### 8.2 I terminalen

```bash
sf data query --target-org crm-arbeidsforhold --query "SELECT Name, Operation__c, Outcome__c, Attempts__c FROM P360ScratchCapture__c ORDER BY Name DESC LIMIT 5"

sf data query --target-org crm-arbeidsforhold --query "SELECT Name, Status__c, Archive_Event_Type__c, Attempt_Count__c, Last_Error_Message__c FROM P360_Archive_Job__c ORDER BY CreatedDate DESC LIMIT 5"

sf data query --target-org crm-arbeidsforhold --query "SELECT Use_Mock_Transport__c FROM P360_Integration_Setting__c"

sf data query --target-org crm-arbeidsforhold --query "SELECT Enabled__c, Scenario__c, MaxFileBytes__c FROM P360ScratchSetting__c"
```

Kommandoane står på éi linje kvar, så dei fungerer både i bash/zsh og i PowerShell. Kontroller målet først, slik som i 6.3, punkt 2.

## 9. Når noko går gale

| Melding                                                              | Kva det betyr                                                                                  | Gjer dette                                                                                                                                                             |
| -------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `STOP: The explicit target is not a locally identified scratch org.` | Alias, uavhengig org-ID eller lokal scratch-identitet stemmer ikkje                            | Kontroller den verifiserte identiteten og `AAREG_SCRATCH_ORG_ID`. Ikkje bruk ei anna org                                                                               |
| `Enable the Success scenario …`                                      | Liksom-P360 er av eller i eit anna scenario                                                    | Kontroller målet og set `Enabled = true` og `Scenario = Success` i P360 Scratch Setting; `verify` overskriv ikkje eksisterande innstillingar                           |
| `Other pending archive jobs exist …`                                 | Det ligg uferdige jobbar. Testen ville ha teke dei òg                                          | Undersøk jobbane og avklar trygg handtering før ny køyring. Ikkje slett postar utan å kontrollere eigarskap og avhengnader                                             |
| `The P360 archive-processing flag must be enabled in scratch.`       | Flagget var ikkje på då Apex-kontrollen køyrde                                                 | Undersøk kvifor flagget ikkje blei sett. Køyr `e2e` via skriptet, ikkje Apex-skriptet åleine, og følg åtvaringane i 7.3                                                |
| `FAIL: … could not be assigned …`                                    | Permission set-et finst ikkje i orga                                                           | Køyr `verify` (for scratch-settet) eller deploy `force-app`                                                                                                            |
| `WARNING: restore the archive-processing flag manually …`            | Skriptet klarte ikkje å slå flagget av igjen                                                   | Køyr `sf project deploy start --source-dir force-app/integration/p360/customMetadata/Feature_Flag.P360_Archive_Processing.md-meta.xml --target-org crm-arbeidsforhold` |
| Du trykte Ctrl+C under `e2e`                                         | Skriptet prøver å gjenopprette flagget, men avbrot garanterer ikkje at oppryddinga lykkast     | Vent på `Archive-processing flag restored …` eller `WARNING …`. Dersom resultatet er ukjent, kontroller flagget i den verifiserte scratch-orga                         |
| Jobb `Succeeded`, men ingen kvitteringar                             | Mocken kan ha vore på og «vunne»                                                               | Kontroller konfigurasjonen og teststega i 7.3. Stol aldri på jobbstatus åleine                                                                                         |
| `Application archive source is unavailable`                          | Workeren fann ikkje søknaden                                                                   | Sjå 4.5. Sjekk at rett versjon av `force-app` er deployert i scratch                                                                                                   |
| Jobb `Manual Review`                                                 | Feilen kan ikkje rettast ved å prøve om att, t.d. fil utan filending, avvising eller tapt svar | Les `Last_Error_Code__c` og `Last_Error_Message__c` på jobben                                                                                                          |
| Jobb `Failed` med `Next_Attempt_Date__c`                             | Mellombels feil. Jobben kan prøvast om att når forsøket forfell                                | Kontroller om ein scheduler faktisk er sett opp i den aktuelle scratch-orga                                                                                            |
