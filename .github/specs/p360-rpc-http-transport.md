---
slug: p360-rpc-http-transport
status: completed
jira-epic: CRMAAREG-180
jira-related-subtask: CRMAAREG-181, CRMAAREG-183
github-issue: 1323
supersedes: p360-rpc-client-boundary
---

# P360 RPC HTTP transport

## Problem statement

`P360_RpcClient` kasta `P360_TransportException` for alle kall, så arkivjobbar kunne berre køyrast mot mock- eller scratch-klientar. SIT2 og produksjon har P360 Named Credentials for NKS og Avvik, men Aa-registeret har ingen eigen transport som kan nytte tilsvarande oppsett.

## Desired outcome

Arkivjobbar sender SIF-operasjonar gjennom ein Named Credential som er vald per miljø i `P360_Integration_Setting__c`. Koden kjenner ikkje endepunkt, nøklar eller tokenar.

## Acceptance criteria

- Endepunktet er `callout:<Named_Credential_Name__c>/<Service>/<Operation>`, metoden `POST`, timeout 25 sekund, `Content-Type: application/json; charset=utf-8` og `Accept: application/json`.
- Named Credential-namnet må vere eit gyldig API-namn; tomt eller ugyldig namn gir `P360_ConfigException` før callout.
- Service- og operasjonsnamn må berre innehalde bokstavar; ugyldige namn, tom body og `null`-request gir `P360_ContractException`.
- Kallaren kan ikkje setje `Authorization`, `authkey`, `clientid` eller `Content-Type`. Andre headerar, til dømes `X-Correlation-ID`, blir sende vidare.
- `Send_Flat_Body__c = true` sender innhaldet i `parameter` utan konvolutt. Body som ikkje har nøyaktig eitt `parameter`-objekt blir avvist utan callout.
- HTTP 401/403 gir ikkje-retrybar `P360_AuthenticationException` utan responsinnhald.
- Andre HTTP-statusar blir returnerte til `P360_ArchiveAdapter`, som klassifiserer 408, 429 og 5xx som retrybare.
- `Read timed out` gir ikkje-retrybar `P360_TimeoutException`, fordi P360 kan ha oppretta saka.
- Tilkoplingsfeil (`connect timed out`, `Unable to tunnel`, `Connection refused`) gir `P360_RetryableException`.
- Manglande credential-tilgang gir `P360_ConfigException`. Andre callout-feil gir generisk, ikkje-retrybar `P360_TransportException` utan plattformmeldinga.
- Ingen unntaksmelding inneheld request- eller responsbody.

## Behavioural test seam

`P360_RpcClient.send(P360_RpcRequest)` med `P360_FakeSifServer` som `HttpCalloutMock`. Testklasse: `P360_RpcClientTest`.

## Implementation decisions

- Credentials, OAuth og headerverdiar ligg i External Credential og Named Credential, ikkje i pakka eller koden.
- Ulike Named Credential-namn per miljø (`P360AaregIntegrationTest`, `P360AaregIntegrationProd`) gjer miljøvalet eksplisitt, men hindrar ikkje åleine at ein refresha sandbox arvar produksjonskonfigurasjon. Følg [sjekklista etter sandbox-refresh](../../docs/operations/p360-prod-oppsett-runbook.md#etter-sandbox-refresh).
- `P360_SifRequestSerializer` er uendra. Flat body blir laga i klienten ved streaming-validering og substring, slik at store base64-filer ikkje blir deserialiserte.
- Klienten loggar ikkje. Arbeidaren lagrar meldinga i `Last_Error_Message__c`, og derfor er meldingane laga utan persondata.

## Out of scope

Oppretting av credentials (sjå runbooks), aktivering av arkivprosessering og retry etter timeout (manuell vurdering).
