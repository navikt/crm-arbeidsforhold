# Avklaringsskjema: direkte lenker, portal og feil

**Oppdatert:** 7. desember 2026. **Status:** G7, delvis implementert og ikke org-verifisert.
Filnavnet er ikke godkjenning.

## Eksisterende kontrakt som bevares

- Hovedside med EntryPortal/gammel forside og eksisterende rollesider
  `Arbeidsgiver__c`, `Samarbeidspartner__c`, `Privatperson__c`.
- Rollepathene er `arbeidsgiver`, `samarbeidspartner`, `privatperson`.
- Forsiden behandler `type=employer|agent|private-person`; org er ni siffer.
- Serveren returnerer `outcome`, `reason`, `roleKey`, `contextType`,
  `organizationNumber` og `capabilities`. **Ikke** erstatt med `status/statusCode`.
- `no-access` og `role-not-active` inngår i eksisterende portalvisning.
  Andre foreslåtte koder blir ikke godkjent ved å stå i dette skjemaet.

## Utfall og kildegrense

| Situasjon                        | Utgangspunkt / vedtak som skal bekreftes                                    |
| -------------------------------- | --------------------------------------------------------------------------- |
| Gyldig rolle/kontekst og GRANTED | Bare godkjente tjenester; tjenestens servergrense sjekker faktisk operasjon |
| Orgrolle uten gyldig org         | Velger/avslag etter eksisterende kontrakt                                   |
| Privat med org                   | Ugyldig kontekst; ingen stille bruk av gammel virksomhet                    |
| Ingen relevant tilgang           | DENIED med trygg portalretur/fast melding                                   |
| Inaktiv/ukjent rolle             | Ingen tilgang; eksisterende trygg retur                                     |
| Teknisk kildefeil                | TECHNICAL_ERROR, egen feil/retry uten gammel godkjenning                    |
| Manglende innlogging             | Avklar faktisk login-/returatferd i nettstedet                              |
| Tom godkjent liste               | Tomtilstand, ikke automatisk kildefeil                                      |

`pageAccess`, navigasjon, sessionStorage og queryparametere er ikke autorisasjon.
Ingen vilkårlig ekstern returnUrl eller frie tekniske/personlige feildetaljer.

## Gjenstående vedtak og verifisering

- [ ] Faktisk publisert rolle-/tjenesterute og login/retur.
- [ ] Tillatte returadresser og fixed message-allowlist.
- [ ] Direkte søknads-/avtale-/tråd-/fillenker mot samme operative scope.
- [ ] Retry, timeout og sikker logging etter eksisterende mønster.
- [ ] Rollebytte, orgbytte, flere faner og cacheoppfrisking.
- [ ] EntryPortal/rolle av, manglende flagg, permission og teknisk feil.
- [ ] Viewerens detalj-/svar-/filkontrakt verifisert separat.

## Testkrav

Gjenbruk portal-/rolleside-Jest. Utvid bare konkret ny atferd.
Kjør Apex-negative direkte kall og full nettstedsreise med faktisk ekstern
minimumstilgang i verifisert ikke-produksjonsorg. Portaltest alene er ikke
publiserings-, fil- eller login-evidens.

## Godkjenning

| Ansvar                | Vedtak / dato / ikke-sensitiv saksreferanse |
| --------------------- | ------------------------------------------- |
| Nettsted-/produkteier | Fyll ut                                     |
| Teknisk-/pakkeeier    | Fyll ut                                     |
| Tilgang/personvern    | Fyll ut                                     |

G7 inngår i L0/L4/L5; ikke bygg nye sider for å lukke et runtime-evidensgap.
Se [register](open-questions.md) og
[originalskjema](archive/2026-12-07/Direkte%20lenke-%2C%20portal-%20og%20feilkontrakt%20er%20godkjent.md).
