# Diagramoversikt

Diagram finst både direkte i Markdown og som eigne Mermaid-kjelder. Start med
[produktbiletet](architecture/aaregisteret-handbok.md#det-store-biletet),
[grupperte Flow-diagram](architecture/aareg-flow-diagrammer.md) eller
[P360-flyten](integrations/p360/kodegjennomgang.md#ein-søknad-på-p360test).

Bruk knappane ved eit diagram for å zoome, nullstille eller opne det i
fullskjerm. I fullskjerm kan du dra diagrammet med mus eller berøring. Du kan
òg rulle med piltastane. Avslutt med knappen eller Escape. Nettlesarar utan
fullskjermstøtte opnar i staden diagrammet i heile nettlesarvindauget.

## Sjølvstendige diagram

### Generell flyt

- [E-postflyt](AAREG_emailFlow.mmd)
- [Kodebaseflyt](AAREG_codebaseFlowchart.mmd)

E-postflyten viser innsending, stadfesting, dialog, mogleg henlegging og
vedtak med eventuell avtale og varsel. Kodebaseflyten viser verksemdskategoriar med
tilhøyrande rettsgrunnlag og formål i søknaden. Diagramma er
forenkla oversikter, ikkje bevis på at varsling eller tilgang har lykkast.
Organisasjonskategorien kan òg vere tom; den grena er ikkje vist.

### Data

- [Application-modell](AAREGerDiagramApplication.mmd)
- [Ny Application-modell](AAREGerDiagramApplicationNew.mmd)

Begge er modellskisser, ikkje stadfesting av dagens org. Den første knyter
søknad til brukar, kontaktar, grunnlagskodar, verksemd og vedtak; vedtaket
har detaljar, og avtalen er knytt til søknad og kontaktar. Den andre innfører
`AAREG_CASE` som samlande node for søknader, verksemd, kontaktar, vedtak og
avtale. [Handboka](architecture/aaregisteret-handbok.md) gir produktkontekst.

### Pakkar

- [Pakkeoversikt](architecture/pakkeoversikt.mmd)
- [Avhengigheitskjerne](architecture/pakkeavhengigheiter-kjerne.mmd)
- [Preflight](architecture/pakkeversjon-preflight.mmd)

Avhengigheitskjernen viser eit utdrag frå rapporten 24. oktober 2026, ikkje
ein oppdatert pakkeplan. Sjå [pakkeavhengigheitene](architecture/pakkeavhengigheiter.md)
for kjelde og avgrensingar.

Preflight les manifest og pakkemetadata og validerer avhengnadsgrafen. Ved
ugyldig graf utan `--apply` blir resultatet ein feil. Med `--apply` blir
foreslåtte rettingar validerte før eit endra manifest blir lagra med backup.
Ein bestilt rapport blir skriven før manifestet; ein bestilt plan blir berre
skriven for ein gyldig graf. Kontroll av pakkemetadata kontaktar Salesforce,
også med `--dry-run`.
Sjå [avhengnadssjekken](../tools/salesforce-project-cli/docs/cli-reference.md#dependencies-check)
for kommando og grenser.

### P360

- [Komponentar](architecture/p360-component-diagram.mmd)
- [Klassar](architecture/p360-class-diagram.mmd)
- [Arkivsekvens](architecture/p360-archive-sequence.mmd)
- [Datamodell](architecture/p360-data-model-relationships.mmd)
- [Arkitekturgrenser](integrations/p360/diagrams/p360-current-architecture.mmd)
- [Frigiving](integrations/p360/diagrams/p360-decision-release-sequence.mmd)
- [Historisk jobboppretting på P360Test](integrations/p360/diagrams/p360-idempotent-job-creation-sequence.mmd)
- [Jobbstatus](integrations/p360/diagrams/p360-archive-job-state.mmd)

Komponentdiagrammet viser at innsending, vedtaksfrigiving, filhendingar,
avtaleendringar og endra saksbehandlar kan føre til arkivjobbar. Jobbservice
opprettar eller gjenbrukar jobbar, claim og worker behandlar dei, og workeren
gir ein bygd førespurnad til adapteren. Ein stub kan brukast i mock-modus.
Den vanlege klienten kan sende HTTP via ein konfigurert Named Credential;
diagrammet stadfestar ikkje ekstern tilkopling.

Klassediagrammet viser kontraktane mellom orkestrator, adapter, RPC-klient,
mapperar og kodetabellteneste, samt jobbservice, claim-service og worker.
Dei viste domenetenestene hentar førebels berre record-ID til arkivkonteksten;
at ei klasse finst, stadfestar ikkje at ho blir brukt i den aktive jobbbanen.
Sekvensen for orkestratoren viser at ugyldig kommando blir avvist; den
identitetsbaserte førespurnaden er ikkje den same som ein komplett
søknadsjobb frå worker. [Teknisk oversikt](integrations/p360/teknisk-oversikt.md)
og [adapterval](integrations/p360/di-og-adapterval.md) forklarer grensene.

Datamodellen knyter kvar arkivjobb til ei tilgangsførespurnad, med valfrie
oppslag til søknad, vedtak og avtale. Snapshot-ID er tekst, ikkje eit
oppslagsfelt. For vedleggsjobbar inngår ContentVersion-ID i
idempotensnøkkelen; jobben har ikkje eit eige ContentVersion-oppslag.
Når P360-prosesseringsflagget er på, krev vedtaksfrigiving custom permission;
deretter sperrar arkivguarden endringar i ordinære felt, men tillèt endringar
i arkiv-ID-felt. Jobb kan opprettast ved ny frigiving når vedtaket har ei
tilknytt tilgangsførespurnad. Når flagget er av, køyrer ikkje desse
guardkontrollane eller jobbopprettinga. Diagrammet om jobboppretting viser den historiske
`P360Test`-flyten, ikkje dagens snapshotflyt. I nyare kjelde prøver
jobbservicen å opprette ein jobb per innsendingssnapshot og gjenbrukar jobb
for same snapshot-ID. Samtidige innsendingar og køleggingsfeil krev eiga
verifikasjon. Sjå [snapshot- og arkivflyten](integrations/p360/innsending-snapshot-og-arkivflyt.md).

Jobbstatusdiagrammet viser `Pending` → `In Progress` → `Succeeded`, eller
`Failed` med nytt claim, eller `Manual Review`. Worker kan returnere ein jobb
til `Pending` om prosesseringsporten er av. Ei autorisert Admin-handling kan
setje ikkje-migreringsjobbar i `Failed` eller `Manual Review` til `Pending`;
forsøksteljaren blir behalden. Utgått lease blir ikkje automatisk henta opp
att. [Teknisk oversikt](integrations/p360/teknisk-oversikt.md#jobbstatus-og-retry)
forklarer føresetnadene og grensene.

### Arbeidskontekst

- [P360 Jira-avhengnader](context/p360/diagrams/p360-jira-dependencies.mmd)
- [Altinn-scenario](integrations/altinn/diagrams/consumer-scenarios.mmd)

P360-diagrammet viser eit historisk arbeidsbilete. Statusane i diagrammet er
ikkje oppdatert Jira-status; kontroller sakene direkte før bruk.

Altinn-diagrammet viser korleis controller og hjelpeklasse brukar ein fabrikk:
fabrikken vurderer scenario-policy og brukarsetting før integrasjonsfasaden
vel vanleg provider eller ein godkjend scenario-provider. Scenario-provider
kontrollerer policy på nytt og les versjonerte scenario frå repositoryet.
Ugyldig eller forbode scenarioaktivering gir feil, ikkje automatisk overgang
til ordinær Altinn. Standardfasaden følgjer integrasjonspakka si eiga
konfigurasjon; diagrammet stadfestar ikkje live-kopling.
