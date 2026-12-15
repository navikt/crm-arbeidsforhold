# Innsendingssnapshot, kundekopi og P360-arkivering

Dette dokumentet viser korleis ei innsending blir frosen, kopiert til kunden og
arkivert i P360. Til slutt følgjer eit **forslag** til korleis same mønster kan
dekkje alle breva. Forslaget er ikkje implementert.

Brytarane `P360_Archive_Processing` og kundekopibrytaren styrer kvar sine
delar av flyten. Denne kjeldebeskrivinga stadfestar ikkje kva verdiar som er
aktive i produksjon. Ein worker som alt har passert flaggkontrollen, kan
fullføre etter at arkivprosesseringa blir slått av.

## Datamodell (ERD)

```mermaid
erDiagram
    Access_Request__c ||--o{ Application__c : "Lookup"
    Access_Request__c {
        Text P360_Case_Number__c "P360-saksnummer"
    }
    Application__c ||--o{ Application_Submission_Snapshot__c : "Master-detail"
    Application__c ||--o{ Application_Decision__c : "Master-detail"
    Application__c ||--o{ Agreement__c : "Lookup"
    Application__c ||--o{ ContentDocumentLink : "vedlegg og kundekopi"
    ContentDocumentLink }o--|| ContentDocument : ""
    ContentDocument ||--|{ ContentVersion : "versjonar"
    Application_Submission_Snapshot__c {
        AutoNumber Name "ASS-000000"
        LongTextArea Content__c "brev-JSON, titlar og attachmentVersionIds"
    }
    P360_Archive_Job__c }o--|| Access_Request__c : "Lookup"
    P360_Archive_Job__c }o--o| Application__c : "Lookup"
    P360_Archive_Job__c }o--o| Application_Decision__c : "Lookup"
    P360_Archive_Job__c }o--o| Agreement__c : "Lookup"
    P360_Archive_Job__c {
        Picklist Archive_Event_Type__c "ApplicationDocument, DecisionDocument, ..."
        Picklist Status__c "Pending, In Progress, Succeeded, Failed, Manual Review"
        Text Idempotency_Key__c "unik per innsending"
        Text Submission_Snapshot_Id__c "Id som tekst, ingen relasjon"
    }
```

Snapshotet har ingen eigen delingsmodell, men følgjer søknaden
(ControlledByParent). Ingen løyvesett i `force-app` viser til objektet; det
beviser ikkje effektiv tilgang for ein brukar i ein org, sidan profil og andre
tildelingar òg kan påverke tilgang. Arkivjobben lagrar ID-en som tekst. Ein
lookup ville kravd lesetilgang til snapshot-objektet for brukaren som køyrer
arkivjobben.

## Flyt ved innsending

```mermaid
flowchart TD
    S[Søkjar sender inn i portalen] --> G{Arkiv eller kundekopi på?}
    G -- Begge av --> N[Ingen snapshot, ingen jobbar] --> OK[Innsending lagra]
    G -- Arkiv på --> A[Lag snapshot: brev + låste vedleggsversjonar]
    A -- Feil --> X[Innsending feilar og blir rulla tilbake]
    A -- OK --> J[Lag P360_Archive_Job__c med Submission_Snapshot_Id__c]
    G -- Berre kundekopi på --> C[Lag snapshot med savepoint]
    C -- Ugyldig brevkonfigurasjon --> X
    C -- Anna snapshotfeil --> R[Rull tilbake snapshot, logg berre feiltype] --> L[Kopijobb med live render]
    C -- OK --> K[Kopijobb med snapshotId]
    J --> K
    K --> OK
    L --> OK
```

Når arkivet er på, må snapshotet finnast. Utan det kan P360 ikkje få nøyaktig
det som vart sendt inn. Når berre kundekopi er på, er kopien ein service til
kunden, så andre snapshotfeil skal ikkje stoppe innsendinga. Ugyldig
brevkonfigurasjon stoppar alltid innsendinga, også når berre kundekopiar er på.

Snapshotet lagrar separate titlar for P360-saka, P360-dokumentet og
kundekopifila. Eldre snapshot har berre `letterTitle`; lesaren utleier om det
gjeld ei endringssøknad frå den frosne tittelen og byggjer dei tidlegare
standardtitlane frå verdien. `letterTitle` blir brukt som kundekopitittel.
Lesaren treng ikkje hente gjeldande søknadsdata for å støtte eldre snapshot.

## Arkivjobben

```mermaid
sequenceDiagram
    participant W as P360_ArchiveJobWorker
    participant B as ApplicationArchiveRequestBuilder
    participant S as SubmissionSnapshotService
    participant R as LetterSourceReader
    participant P as P360 (SIF)
    W->>W: Hent jobb (user mode, berre jobbfelt)
    W->>B: build(job)
    B->>S: read(applicationId, snapshotId)
    Note over S: System mode, men berre<br/>Id = snapshotId OG Application__c = applicationId
    S-->>B: brev, P360- og kundetitlar + attachmentVersionIds
    B->>R: attachmentVersions(applicationId, versionIds)
    Note over R: Berre versjonar som framleis<br/>er kopla til søknaden
    alt Alle versjonar finst
        B-->>W: arkivforespurnad
        W->>P: Arkiver dokument og vedlegg
        P-->>W: OK, jobb Succeeded
    else Ein versjon manglar
        B-->>W: P360_ContractException
        W->>W: Jobb til Manual Review
    end
```

Vedlegg som søkjaren lastar opp etter innsendinga, kjem ikkje med, fordi
snapshotet har låst dei eksakte versjonane (funn D).

## Kundekopi og rekkjefølgje

```mermaid
sequenceDiagram
    participant J1 as Kopijobb (snapshot 1, gammal)
    participant J2 as Kopijobb (snapshot 2, ny)
    participant A as Application__c
    participant F as Kundekopi (fil)
    J2->>A: isSuperseded? (FOR UPDATE)
    A-->>J2: Nei, nyaste
    J2->>F: Lagre kopi av snapshot 2
    J1->>A: isSuperseded? (FOR UPDATE)
    A-->>J1: Ja, nyare snapshot finst
    J1-->>J1: Hopp over, ingen feil
```

Låsen på søknadsraden gjer at sjekken og ei ny innsending ikkje kan skje
samtidig. Ein eldre jobb kan dermed ikkje overskrive ein nyare kopi (funn C).

Rekkjefølgja gjeld òg når snapshotet feilar og kundekopien blir laga frå
live-data. Når kundekopiar er på, lagrar innsendinga ein intern nøkkel på søknaden. Begge
kopivegane må matche nøkkelen under radlåsen før dei lagrar ei fil.
Nøkkelen blir lagra sjølv om kopijobben ikkje kan køyrast, og snapshotjobbar
sjekkar framleis nyaste snapshot når nøkkelen passar. For eldre søknader utan
nøkkel blir snapshotjobbar òg samanlikna med nyaste snapshot.

## Tilgang

```mermaid
flowchart LR
    subgraph Portal
        U[Søkjar]
    end
    subgraph Internt
        SS[(Application_Submission_Snapshot__c)]
        JOB[(P360_Archive_Job__c)]
        PU[Arkivbrukar]
    end
    U -- "insert as system ved innsending" --> SS
    U -. "tilgang må verifiserast i org" .-> SS
    PU -- "les jobb (user mode)" --> JOB
    PU -. "tilgang må verifiserast i org" .-> SS
    JOB -- "snapshot-Id som tekst" --> RD[SnapshotReader, system mode, avgrensa til søknaden]
    RD --> SS
```

Søkjaren eig ikkje lenger ei fil med persondata som han kan slette eller endre
(funn B). Systemlesinga er avgrensa til éin søknad, så eit framandt
snapshot-Id gir ingen data.

## Kjent avgrensing: andre brev les framleis levande data

Copilot-reviewen av `5e91c9f` fann fire problem som har same rotårsak:
jobbar som køyrer seinare, byggjer brevet på nytt frå dagens data.

| Brev eller jobb         | Kva kan endre seg før jobben køyrer          | Konsekvens                                         |
| ----------------------- | -------------------------------------------- | -------------------------------------------------- |
| Avgjerd                 | Søknaden blir sett over til ny saksbehandlar | P360 får annan signatar enn kundens PDF            |
| Avtale                  | Avtalen blir deaktivert                      | Originalbrevet viser «Deactivated»                 |
| Oppseiing av avtale     | Oppseiingsdato manglar ved portaloppseiing   | Brevet får jobbdatoen, som kan endre seg ved retry |
| Ansvarleg saksbehandlar | To jobbar for same sak overlappar            | P360 kan stå att med feil saksbehandlar            |

```mermaid
flowchart LR
    subgraph "I dag (utanom innsending)"
        E1[Hending] --> J1[Jobb i kø] --> L1[Les levande data] --> P1[Render brev] --> A1[P360 / kundekopi]
    end
    subgraph "Forslag"
        E2[Hending] --> F2[Render og frys brevet] --> J2[Jobb i kø med snapshot-Id] --> A2[P360 og kundekopi les same versjon]
    end
```

**Forslag (ikkje vedteke):** generaliser snapshotet til eitt internt objekt for
alle brev, frose i same transaksjon som hendinga. Kundekopi og P360 les då same
versjon. For ansvarleg saksbehandlar er det ikkje noko brev å fryse, så der må
jobbane for same sak køyre éin om gongen. Alternativt må jobben lese
saksbehandlaren på nytt etter kallet og leggje ein ny jobb i kø viss han har
endra seg.

```mermaid
erDiagram
    Access_Request__c ||--o{ Letter_Snapshot__c : "Master-detail (forslag)"
    Letter_Snapshot__c {
        Picklist Letter_Kind__c "Submission, Decision, Agreement, Termination"
        Text Source_Record_Id__c "søknad, avgjerd eller avtale"
        LongTextArea Content__c "frose brev og vedleggsversjonar"
        Date Document_Date__c "stabil hendingsdato"
    }
    P360_Archive_Job__c {
        Text Letter_Snapshot_Id__c "forslag"
    }
```

Forslaget krev ei eiga avgjerd om master-objekt. `Agreement__c` har lookup til
både søknad og tilgangsførespurnad, men det er ikkje stadfesta at alle avtalar
har `Access_Request__c` utfylt. Det bør takast i ein eigen PR og ikkje utvide PR #1326 vidare.

## Avstemming av ansvarleg saksbehandlar

[Oppgåva om overlappande P360-oppdateringar](https://github.com/navikt/crm-arbeidsforhold/issues/1376)
blir løyst med avstemming etter kallet, ikkje med serialisering av jobbane.
Dette erstattar den historiske avgrensinga for ansvarleg saksbehandlar i
tabellen ovanfor; snapshotforslaget for andre brev er ikkje endra.

Etter alle callouts i ein batch les `P360_ArchiveJobWorker` gjeldande
saksbehandlar for søknadene som fekk ei vellukka `CaseResponsiblePerson`-oppdatering.
Viss sendt NAV-ident eller fjerning av ansvarleg person ikkje stemmer med
gjeldande tildeling, ber worker-en den eksisterande jobbkøtenesta om ei ny
oppdatering. Ein ventande jobb blir gjenbrukt; elles blir ein ny jobb oppretta.
Den neste jobben byggjer førespurnaden frå gjeldande tildeling.

Lesinga skjer i system mode utan sharing, avgrensa til søknader frå dei
fullførte jobbane. Jobbstatus og avstemming blir lagra etter callouts, slik at
avstemming ikkje introduserer DML før neste callout i batchen. Feila eller
hoppa over oppdateringar får ikkje avstemmingsjobbar.

Løysinga er meint å gi eventual consistency: P360 kan mellombels ha den gamle
saksbehandlaren, og ei seinare vellukka oppdatering kan rette verdien.
Kølegging kan likevel feile eller bli hoppa over når porten er av; då er
ikkje automatisk korrigering garantert. Eksisterande retry-, logging- og
manuell-oppfølging-mønster blir vidareførte. Dette er ikkje ei godkjenning til
å aktivere arkivbehandling i produksjon.

Regresjonstesten
`P360_ArchiveJobWorkerTest.olderCaseworkerUpdateCompletingLastQueuesCurrentCaseworker`
simulerer at ei eldre oppdatering fullfører sist og kontrollerer avstemming
mot den simulerte P360-klienten. Dette er ikkje bevis på ei ny testkøyring
eller på resultatet i eit org.
