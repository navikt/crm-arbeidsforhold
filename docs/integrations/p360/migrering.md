# Migrering av eksisterande saker til P360

Status: implementert for [#1343](https://github.com/navikt/crm-arbeidsforhold/issues/1343).
Aktiveringsrekkjefølgja står i [Aktivering, brytarar og migrering](aktivering-og-migrering.md).

## Mål

Alle søknader som er sende inn før P360-arkiveringa vart slått på, skal arkiverast i P360 før nye dokument blir sende.
Sakene skal opprettast i den rekkjefølgja søknadene kom inn. Hendingane i kvar sak skal arkiverast i datorekkjefølgje:
søknad, vedtak, avtale og avslutning.

## Omgrep

| Omgrep           | Tyding                                                                                                   |
| ---------------- | -------------------------------------------------------------------------------------------------------- |
| Kjede            | Éin `Access_Request__c` med minst éin innsend søknad. Éi kjede blir éi sak i P360.                       |
| Migreringsjobb   | `P360_Archive_Job__c` med `Is_Migration__c = true`.                                                      |
| Sekvensnøkkel    | `Sequence_Key__c`. Styrer rekkjefølgja migreringsjobbane blir arkiverte i.                               |
| Migreringsmerket | `P360_Integration_Setting__c.Migration_Completed__c` (org-standard). Viser at migreringa er ferdig.      |
| Live jobb        | Ein jobb som blir oppretta av innsending, vedtaksfrigjeving, avtale eller avslutning når brytaren er på. |

## Kva som blir migrert

Batchen `P360_MigrationEnqueueBatch` lagar éin jobb per hending:

| Hending    | Utval                                                                             | Hendingsdato                                                         | Rang |
| ---------- | --------------------------------------------------------------------------------- | -------------------------------------------------------------------- | ---- |
| Søknad     | `Application__c` med `Status__c != 'Draft'` og `ApplicationSubmittedDate__c` sett | `ApplicationSubmittedDate__c`                                        | 1    |
| Vedtak     | `Application_Decision__c` med `Process_status__c` lik Completed, Archived, Closed | `Decision_date__c`, elles opprettingsdato                            | 2    |
| Avtale     | Alle `Agreement__c` på kjeda                                                      | `lastRevisionDate__c`, elles opprettingsdato                         | 3    |
| Avslutning | `Agreement__c` med `Status__c = 'Deactivated'`                                    | `AA_ConfirmedAgreementCancellationDate__c`, elles siste endringsdato | 4    |

Avslåtte og trekte søknader blir også migrerte. Vedtak under arbeid (`In progress`) blir ikkje migrerte. Dei blir
arkiverte som vanleg når dei blir frigjevne. Migreringa krev ikkje `Ready_For_P360_Archive__c`, sidan avslutta vedtak
frå før P360 aldri har vore frigjevne.

Dokumenta får den opphavlege datoen frå hendinga, ikkje migreringsdatoen. Søknaden blir arkivert med det
dokumentsettet han har når jobben køyrer. Tidlegare innsendingsrundar blir ikkje rekonstruerte.

## Rekkjefølgje

Sekvensnøkkelen har forma:

```text
førsteInnsending(yyyyMMdd)|accessRequestId|hendingsdato(yyyyMMdd)|rang|postId
```

- Kjedene blir sorterte på datoen den første søknaden i kjeda kom inn.
- Innanfor ei kjede blir hendingane sorterte på dato, deretter på rang.
- Claim-tenesta tek berre den første uferdige jobben i kvar kjede. Neste jobb i kjeda blir ikkje teken før den førre
  har status `Succeeded`. Saka blir derfor oppretta av den første jobben, og resten blir lagde i same sak.
- Fleire kjeder kan arkiverast i same køyring, opptil batchstorleiken til schedulaen. Rekkjefølgja mellom kjedene
  følgjer sekvensnøkkelen.
- Arbeidaren handsamar jobbane i ei køyring i sekvensrekkjefølgje.

## Haldne live-jobbar

Så lenge migreringsmerket ikkje er sett, tek claim-tenesta berre migreringsjobbar. Live-jobbar blir oppretta som
vanleg, men blir verande `Pending` til merket er sett. Dette gjeld òg i orgar som aldri skal migrere, til dømes ein ny
scratch-org: set merket før arkiveringa blir testa. Skripta `scripts/apex/p360MockArchiveFlow.apex` og
`scripts/apex/p360ScratchSubmissionE2E.apex` set merket sjølve.

Merket er ein Custom Setting-verdi og blir ikkje overskriven av pakkeoppgraderingar.

## Idempotens

Migreringsjobbane brukar same idempotensnøklar som live-jobbane (`P360_IdempotencyKey`). Det gir tre eigenskapar:

- Batchen kan køyrast fleire gonger utan duplikat.
- Finst det ein open live-jobb for same hending (`Pending`, `In Progress`, `Failed` eller `Manual Review`), blir han
  merkt som migreringsjobb og får sekvensnøkkel. Han blir då arkivert på rett plass i kjeda.
- Ein live-jobb som alt har status `Succeeded`, blir ikkje endra.

Søknaden får nøkkelen for første innsending. Ei seinare innsending etter krav om meir informasjon får som før ein ny
jobb med nytt løpenummer.

## Brevtekst for migrerte dokument

Byggjarane lagar brev for migreringsjobbar med varianten `MIGRATION`. Unntaket er søknadsjobbar som alt har eit innsendingssnapshot: dei arkiverer det frosne brevet og dei frosne vedlegga frå snapshotet. Brevkonfigurasjon kan derfor gje migrerte
dokument eigne tekstar eller felt, til dømes ein merknad om at dokumentet er arkivert i etterkant. Utan konfigurasjon
for `MIGRATION` blir breva like som for live-jobbar. Sjå [Brevkonfigurasjon](brevkonfigurasjon.md).

## Prosedyre

Føresetnader: pakka er installert med `P360_Archive_Processing` av, og P360-tilkoplinga er sett opp og røyktesta.
Utføraren treng opprettingstilgang til `P360_Archive_Job__c` og rett til å køyre anonym Apex.
I produksjon blir prosedyren utført av menneske med godkjenning frå Team Platforce.

1. Kontroller at migreringsmerket ikkje er sett:

    ```sql
    SELECT Migration_Completed__c FROM P360_Integration_Setting__c WHERE SetupOwnerId = '<org-id>'
    ```

2. Legg migreringsjobbane i kø med anonym Apex:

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

    Talet på søknadsjobbar skal vere likt talet på innsende søknader med søknadsobjekt.

4. Slå på `P360_Archive_Processing`. Schedulaen startar migreringsjobbane i sekvensrekkjefølgje.
5. Køyr batchen ein gong til. Han fangar opp hendingar mellom steg 2 og 4, og hendingar som ikkje laga live-jobb medan
   brytaren var av. Eksisterande jobbar blir ikkje dupliserte.
6. Følg framdrifta:

    ```sql
    SELECT Status__c, COUNT(Id) FROM P360_Archive_Job__c
    WHERE Is_Migration__c = TRUE GROUP BY Status__c
    ```

7. Handter stoppa kjeder (sjå under) til ingen migreringsjobbar har anna status enn `Succeeded`.
8. Set migreringsmerket: **Setup → Custom Settings → P360 Integration Setting → Manage**, rediger org-standarden og
   kryss av for `Migration Completed`. Live-jobbane som har venta, blir då sende i køyrekkjefølgje.

## Stoppa kjeder

Ein jobb i `Manual Review` stoppar berre si eiga kjede. Andre kjeder held fram. Det same gjeld ein jobb i `Failed`
fram til neste forsøk, og ein jobb i `In Progress`.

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
- **Hopp over:** set `Is_Migration__c = false`. Jobben blir verande i `Manual Review`, og resten av kjeda held fram.
  Bruk dette berre når hendinga skal arkiverast manuelt eller ikkje skal arkiverast.

## Rollback

- Stopp arkiveringa ved å slå av `P360_Archive_Processing`. Påbyrja jobbar blir lagde tilbake som `Pending`.
- Uarkiverte migreringsjobbar kan slettast. Batchen kan køyrast på nytt seinare.
- Dokument som alt er sende, blir verande i P360. Retting der skjer i P360 etter arkivrutinane.
- Fjernar du migreringsmerket, blir live-jobbane haldne att på nytt.

## Produksjonstryggleik

- Installasjonen endrar ingenting så lenge `P360_Archive_Processing` er av.
- Batchen les alle søknader, vedtak og avtaler i systemmodus. Han kan berre startast av brukarar som kan opprette
  arkivjobbar; andre får `P360_ContractException`.
- Batchen loggar ikkje persondata. Ved feil blir berre statuskoden rapportert.
- Live-jobbar kan ikkje passere migreringa før merket er sett.
- Agentar skal aldri aksessere produksjon. Team Platforce godkjenner og verifiserer produksjonssteg.

## Testar

| Test                                                                                      | Dekkjer                                           |
| ----------------------------------------------------------------------------------------- | ------------------------------------------------- |
| `P360_MigrationEnqueueBatchTest.queuesMigrationJobsInSubmissionOrder`                     | Utval, sekvensrekkjefølgje og idempotensnøklar    |
| `P360_MigrationEnqueueBatchTest.skipsDraftsAndUnfinishedDecisions`                        | Utkast og vedtak under arbeid blir ikkje migrerte |
| `P360_MigrationEnqueueBatchTest.rerunAndLiveJobsDoNotCreateDuplicates`                    | Ny køyring, opne og ferdige live-jobbar           |
| `P360_MigrationEnqueueBatchTest.minimumAccessUserCannotQueueMigrationJobs`                | Tilgangskontroll                                  |
| `P360_ArchiveJobClaimServiceTest.newJobsAreHeldUntilTheMigrationIsCompleted`              | Live-jobbar blir haldne att                       |
| `P360_ArchiveJobClaimServiceTest.migrationJobsAreClaimedInSequenceOrderOnePerChain`       | Éin jobb per kjede, i sekvensrekkjefølgje         |
| `P360_ArchiveJobClaimServiceTest.aChainWaitsWhileAnEarlierMigrationJobIsNotArchived`      | Ei kjede ventar på uferdige jobbar                |
| `P360_ArchiveJobClaimServiceTest.aChainContinuesWhenItsEarlierMigrationJobsHaveSucceeded` | Kjeda held fram etter `Succeeded`                 |
| `P360_ArchiveJobWorkerTest.migratedDecisionUsesTheMigrationLetterText`                    | `MIGRATION`-varianten i brevet                    |
