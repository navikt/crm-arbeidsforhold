# P360 External Credentials

Denne mappa dokumenterer External Credentials for autentisering mot P360 og
Entra ID. Ingen External Credential-metadata er lagra her; oppsettet blir gjort
per miljø.

External Credentials skal støtte trygg autentisering utan at secrets hardkodast i Apex.

## Ansvar

External Credentials skal støtte:

- autentisering mot P360
- integrasjon med Entra ID der relevant
- principal-konfigurasjon
- sikker handtering av credentials
- miljøstyrt autentisering

## Skal ikkje

External Credentials skal ikkje:

- innehalde use case-logikk
- brukast til å lagre forretningskonfigurasjon
- erstatte P360-kodeverk eller mappingmetadata

## Typiske metadata

Ingen. External Credential `P360AaregIntegration` (OAuth 2.0 Client Credentials,
named principal `P360 AAREG System`) blir oppretta manuelt per miljø. Principalen
held òg `authkey` og `clientid` som krypterte Authentication Parameters.

Sjå [P360 credentials og callout](../../../../docs/integrations/p360/credentials-og-callout.md),
[SIT2-runbook](../../../../docs/operations/p360-sit2-oppsett-runbook.md) og
[produksjonsrunbook](../../../../docs/operations/p360-prod-oppsett-runbook.md).

## Drift

Endringar må koordinerast med:

- Named Credential
- Entra ID-appregistrering
- P360-endepunkt
- tilgangsstyring
- sikkerheitsansvarlege
