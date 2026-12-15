# Runbook: sletting av AAREG_decisionPDF og DecisionController

Status: metadataa finst i repoet, og slettinga er utsett. Ei tidlegare
scratch-verifisering gjeld ikkje automatisk tilstanden etter at metadataa
vart lagde tilbake. Tilstanden i kvart org må kontrollerast på nytt.

> **Utsett til seinare release:** Sida og kontrollaren er lagde tilbake i repoet. Den nye vedtaks-PDF-en ligg bak brytaren
> `AAREG_Customer_Letter_Copies`, og den gamle løysinga må finnast så lenge brytaren er av. Køyr slettinga
> i SIT2 og produksjon først i ein release etter at brytaren er på i produksjon. Sjå
> [Aktivering, brytarar og migrering](../integrations/p360/aktivering-og-migrering.md).

Saka er [#1341](https://github.com/navikt/crm-arbeidsforhold/issues/1341). Bakgrunnen er at kundeversjonen av vedtaket kan lagast frå den felles brevmalen, sjå [Brevmal og dokumentkjelde](../integrations/p360/brevmal-og-dokumentkjelde.md) og [#1330](https://github.com/navikt/crm-arbeidsforhold/issues/1330). Faktisk bruk av den gamle sida må vurderast i målmiljøet før ei eventuell sletting.

Dette dokumentet følgjer den generelle [runbooken for metadataopprydding](salesforce-metadata-cleanup-runbook.md). Det skal ikkje innehalde org-ID-ar, credentials eller persondata.

[Team Arbeidsforhold](https://teamkatalog.nav.no/team/29d44f3f-ff09-477c-b26a-83cd0aa66116) eig produktet. [Team Platforce](https://teamkatalog.nav.no/team/06a47c6b-557c-491e-b036-d6abbc77b04f) godkjenner, utfører og verifiserer slettinga i produksjon. Agentar skal aldri aksessere produksjon.

## Metadata som blir sletta

| Metadatatype | API-namn                 | Repo-sti før sletting                                                      | Grunngjeving                                                           |
| ------------ | ------------------------ | -------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| `ApexPage`   | `AAREG_decisionPDF`      | `force-app/main/default/pages/AAREG_decisionPDF.page`                      | Ingen komponent, flexipage, LWC, Flow eller nettstad lenkjer til sida. |
| `ApexClass`  | `DecisionController`     | `force-app/externalApplicationDecision/classes/DecisionController.cls`     | Berre brukt som controller for `AAREG_decisionPDF`.                    |
| `ApexClass`  | `DecisionControllerTest` | `force-app/externalApplicationDecision/classes/DecisionControllerTest.cls` | Testar berre `DecisionController` og `AAREG_decisionPDF`.              |

Ingen metadata er planlagde omdøypte. Ei framtidig sletting av klassane må
òg vurdere mappa `force-app/externalApplicationDecision/` og innhaldet hennar.

Permission set-et `AAREG_CommunityPermission` mistar to tilgangar i same endring:

- `classAccesses` for `DecisionController`;
- `pageAccesses` for `AAREG_decisionPDF`.

Desse blir **ikkje** sletta og skal framleis finnast etterpå:

- `ApexPage/AAREG_LetterPDF` og `ApexClass/AAREG_LetterPdfController`: ny kjelde for kunde-PDF-ar.
- `ApexPage/AAREG_decisionInternalPDF`: blir framleis brukt som førehandsvising på flexipagen `Arbeidsforhold_Vedtak_Recordpage`.
- `ApexClass/AAREG_ApplicationDecisionController` og `AAREG_ApplicationDecisionPDFFileService`.

## Førehandskontroll per org

1. Registrer målorg, godkjenning, endringsvindu og rollback-eigar i [#1341](https://github.com/navikt/crm-arbeidsforhold/issues/1341).
2. Verifiser at eksplisitt mål er rett org. For SIT2 krevst fersk godkjenning av eksakt mål og handling. Produksjon blir utført av Team Platforce.
3. Kontroller at releasen med [#1330](https://github.com/navikt/crm-arbeidsforhold/issues/1330) er installert i målorgen. Kunde-PDF-en for vedtak må lagast av `AAREG_LetterPDF` før den gamle sida blir sletta.
4. Kontroller at komponentane finst. Bruk Tooling API:

    ```sql
    SELECT Id, Name FROM ApexClass WHERE Name IN ('DecisionController','DecisionControllerTest')
    SELECT Id, Name FROM ApexPage WHERE Name = 'AAREG_decisionPDF'
    ```

5. Kontroller avhengigheiter med ID-ane frå steget over. `RefMetadataComponentName` kan ikkje brukast i filter, så filtrer på ID:

    ```sql
    SELECT MetadataComponentType, MetadataComponentName, RefMetadataComponentType, RefMetadataComponentName
    FROM MetadataComponentDependency
    WHERE RefMetadataComponentId IN ('<DecisionController-id>', '<AAREG_decisionPDF-id>')
    ```

    Forventa resultat er berre dei tre interne avhengigheitene mellom komponentane som skal slettast:

    | Komponent                          | Avhengig av                    |
    | ---------------------------------- | ------------------------------ |
    | `ApexClass DecisionControllerTest` | `ApexClass DecisionController` |
    | `ApexClass DecisionControllerTest` | `ApexPage AAREG_decisionPDF`   |
    | `ApexPage AAREG_decisionPDF`       | `ApexClass DecisionController` |

    Stopp dersom andre komponentar, til dømes ein flexipage, ein nettstad eller ei anna Visualforce-side, er avhengige av dei.

6. Søk etter direkte lenkjer til `/apex/AAREG_decisionPDF` i nettstad, e-postmalar, Custom Labels og tilpassa knappar. Tooling-tabellen fangar ikkje alle URL-referansar.

## Destructive deployment

**Ikkje køyr dette no:** Slettinga er utsett, og gjeldande
`AAREG_CommunityPermission` i repoet inneheld framleis begge tilgangane.
Før ein seinare sletting må den godkjende endringa fjerne dei to oppføringane
frå permission set-kjelda, medan dei andre rettane blir bevarte og reviewa.
`package.xml` nedanfor vel permission set-et frå prosjektkjelda; manifestet
aleine fjernar ikkje tilgangane.

Når føresetnadene er oppfylte, lag manifestfila og destructive-manifestet i
ei mellombels mappe utanfor repoet. Erstatt `<tmp>` og `<verifisert-mål>` med
faktiske verdiar; dei er plasshaldarar, ikkje køyrbare shell-argument.

`package.xml`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<Package xmlns="http://soap.sforce.com/2006/04/metadata">
    <types>
        <members>AAREG_CommunityPermission</members>
        <name>PermissionSet</name>
    </types>
    <version>67.0</version>
</Package>
```

`destructiveChangesPost.xml`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<Package xmlns="http://soap.sforce.com/2006/04/metadata">
    <types>
        <members>DecisionController</members>
        <members>DecisionControllerTest</members>
        <name>ApexClass</name>
    </types>
    <types>
        <members>AAREG_decisionPDF</members>
        <name>ApexPage</name>
    </types>
    <version>67.0</version>
</Package>
```

Køyr frå rota av repoet, med eksplisitt mål. Køyr `--dry-run` først:

```bash
sf project deploy start \
  --manifest <tmp>/package.xml \
  --post-destructive-changes <tmp>/destructiveChangesPost.xml \
  --target-org <verifisert-mål> \
  --dry-run
```

Fjern `--dry-run` når resultatet er `Succeeded`. I SIT2 gjeld same kommando etter fersk godkjenning. I produksjon brukar Team Platforce sin godkjende prosess. Sletting av Apex der krev at testane i målorgen blir køyrde.

## Verifikasjon etter deploy

1. Deployen har status `Succeeded`. Registrer deploy-ID.
2. Spørjingane i steg 4 under førehandskontrollen returnerer 0 rader.
3. `AAREG_LetterPDF`, `AAREG_LetterPdfController` og `AAREG_decisionInternalPDF` finst framleis.
4. Køyr `AAREG_LetterPdfControllerTest` og `AAREG_ApplicationDecisionPDFFileSerTest`. Begge skal vere grøne.
5. Bruk eit godkjent, syntetisk testvedtak og kontroller at kunde-PDF-en har `LetterKind__c = DECISION`. Avklar og isoler eventuelle eksterne effektar før testen.
6. Registrer verifikasjonen i fana «Metadata og opprydding» i Arbeidsforhold Admin, sjå [kapittel 5.11](../surfaces/aareg-admin-app.md#511-metadata-og-opprydding).

## Feil og rollback

Rollback er å gjenopprette dei seks filene og dei to permission set-oppføringane frå commit-en før slettinga. Deploy dei deretter som vanleg metadata etter gjeldande godkjenning. Den nye vedtaks-PDF-en er ikkje avhengig av den gamle sida, men kundeflyten må verifiserast etter rollback.

Stopp dersom førehandskontrollen finn andre avhengigheiter eller lenkjer. Registrer funnet i [#1341](https://github.com/navikt/crm-arbeidsforhold/issues/1341) før neste forsøk.

## Logg per org

### Scratch-org `crm-arbeidsforhold`

| Felt                | Verdi                                                                                                           |
| ------------------- | --------------------------------------------------------------------------------------------------------------- |
| Målorg og miljø     | Scratch-org `crm-arbeidsforhold`, verifisert som scratch med Dev Hub før handling                               |
| Godkjenning         | Generell autorisasjon for scratch-org i `AGENTS.md`                                                             |
| Førehandskontroll   | 2026-12-03: komponentane fanst. Berre dei tre interne avhengigheitene. Repo-søk fann berre permission set-et.   |
| Dry-run             | `Succeeded`                                                                                                     |
| Deploy-ID og status | `0AfJX00000l26kb0AA`, `Succeeded`. Alle tre komponentane rapporterte som sletta.                                |
| Etterkontroll       | 0 rader for sletta komponentar. `AAREG_LetterPDF`, `AAREG_decisionInternalPDF` og controllerane finst framleis. |
| Apex-testresultat   | `AAREG_LetterPdfControllerTest` og `AAREG_ApplicationDecisionPDFFileSerTest`: 19/19 grøne                       |
| Avvik og oppfølging | Ingen                                                                                                           |

### SIT2

| Felt                | Verdi           |
| ------------------- | --------------- |
| Målorg og miljø     | SIT2            |
| Godkjenning         | Ikkje gitt enno |
| Førehandskontroll   |                 |
| Dry-run             |                 |
| Deploy-ID og status |                 |
| Etterkontroll       |                 |
| Apex-testresultat   |                 |
| Avvik og oppfølging |                 |

### Produksjon

Team Platforce fyller ut tilsvarande logg og legg referanse til evidensen i [#1341](https://github.com/navikt/crm-arbeidsforhold/issues/1341).
