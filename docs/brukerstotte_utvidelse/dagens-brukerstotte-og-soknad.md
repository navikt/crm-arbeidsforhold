# Dagens brukerstøtte og søknadsflyt

**Avstemt:** 7. desember 2026.
Den detaljerte gamle analysen finnes i
[arkivet](archive/2026-12-07/dagens-brukerstotte-og-soknad.md).

## Eksisterende modell

- Gammel organisasjonsflyt og nye portalkomponenter finnes samtidig.
- Organisasjonsroller bruker fortsatt `LastUsedOrganization__c` som
  overgangskontekst for eksisterende undersider.
- Rolle- og capabilitymetadata ligger i kontaktmodellområdet.
  Partner kopierer arbeidsgivers ressurser; privat har ingen tjenestecapabilities.
- Støtteskjemaet bruker gammel utkastopprettelse, mens redigering/ferdigstilling
  og filberikelse delvis kaller MessageUploadService-validering.
- Trådlisten og støtte-/trådflowene er fortsatt organisasjonsorienterte.
- Søknadens kontaktmodell/skyggejobb og recipient gjør ikke støttevarsling
  eller personlig dialog ferdig.

Det er feil å videreføre at all tilgangskontroll bare finnes på forsiden.
Det er også feil å erklære at alle operative kall allerede er sikret.

## Gjeldende detaljgrunnlag

Se [situasjonsanalysen](current-implementation.md) for konkrete kilder og
[teknisk spesifikasjon](proposed-changes.md) for grensekontrakter.
[Kontakt-/e-postgrunnlaget](acr-email-handling.md) beskriver godkjent modell.

Arbeidsgiverflyten bevares og fullføres i L1, partnerpolicy i L2 og personlig
støtte/dialog i L3–L4. Ingen framtidig rolle, ny portal eller konkurrerende
kontaktmodell inngår i dette oppdraget.
