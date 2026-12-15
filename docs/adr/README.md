---
tittel: ADR (SF)
kilde: Confluence — ADR (SF) (PDF-eksport)
hentet: 2026-09-08
speilkopi: delvis
---

# ADR (SF)

Denne siden samler Architecture Decision Records for Aa-registeret Salesforce-løsningen.

ADR-er brukes til å dokumentere viktige arkitektur- og designbeslutninger, inkludert kontekst, vurderte alternativer, valgt løsning og konsekvenser.

Målet er ikke å dokumentere alt vi gjør, men å dokumentere beslutninger som er viktige nok til at framtidige utviklere bør forstå hvorfor løsningen ble slik.

## Når skal vi skrive en ADR?

Skriv en ADR når en beslutning:

- påvirker flere deler av løsningen
- er vanskelig eller kostbar å endre senere
- avklarer en teknisk retning
- velger mellom flere reelle alternativer
- påvirker sikkerhet, drift, testbarhet eller videreutvikling
- etablerer en standard andre bør følge

## Format

Hver ADR bør minimum inneholde:

- Status
- Dato
- Kontekst
- Beslutning
- Alternativer vurdert
- Konsekvenser
- Oppfølging

## Navngiving

ADR-er navngis med løpenummer og kort tittel.

## ADR-er i dette repoet

| ADR                                                                       | Tittel                                                                                              | Status           | Dato       |
| ------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- | ---------------- | ---------- |
| [ADR-0001](0001-arkitekturprinsipp-lagdeling-og-namnestandard.md)         | Etablere felles arkitekturprinsipp, lagdeling og namnestandard for Aa-registeret Salesforce-pakken  | UNDER BEHANDLING | 2026-04-26 |
| [ADR-0002](0002-accountcontactrelation-for-personkontoer.md)              | AccountContactRelation objekt brukes for kontakter tilknyttet Personkontoer                         | Foreslått        | 2026-08-26 |
| [ADR-0003](0003-e-post-for-personkonto-via-aareg-og-krr.md)               | Håndtering av e-postadresse for personkonto via AAREG og KRR                                        | Foreslått        | 2026-08-27 |
| [ADR-0004](0004-p360-composition-root-og-kontraktsgrense.md)              | P360 composition root og kontraktsgrense                                                            | Foreslått        | 2026-09-10 |
| [ADR-0005](0005-repositorystruktur-ny-kode-og-legacy.md)                  | Avgrense repositorystrukturen til ny kode                                                           | Foreslått        | 2026-10-04 |
| [ADR-0006](0006-kontaktmodell-ein-kontakt-acr-og-roller.md)               | Éin kontakt per person, ACR for organisasjonar og roller på RelatedContact                          | Foreslått        | 2026-11-23 |
| [ADR-0007](0007-kontaktpunkt-i-eige-objekt.md)                            | Adresser i eige kontaktpunktobjekt, ikkje på ACR eller Contact                                      | Foreslått        | 2026-11-23 |
| [ADR-0008](0008-skjerming-i-kontaktmodellen.md)                           | Skjerma personar blir haldne utanfor kontaktmodellen                                                | Foreslått        | 2026-11-24 |
| [ADR-0009](0009-experience-bundle-i-git-med-auto-deploy.md)               | Experience-bundlen i Git med automatisk deploy og miljøbyte                                         | Foreslått        | 2026-11-30 |
| [ADR-0010](0010-synlegheit-i-admin-med-public-groups-og-sharing-rules.md) | Synlegheit i Arbeidsforhold Admin med public groups og sharing rules, utan rollehierarki            | Vedteken         | 2026-12-03 |
| [ADR-0011](0011-redigerbar-konfigurasjon-med-overstyringspostar.md)       | Redigerbar konfigurasjon i Arbeidsforhold Admin med overstyringspostar, ikkje Metadata API frå Apex | Foreslått        | 2026-12-08 |

## Repo-lokal konvensjon

ADR-er bruker én felles, løpende nummerserie på tvers av beslutningsområder. Nummeret beskriver dokumentrekkefølge, ikke et eget faglig spor. Nye ADR-er får neste ledige nummer; kontroller listen over og filene i mappen før du velger nummer.

Gyldige statusverdier for nye ADR-er er:

- `Foreslått` — beslutningen er under vurdering.
- `Vedtatt` — beslutningen er godkjent og normativ.
- `Erstattet` — beslutningen er erstattet av en nyere ADR.
- `Trukket` — forslaget skal ikke følges.

Malens seksjoner (`Status`, `Dato`, `Kontekst`, `Beslutning`, `Alternativer vurdert`, `Konsekvenser` og `Oppfølging`) er obligatoriske for nye ADR-er. Eksisterende speilkopier omskrives ikke retroaktivt i repoet uten at Confluence-kilden oppdateres samtidig.

## Avvik funnet ved speiling

Dette er historiske merknader frå speilinga. Tilvisinga til neste ledige
nummer nedanfor er ikkje oppdatert; bruk registeret over i staden.

**Nummerserien er ikke entydig.** Confluence-indekssiden bruker «ADR-0001 Funksjonsbasert repositorystruktur innenfor force-app» som eksempel på navngiving, men den speilede ADR-0001 heter «Etablere felles arkitekturprinsipp, lagdeling og namnestandard». Det er uklart om eksempelet er fiktivt, om det finnes en eldre ADR-0001, eller om repositorystruktur-dokumentet var ment å være ADR-0001.

**Datoene er rettet.** PDF-eksporten av ADR-0002 og ADR-0003 oppga 2025. Riktig år er 2026, bekreftet av dokumenteier. Med rettede datoer følger nummereringen kronologi: ADR-0001 (april 2026), ADR-0002 (august 2026), ADR-0003 (august 2026).

**To ulike ADR-spor.** ADR-0002 og ADR-0003 handler om personkonto, kontaktrelasjoner og e-post — ikke om integrasjonsarkitektur. ADR-0001 handler om lagdeling og navnestandard. Det ser ut til å være to uavhengige beslutningsspor i samme nummerserie.

**Konsekvens:** ADR-0005 dokumenterer forslaget til repositorystruktur. Neste ledige nummer er ADR-0010. Sak #988 følgjer opp attståande spørsmål om nummerserie, statusvokabular og malbruk.

**Statusvokabularet varierer:** «UNDER BEHANDLING» i ADR-0001, «Foreslått» i ADR-0002 og ADR-0003. Bør normaliseres.
