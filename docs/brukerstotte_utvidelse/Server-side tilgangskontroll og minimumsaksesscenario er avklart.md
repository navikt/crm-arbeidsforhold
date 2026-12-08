# Avklaringsskjema: servergrenser og minimumstilgang

**Oppdatert:** 7. desember 2026. **Status:** Åpen G5 og relevant G2/G3/G7.
Filnavnet betyr ikke at tilgangen er verifisert.

## Fast serverkontrakt

Klient, URL, sidevisning, ACR og lagret organisasjon er ikke autorisasjonsbevis.
Hver berørt operativ grense skal:

1. Identifisere pålogget bruker på serveren.
2. Validere rolle, aktuell rettighet og organisasjons-/personbinding.
3. Håndheve vedtatt operasjon og record-/filscope.
4. Kontrollere CRUD/FLS og sharing i faktisk execution mode.
5. Avvise uten data/skriving ved avslag eller teknisk feil.
6. Følge etablert feil-/loggmønster uten persondata eller secrets.

`decide` bruker `outcome`, `reason` og eksisterende felt, ikke et nytt generelt
statusobjekt. Operative endpoints kan ha egne eksisterende feilkontrakter;
de skal ikke automatisk returnere en portalavgjørelse.

## Metode- og datamatrise som skal fylles ut

| Grense                                 | Observert                                                 | Vedtak / nødvendig verifisering                                     |
| -------------------------------------- | --------------------------------------------------------- | ------------------------------------------------------------------- |
| Portal getPortal/decide/orgliste       | Eksisterende rolle-/flagg-/organisasjonspolicy            | Sideeffekter, feil og effektiv minimumstilgang                      |
| Støtteutkast                           | beginDraft/binding finnes; skjema bruker gammel initDraft | Tillatte input, eier/status/kontekst og gammel utkastkompatibilitet |
| Redigering/ferdigstilling/filberikelse | Utkastvalidering er delvis koblet                         | Full negativ record-/filscope, allowlist og aktuell rettighet       |
| Trådliste                              | Konto fra LastUsedOrganization, cacheable                 | Godkjent org-/personfilter og oppfrisking                           |
| Detalj/svar/filer                      | Pakkeeid viewer                                           | Direkte kall/lenker, CRUD/FLS, sharing og lukket tråd               |
| Profil/kontaktpunkt                    | Egen gate og kontekstmodell                               | Rolle-/profil-/adressekombinasjon og manglende adresse              |
| Søknad/avtale                          | Eksisterende status-/deling-/FLS-kontroller               | Vedtatt lese-/skriveoperasjon; ikke generell sertifisering          |

Fyll ut konkrete metoder, objekter, lesbare/skrivbare felt, execution mode,
bulkgrenser, callout/DML-rekkefølge, testseam og forventet feil.
Ingen View All/Modify All for å omgå manglende scope.

## Minimumstilgang: to separate scenarier

### Intern Apex-testbruker

Bruk `Minimum Access - Salesforce` og `System.runAs(minimumAccessUser)`
der atferden ikke krever sterkere rettigheter. Gi bare scenarioets nødvendige
permission sets. Assertion/lifecycle bruker `System.Assert.*` og `System.Test.*`.
Et privilegert oppsett må ikke skjule manglende sluttbrukertilgang.

### Faktisk ekstern Experience Cloud-bruker

En ekstern bruker skal **ikke** automatisk opprettes fra den interne
Minimum Access-profilen. Verifiser faktisk ekstern lisens og kompatibel profil,
nettstedsmedlemskap, nødvendig bruker-/kontaktbinding og minst mulige permissions.

| Oppsett                                  | Faktisk konfigurasjon / evidens som skal fylles ut |
| ---------------------------------------- | -------------------------------------------------- |
| Ekstern lisens/profil                    | Fyll ut, ikke inventer                             |
| Nettstedsmedlemskap og Apex Class Access | Fyll ut                                            |
| Inquiry/Thread/svar/filer                | CRUD/FLS og effektiv record-/fildeling             |
| Kontaktpunkt/profil                      | Kontekstbegrensede lese-/skrivemuligheter          |
| Intern saksbehandler                     | Minste kø-/group-/sharing-/svarrett                |

Interne public groups/sharing rules etter ADR-0010 er ikke ekstern
autorisasjon. Kontaktmodellens Admin-permission skal ikke brukes som ekstern profil.

## Negative og positive tester

- Godkjent bruker utfører bare vedtatt operasjon innen eget scope.
- Annen bruker/person/org/rolle eller filbinding gir ingen data/skriving.
- Manglende rettighet, tilbakekalling, feil status, manglende CRUD/FLS og sharing.
- Tekniske kildefeil skilles fra avslag; tom liste skilles fra feil.
- Direkte controllerkall, tråd-/fillenker, opplasting, kobling, sletting og nedlasting.
- Gammel arbeidsgiver-/støtteflyt, flagg av og skjerming.
- Personhenvendelse med gammel organisasjon valgt, intern svar/lukking og rollback.

Org-avhengige tester kan ikke merkes bestått uten faktisk resultat.
Se [verifiseringsrapporten](verifisering.md).

## Godkjenning

| Ansvar                         | Vedtak / dato / ikke-sensitiv saksreferanse |
| ------------------------------ | ------------------------------------------- |
| Tilgang/personvern             | Fyll ut                                     |
| Salesforce-/nettstedsansvarlig | Fyll ut                                     |
| Teknisk-/pakkeeier             | Fyll ut                                     |
| Produkt-/dialogeier            | Fyll ut                                     |

Lukk G5 for den aktuelle skiven, ikke som generell godkjenning av alle
gamle controllere. Se [register](open-questions.md), [plan](implementation-plan.md)
og [originalskjema](archive/2026-12-07/Server-side%20tilgangskontroll%20og%20minimumsaksesscenario%20er%20avklart.md).
