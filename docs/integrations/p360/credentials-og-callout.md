# P360 credentials og callout

Dette dokumentet viser ei tidlegare kartlegging av korleis NKS og Avvik kallar Public 360, kva
Aa-registeret treng, og korleis eit kall går frå arkivjobb til P360.

Kartlegginga er gjord med lesetilgang i SIT2 og med lesekommandoar som eit
menneske køyrde i produksjon. Ingen hemmelege verdiar er henta eller
dokumenterte. Miljøtabellen er eit historisk augneblinksbilete, ikkje ei
stadfesting av dagens oppsett. Få tilstanden kontrollert av ein autorisert
person før oppsett eller endringar blir planlagde.

<span id="dagens-oppsett"></span>

## Kartlagt oppsett

| Miljø | Named Credential           | Endepunkt                      | External Credential    | Principal           | Principal-tilgang                                                 |
| ----- | -------------------------- | ------------------------------ | ---------------------- | ------------------- | ----------------------------------------------------------------- |
| SIT2  | `NKSP360IntegrationTest`   | `nav-test.public360online.com` | `P360NKSIntegration`   | `NKS`               | permission set `Test_P360Integration`                             |
| SIT2  | _manglar_                  | –                              | –                      | –                   | Avvik-koden peikar på `P360AvvikIntegrationProd`, som ikkje finst |
| PROD  | `P360NKSIntegrationProd`   | `nav.public360online.com`      | `P360NKSIntegration`   | `P360 NKS System`   | `Kontaktsenter` og to profileigde permission set                  |
| PROD  | `P360AvvikIntegrationProd` | `nav.public360online.com`      | `P360AvvikIntegration` | `P360 Avvik System` | `Avvik_*` og to profileigde permission set                        |

Felles for alle:

- Endepunktsti: `/Biz/v2/api/call/SI.Data.RPC/SI.Data.RPC`.
- External Credential brukar OAuth 2.0 Client Credentials med klientnøkkel i
  `Authorization`-headeren (`ClientCredentialsClientSecretBasic`).
- Named Credential sender i tillegg headerane `authkey` og `clientid` som P360
  krev.
- NKS vel Named Credential gjennom `NKS_NewsArchiveSettings__c.CalloutName__c`.
  Avvik har namnet hardkoda i Apex.
- Ved kartlegginga vart det ikkje funne P360-credentials for Aa-registeret i
  SIT2 eller produksjon.

## Aa-registeret sitt oppsett

Aa-registeret får eigne credentials og deler ikkje principal med NKS eller
Avvik. Då kan tilgang, nøklar og revisjon styrast åtskilt.
Tabellen og sekvensdiagrammet viser det planlagde oppsettet, ikkje eit
verifisert aktivt miljø eller ein stadfesta autentiseringskontrakt med P360.

| Del                        | SIT2 og andre testmiljø                                                        | Produksjon                                                                |
| -------------------------- | ------------------------------------------------------------------------------ | ------------------------------------------------------------------------- |
| External Credential        | `P360AaregIntegration`                                                         | `P360AaregIntegration`                                                    |
| Named principal            | `P360 AAREG System`                                                            | `P360 AAREG System`                                                       |
| Named Credential           | `P360AaregIntegrationTest`                                                     | `P360AaregIntegrationProd`                                                |
| URL                        | `https://nav-test.public360online.com/Biz/v2/api/call/SI.Data.RPC/SI.Data.RPC` | `https://nav.public360online.com/Biz/v2/api/call/SI.Data.RPC/SI.Data.RPC` |
| Principal-tilgang          | `P360_RPC_Callout_Access`                                                      | `P360_RPC_Callout_Access`                                                 |
| `Named_Credential_Name__c` | `P360AaregIntegrationTest`                                                     | `P360AaregIntegrationProd`                                                |
| `Use_Mock_Transport__c`    | `false`                                                                        | `false`                                                                   |
| `Rpc_Client_Class__c`      | tom                                                                            | tom                                                                       |
| `Send_Flat_Body__c`        | avgjerast i SIT2-røyktest                                                      | same verdi som verifisert i SIT2                                          |

Credentials blir oppretta manuelt og ligg ikkje i pakka. Ulike Named
Credential-namn skil dei planlagde oppsetta, men er ikkje i seg sjølve ei
sperre mot produksjonskall. Ein sandbox-kopi kan ha med seg innstillingar frå
kjelda. Ein autorisert person må kontrollere både vald Named Credential og
faktisk endepunkt i miljøet før callouts eller prosessering blir aktiverte.

### Scratch-oppsett for P360-saksvising

P360-saksvisinga i Arbeidsforhold Admin kallar P360 som den innlogga brukaren.
I tillegg til principal-tilgangen for integrasjonsbrukaren må
`AAREG_Admin_P360_Read` ha tilgang til same principal. Credential og
principal-tilgangen er org-spesifikke og blir ikkje lagra i pakka.

Etter at External Credential og Named Credential er oppretta i
`crm-arbeidsforhold` scratch-org, køyr:

```bash
npm run admin:scratch -- p360-principal
```

Kommandoen verifiserer scratch-målet, viser deploy-preview og deployar deretter
ein mellombels kopi av `AAREG_Admin_P360_Read` frå repoet med principal-tilgang.
Han flettar ikkje inn andre endringar som berre finst i orgen. Vurder kjelda og
eventuelle org-lokale tilpassingar før kommandoen blir køyrd: preview og deploy
skjer i same køyring utan interaktiv pause. Køyr han på nytt etter seinare deploy av
admin-metadata. SIT2-oppsettet er omtalt i
[runbooken](../../operations/p360-sit2-oppsett-runbook.md).

## Slik går eit kall

```mermaid
sequenceDiagram
    participant Job as P360_ArchiveJobWorker
    participant Adapter as P360_ArchiveAdapter
    participant Client as P360_RpcClient
    participant NC as Named Credential<br/>P360AaregIntegration{Test|Prod}
    participant EC as External Credential<br/>P360AaregIntegration
    participant Entra as Entra ID
    participant P360 as Public 360 SIF RPC

    Job->>Adapter: archive(request)
    Adapter->>Client: send(CaseService, CreateCase, {"parameter":{...}})
    Client->>Client: les Named_Credential_Name__c og Send_Flat_Body__c
    Client->>NC: POST callout:P360AaregIntegrationTest/CaseService/CreateCase
    NC->>EC: hent token for principal P360 AAREG System
    EC->>Entra: client credentials (Basic)
    Entra-->>EC: access token
    NC->>P360: POST .../SI.Data.RPC/SI.Data.RPC/CaseService/CreateCase<br/>Authorization, authkey, clientid
    P360-->>Client: 200 {"Successful":true,"CaseNumber":"26/00042"}
    Client-->>Adapter: P360_RpcResponse
    Adapter-->>Job: success, saksnummer
```

`P360_RpcClient` set aldri `Authorization`, `authkey` eller `clientid`.
Desse kjem frå Named Credential og External Credential.

## Feilhandtering

| Situasjon                         | Unntak                         | Jobbstatus                                  |
| --------------------------------- | ------------------------------ | ------------------------------------------- |
| Named Credential ikkje sett       | `P360_ConfigException`         | `Manual Review`                             |
| Andre feil som nemner credential  | `P360_ConfigException`         | `Manual Review`                             |
| HTTP 401/403                      | `P360_AuthenticationException` | `Manual Review`                             |
| HTTP 408, 429, 5xx                | `P360_RetryableException`      | `Failed` med ny forsøkstid                  |
| Kjende tilkoplingsfeilsignal      | `P360_RetryableException`      | `Failed` med ny forsøkstid                  |
| Read timeout                      | `P360_TimeoutException`        | `Manual Review`. Sjekk P360 før nytt forsøk |
| `Successful=false` eller anna 4xx | `P360_ContractException`       | `Manual Review`                             |
| Andre callout-feil                | `P360_TransportException`      | `Manual Review`                             |

Klassifiseringa av callout-feil byggjer på kjende tekstsignal frå Salesforce;
timeout og kjende tilkoplingssignal blir sjekka før `credential`.
Manglande principal-tilgang blir ikkje nødvendigvis gjenkjend som
`P360_ConfigException` dersom feilmeldinga ikkje inneheld `credential`.

Ved retrybar feil tillèt workeren fem forsøk totalt. I normal automatisk
flyt er ventetidene mellom forsøka 1, 5, 15 og 60 minutt; den femte
listeverdien på 360 minutt blir ikkje brukt med den gjeldande grensa. Ved femte
feil går jobben til `Manual Review`.

## Body-format

SIF-dokumentasjonen og serialiseringa vår brukar `{"parameter":{...}}`. NKS
og Avvik sender innhaldet utan konvolutt. `Send_Flat_Body__c` vel format utan
kodeendring. Det første `ping` og `findCase` i SIT2 avgjer kva tenanten
godtek. Sjå [SIT2-runbooken](../../operations/p360-sit2-oppsett-runbook.md).

## Opne avklaringar

- P360-teamet: `authkey` og `clientid` for Aa-registeret, stadfesting av
  `DefaultValueSet` `Aa-registerSalesForce` og body-format.
- Entra: appregistrering, klienthemmelegheit og scope for P360.
- Team Platforce: godkjenning av produksjonsoppsettet.

Sporast i [SIT2-oppsett](https://github.com/navikt/crm-arbeidsforhold/issues/1324),
[produksjonsoppsett](https://github.com/navikt/crm-arbeidsforhold/issues/1325)
og [RPC-avklaring](https://github.com/navikt/crm-arbeidsforhold/issues/1017).
