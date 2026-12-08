# Kontakt, ACR og e-post i portalutvidelsen

**Oppdatert:** 7. desember 2026. **Status:** Besluttet kontaktmodell; åpen
anvendelse i støtte- og meldingsflyten.

## Besluttet og observert

Gjenbruk [kontaktmodellspesifikasjonen](../../.github/specs/aareg-contact-model.md),
[ADR-0006](../adr/0006-kontaktmodell-ein-kontakt-acr-og-roller.md) og
[ADR-0007](../adr/0007-kontaktpunkt-i-eige-objekt.md). Oppdragsgiver har godkjent
modellretningen for denne oppgaven; ADR-enes formelle status er et eget avstemmingspunkt.

- Domenekontakt identifiseres av innlogget portalbruker, ikke e-postmatching.
- ACR knytter kontakten til en organisasjon. Den dokumenterer ikke i seg selv
  aktuell fullmakt eller rettighet. Velgeren kommer fra Altinn, ikke ACR.
- Standard `AccountContactRelation.Roles` skal ikke brukes.
- Privat og organisasjonsspesifikk adresse ligger på `AAREG_Contact_Point__c`.
  Ingen adresse brukes som fallback for en annen kontekst.
- `RelatedContact__c.Role__c` beskriver deltakelse i søknad, ikke portalrolle.
- `User.ContactId`, `User.Email`, Person Account og KRR endres ikke.

## Hva som må gjøres for brukerstøtte

[AAREG_createSupportContact](../../force-app/main/default/flows/AAREG_createSupportContact.flow-meta.xml)
matcher fortsatt Contact på organisasjon og e-post.
[Støttevarslingen](../../force-app/main/default/flows/AAREG_SupportSendNotificationToUser.flow-meta.xml)
bruker `Inquiry.ContactId__c` som mål for e-postkøen. Kontaktmodellens søknadsresolver
gjør ikke støtteflyten automatisk kontaktpunktbasert.

Anbefalt videre arbeid:

1. Finn domenekontakten fra innlogget bruker på serveren.
2. Velg kontaktpunkt for servervalidert kontekst.
3. Krev adresse hvis riktig kontaktpunkt mangler; ikke bruk organisasjonsadresse
   for privat henvendelse eller omvendt.
4. Avklar om meldingsadressen er et øyeblikksbilde ved innsending eller den aktuelle
   adressen ved senere varsling. Denne kommunikasjonsbeslutningen er fortsatt åpen.
5. Avgrens Flow-grenene slik at eksisterende og skjermede brukere beholder godkjent
   eldre flyt. Ikke la e-postmatching overta identitetsbindingen i ny personflyt.

## Erstattede alternativer

Den tidligere anbefalingen om `Contact.Email`/PersonEmail som master, ny
`AAREG_PersonEmail__c`, rolleklassifisering i ACR og ny generell kontaktkonteksttjeneste
er ikke gjeldende implementeringsplan. Den finnes i
[originaldokumentet](archive/2026-12-07/acr-email-handling.md).
Gjenbruk eksisterende service og profilkontroller fremfor en konkurrerende modell.

Se [åpne kommunikasjonsbeslutninger](open-questions.md) og
[teknisk spesifikasjon](proposed-changes.md).
