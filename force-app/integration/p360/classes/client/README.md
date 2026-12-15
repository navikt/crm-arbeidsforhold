# P360 Client

Denne mappa inneheld låg-nivå transport mot P360 RPC.

Client-laget har ansvar for teknisk kommunikasjon med P360. Det skal ikkje kjenne Aa-registeret-domene eller use case-logikk.

## Ansvar

Client-laget skal:

- byggje HTTP-requestar
- bruke Named Credential og External Credential
- setje nødvendige headers
- serialisere request
- deserialisere response
- handtere HTTP-statuskodar
- handtere timeout
- handtere transportfeil
- utføre låg-nivå transportlogging der det er relevant

## Skal ikkje

Client-laget skal ikkje:

- kjenne Application, Agreement eller Decision
- kjenne Aa-registeret-use case
- innehalde forretningsreglar
- gjere domenemapping
- vurdere arkivfaglege reglar
- hente Salesforce-data for arkivering

## Typiske klasser

```text
P360_IRpcClient.cls
P360_RpcClient.cls
P360_ConnectivityCheck.cls
```

Transportobjekta `P360_RpcRequest` og `P360_RpcResponse` ligg i `classes/contract/dto/`.

## Namnestandard

Interface:

```text
P360_IRpcClient
```

Implementasjon:

```text
P360_RpcClient
```

Transportobjekt:

```text
P360_RpcRequest
P360_RpcResponse
```

## Transport

`P360_RpcClient` sender `POST callout:<Named_Credential_Name__c>/<Service>/<Operation>`.
Named Credential og External Credential set `Authorization`, `authkey` og `clientid`;
klienten avviser kallarar som prøver å setje dei. `Send_Flat_Body__c` fjernar
`parameter`-konvolutten for tenantar som krev flat body.

`P360_ConnectivityCheck` er ein lesande røyktest for runbookane. Han brukar alltid
den reelle RPC-klienten, også når mock er vald for arkivjobbar, og sender eit
kall til det konfigurerte P360-endepunktet. Kontroller målet og følg reglane
for org-tilgang og live-integrasjonar før køyring:

```apex
System.debug(LoggingLevel.ERROR, JSON.serialize(new P360_ConnectivityCheck().ping()));
```

Sjå [spec for HTTP-transport](../../../../../.github/specs/p360-rpc-http-transport.md).

## Feilhandtering

Transportfeil skal kastast som definerte P360-exceptions, til dømes:

```text
P360_ConfigException           manglande innstilling eller credential-tilgang
P360_ContractException         ugyldig request
P360_AuthenticationException   HTTP 401/403
P360_TimeoutException          read timeout, ikkje automatisk retry
P360_RetryableException        tilkoplingsfeil
P360_TransportException        andre callout-feil
```

## Test

Testar og mocks for client-laget skal liggje under:

```text
force-app/tests/classes/integration/p360/client/
```

`P360_FakeSifServer` i `force-app/tests/classes/integration/p360/test/` er ein
`HttpCalloutMock` for SIF. Ende-til-ende-scenario ligg i
`force-app/tests/classes/integration/p360/e2e/P360_ArchiveEndToEndTest.cls`.
