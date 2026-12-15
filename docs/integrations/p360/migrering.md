# Migrering av eksisterande saker til P360

Kode for migrering finst i repoet; [#1343](https://github.com/navikt/crm-arbeidsforhold/issues/1343)
følgjer vidare arbeid. Kode i repoet er ikkje bevis for at migreringa er køyrd
eller verifisert i eit miljø. Aktiveringsrekkjefølgja står i
[Aktivering, brytarar og migrering](aktivering-og-migrering.md).

## Mål

Alle hendingar før ein fast migreringsgrense skal arkiverast i P360 før nye dokument blir sende. Grensa er den
eksklusive datoen `Migration_Cutoff__c`: hendingar på denne datoen eller seinare er ikkje del av migreringa. Set
grensa før første køyring, og ikkje endre henne mellom køyringar eller reruns.

Kjedene skal fullførast éi om gongen i rekkjefølgja søknadene kom inn. Hendingane i kvar kjede blir arkiverte i
datorekkjefølgje: søknad, vedtak, avtale og avslutning.

## Omgrep

| Omgrep           | Tyding                                                                                                                                          |
| ---------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| Kjede            | Éin `Access_Request__c` med minst éin innsend søknad. Éi kjede blir éi sak i P360.                                                              |
| Migreringsjobb   | `P360_Archive_Job__c` med `Is_Migration__c = true`.                                                                                             |
| Sekvensnøkkel    | `Sequence_Key__c`. Styrer rekkjefølgja migreringsjobbane blir arkiverte i.                                                                      |
| Migreringsgrense | `P360_Integration_Setting__c.Migration_Cutoff__c` (org-standard). Første dato som ikkje blir migrert.                                           |
| Migreringsmerket | `P360_Integration_Setting__c.Migration_Completed__c` (org-standard). Operatørstyrt merking; er ikkje i seg sjølv bevis for fullført arkivering. |
| Live jobb        | Ein jobb som blir oppretta av innsending, vedtaksfrigjeving, avtale eller avslutning når brytaren er på.                                        |

## Kva som blir migrert

Batchen `P360_MigrationEnqueueBatch` lagar éin jobb per hending:

| Hending    | Utval                                                                                              | Hendingsdato                                                         | Rang |
| ---------- | -------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- | ---- |
| Søknad     | `Application__c` med `Status__c != 'Draft'` og `ApplicationSubmittedDate__c < Migration_Cutoff__c` | `ApplicationSubmittedDate__c`                                        | 1    |
| Vedtak     | Ferdig vedtak på ei søknad innanfor grensa                                                         | `Decision_date__c`, elles opprettingsdato                            | 2    |
| Avtale     | Avtalehending på ei kjede innanfor grensa                                                          | `lastRevisionDate__c`, elles opprettingsdato                         | 3    |
| Avslutning | Deaktivert avtale med avslutningshending innanfor grensa                                           | `AA_ConfirmedAgreementCancellationDate__c`, elles siste endringsdato | 4    |

Avslåtte og trekte søknader blir også migrerte. Vedtak under arbeid (`In progress`) blir ikkje migrerte. Dei blir
arkiverte som vanleg når dei blir frigjevne. Migreringa krev ikkje `Ready_For_P360_Archive__c`, sidan avslutta vedtak
frå før P360 aldri har vore frigjevne. Grensa blir brukt på kvar hending: for vedtak blir `CreatedDate` brukt når
vedtaksdato manglar, og for avtaler blir opprettingsdato eller siste endringsdato brukt når den tilsvarande
hendingstida manglar. Hendingar på grensedatoen er ikkje med.

Dokumenta får den opphavlege datoen frå hendinga, ikkje migreringsdatoen. Søknaden blir arkivert med det
dokumentsettet han har når jobben køyrer. Tidlegare innsendingsrundar blir ikkje rekonstruerte.

## Samspel med kontaktmodellmigreringa

P360-migreringa og kontaktmodellmigreringa er separate operasjonar. P360-migreringa køyrer
`P360_MigrationEnqueueBatch` og handterer arkivjobbar; kontaktmodellmigreringa køyrer
`AAREG_ContactMigrationBatch` og koplar klasse A-søknader til domenekontaktar, ACR, kontaktpunkt og
`Submitter`-deltakingar. Kontaktmodellflagga køyrer ikkje P360-batchen, og P360-brytaren styrer ikkje
kontaktmodell-`APPLY`.

Operasjonane deler likevel kjeldedata. P360-arkivbrevet blir bygd når arkivjobben blir prosessert, frå gjeldande
søknad og gjeldande `RelatedContact__c`-rader. Kontaktmodell-`APPLY` kan opprette eller oppdatere ei
`RelatedContact__c`-rad med innsendarrolle og e-posten frå søknaden. Ei P360-jobb som er køyrd i kø, har derfor
ikkje nødvendigvis fryst kontaktinnhaldet. Dersom kontaktmodellmigreringa skjer før P360-arbeidaren prosesserer
jobben, kan den genererte historiske P360-fila innehalde andre kontaktopplysningar enn ho ville hatt før
kontaktmodell-`APPLY`.

Før kombinert migrering skal produkteigar fastsetje rekkjefølgja og kva kontaktinnhald som er venta i arkivet.
Samanlikn brevinnhaldet før og etter kontaktmodell-`APPLY` i godkjend testoppsett; ikkje bruk berre køstatus eller
kontaktmodellens `VERIFY` som bevis på P360-dokumentlikskap. Fullført P360-arkivering blir ikkje endra når
kontaktmodellflagga seinare blir slått av. P360-prosessering kan sende dokument eksternt; følg ekstern
integrasjonsgodkjenning og denne runbooken før aktivering.

## Rekkjefølgje

Sekvensnøkkelen har forma:

```text
førsteInnsending(yyyyMMdd)|accessRequestId|hendingsdato(yyyyMMdd)|rang|postId
```

- Kjedene blir sorterte på datoen den første søknaden i kjeda kom inn.
- Innanfor ei kjede blir hendingane sorterte på dato, deretter på rang.
- Claim-tenesta tek berre den første uferdige jobben i den tidlegaste kjeda. Neste jobb i kjeda blir ikkje teken før
  den førre har status `Succeeded`. Ein søknadsjobb kan opprette sak dersom saksnummer manglar. Vedtak og avtale krev
  eit lagra saksnummer og får ein retrybar feil dersom det manglar. Jobbsuksess med stub er ikkje bevis for ei sak i P360.
- Kontrollér hendingsdatoane før migrering: ei eldre vedtaks- eller avtaledato kan plassere jobben føre
  søknadsjobben i same kjede og dermed hindre framdrift når saksnummer manglar.
- Ei kjede blir fullført før neste kjede startar. Ein jobb i `In Progress`, eller ein `Failed`-jobb som ikkje er
  klar for nytt forsøk, held alle seinare kjeder att.
- `Manual Review` er det avtalte `stop_chain`-unntaket: den kjeda blir halden att, men neste kjede kan starte.
- Arbeidaren handsamar jobbane i ei køyring i sekvensrekkjefølgje.

## Haldne live-jobbar

Så lenge migreringsmerket ikkje er sett, tek claim-tenesta berre migreringsjobbar. Live-jobbar blir oppretta som
vanleg, men blir verande `Pending` til merket er sett. Dette gjeld òg i orgar som aldri skal migrere, til dømes ein ny
scratch-org: set merket før arkiveringa blir testa. Skripta `scripts/apex/p360MockArchiveFlow.apex` og
`scripts/apex/p360ScratchSubmissionE2E.apex` set merket sjølve.

Merket er ein Custom Setting-verdi og blir ikkje overskriven av pakkeoppgraderingar.

## Idempotens

Migreringsjobbane brukar same idempotensnøklar som live-jobbane (`P360_IdempotencyKey`). Det gir desse eigenskapane:

- Batchen kan køyrast fleire gonger utan duplikat, og same cutoff avgrensar alle køyringane.
- Finst det ein open live-jobb for same hending innanfor grensa (`Pending`, `In Progress`, `Failed` eller
  `Manual Review`) utan sekvensnøkkel, blir han merkt som migreringsjobb og får sekvensnøkkel.
- Ein jobb som alt har sekvensnøkkel, blir ikkje adoptert på nytt. Dette held eit manuelt hoppa over jobbsteg ute av
  migreringa ved rerun.
- Ein live-jobb som alt har status `Succeeded`, blir ikkje endra.

Søknaden får nøkkelen for første innsending. Ei seinare innsending etter krav om meir informasjon får som før ein ny
jobb med nytt løpenummer.

## Brevtekst for migrerte dokument

Byggjarane lagar alltid nye brev for migreringsjobbar med varianten `MIGRATION`, også når ein søknadsjobb har eit
innsendingssnapshot. Søknadsbrevet blir regenerert frå noverande søknad, og alle noverande vedlegg og lagra PDF-ar blir
lagde ved. Live-jobbar brukar framleis det frosne snapshotet og held lagra brevkopiar utanfor vedleggslista.

Alle migrerte brev får ei arkivmerknad som ikkje blir vist i kundekopiar: `Migrert frå Salesforce <dato>`. Datoen er
den faste `Migration_Cutoff__c`, formatert som `dd.MM.yyyy`; merknaden krev ikkje Custom Metadata-konfigurasjon.
Migrerte avslutningsbrev utan stadfesta sluttdato brukar `LastModifiedDate`, og migrerte vedtaksbrev utan
vedtaksdato brukar `CreatedDate`, som i sekvensnøkkelen.

## Prosedyre

> **Ekstern effekt:** Når prosesseringa blir slått på, kan jobbane sende
> dokument til P360. Kontroller mål, datagrunnlag og mottakar, og avklar
> test- og tilbakeføringsplan før aktivering. Agentar treng eiga godkjenning
> for live eksterne integrasjonar, også frå scratch-org; kvar agentkommando
> mot andre ikkje-produksjonsorg krev fersk godkjenning av mål og handling.
> Agentar skal aldri aksessere produksjon.

Føresetnader: pakka er installert med `P360_Archive_Processing` av, og P360-tilkoplinga er sett opp og røyktesta.
Utføraren treng anten aktiv Full admin-tildeling og `AAREG_Migration_Run` med P360-senteret på, eller opprettingstilgang
til `P360_Archive_Job__c` og rett til å køyre anonym Apex.
I produksjon blir prosedyren utført av menneske med godkjenning frå Team Platforce.

1. Set `Migration_Cutoff__c` på org-standarden i **Setup → Custom Settings → P360 Integration Setting → Manage**.
   Bruk den første datoen som ikkje skal migrerast. Kontroller at grensa er sett og at migreringsmerket ikkje er sett:

    ```sql
    SELECT Migration_Cutoff__c, Migration_Completed__c
    FROM P360_Integration_Setting__c WHERE SetupOwnerId = '<org-id>'
    ```

    Grensa skal ikkje endrast før migreringa er ferdig, heller ikkje mellom batchkøyringar.

2. Legg migreringsjobbane i kø. I **Arbeidsforhold Admin → Konfigurasjon → P360-senter** vel ein Full admin
   **Legg P360-migrering i kø** og stadfestar grensa. Ein aktiv batch eller eit fullføringsmerke sperrar
   app-handlinga. Når appen legg batchen i kø, blir dato, jobb-ID og utfallet `Queued` lagra i applikasjonsloggen
   (`AAREG_P360_Migration`) med operatør og tidspunkt. Ein loggfeil rullar tilbake kølegginga.

    Alternativt kan ein bruke den eksisterande prosedyren med anonym Apex:

    ```apex
    Id asyncJobId = P360_MigrationEnqueueBatch.run();
    System.debug(asyncJobId);
    ```

    Batchen tek 50 kjeder per transaksjon. Følg han under **Setup → Apex Jobs**. Batchen er uavhengig av
    `P360_Archive_Processing` og sender ingenting til P360.

3. Kontroller køen:

    ```sql
    SELECT Archive_Event_Type__c, COUNT(Id) FROM P360_Archive_Job__c
    WHERE Is_Migration__c = TRUE GROUP BY Archive_Event_Type__c
    ```

    Samanlikn talet på søknadsjobbar med søknader før cutoff som ikkje er utkast og har ei tilgangssak.
    Ein jobb som allereie er arkivert, blir ikkje nødvendigvis merkt som migreringsjobb; undersøk slike avvik.

4. Slå på `P360_Archive_Processing`. Schedulaen fullfører éi kjede om gongen. Live-jobbar blir haldne att medan
   `Migration_Completed__c` er av.
5. Køyr batchen ein gong til med same cutoff. Han fangar opp historiske hendingar som mangla live-jobb medan brytaren
   var av; nye hendingar på eller etter cutoff blir ikkje tekne med. Eksisterande jobbar blir ikkje dupliserte.
6. Følg framdrifta:

    ```sql
    SELECT Status__c, COUNT(Id) FROM P360_Archive_Job__c
    WHERE Is_Migration__c = TRUE GROUP BY Status__c
    ```

7. Handter stoppa kjeder (sjå under) til ingen migreringsjobbar har anna status enn `Succeeded`.
8. Set migreringsmerket: **Setup → Custom Settings → P360 Integration Setting → Manage**, rediger org-standarden og
   kryss av for `Migration Completed`. Live-jobbane som har venta, kan då
   veljast for prosessering; faktisk sending avheng av mellom anna flagg,
   adapterval og utfallet av kvar jobb.

## Stoppa kjeder

Ein jobb i `Manual Review` stoppar berre si eiga kjede; dette er `stop_chain`-unntaket som lèt neste kjede starte.
Ein jobb i `In Progress` eller ein `Failed`-jobb som ikkje er klar for nytt forsøk, held alle seinare kjeder att.

Finn stoppa kjeder:

```sql
SELECT Access_Request__c, Archive_Event_Type__c, Sequence_Key__c, Last_Error_Code__c, Last_Error_Message__c
FROM P360_Archive_Job__c
WHERE Is_Migration__c = TRUE AND Status__c = 'Manual Review'
ORDER BY Sequence_Key__c
```

Rett årsaka først, til dømes tilkopling, brevkonfigurasjon eller manglande data. Vel så éi av to handlingar, og fyll
ut `Manual_Release_Type__c`, `Manual_Release_Reason__c`, `Manual_Released_By__c` og `Manual_Released_Date__c`:

- **Prøv på nytt:** set `Status__c = 'Pending'` og tøm `Next_Attempt_Date__c`.
- **Hopp over:** set `Is_Migration__c = false`. Jobben blir verande i `Manual Review` med `Sequence_Key__c`; resten av
  kjeda held fram, og ein rerun adopterer ikkje jobben på nytt. Bruk dette berre når hendinga skal arkiverast manuelt
  eller ikkje skal arkiverast.

## Rollback

- Slå av `P360_Archive_Processing` for å stanse nye claim. Ein worker som ser flagget av ved start,
  legg claima jobbar tilbake som `Pending`. Ein worker som alt har passert kontrollen, kan likevel
  fullføre; følg med på køyringar og resultat før vidare tiltak.
- Vurder uarkiverte migreringsjobbar etter ein godkjend oppryddings- og rollbackplan. Ikkje slett
  jobbar utan å kontrollere avhengnader og eventuell ekstern effekt. Batchen kan køyrast på nytt seinare.
- Dokument som alt er sende, blir verande i P360. Retting der skjer i P360 etter arkivrutinane.
- Fjernar du migreringsmerket, blir live-jobbane haldne att på nytt.

## Produksjonstryggleik

- Flagget er ikkje eit vern mot alle endringar frå ein pakkeinstallasjon; kontroller metadata,
  innstillingar og konsekvensar separat før installasjon.
- Batchen les søknader, vedtak og avtaler i systemmodus. Den direkte inngangen krev tilgang til å opprette
  arkivjobbar. For batchen som er starta frå Admin, kontrollerer `start()` og `execute()` i staden at operatøren
  framleis har den nødvendige Admin-tilgangen. Manglande tilgang gir `P360_ContractException`.
- Batchen loggar ikkje persondata. Ved feil blir berre statuskoden rapportert.
- Live-jobbar kan ikkje passere migreringa før merket er sett.
- Agentar skal aldri aksessere produksjon. Team Platforce godkjenner og verifiserer produksjonssteg.

## Testar

| Test                                                                                       | Dekkjer                                           |
| ------------------------------------------------------------------------------------------ | ------------------------------------------------- |
| `P360_MigrationEnqueueBatchTest.queuesMigrationJobsInSubmissionOrder`                      | Utval, sekvensrekkjefølgje og idempotensnøklar    |
| `P360_MigrationEnqueueBatchTest.skipsDraftsAndUnfinishedDecisions`                         | Utkast og vedtak under arbeid blir ikkje migrerte |
| `P360_MigrationEnqueueBatchTest.excludesEventsOnOrAfterTheFixedCutoffAcrossReruns`         | Fast cutoff på søknader og hendingar              |
| `P360_MigrationEnqueueBatchTest.rerunAndLiveJobsDoNotCreateDuplicates`                     | Ny køyring, opne og ferdige live-jobbar           |
| `P360_MigrationEnqueueBatchTest.minimumAccessUserCannotQueueMigrationJobs`                 | Tilgangskontroll                                  |
| `P360_MigrationEnqueueBatchTest.minimumAccessUserCannotCallBatchCallbacks`                 | Tilgangskontroll i batch-callbacks                |
| `P360_MigrationEnqueueBatchTest.migrationBatchRequiresACutoffDate`                         | Obligatorisk migreringsgrense                     |
| `P360_ArchiveJobClaimServiceTest.newJobsAreHeldUntilTheMigrationIsCompleted`               | Live-jobbar blir haldne att                       |
| `P360_ArchiveJobClaimServiceTest.migrationJobsAreClaimedInStrictChainOrder`                | Ei kjede om gongen, i sekvensrekkjefølgje         |
| `P360_ArchiveJobClaimServiceTest.aChainWaitsWhileAnEarlierMigrationJobIsNotArchived`       | Ei kjede ventar på uferdige jobbar                |
| `P360_ArchiveJobClaimServiceTest.aChainContinuesWhenItsEarlierMigrationJobsHaveSucceeded`  | Kjeda held fram etter `Succeeded`                 |
| `P360_ArchiveJobWorkerTest.migratedApplicationRegeneratesSnapshotAndIncludesSavedPdf`      | Regenerert brev, cutoff-merknad og lagra PDF      |
| `P360_ArchiveJobWorkerTest.migratedDecisionWithoutDecisionDateUsesCreatedDate`             | Historisk fallback for vedtaksdato                |
| `P360_ArchiveJobWorkerTest.migratedTerminationWithoutCancellationDateUsesLastModifiedDate` | Historisk fallback for avslutningsdato            |
