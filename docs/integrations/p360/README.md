# P360: arkivering

Målet er å arkivere søknaden og tilhøyrande dokument i Public 360. Dette er
ikkje ei ferdig live-integrasjon: faktisk transport, autentisering, ekstern
kontrakt og komplett dokumentinnhald må framleis avklarast og verifiserast.

`main` inneheld mellom anna innsendingskopling, arkivjobbar og ein RPC-klient
som kan gjere HTTP-kall gjennom ein konfigurert Named Credential. Kode i
repoet er ikkje bevis for kva som er installert eller aktivert i eit org,
eller for at ein ekstern P360-kontrakt er verifisert. Arkivprosessering er
av som standard i kjelda.

> **Utdatert detaljdokumentasjon:** Fleire av sidene nedanfor skildrar ei
> eldre `P360Test`-grein og gir feil bilde av dagens `main`, særleg for
> innsending og transport. Kontroller opplysningane mot
> [rollout-spesifikasjonen](../../../.github/specs/p360-mainline-rollout.md),
> [HTTP-transporten](../../../.github/specs/p360-rpc-http-transport.md) og
> den aktuelle kjelda før bruk. Historiske testresultat beviser ikkje eit
> nytt testresultat eller mottak i P360.

## Vel leserute

| Eg vil                                           | Start her                                                                                                                                                                                                                                                   |
| ------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Forstå jobb, dokument og skiljet mellom greinene | [Kodegjennomgang](kodegjennomgang.md) og [teknisk oversikt](teknisk-oversikt.md)                                                                                                                                                                            |
| Sjå inngangar og sideeffektar                    | [Inngangskart](kartlegging-av-dagens-flytar.md)                                                                                                                                                                                                             |
| Teste stegvis med forventa resultat              | [Verifikasjonsplan](inngangar-og-verifikasjonsplan.md) og [scenario-testplan](../../testing/aaregisteret-scenario-testplan.md)                                                                                                                              |
| Finne mock- og regresjonstestar                  | [Mock-testguide](user-testing-guide.md) og [testgjennomgang](../../operations/p360-og-crm-arbeidsforhold-testgjennomgang.md)                                                                                                                                |
| Forstå testmottaket utan P360-server             | [Scratch-guide](scratch-brukarguide.md) og [kontrakttest](scratch-kontrakttest-og-interne-val.md)                                                                                                                                                           |
| Finne tidlegare resultat                         | [Testlogg og evidens](test-log.md) og [arkivet](../../archive/README.md#p360)                                                                                                                                                                               |
| Forstå filval og ny innsending                   | [Vedleggsutval og innsendingsidentitet](vedleggsutval-og-innsendingsidentitet-design.md)                                                                                                                                                                    |
| Undersøkje SIF-kontrakten                        | [SIF-operasjonar](sif-rpc-operasjonar.md), [API-kontraktar](sif-api-kontrakter.md) og [adapterval](di-og-adapterval.md)                                                                                                                                     |
| Sjå jobbmodell og vidare arbeid                  | [Datamodell](../../architecture/p360-data-model-og-arkiveringsjob.md), [roadmap](../../../.github/specs/p360-completion-roadmap.md) og [historisk Jira-oppdateringsforslag](../../context/p360/jira-oppdateringsoversikt.md)                                |
| Forstå rammeverk og lagdeling                    | [Overordna rammeverk](overordnet-rammeverk.md) og [lagdelt struktur og namnestandard](lagdelt-struktur-og-namnestandard.md)                                                                                                                                 |
| Gå gjennom integrasjonen steg for steg           | [Steg for steg](steg-for-steg-gjennomgang.md)                                                                                                                                                                                                               |
| Teste mock-flyten i scratch-org                  | [Mock-flyt for brukartest](user-testing-guide.md) og [scenariodekning](scenario-testdekning.md)                                                                                                                                                             |
| Setje opp credentials og teste mot P360-test     | [Credentials og callout](credentials-og-callout.md), [SIT2-runbook](../../operations/p360-sit2-oppsett-runbook.md) og [produksjonsrunbook](../../operations/p360-prod-oppsett-runbook.md)                                                                   |
| Slå opp ein SIF-operasjon                        | [SIF RPC-kontraktsoppslag](sif-rpc-kontrakt-oppslag.md)                                                                                                                                                                                                     |
| Følgje Jira og status                            | [Jira-oversikt](../../context/p360/jira-oversikt.md), [Jira-saker](../../context/p360/jira/README.md), [lokal implementasjonsstatus](../../context/p360/lokal-implementasjonsstatus.md) og [GitHub issue-triage](../../context/p360/github-issue-triage.md) |

## Viktige grenser

- `P360_Archive_Processing` er prosesseringsporten. Kjeldemetadata set han til
  `false`; det er ikkje ei observasjon av eit org.
- `Use_Mock_Transport__c` vel suksess-stub, ikkje prosesseringsport.
  `P360_Archive_Release` styrer frigivingsrett, ikkje prosesseringsport.
- `Succeeded` med stub eller ei scratch-kvittering beviser ikkje at ekte P360
  har motteke noko. Live testing og eventuell aktivering krev eigne avklaringar
  og godkjenningar; agentar skal ikkje aksessere produksjon.
- Andre integrasjonar og varslingar kan framleis ha sideeffektar sjølv om
  P360 er mocka. Sjå [verifikasjonsplanen](inngangar-og-verifikasjonsplan.md).
- [SIF RPC-forståelse](sif-rpc-forstaelse.md) er ei historisk speilkopi frå
  2026-09-08, ikkje oppdatert implementasjonsstatus eller transportbevis.
