# Kontaktmodell for Aa-registeret

Én varig domenekontakt per portalbruker, forvaltede organisasjonsrelasjoner
med ACR og deltakelse på søknader. Privat og virksomhetsspesifikk e-post lagres
i **`AAREG_Contact_Point__c`**, ikke på ACR. Ingen fallback mellom kontekster.

## Gjeldende grunnlag

| Dokument                                                              | Innhold                                                      |
| --------------------------------------------------------------------- | ------------------------------------------------------------ |
| [Spesifikasjon](../../../.github/specs/aareg-contact-model.md)        | Godkjent teknisk retning, modell, brytere, migrering og krav |
| [ADR-0006](../../adr/0006-kontaktmodell-ein-kontakt-acr-og-roller.md) | Domenekontakt, ACR og deltakelse                             |
| [ADR-0007](../../adr/0007-kontaktpunkt-i-eige-objekt.md)              | Adresser i eget kontaktpunktobjekt                           |
| [ADR-0008](../../adr/0008-skjerming-i-kontaktmodellen.md)             | Skjerming og bevart gammel flyt                              |
| [Inngangsportal](inngangsportal.md)                                   | Eksisterende sider, tilgangskontrakt og gjenstående kobling  |
| [Utrulling](utrulling.md)                                             | Kontaktmodellfaser og selektiv rolleaktivering               |
| [Produksjonsisolering](produksjonsisolering.md)                       | Evidenskrav og avgrensning, ikke produksjonsgaranti          |
| [Testing](testing/README.md)                                          | Eksisterende testgrunnlag og operatørveiledning              |
| [Claude-brief](claude-brief.md)                                       | Designgrunnlag; ikke bevis for ferdige tjenester             |
| [Ny støtteavstemming](../../brukerstotte_utvidelse/README.md)         | Situasjon, gaps, spesifikasjon og leveranseplan etter merge  |

Spesifikasjonen gjelder foran eldre skisser. Modellen er godkjent som
utgangspunkt i støtteoppdraget, men ADR-0006/0007/0008 står formelt
«Foreslått». ADR-eier må avstemme status; denne oppdateringen endrer ikke ADR-ene.

## Godkjent modell, observert implementasjon

- Forsiden tilbyr rollevalg. For organisasjonsroller brukes en søkbar
  virksomhetsvelger med grunnlag i Altinn.
- `Contact.AAREG_Identity_Key__c` knytter domenekontakten til portalbrukeren.
  Teknisk primærkonto konfigureres i `AAREG_Default_Settings__c`.
- ACR dokumenterer forvaltet organisasjonsrelasjon med `AAREG_Managed__c`
  og Altinn-verifiseringstidspunkt. Den er ikke autorisasjonskilde.
- `AccountContactRelation.Roles` brukes ikke. `RelatedContact__c.Role__c`
  er søknadens deltakelsesrolle, ikke rollen valgt på portalens forside.
- Kontaktpunktet har privat deling og unik kontekstnøkkel.
  Deltakelsens e-post er et transaksjonsøyeblikksbilde.
- `User.ContactId`, `User.Email`, Person Account og KRR endres ikke.
- Portal, velger, profil, skyggejobb og migrering finnes bak eksisterende brytere.
  Skjermet gammel flyt skal bevares.

Tidligere formulering om e-postfelt på ACR er erstattet av spesifikasjonen,
ADR-0007 og implementasjonen. Personlig støtte og støttevarsling er
**ikke** automatisk ferdig når kontaktmodellen finnes.

## Historikk

[Arkivet](arkiv/README.md) inneholder gamle analyser og skisser.
[Originalene fra denne oppdateringen](arkiv/2026-12-07/README.md) er historikk,
ikke gjeldende grunnlag. Bare de fire avstemte dokumentene er oppdatert her;
andre design-/testdokumenter er ikke nye verifiseringsrapporter.
