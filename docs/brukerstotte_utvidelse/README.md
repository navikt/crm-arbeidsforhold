# Utvidelse av brukerportalen for Aa-registeret

Oppdatert 7. desember 2026 etter gjennomgang av dagens branch. Arbeidet omfatter analyse,
verifisering og dokumentasjon, ikke implementering eller aktivering av nye tjenester.

## Les dette først

| Leveranse                                                  | Gjeldende dokument                                              |
| ---------------------------------------------------------- | --------------------------------------------------------------- |
| Mål, besluttet modell og avgrensning                       | [Oversikt](overview.md)                                         |
| A: Situasjonsanalyse og endringer fra main                 | [Dagens implementasjon](current-implementation.md)              |
| B: Implementert, delvis implementert og manglende          | [Gap-analyse](gap-analysis.md)                                  |
| C: Kontrakter, berørte filer og feature toggles            | [Teknisk løsningsspesifikasjon](proposed-changes.md)            |
| D: Små leveranser med avhengigheter og akseptansekriterier | [Implementeringsplan](implementation-plan.md)                   |
| Forslag til Epics, Stories og Tasks                        | [Jira-forslag](jira-forslag.md)                                 |
| Beslutninger som fortsatt kreves                           | [Avklaringer](open-questions.md)                                |
| Risiko og testkrav                                         | [Risiko og testing](risks-and-testing.md)                       |
| Faktisk utførte kontroller og org-begrensninger            | [Verifisering](verifisering.md)                                 |
| Kontakt, ACR og adresser                                   | [Kontakt- og e-postmodell](acr-email-handling.md)               |
| Gate før hver implementeringsleveranse                     | [Klargjøringssjekkliste](implementation-readiness-checklist.md) |
| Regler for videre agentarbeid                              | [Agent-instruks](agent-instruks.md)                             |
| Hva som er erstattet i dokumentasjonen                     | [Endrings- og beslutningslogg](decision-log.md)                 |

## Status og kildeprioritet

- **Besluttet:** Kontaktmodellen behandles som godkjent etter oppdragsgivers uttrykkelige
  avklaring. [Kontaktmodellspesifikasjonen](../../.github/specs/aareg-contact-model.md)
  beskriver modellen. ADR-0006/0007/0008 har fortsatt formell status «Foreslått» i repoet;
  dette er et dokumentasjonsavvik, ikke en invitasjon til å velge en annen modell.
- **Observert:** Portal, rollesider, rollemetadata, tilgangstjeneste og kontaktpunkt finnes
  allerede i kodebasen. Det beviser ikke at de er deployert eller aktive i scratch-org.
- **Anbefalt:** Fullfør disse grensene i små leveranser. Ikke bygg en parallell portal.
- **Verifisert i scratch:** 3 roller, 16 capabilities, 5 støtteflows og relevante
  Apex-kilder er avstemt. 68 Apex-tester er bestått. Alle 9 flagg er på i scratch
  uten pilotpermission, og 2 permission-avvik er dokumentert.
  Dette er ikke full login-/viewer-/filverifisering; se [rapporten](verifisering.md).
- **Uavklart:** Partnerens autoritative rettighetskilde, detaljert meldingsscope og
  enkelte operasjonsrettigheter. Dokumentnavn som inneholder «godkjent» er ikke
  godkjenningsbevis når innholdet fortsatt sier «For avklaring».

Denne oppdaterte dokumentpakken erstatter eldre situasjonsbeskrivelser og planer i denne
mappen. Den endrer ikke domenebeslutninger, rettigheter, kode eller metadata.

## Historikk

[Originalene fra før oppdateringen](archive/2026-12-07/README.md) er bevart byte-for-byte
etter godkjenning. De beskriver tidligere vurderinger, ikke gjeldende implementeringskrav.
Arkivets relative lenker må leses i den opprinnelige filens kontekst.

De fem detaljerte avklaringsskjemaene er fortsatt arbeidsgrunnlag, ikke vedtak.
Bruk [det oppdaterte beslutningsregisteret](open-questions.md) til å skille allerede
besluttet kontaktmodell fra gjenstående tilgangs- og meldingsbeslutninger.
