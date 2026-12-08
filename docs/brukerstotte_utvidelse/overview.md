# Mål og avgrensning for portalutvidelsen

**Oppdatert:** 7. desember 2026. **Status:** Analysegrunnlag og anbefalt videre arbeid.

## Besluttet løsning

1. Gjenbruk dagens Experience Cloud-inngang med tre rollevalg: arbeidsgiver,
   samarbeidspartner/fullmektig og privatperson/arbeidstaker.
2. Hver rolle har egen side. Direkte lenker og portalnavigasjon skal bruke samme
   serverkontroll. Rollevalg og URL-parametere gir aldri tilgang.
3. Organisasjonsroller trenger en validert organisasjon. Privatpersonen handler på egne
   vegne uten organisasjonskrav.
4. Bevar eksisterende virksomhetsrepresentant- og brukerstøtteflyt under overgangen.
5. Kontaktmodellen er godkjent som utgangspunkt: én domenekontakt per portalbruker,
   ACR til organisasjoner, deltakelsesrolle på `RelatedContact__c` og adresser i
   `AAREG_Contact_Point__c`. Ikke endre `User.ContactId`, Person Account eller KRR.
6. Nye funksjoner skal kunne aktiveres og deaktiveres kontrollert. Ingen funksjonell
   implementering starter før oppdragsgiver har godkjent den konkrete leveransen.

## Dagens løsning er lenger kommet enn den gamle planen

`aaregEntryPortal`, `aaregRolePage`, `AAREG_EntryPortalController` og
`AAREG_RoleAccessService` finnes allerede. Rollevalget skal ikke bygges en gang til.
Partner bruker foreløpig samme Altinn-ressurser som arbeidsgiver. Privatrollen får
`GRANTED` uten organisasjon, men ingen tjenestecapabilities fra repoets metadata.
Rollesiden viser «Min profil», ikke en ferdig personlig meldingsflyt.

Det er viktig å skille mellom **tilgang til et rolleskall** og **tilgang til en
forretningsoperasjon**. En portalavgjørelse beskytter ikke automatisk alle undersider.

## Kontakt, identitet, rolle og arbeidskontekst

| Begrep              | Gjeldende avgrensning                                                                  |
| ------------------- | -------------------------------------------------------------------------------------- |
| Innlogget identitet | Serverens `UserInfo.getUserId()`; eksisterende personbinding brukes ved Altinn-oppslag |
| Domenekontakt       | `Contact.AAREG_Identity_Key__c` inneholder portalbrukerens ID, ikke e-post             |
| ACR                 | Forvaltet organisasjonsrelasjon; ikke bevis på aktuell representasjonsrett             |
| Deltakelsesrolle    | `RelatedContact__c.Role__c`, eksempelvis `Submitter`; ikke portalrolle                 |
| Portalrolle         | `Employer`, `Partner` eller `Private`; bestemmer ønsket brukeropplevelse               |
| Capability          | Serverbestemt funksjonsrettighet i valgt, validert kontekst                            |
| Adresse             | Privat eller organisasjonsspesifikt kontaktpunkt, uten fallback mellom kontekster      |
| Siste organisasjon  | Overgangsfelt for eksisterende undersider, ikke autorisasjonsbevis                     |

Eldre krav om at `LastUsedOrganization__c` bare brukes av virksomhetsrepresentanter
beskriver ikke dagens implementasjon: portalen skriver feltet også for godkjent
arbeidsgiver- og partnerkontekst. Det er en dokumentert overgang, ikke en ny domenemodell.
Privatflyten skal ikke arve dette feltet.

## Oppdatert målflyt

```mermaid
flowchart TD
    P[Eksisterende inngangsportal] --> R[Eksisterende rolleside]
    L[Direkte lenke] --> R
    R --> A[Serveravgjørelse for rolle og kontekst]
    A -- GRANTED --> U[Gjenbrukte tjenestesider]
    A -- Manglende organisasjon --> V[Organisasjonsvelger]
    V --> A
    A -- DENIED --> D[Sikker avvisning eller retur]
    A -- TECHNICAL_ERROR --> E[Feilmelding og nytt forsøk]
    U --> K[Ny kontroll av operasjon og record-scope]
    K --> DATA[Henvendelse, tråd, svar og filer]
```

## Gjenstående arbeid

- Godkjenn partnerkilde og operasjonsmatrise, uten å åpne kontaktmodellen på nytt.
- Koble eksisterende tilgangstjeneste til alle berørte tjenestegrenser.
- Fullfør organisasjonsbundet støtteinnsending; en serverbundet utkasttjeneste finnes,
  men dagens skjema bruker fortsatt den eldre utkastmetoden.
- Etabler personlig støtte og meldinger med godkjent eierskap, filter, filtilgang,
  varsling og intern saksbehandlerflyt.
- Verifiser repo mot scratch-org, og test aktivering og tilbakerulling per rolle.

Fremtidige roller, ny Person Account-modell, KRR-synkronisering, generell
autorisasjonsplattform, metadataopprydding og produksjonsaktivering er utenfor denne fasen.
Se [gap-analysen](gap-analysis.md), [spesifikasjonen](proposed-changes.md) og
[implementeringsplanen](implementation-plan.md).
