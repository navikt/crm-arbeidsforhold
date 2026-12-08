# Gap-analyse for samarbeidspartner og privatperson

**Oppdatert:** 8. desember 2026. Status gjelder repoet på `26333e50`, ikke en
verifisert deploy. Kildegrunnlag: [situasjonsanalysen](current-implementation.md).

## 1. Funksjonelle, tekniske og konfigurasjonsmessige gap

| Område                                                         | Type                      | Status                       | Gjenbruk og gjenstående arbeid                                                                                                                                                                                                                                                         | Leveranse       |
| -------------------------------------------------------------- | ------------------------- | ---------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------- |
| Rollevalg på eksisterende hovedinngang                         | Funksjonelt               | Implementert                 | `aaregEntryPortal`; ikke ny landingsside                                                                                                                                                                                                                                               | L0-verifisering |
| Tre rollesider og direkte rollelenker                          | Funksjonelt/konfigurasjon | Implementert i repo          | Eksisterende `Aa_registeret1`-ruter; login/publisering må verifiseres i org                                                                                                                                                                                                            | L0              |
| Serveravgjørelse for rolle og kontekst                         | Teknisk                   | Implementert fundament       | Gjenbruk `decide`/`require`; beskytter ikke automatisk undersider                                                                                                                                                                                                                      | L1–L4           |
| Godkjent kontaktmodell og profil                               | Teknisk/konfigurasjon     | Implementert fundament       | Gjenbruk domenekontakt og kontaktpunkt; ingen ny e-postmaster                                                                                                                                                                                                                          | L0, L3          |
| Arbeidsgiverens organisasjonsflyt                              | Funksjonelt               | Delvis implementert          | Gjenbruk Altinn-valg og paneler; operative kontroller og regresjon mangler                                                                                                                                                                                                             | L1–L2           |
| Partnerens representasjons-/rettighetskilde                    | Funksjonelt/teknisk       | Uavklart                     | Dagens metadata kopierer arbeidsgiver; krever eksplisitt godkjenning eller målrettet kildeendring                                                                                                                                                                                      | L0, L2          |
| Partnerens godkjente tjenester                                 | Konfigurasjon             | Uavklart                     | Godkjenn capability- og operasjonsmatrise før metadata aktiveres                                                                                                                                                                                                                       | L0, L2          |
| Organisasjonsbundet støtteutkast                               | Teknisk                   | Delvis implementert          | `beginDraft` og serverbinding finnes; dagens LWC bruker gammel metode                                                                                                                                                                                                                  | L1              |
| Privatpersonens rolleskall                                     | Funksjonelt               | Implementert                 | Ingen organisasjon; tom capabilityliste og profilpanel                                                                                                                                                                                                                                 | L0              |
| Personlig støtteinnsending                                     | Funksjonelt/teknisk       | Mangler                      | Personscope, serverbinding, kontekststempling og Flow-grener                                                                                                                                                                                                                           | L3              |
| Personlig trådliste                                            | Funksjonelt/teknisk       | Mangler                      | Tilpass eksisterende liste/controller; aldri siste organisasjon som privatfilter                                                                                                                                                                                                       | L4              |
| Svar, tråddetalj og filscope for nye roller                    | Teknisk/konfigurasjon     | Ikke verifisert/ufullstendig | Avhengighetsviewer må verifiseres; deler uten lokal kode kan kreve annen pakkes eier                                                                                                                                                                                                   | L1, L4          |
| Kontaktpunkt i støttevarsling                                  | Teknisk                   | Mangler integrasjon          | Varsling bruker Inquiry-kontakt; godkjenn øyeblikksbilde kontra aktuell adresse                                                                                                                                                                                                        | L0, L3          |
| «Du sender som …» og kontekstbytte                             | Funksjonelt/teknisk       | Delvis implementert          | Kontekstlinje finnes; selve skjemaet må bindes til faktisk operasjon. Besluttet 8. desember: oppretteren kan fullføre innsending og gjenoppta nytt bundet utkast i opprinnelig org hvis ny serverkontroll består; aldri vis/flytt til ny org. Gamle utkast og teknisk binding gjenstår | L1, L3          |
| Minimumsrettigheter og intern behandling av personhenvendelser | Konfigurasjon             | Uavklart/ikke org-verifisert | CRUD/FLS, sharing, kø/eier, svar og lukking som egen gjennomgående kontroll                                                                                                                                                                                                            | L0, L3–L4       |
| Feature toggles for portal og roller                           | Teknisk/konfigurasjon     | Implementert                 | Gjenbruk ni eksisterende flagg; tjenesteaktivering må kobles til komplett backend                                                                                                                                                                                                      | L1–L5           |
| Selektiv pilot og oppgraderingssikker konfigurasjon            | Konfigurasjon/drift       | Delvis avklart               | Eksisterende faseprofiler aktiverer alle brukerflagg; ikke trygg selektiv partnerpilot uten avstemming                                                                                                                                                                                 | L0, L5          |
| Repo mot scratch, effektiv tilgang og publisert nettsted       | Verifisering              | Delvis verifisert            | Mål, metadata og 68 Apex-tester verifisert; flagg-/permission-avvik og sluttbruker-/filverifisering gjenstår                                                                                                                                                                           | L0, L5          |

## 2. Tidligere planlagte endringer som ikke lenger skal bygges

- Ny separat portal, ny rollesidekomponent og nytt generelt rolleregister.
- Ny `AAREG_RoleAccessService` eller ny feature-toggle-mekanisme.
- Ny domenekontaktmodell eller alternativ e-posttabell.
- Adressefelter på ACR eller privat e-post på Contact som ny master.
- Bruk av `AccountContactRelation.Roles` til portalroller eller tilgang.
- Generelt krav om ADR-0002/0003-godkjenning før hele oppgaven kan fortsette.
  Kontaktmodellretningen er allerede avklart; de gjenværende tilgangs- og
  kommunikasjonsbeslutningene skal behandles konkret.
- Uendret videreføring av alle sikkerhetsfunn fra november. HomeController og
  deler av utkastflyten er strammet inn.

## 3. Det som varierer mellom brukergruppene

| Rolle             | Identitet og kontekst                                | Hva kan gjenbrukes                                  | Hva må avklares/fullføres                                                 |
| ----------------- | ---------------------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------------- |
| Arbeidsgiver      | Innlogget person og validert organisasjon fra Altinn | Portal, velger, profiler, søknad og avtalevisning   | Kontroll av operasjon, record-scope og støttebinding                      |
| Samarbeidspartner | Innlogget person og valgt organisasjon i dagens kode | Samme rolleskall og dialogkomponenter               | Autoritativ representasjon, tilbakekalling, capability-/skriverettigheter |
| Privatperson      | Innlogget person på egne vegne, uten organisasjon    | Portal, personprofil og visuelle dialogbyggesteiner | Egen henvendelse, tråd, svar, filer, adresser og intern behandling        |

## 4. Avhengigheter

```mermaid
flowchart LR
    D[Kontaktmodell: besluttet og implementert] --> P[Personbinding og kontaktpunkt]
    G[Godkjent rettighets- og meldingsmatrise] --> O[Operasjon og record-scope]
    E[Eksisterende portal] --> O
    O --> S[Støtteinnsending]
    P --> S
    S --> M[Liste, detalj, svar, filer og varsling]
    M --> V[Pilot og tilbakerulling]
    R[Org-avstemming og lisens-/delingsevidens] --> V
```

Partneravklaring trenger ikke blokkere ferdigstilling av arbeidsgiverens støttebinding.
Personlig innsending kan deployeres mørkt før personlig meldingslesing er ferdig,
men skal ikke aktiveres for brukere før nødvendig svar-, fil- og varslingsflyt er
verifisert. Ingen gap lukkes bare fordi en knapp er synlig eller en lokal mocktest er grønn.
