# P360 Mapper

Denne mappa inneheld mapperar for P360-integrasjonen.

Mapperane skal vere reine transformasjonsklasser mellom intern modell og ekstern P360-kontrakt.

## Ansvar

Mapperane skal:

- mappe frå intern Aa-registeret-modell til P360 request DTO
- mappe frå P360 response DTO til internt resultat
- bruke kodeverkteneste ved behov
- gjere eksplisitt og testbar feltmapping
- halde mappinglogikk samla på éin stad

## Skal ikkje

Mapperane skal ikkje:

- gjere SOQL
- gjere DML
- gjere callouts
- hente metadata direkte dersom dette skal gå via service
- innehalde use case-flyt
- innehalde transportlogikk
- skjule forretningsreglar som burde liggje i domain eller orchestration

## Typiske klasser

```text
AAREG_ApplicationToP360CaseMapper.cls
AAREG_ApplicationToP360DocumentMapper.cls
AAREG_DecisionToP360DocumentMapper.cls
AAREG_ApplicationFileToP360FileMapper.cls
AAREG_AgreementArchiveRequestBuilder.cls
AAREG_ResponsiblePersonRequestBuilder.cls
```

## Namnestandard

Aa-registeret-forankra mapperar:

```text
AAREG_<Source>To<Target>Mapper
```

P360-responsmapperar:

```text
P360_<Operation>ResultMapper
```

## Test

Testar for mapperar skal liggje under:

```text
force-app/tests/classes/integration/p360/mapper/
```

Mappertestar skal dekke både happy path og sad path.

`AAREG_ApplicationToP360CaseMapper` lagar ein CreateCase-førespurnad med standardverdiar frå den injiserte kodetabelltenesta. Mapperen utfører ikkje SOQL eller callouts sjølv. `AAREG_ApplicationArchiveRequestBuilder` bruker han når søknaden ikkje har eit P360-saksnummer.

`AAREG_ApplicationToP360DocumentMapper` lagar ein CreateDocument-førespurnad med mellom anna dokumentdato, saksnummer, ekstern identitet, filer og avsendar. Arkiv, inngåande dokumentkategori, journalstatus og tilgang blir slått opp gjennom kodetabelltenesta. Arkivbyggjaren kan bruke filer frå innsendingssnapshot eller migreringskjelde.

`AAREG_DecisionToP360DocumentMapper` mappar vedtaksdokument med mottakar og dei konfigurerte verdiane for utgåande dokument, journalstatus og tilgang. Begge dokumentmapparane byggjer førespurnader; val av adapter og faktisk overføring skjer andre stader.

`AAREG_ApplicationFileToP360FileMapper` mappar filnamn, format og base64-innhald til `P360_FileParameterDto`. Han gjer ingen SOQL, DML, callout eller opplasting; henting og storleiksvalidering blir handterte utanfor mapperen.
