---
slug: p360-archive-end-to-end-tests
status: completed
jira-epic: CRMAAREG-295
github-issue: 1323
---

# P360 archive end-to-end tests

## Problem statement

Eksisterande arbeidartestar brukte ein fangande RPC-klient, så HTTP-transport, serialisering, adapterklassifisering og retry-reglar var ikkje testa saman.

## Desired outcome

Lesbare scenario i scratch-org viser kva som skjer frå innsending til arkivresultat, med ekte kode i alle lag unntatt nettverket.

## Acceptance criteria

- Kvart scenario er skrive som Given / When / Then.
- Søknaden blir send inn av ein community-brukar via `AAREG_ApplicationController.processApplication`.
- Arbeidaren køyrer som Queueable (`System.enqueueJob`) for ein minimum-access-brukar med behandlings- og callout-tilgang.
- Scenario:
  - P360 svarar normalt: jobben er `Succeeded`, P360 får `CreateCase` og deretter `CreateDocument`, og saksnummeret blir skrive til tilgangsførespurnaden.
  - 503: jobben er `Failed` med ny forsøkstid, og ingen dokument blir sende.
  - P360 avviser med persondata i feilen: `Manual Review`, og feilteksten blir ikkje lagra.
  - 401: `Manual Review` med `P360_AuthenticationException`.
  - Read timeout: `Manual Review` med `P360_TimeoutException`, utan automatisk retry.
  - Flat body: P360 får ingen `parameter`-konvolutt.

## Behavioural test seam

Innsending via controller, deretter `P360_ArchiveJobClaimService` og `P360_ArchiveJobWorker`, med `P360_FakeSifServer` bak Named Credential `P360AaregIntegrationTest`. Testklasse: `P360_ArchiveEndToEndTest`.

## Implementation decisions

- `P360_FakeSifServer` er ein gjenbrukbar `HttpCalloutMock` som hugsar requestane og kan simulere 503, avvising, vilkårleg status, timeout og callout-feil per operasjon.
- All DML skjer før `System.Test.startTest()`, slik at callouts startar i ein rein transaksjon som i drift.

## Out of scope

Kall mot ekte P360-test. Det blir gjort med connectivity check etter SIT2-runbooken.
