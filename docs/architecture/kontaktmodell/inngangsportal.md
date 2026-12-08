# Inngangsportal og rollesider

**Avstemt:** 7. desember 2026 mot samlet lokal kode etter merge.
Rutemetadata, relevante Apex-kilder og 68 fokuserte Apex-tester er verifisert
i scratch. Faktisk login, publisering, viewer og filtilgang er ikke
ende-til-ende-verifisert i dette arbeidet; se
[verifiseringsrapporten](../../brukerstotte_utvidelse/verifisering.md).

## Eksisterende flyt

```mermaid
flowchart TD
    A[Forside] --> B{EntryPortal aktiv og bruker ikke skjermet?}
    B -- Nei eller feil --> C[Gammel aareg_home]
    B -- Ja --> D[Arbeidsgiver / Samarbeidspartner / Privatperson]
    D --> E[Eksisterende rolleside]
    E --> F{Serverens decide}
    F -- GRANTED --> G[Godkjente tjenestepaneler]
    F -- Ugyldig orgkontekst --> H[Organisasjonsvelger]
    H --> F
    F -- Avslag / rolle ikke aktiv --> A
    F -- TECHNICAL_ERROR --> I[Feil og prøv igjen]
```

| Del                                     | Ansvar                                                            |
| --------------------------------------- | ----------------------------------------------------------------- |
| `AAREG_PortalRole__mdt`                 | Rolle, konteksttype, side, bryter og aktivering                   |
| `AAREG_RoleCapability__mdt`             | Capability og aktuell ressurs per rolle                           |
| `AAREG_RoleAccessService`               | `decide` og operativ `require`                                    |
| `AAREG_EntryPortalController`           | Portalstatus, orgliste, avgjørelse og overgangssideeffekter       |
| `aaregEntryPortal`                      | Rollevalg eller gammel forside                                    |
| `aaregRolePage`                         | Designattributt `roleKey`, velger, beslutning, paneler og retry   |
| `aaregPortalNav` / `aaregPortalContext` | Brødsmulesti, kontekstlinje og validert klientkontekst            |
| `aaregPortalFlag`                       | Deler pågående getPortal-kall på siden; ingen varig tilgangscache |

## Sider og direkte lenker

Eksisterende Experience-ruter i `Aa_registeret1`:

| Rolle    | Sidenavn               | Rutepath            |
| -------- | ---------------------- | ------------------- |
| Employer | `Arbeidsgiver__c`      | `arbeidsgiver`      |
| Partner  | `Samarbeidspartner__c` | `samarbeidspartner` |
| Private  | `Privatperson__c`      | `privatperson`      |

Forsiden behandler `type=employer|agent|private-person` og `org` med ni siffer.
Rollesiden kontrollerer tilgang på nytt. Ruter/meldingskoder er allowlistet;
forsiden viser blant annet `no-access` og `role-not-active`.
`pageAccess: UseParent` er ikke operativ tilgangskontroll.

Login, publisert routing og direkte tjeneste-/record-/fillenker må fortsatt
verifiseres i riktig ikke-produksjonsorg. Ingen ny hovedportal eller
parallelle rollesider skal bygges.

## Beslutningskontrakt og sideeffekter

`decide(roleKey, contextKey)` returnerer `outcome`, `reason`, `roleKey`,
`contextType`, `organizationNumber` og `capabilities`. Bevar `outcome`.

- `GRANTED`: godkjent organisasjonscapability, eller gyldig personpolicy.
- `DENIED`: blant annet ukjent/inaktiv rolle, ugyldig kontekst eller manglende tilgang.
- `TECHNICAL_ERROR`: teknisk tilgangsfeil uten godkjent tilgang.
- `require(roleKey, contextKey, capability)` avviser uautorisert operasjon.
  Eksisterende feil-/fallbackgrener må testes; «kaster aldri» og full logging
  er ikke en dokumentert generell garanti.

Portalcontrollerens organisasjonsavgjørelse skriver `LastUsedOrganization__c`
og deler avtaler når `AGREEMENTS` er tildelt. Privat avgjørelse tømmer ikke
brukerfeltet; feltet skal aldri brukes til privat autorisasjon.

## Navigasjon og utseende

Brødsmulesti og kontekstlinje gjenbrukes på portal- og tjenestesider.
Klientens sessionStorage husker rolle, organisasjonsnummer og eventuelt
organisasjonsnavn, men gir ikke autorisasjon.
Gammel brødsmulesti/banner vises ved deaktivert portal eller relevant feil.

Bruk eksisterende Aksel v8-komponenter/stiler og tilgjengelig navigasjon.
Test semantiske lenker, tastatur, smal skjerm og kontekstvisning i aktuell skive.
Visningen er ikke bevis for at underliggende data tilhører valgt rolle.

## Brytere og faktisk gjenstående arbeid

EntryPortal, RoleEmployer, RolePartner og RolePrivate har prefikset
`AAREG_ContactModel_`. Alle er av i repoet. Pilot krever konfigurert
custom permission; feil/manglende bryter gir av. Se [utrulling](utrulling.md).

- Partner kopierer arbeidsgivers Altinn-ressurser. Kilden og operasjonene må godkjennes.
- Private personpolicy kan gi GRANTED med tom capabilityliste. Det finnes
  ingen Private tjenestecapabilities i repoet.
- Privat «Min profil»-panel og profilserver har separate gateplasseringer;
  test rolle-/profilkombinasjonen.
- Støtteutkastvalidering er **delvis** koblet via MessageUploadService.
  Produktet bruker ennå gammel utkastopprettelse, ikke `beginDraft`.
- Personlig innsending, Flows, varsling, trådliste, viewer, svar og filer må
  fullføres sammen med godkjent eierskap før personrolle aktiveres.

## Deploy og rollback

ExperienceBundle ligger i
`force-app/unpackagable-with-auto-deploy/experiences/Aa_registeret1`, utenfor
2GP og med repoets auto-deploy-oppsett. Den gamle beskrivelsen av generell
manuell sidedeploy er derfor ikke dagens kildegrunnlag.

Kontroller Network/Site, deployrekkefølge, miljøtilpasning og ventende
Builder-endringer etter [nettstedsveiledningen](../../surfaces/aaregisteret-nettstad.md).
Publisering er en egen handling; ingen deploy/publisering er kjørt i dette arbeidet.
Agenter bruker aldri produksjon.

EntryPortal av gjenoppretter gammel forside ved ny sidelasting; rollesidene
avviser ny portaltilgang. Fremtidige personmeldinger må ha avtalt sikker
oppfølging ved rollback og må aldri havne i gammel organisasjonsliste.
Se [teknisk spesifikasjon](../../brukerstotte_utvidelse/proposed-changes.md)
og [plan](../../brukerstotte_utvidelse/implementation-plan.md).
