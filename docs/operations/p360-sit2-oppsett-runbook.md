# Runbook: P360-oppsett for Aa-registeret i SIT2

| Felt              | Verdi                                                                                 |
| ----------------- | ------------------------------------------------------------------------------------- |
| Mål               | Aa-registeret i SIT2 kan kalle Public 360-test gjennom eigne credentials              |
| Issue             | [#1324](https://github.com/navikt/crm-arbeidsforhold/issues/1324)                     |
| Utførast av       | Utviklar i Team Arbeidsforhold med admin i SIT2                                       |
| Godkjenning       | Team Arbeidsforhold. Agentar treng ny, eksplisitt godkjenning for kvar SIT2-handling  |
| Bakgrunn          | [P360 credentials og callout](../integrations/p360/credentials-og-callout.md)         |
| Føresetnad i kode | Pakkeversjon med `P360_RpcClient`-transport og `P360_ConnectivityCheck` er installert |

> Lim aldri inn klienthemmelegheit, `authkey`, `clientid` eller tokenar i
> issues, PR-ar, Slack eller denne runbooken. Evidens skal berre vise utfall,
> statuskodar og tidspunkt.

## 0. Før du startar

Skaff desse verdiane gjennom ein sikker kanal:

| Verdi                                                         | Frå          |
| ------------------------------------------------------------- | ------------ |
| Entra tenant-ID                                               | Entra / Nais |
| Klient-ID og klienthemmelegheit for Aa-registeret si P360-app | Entra        |
| Scope for P360-test                                           | P360-teamet  |
| `authkey` og `clientid` for P360-test                         | P360-teamet  |
| Stadfesting av `DefaultValueSet` `Aa-registerSalesForce`      | P360-teamet  |

Kontroller at du er i SIT2: **Setup → Company Information** skal vise
sandboxnamnet, og URL-en skal innehalde `--sit2` eller tilsvarande
sandboxprefiks.

## 1. External Credential

**Setup → Named Credentials → External Credentials → New**

| Felt                                    | Verdi                                                             |
| --------------------------------------- | ----------------------------------------------------------------- |
| Label                                   | `P360 AAREG Integration`                                          |
| Name                                    | `P360AaregIntegration`                                            |
| Authentication Protocol                 | OAuth 2.0                                                         |
| Authentication Flow Type                | Client Credentials with Client Secret Flow                        |
| Identity Provider URL                   | `https://login.microsoftonline.com/<tenant-id>/oauth2/v2.0/token` |
| Scope                                   | scope frå P360-teamet                                             |
| Pass client credentials in request body | av (same som NKS: Basic)                                          |

Set **Additional Status Codes for Token Refresh** til `403`. P360 svarar med
403 når tokenet er utløpt, og Salesforce hentar då nytt token og prøver kallet
på nytt. Metadata-namnet er parameteren `AdditionalRefreshStatusCode` med
verdien `403`.

Under **Principals → New**:

| Felt           | Verdi               |
| -------------- | ------------------- |
| Parameter Name | `P360 AAREG System` |
| Sequence       | 1                   |
| Client ID      | klient-ID frå Entra |
| Client Secret  | klienthemmelegheit  |

Legg i tillegg til to **Authentication Parameters** på principalen, slik at
P360-nøklane blir lagra kryptert:

| Name       | Value                      |
| ---------- | -------------------------- |
| `authkey`  | `authkey` frå P360-teamet  |
| `clientid` | `clientid` frå P360-teamet |

## 2. Named Credential

**Setup → Named Credentials → New**

| Felt                          | Verdi                                                                          |
| ----------------------------- | ------------------------------------------------------------------------------ |
| Label                         | `P360 AAREG Integration Test`                                                  |
| Name                          | `P360AaregIntegrationTest`                                                     |
| URL                           | `https://nav-test.public360online.com/Biz/v2/api/call/SI.Data.RPC/SI.Data.RPC` |
| Enabled for Callouts          | på                                                                             |
| External Credential           | `P360AaregIntegration`                                                         |
| Generate Authorization Header | på                                                                             |
| Allow Formulas in HTTP Header | på                                                                             |
| Allow Formulas in HTTP Body   | av                                                                             |

**Custom Headers → New**:

| Name       | Value                                          |
| ---------- | ---------------------------------------------- |
| `authkey`  | `{!$Credential.P360AaregIntegration.authkey}`  |
| `clientid` | `{!$Credential.P360AaregIntegration.clientid}` |

Merk: NKS i produksjon har headerverdiane rett i Named Credential. Formlar mot
External Credential held nøklane krypterte og skjulte for alle som berre kan
sjå Named Credential.

## 3. Principal-tilgang

1. **Setup → Permission Sets → P360 RPC Callout Access → External Credential Principal Access → Edit**.
2. Legg til `P360AaregIntegration - P360 AAREG System`.
3. Tildel `P360 RPC Callout Access` til:
    - brukaren som køyrer den planlagde arkivjobben,
    - personen som køyrer røyktesten i steg 5.
4. Når P360-saksvising i Arbeidsforhold Admin skal brukast, legg same principal
   til `AAREG_Admin_P360_Read`. Settet ligg i admin-PSG-ane og gir dei
   innlogga brukarane principal-tilgang utan å tildele dei
   `P360_RPC_Callout_Access`.

## 4. Integrasjonsinnstilling

**Setup → Custom Settings → P360 Integration Setting → Manage → Edit (org default)**

| Felt                       | Verdi                                    |
| -------------------------- | ---------------------------------------- |
| `Named_Credential_Name__c` | `P360AaregIntegrationTest`               |
| `Use_Mock_Transport__c`    | `false`                                  |
| `Rpc_Client_Class__c`      | tom                                      |
| `Send_Flat_Body__c`        | `false` (blir avgjort i steg 6)          |
| `External_System__c`       | tom eller verdi stadfesta av P360-teamet |

Ikkje slå på arkivprosesseringa (`P360_Archive_Processing`) enno.

## 5. Røyktest: tilkopling

Køyr i **Developer Console → Execute Anonymous** som ein brukar med
`P360 RPC Callout Access`:

```apex
System.debug(LoggingLevel.ERROR, JSON.serialize(new P360_ConnectivityCheck().ping()));
```

| Resultat (`outcome`)           | Tyding og tiltak                                                                      |
| ------------------------------ | ------------------------------------------------------------------------------------- |
| `OK`                           | Tilkopling, token og P360-nøklar fungerer. Gå til steg 6                              |
| `P360_ConfigException`         | Innstilling manglar, eller brukaren manglar principal-tilgang. Kontroller steg 3 og 4 |
| `P360_AuthenticationException` | Token eller `authkey`/`clientid` er avvist. Kontroller steg 1, 2 og verdiane frå P360 |
| `P360_RetryableException`      | Nettverk eller DNS. Prøv igjen og kontroller URL                                      |
| `HTTP_ERROR` med 404           | Feil sti i URL. Skal slutte på `/SI.Data.RPC/SI.Data.RPC`                             |
| `P360_UNSUCCESSFUL`            | P360 svarte, men avviste kallet. Prøv steg 6 med motsett body-format                  |

Lim inn heile JSON-resultatet (det inneheld ikkje responsinnhald) i
[#1324](https://github.com/navikt/crm-arbeidsforhold/issues/1324).

Merk: søknad, vedtak og avtale blir sende som HTML. Kontroller i P360 at
dokumentet er lesbart, og noter om P360 har konvertert det til PDF/A. Sjå
[#1329](https://github.com/navikt/crm-arbeidsforhold/issues/1329).

## 6. Røyktest: body-format

Slå opp ei kjend testsak i P360-test, til dømes ei sak NKS har oppretta:

```apex
System.debug(LoggingLevel.ERROR, JSON.serialize(new P360_ConnectivityCheck().findCase('<YY/NNNNN>')));
```

- `OK` med `totalCount` 1: formatet med `parameter`-konvolutt fungerer. La
  `Send_Flat_Body__c = false` stå.
- `P360_UNSUCCESSFUL` eller `totalCount` 0 for ei sak som finst: set
  `Send_Flat_Body__c = true` og køyr på nytt.
- Dokumenter kva verdi som verka, i issuet. Same verdi skal brukast i
  produksjon.

## 7. Kontrollert ende-til-ende-test

Gjer dette berre etter avtale med P360-teamet, fordi det opprettar ei sak i
P360-test. Flagget gjeld heile orgen: kontroller og isoler andre køar,
schedularar og pågåande jobbar før det blir slått på:

1. Slå på `P360_Archive_Processing` i SIT2.
2. Send inn éin søknad med syntetiske data frå testbrukar.
3. Følg arkivjobben (`P360_Archive_Job__c`) til `Succeeded`, og kontroller at
   `Access_Request__c.P360_Case_Number__c` er sett.
4. Kontroller saka og dokumentet i P360-test saman med P360-teamet.
5. Slå av `P360_Archive_Processing` igjen dersom vidare testing ikkje er avtalt.

Kundebreva har ein eigen brytar, `AAREG_Customer_Letter_Copies`. Følg rekkjefølgja i
[Aktivering, brytarar og migrering](../integrations/p360/aktivering-og-migrering.md#rekkjefølgje-for-aktivering).

## Rollback

1. Set `Named_Credential_Name__c` til tom eller `Use_Mock_Transport__c = true`.
2. Slå av `P360_Archive_Processing`.
3. Fjern principal-tilgangen frå `P360 RPC Callout Access`.
4. Slett Named Credential og External Credential dersom oppsettet skal fjernast.
5. Be Entra-eigaren rotere klienthemmelegheita dersom ho kan vere eksponert.

Ein worker som alt har passert flagg- eller konfigurasjonskontrollen, kan
fullføre. Kontroller køyringar og eventuell ekstern effekt før rollback blir
rekna som fullført.

## Evidens

Registrer i [#1324](https://github.com/navikt/crm-arbeidsforhold/issues/1324):
dato, kven som utførte, resultat frå steg 5 og 6, valt `Send_Flat_Body__c`, og
eventuelt jobb-ID og P360-saksnummer frå steg 7.
