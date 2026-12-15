# Runbook: P360-oppsett for Aa-registeret i produksjon

| Felt        | Verdi                                                                                                                                      |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| Mål         | Aa-registeret i produksjon kan arkivere i Public 360 produksjon                                                                            |
| Issue       | [#1325](https://github.com/navikt/crm-arbeidsforhold/issues/1325)                                                                          |
| Utførast av | Menneske med produksjonsadmin. **Agentar skal aldri utføre eller lese noko i produksjon**                                                  |
| Godkjenning | Team Platforce må godkjenne før start og verifisere etterpå                                                                                |
| Føresetnad  | [SIT2-runbooken](p360-sit2-oppsett-runbook.md) er fullført med evidens i [#1324](https://github.com/navikt/crm-arbeidsforhold/issues/1324) |
| Bakgrunn    | [P360 credentials og callout](../integrations/p360/credentials-og-callout.md)                                                              |

> Lim aldri inn klienthemmelegheit, `authkey`, `clientid` eller tokenar i
> issues, PR-ar, Slack eller denne runbooken.

## 0. Godkjenning og førebuing

- [ ] Team Platforce har godkjent endringa i [#1325](https://github.com/navikt/crm-arbeidsforhold/issues/1325).
- [ ] Produksjonsverdiar er mottekne gjennom sikker kanal: Entra klient-ID og
      klienthemmelegheit, scope, `authkey` og `clientid` for produksjon.
- [ ] P360-teamet har stadfesta `DefaultValueSet` og at Aa-registeret kan
      opprette saker i produksjonsarkivet.
- [ ] `Send_Flat_Body__c`-verdien frå SIT2 er kjend.
- [ ] Installert pakkeversjon i produksjon inneheld `P360_ConnectivityCheck`.

## 1. External Credential

Same oppsett som i SIT2-runbooken steg 1, med produksjonsverdiar:

| Felt                      | Verdi                                                             |
| ------------------------- | ----------------------------------------------------------------- |
| Name                      | `P360AaregIntegration`                                            |
| Identity Provider URL     | `https://login.microsoftonline.com/<tenant-id>/oauth2/v2.0/token` |
| Scope                     | produksjonsscope frå P360-teamet                                  |
| Principal                 | `P360 AAREG System` med produksjonsnøklar                         |
| Authentication Parameters | `authkey` og `clientid` for produksjon                            |

Set **Additional Status Codes for Token Refresh** til `403`, som i SIT2.

Ikkje gjenbruk `P360NKSIntegration` eller `P360AvvikIntegration`.

## 2. Named Credential

| Felt                          | Verdi                                                                                                                  |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| Label                         | `P360 AAREG Integration Prod`                                                                                          |
| Name                          | `P360AaregIntegrationProd`                                                                                             |
| URL                           | `https://nav.public360online.com/Biz/v2/api/call/SI.Data.RPC/SI.Data.RPC`                                              |
| External Credential           | `P360AaregIntegration`                                                                                                 |
| Generate Authorization Header | på                                                                                                                     |
| Allow Formulas in HTTP Header | på                                                                                                                     |
| Custom Headers                | `authkey` = `{!$Credential.P360AaregIntegration.authkey}`, `clientid` = `{!$Credential.P360AaregIntegration.clientid}` |

## 3. Principal-tilgang

Legg `P360AaregIntegration - P360 AAREG System` til i `P360 RPC Callout Access`.
Tildel permission settet berre til brukaren som køyrer arkivjobben, og
mellombels til personen som køyrer røyktesten. Fjern det frå personen etter
steg 5.

## 4. Integrasjonsinnstilling

| Felt                       | Verdi                      |
| -------------------------- | -------------------------- |
| `Named_Credential_Name__c` | `P360AaregIntegrationProd` |
| `Use_Mock_Transport__c`    | `false`                    |
| `Rpc_Client_Class__c`      | tom                        |
| `Send_Flat_Body__c`        | verdien verifisert i SIT2  |

`P360_Archive_Processing` skal framleis vere av.

## 5. Røyktest

```apex
System.debug(LoggingLevel.ERROR, JSON.serialize(new P360_ConnectivityCheck().ping()));
```

Forventa `outcome` er `OK`. Sjå tabellen i SIT2-runbooken steg 5 ved andre
utfall. Lim inn JSON-resultatet i
[#1325](https://github.com/navikt/crm-arbeidsforhold/issues/1325).

`findCase` skal berre brukast med eit saksnummer P360-teamet har gitt for
formålet.

## 6. Aktivering

Aktivering av arkivprosessering er ei eiga avgjerd og er ikkje del av denne
runbooken. Sjå [P360 utrulling](../../.github/specs/p360-mainline-rollout.md).

Rekkjefølgja for brytarane, migreringa og kundebreva står i
[Aktivering, brytarar og migrering](../integrations/p360/aktivering-og-migrering.md#rekkjefølgje-for-aktivering).

## Etter sandbox-refresh

Ein sandbox som er kopiert frå produksjon, kan arve både
`P360AaregIntegrationProd` og `Named_Credential_Name__c = P360AaregIntegrationProd`.
Då kan han i verste fall opprette saker i produksjonsarkivet. Etter kvar refresh:

1. Set `Named_Credential_Name__c` til `P360AaregIntegrationTest` eller tom.
2. Kontroller at `P360AaregIntegrationProd` ikkje finst i sandboxen, eller
   slett han.
3. Kontroller at `P360_Archive_Processing` er av til testoppsettet er klart.

Legg desse stega inn i den faste sandbox-refresh-sjekklista.

## Rollback

1. Slå av `P360_Archive_Processing` dersom han er på.
2. Set `Named_Credential_Name__c` til tom. Standardklienten kan då ikkje
   starte nye kall utan ei gyldig innstilling; kontroller òg vald klient og
   køyringar som alt har passert flagg- eller konfigurasjonskontrollen.
3. Fjern principal-tilgangen frå `P360 RPC Callout Access`.
4. Roter klienthemmelegheit og P360-nøklar dersom dei kan vere eksponerte.

Å slå av flagget stoppar ikkje nødvendigvis ein worker som alt køyrer. Følg
med på køyringar og eventuell ekstern effekt før rollback blir rekna som fullført.

## Evidens

Registrer i [#1325](https://github.com/navikt/crm-arbeidsforhold/issues/1325):
godkjenning frå Team Platforce, dato, kven som utførte, resultatet frå steg 5,
og Team Platforce si verifisering.
