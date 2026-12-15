---
tittel: Arkitektur og design (SF)
kilde: Confluence — Arkitektur og design (SF) (PDF-eksport)
hentet: 2026-09-08
speilkopi: delvis
---

# Arkitektur og design (SF)

Denne siden samler arkitektur- og designbeslutninger for Salesforce-løsningen til Aa-registeret.

Formålet er å gi utviklere, arkitekter og forvaltere ett sted å finne tekniske føringer, strukturelle valg og begrunnelser for hvordan løsningen er bygget.

Her dokumenterer vi beslutninger som påvirker flere deler av løsningen, for eksempel repositorystruktur, lagdeling, avhengigheter, integrasjonsmønstre, tekniske grenser og overordnede designprinsipper.

## Hva hører hjemme her?

- Overordnet arkitektur for Aa-registeret Salesforce-pakken
- Repositorystruktur og mappestruktur
- Lagdeling og ansvarsdeling
- Designprinsipper som gjelder på tvers av funksjonsområder
- ADR-er som påvirker flere deler av løsningen
- Tekniske valg som bør være stabile over tid

## Hva hører ikke hjemme her?

- Detaljert dokumentasjon for én spesifikk integrasjon
- Operasjonelle runbooks
- Enkeltstående feilbeskrivelser
- Midlertidige notater fra utviklingsarbeid
- Funksjonell brukerdokumentasjon

Detaljer for konkrete integrasjoner ligger under `Salesforce / Integrasjoner`.

## Hvor er fasit?

Vi deler kilden etter dokumenttype:

| Dokumenttype                                | Fasit      | Plassering                                             |
| ------------------------------------------- | ---------- | ------------------------------------------------------ |
| ADR-er                                      | Repoet     | `docs/adr/`                                            |
| Tekniske føringer, lagdeling, navnestandard | Repoet     | `docs/architecture/`                                   |
| Integrasjonsspesifikk teknisk dokumentasjon | Repoet     | `docs/integrations/<integrasjon>/`                     |
| Operative utviklingsstandarder              | Repoet     | `.github/instructions/`, `AGENTS.md`, relevante skills |
| Feature-spesifikasjoner                     | Repoet     | `.github/specs/`                                       |
| Arbeidsoppgaver                             | Repoet     | GitHub Issues                                          |
| Forvaltnings- og prosessdokumentasjon       | Confluence | Confluence                                             |
| Funksjonell brukerdokumentasjon             | Confluence | Confluence                                             |
| Operasjonelle runbooks                      | Confluence | Confluence                                             |

Dokumenter som er merket `speilkopi: ja` i frontmatter er kopiert fra Confluence og skal ikke redigeres her uten at kilden oppdateres. Ved `speilkopi: delvis` må en skille speilet innhold fra repo-lokale tillegg før endring. Kontroller eierskap og kilde også for dokumenter uten speilmerking.

## Utviklingsstandarder

Maskinlesbare instruksjonsfiler, `AGENTS.md` og relevante skills er fasit for agentadferd og operativ utvikling. [Utviklingsstandardene](../utviklingsstandarder.md) er fra 2026-10-22 en repo-eid oversikt som peker til den operative fasiten; den skal ikke konkurrere med eller overstyre instruksjonsfilene. Confluence skal oppdateres til å vise denne kildeoppdelingen.

README-struktur og dokumentasjonsstandarder håndheves gjennom repository-instruksjonene og etablerte dokumentmaler. Confluence kan beskrive og lenke til standardene, men skal ikke være en konkurrerende operativ fasit.

## Dokumenter i dette området

| Dokument                                                                                           | Innhold                                                                                          | Status              |
| -------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------ | ------------------- |
| [Heile løysinga: arkitektur og flyt](hele-loysinga.md)                                             | Samla oversikt over repository, domene, brukarjourneys, integrasjonar, testar og edge cases      | Repo-eigd oversikt  |
| [Pakkeavhengigheiter](pakkeavhengigheiter.md)                                                      | Dei 19 avhengigheitene, pakkeroller, daterte versjonar, minimumskrav og Mermaid-diagram          | Repo-eigd oversikt  |
| [Forbetringsforslag og målmodell](forbetringsforslag-og-malmodell.md)                              | Prioriterte forslag til data, sikkerheit, automasjon, integrasjon og Well-Architected-forbetring | Forslag             |
| [Arkitekturprinsipp, lagdeling og namnestandard](arkitekturprinsipp-lagdeling-og-namnestandard.md) | Normativ side for lagdeling, designprinsipp og navnestandard                                     | Speilkopi           |
| [Repositorystruktur](repositorystruktur.md)                                                        | `domain/`, `integration/`, `surfaces/`, `tests/` under `force-app`                               | UTKAST              |
| [P360 datamodell og asynkron arkiveringsjobb](p360-data-model-og-arkiveringsjob.md)                | `Access_Request__c`-hierarki og P360-jobbmodell                                                  | Delvis implementert |
| [Handbok](aaregisteret-handbok.md)                                                                 | Startside for produktet, brukarvegane og korleis delane heng saman                               |                     |
| [Kjeldekart og teststrategi](arbeidsforhold-kjeldekart-og-teststrategi.md)                         | Kjeldesporing og konkrete testscenario                                                           |                     |
| [Flow-katalog](aareg-flow-katalog.md)                                                              | Kva kvar Flow gjer                                                                               |                     |
| [Flow-diagram](aareg-flow-diagrammer.md)                                                           | Grupperte diagram for Flow-ane                                                                   |                     |
| [Pakkekallstader](aaregisteret-pakkekallsite-matrise.md)                                           | Kvar pakkeavhengigheitene blir brukte i kjelda                                                   |                     |

Integrasjonsspesifikk dokumentasjon ligger under [docs/integrations/](../integrations/README.md).
Domenedokumentasjon ligger under [docs/domain/](../domain/README.md), brukerflater under [docs/surfaces/](../surfaces/README.md) og utviklingsstandarder i [docs/utviklingsstandarder.md](../utviklingsstandarder.md).

## ADR-er i dette repoet

Full oversikt og navngivingsregler: [docs/adr/README.md](../adr/README.md).
Tabellen under er eit utval, ikkje den komplette ADR-lista.

| ADR                                                                      | Tittel                                                                                             | Status           | Dato       |
| ------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------- | ---------------- | ---------- |
| [ADR-0001](../adr/0001-arkitekturprinsipp-lagdeling-og-namnestandard.md) | Etablere felles arkitekturprinsipp, lagdeling og namnestandard for Aa-registeret Salesforce-pakken | UNDER BEHANDLING | 2026-04-26 |
| [ADR-0002](../adr/0002-accountcontactrelation-for-personkontoer.md)      | AccountContactRelation objekt brukes for kontakter tilknyttet Personkontoer                        | Foreslått        | 2026-08-26 |
| [ADR-0003](../adr/0003-e-post-for-personkonto-via-aareg-og-krr.md)       | Håndtering av e-postadresse for personkonto via AAREG og KRR                                       | Foreslått        | 2026-08-27 |
| [ADR-0004](../adr/0004-p360-composition-root-og-kontraktsgrense.md)      | P360 composition root og kontraktsgrense                                                           | Foreslått        | 2026-09-10 |
| [ADR-0005](../adr/0005-repositorystruktur-ny-kode-og-legacy.md)          | Avgrense repositorystrukturen til ny kode                                                          | Foreslått        | 2026-10-04 |
| [ADR-0006](../adr/0006-kontaktmodell-ein-kontakt-acr-og-roller.md)       | Éin kontakt per person, ACR for organisasjonar og roller på RelatedContact                         | Foreslått        | 2026-11-23 |
| [ADR-0007](../adr/0007-kontaktpunkt-i-eige-objekt.md)                    | Adresser i eige kontaktpunktobjekt, ikkje på ACR eller Contact                                     | Foreslått        | 2026-11-23 |
