# Kontaktmodell for Aa-registeret

Éin varig kontakt per person. Kontakten er knytt til organisasjonar med ACR og til søknader med
rolle. Ho har éi privat e-postadresse og éi adresse per organisasjon, utan fallback mellom dei.

## Gjeldande dokument

| Dokument                                                              | Innhald                                                   |
| --------------------------------------------------------------------- | --------------------------------------------------------- |
| [Spesifikasjon](../../../.github/specs/aareg-contact-model.md)        | Avgjerder, datamodell, brytarar, krav, migrering og test. |
| [ADR-0006](../../adr/0006-kontaktmodell-ein-kontakt-acr-og-roller.md) | Arkitekturavgjerda og alternativa.                        |
| [ADR-0007](../../adr/0007-kontaktpunkt-i-eige-objekt.md)              | Adresser i eige kontaktpunktobjekt.                       |
| [ADR-0008](../../adr/0008-skjerming-i-kontaktmodellen.md)             | Skjerma personar blir haldne utanfor kontaktmodellen.     |
| [Utrulling](utrulling.md)                                             | Fasar, brytarprofilar, sjekkliste og tilbakerulling.      |
| [Produksjonsisolering](produksjonsisolering.md)                       | Vilkår for å installere i produksjon med brytarane av.    |
| [Inngangsportal](inngangsportal.md)                                   | Rolleval på forsida, rollesider og tilgangskontroll.      |
| [Claude-brief](claude-brief.md)                                       | Historisk grunnlag for wireframes og diagram.             |
| [Testing](testing/README.md)                                          | Automatiske testar, operatørrettleiing og testskript.     |

Spesifikasjonen gjeld føre alt anna i denne mappa.

## Avgjort 23. november 2026

- Rolle først, på forsida: «Arbeidsgiver», «Samarbeidspartner» eller «Privatperson». Søknaden og dei andre
  tenestene har ikkje eige rolleval. Sjå [inngangsportal.md](inngangsportal.md).
- Deretter søkbar organisasjonsveljar på namn og organisasjonsnummer, fylt frå Altinn.
- E-post per organisasjon blir lagra i eit eige kontaktpunkt, ikkje på ACR. Sjå [ADR-0007](../../adr/0007-kontaktpunkt-i-eige-objekt.md).
- Runtime-endringane ligg bak `AAREG_ContactModel_Master` og eigne underflagg; alle flagga er av i kjeldekoden.
  Admin-status og migreringsoperasjonar har eigne løyve og er ikkje stengde av masterporten.
- Kontaktmodellens Salesforce-dataflyt og P360-arkivering er separate, men P360-brev les `RelatedContact__c`.
  Koordiner migreringane og samanlikn arkivinnhald før ei kombinert køyring. Sjå [utrulling](utrulling.md).

## Arkiv

[arkiv/](arkiv/README.md) inneheld analysar, vurderingar og skisser som ligg til grunn for
avgjerdene. Dei er ikkje oppdaterte etter avgjerdene og skal lesast som historikk.
