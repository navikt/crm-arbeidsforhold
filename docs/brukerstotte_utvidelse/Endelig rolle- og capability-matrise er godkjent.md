# Avklaringsskjema: rolle- og operasjonsmatrise

**Oppdatert:** 7. desember 2026. **Status:** Åpen G2, ikke godkjent.
Filnavnet er historisk og er ikke et vedtak.

## Delbeslutning for L1 – 8. desember 2026

Oppdragsgiver har godkjent at arbeidsgiverens støtteflyt fortsatt kan brukes
med enten `nav_arbeidsforhold_aa-registeret-sok-tilgang` eller
`nav_arbeidsforhold_aa-registeret-brukerstotte` for den aktuelle virksomheten.
Aktuell rettighet må kontrolleres på serveren. Dette bevarer eksisterende
`SUPPORT`-mapping og krever ikke at brukeren har begge rettighetene.

Vedtaket gjelder bare rettighetsgrunnlaget i L1. Utkasteierskap er avklart
nedenfor; konkrete server-/filgrenser og øvrig operasjonsmatrise er fortsatt
åpne. Søknad, avtale, partner og privatperson er ikke godkjent
gjennom dette vedtaket. Se [beslutningsloggen](decision-log.md).

### Påfølgende delbeslutning samme dag – utkast

Bare oppretteren med aktuell virksomhetsrettighet kan åpne, redigere og
sende utkastet eller håndtere dets vedlegg. En annen ekstern representant
med rettighet for samme virksomhet har ikke tilgang til utkastet.
L1 innfører ikke deling eller overtakelse.

Dette avklarer utkastets eierskap, men ikke gammel utkastkompatibilitet,
kontekstbytte, konkrete filgrenser eller tilgang til innsendte henvendelser.
Intern saksbehandling omfattes ikke av denne eksterne utkastregelen.

Rolle velger opplevelse og kontekst, ikke tilgang. Capabilities er overordnede
tjenester; en `AGREEMENTS`-capability gir ikke automatisk godkjent sletting,
oppretting eller kontaktendring.

## Observert metadata, ikke ny godkjenning

| Rolle / rettighet              | Kontekst                   | Capabilities                                                          |
| ------------------------------ | -------------------------- | --------------------------------------------------------------------- |
| Employer / `sok-tilgang`       | Organisasjon               | APPLICATION, MY_APPLICATIONS, AGREEMENTS, SUPPORT, MESSAGES           |
| Employer / bare `brukerstotte` | Organisasjon               | AGREEMENTS, SUPPORT, MESSAGES                                         |
| Partner                        | Organisasjon               | Kopierer Employer; kilde/operasjoner er åpen G1/G2                    |
| Private                        | Person, ingen organisasjon | Ingen tjenestecapabilities; personpolicy kan gi GRANTED med tom liste |

«Virksomhetsrepresentant» og «eksisterende brukerstøttebruker» beskriver dagens
organisasjonsflyt, ikke to nye metadata-roller.
Fremtidige roller inngår ikke i første leveranse.

## Matrise som skal vedtas

Fyll ut per rolle og operasjon: **ikke tillatt**, **lesing**, **oppretting**,
**endring**, **sletting**, kilde, scope og vilkår. Flere rettigheter skal ikke
slås sammen på tvers av roller/kontekster uten eksplisitt godkjenning.

| Operasjon                            | Employer | Partner | Private | Autoritativ rettighet / scope |
| ------------------------------------ | -------- | ------- | ------- | ----------------------------- |
| Ny/innsendt søknad                   | Fyll ut  | Fyll ut | Fyll ut | Fyll ut                       |
| Liste/detalj søknad                  | Fyll ut  | Fyll ut | Fyll ut | Fyll ut                       |
| Liste/detalj avtale                  | Fyll ut  | Fyll ut | Fyll ut | Fyll ut                       |
| Endre avtale-/kontaktdata            | Fyll ut  | Fyll ut | Fyll ut | Fyll ut                       |
| Opprette/redigere/sende støtteutkast | Fyll ut  | Fyll ut | Fyll ut | Fyll ut                       |
| Trådliste/detalj                     | Fyll ut  | Fyll ut | Fyll ut | Fyll ut                       |
| Svar / lukket tråd                   | Fyll ut  | Fyll ut | Fyll ut | Fyll ut                       |
| Laste opp/ned/slette vedlegg         | Fyll ut  | Fyll ut | Fyll ut | Fyll ut                       |
| Endre kontekstadresse                | Fyll ut  | Fyll ut | Fyll ut | Fyll ut                       |

## Beslutningspunkter

- [ ] Hva bare `brukerstotte` gir av avtale-lesing og -endring.
- [ ] Partnerens representasjonskilde, aktive rettighet, tilbakekalling og ferskhet.
- [ ] Personens tjenester og egen-scope; ingen virksomhetsarv.
- [ ] Flere roller, flere representanter og samme organisasjons tråder.
- [ ] Scope ved utkast-/rollebytte og hvilke historiske meldinger som kan følges opp.
- [ ] CRUD/FLS og sharing per operasjon, separat fra capability.

## Feil og tester

Avgjørelsesfeltet er `outcome`: GRANTED, DENIED eller TECHNICAL_ERROR.
Direkte kall må håndheve samme vedtatte operasjon. Tom liste er ikke kildefeil.
Test godkjent handling, manglende capability, kildefeil, annen person/org,
tilbakekalling, flagg av og gammel arbeidsgiver-/støtteflyt.

## Godkjenning og leveransekobling

| Ansvar              | Beslutning / dato / ikke-sensitiv saksreferanse |
| ------------------- | ----------------------------------------------- |
| Produkt-/domeneeier | Fyll ut                                         |
| Tilgang/personvern  | Fyll ut                                         |
| Teknisk ansvarlig   | Fyll ut                                         |

G2 lukkes per aktuell skive L1–L4, ikke ved automatisk godkjenning av hele
matrisen. Se [register](open-questions.md), [plan](implementation-plan.md) og
[originalskjema](archive/2026-12-07/Endelig%20rolle-%20og%20capability-matrise%20er%20godkjent.md).
