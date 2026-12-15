# P360 Named Credentials

Denne mappa dokumenterer Named Credentials for kall mot P360. Ingen
Named Credential-metadata er lagra her; oppsettet blir gjort per miljø.

Named Credentials skal brukast for å konfigurere endpoint og autentiseringsoppsett for P360-kall på ein trygg og miljøstyrt måte.

## Ansvar

Named Credentials skal støtte:

- trygg endpoint-konfigurasjon
- miljøskilje mellom test og produksjon
- bruk saman med External Credentials
- kall frå Apex utan hardkoda URL-ar og secrets

## Skal ikkje

Named Credentials skal ikkje:

- brukast saman med hardkoda secrets i Apex
- innehalde verdiar som burde styrast via sikker credential-konfigurasjon
- blandast med use case-logikk

## Typiske metadata

Ingen. Named Credentials for Aa-registeret blir oppretta manuelt per miljø:

```text
P360AaregIntegrationTest   (nav-test.public360online.com)
P360AaregIntegrationProd   (nav.public360online.com)
```

Sjå [P360 credentials og callout](../../../../docs/integrations/p360/credentials-og-callout.md).

## Apex-regel

Apex-kode skal bruke Named Credential-alias, ikkje hardkoda endpoint.

Eksempel på prinsipp:

```text
callout:P360AaregIntegrationTest/CaseService/CreateCase
```

`P360_RpcClient` les namnet frå `P360_Integration_Setting__c.Named_Credential_Name__c`.

## Miljøstyring

Sjølve Named Credential-recorden blir ikkje oppretta via kjeldekontrollert metadata i dette repoet, sidan oppsettet er miljøspesifikt og knytt til sensitiv External Credential-konfigurasjon. Kva Named Credential-namn Apex skal bruke, blir styrt via Custom Setting `P360_Integration_Setting__c` (`objects/P360_Integration_Setting__c/`), som er data og ikkje blir overskriven av deploy.

Scratch-orgar og sandkasser kan bruke stub for arkivadapteren ved å setje
`P360_Integration_Setting__c.Use_Mock_Transport__c = true`. Dette er ein
eksplisitt modus, ikkje ein automatisk fallback ved transportfeil.
`P360_ConnectivityCheck` brukar likevel den verkelege RPC-klienten uavhengig
av mock-innstillinga. Kontroller mål og tilkopling før røyktesten; han kan
gjere eit eksternt kall. Produksjon skal bruke `false` og krev då Named
Credential + External Credential.

## Oppsett

- SIT2: [SIT2-runbook](../../../../docs/operations/p360-sit2-oppsett-runbook.md)
- Produksjon: [produksjonsrunbook](../../../../docs/operations/p360-prod-oppsett-runbook.md)

## Drift

Endringar i Named Credential må koordinerast med:

- miljø
- Entra ID-oppsett
- P360-endepunkt
- External Credential
- CI/CD og deployment
