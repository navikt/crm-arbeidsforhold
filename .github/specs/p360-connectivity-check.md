---
slug: p360-connectivity-check
status: completed
jira-epic: CRMAAREG-180
jira-related-subtask: CRMAAREG-183
github-issue: 1323
---

# P360 connectivity check

## Problem statement

Etter manuelt credential-oppsett i SIT2 eller produksjon treng vi ein trygg måte å bevise at miljøet når P360, utan å opprette saker og utan å dele responsinnhald.

## Desired outcome

Ein person med `P360_RPC_Callout_Access` kan køyre éi linje anonymous Apex og få eit resultat som kan limast inn i eit issue.

## Acceptance criteria

- `new P360_ConnectivityCheck().ping()` kallar `CaseService/Ping` gjennom den ekte `P360_RpcClient`, aldri mock eller scratch-klient.
- `findCase('YY/NNNNN')` kallar `CaseService/GetCases` med berre saksnummeret; andre format blir avviste før callout.
- Resultatet har `operation`, `statusCode`, `successful`, `totalCount`, `outcome`, `retryable` og `durationMilliseconds`.
- `outcome` er `OK`, `P360_UNSUCCESSFUL`, `HTTP_ERROR`, `UNREADABLE_RESPONSE` eller namnet på P360-unntaket.
- Resultatet inneheld aldri responsbody, saksinnhald eller P360-feiltekst.

## Behavioural test seam

`P360_ConnectivityCheck.ping()` og `findCase(String)` med `P360_FakeSifServer`. Testklasse: `P360_ConnectivityCheckTest`.

## Implementation decisions

- Berre leseoperasjonar.
- Klassen er tilgjengeleg via `P360_RPC_Callout_Access`.

## Out of scope

Automatisk overvaking eller planlagd helsesjekk.
