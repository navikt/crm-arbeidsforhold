# Avklaringsskjema: datakilder og rettigheter

**Oppdatert:** 7. desember 2026. **Status:** Åpen G1 og relevant G2/G5.
Filnavnet betyr ikke at kildene er godkjent.

## Fast utgangspunkt

Skill identitet, representasjon, operativ rettighet og Salesforce-datatilgang.
Den godkjente kontaktmodellen skal ikke velges på nytt:

- Domenekontakten er knyttet til portalbrukeren med unik identitetsnøkkel.
- ACR er forvaltet organisasjonsrelasjon, ikke autorisasjonskilde.
  `AccountContactRelation.Roles` inngår ikke.
- KRR, User.ContactId, User.Email og Person Account endres ikke.
- Personpolicy krever personidentitet og ingen organisasjon, men det gir
  ikke automatisk rett til personlig støtte, svar eller filer.

## Partner: kilde- og konfliktvedtak

Oppdragsgiver har oppgitt ressursen
`nav_arbeidsforhold_aa-registeret-oppslag-samarbeidspartnere` for
samarbeidspartneres brukerstøtte. Den er ikke funnet i den undersøkte lokale
koden. Operasjoner og teknisk kontrakt er ikke verifisert; partnerens
operasjoner avklares for L2. Opplysningen gir ikke i seg selv partneren
tilgang i L1.

**Senere kildegrunnlag:** Et utdrag oppgitt av oppdragsgiver knytter
oppslagsressursen til brukerstøtte for samarbeidspartnere. Det beskriver ikke
operasjoner eller den tekniske rettighetskontrakten; disse avklares fortsatt
for L2. Se [beslutningsloggen](decision-log.md) for kilde og begrensninger.

| Beslutning           | Observert / utgangspunkt                | Vedtak som skal fylles ut           |
| -------------------- | --------------------------------------- | ----------------------------------- |
| Pålogget identitet   | Eksisterende innlogging og serverbruker | Fyll ut verifiseringskrav           |
| Representasjon       | Partner bruker i dag Employer-policy    | Autoritativ kilde og kildeeier      |
| Operativ rettighet   | Kopiert Altinn-ressursmetadata          | Ressurs/vilkår per operasjon        |
| Ferskhet             | Må vurderes ved faktisk handling        | Målbart oppfriskingskrav            |
| Tilbakekalling/utløp | Ikke bevis ut fra lagret ACR            | Stopp-/lese-/svarregel              |
| Flere kilder         | Ingen automatisk fallback godkjent      | Prioritet og sikker konfliktregel   |
| Salesforce-tilgang   | Ikke org-verifisert                     | Lisens, profil, CRUD/FLS og sharing |

Avklar også flere samtidige organisasjoner/roller, vedlikeholdsansvar,
sporbarhet og håndtering av kilde utilgjengelig. Ingen ny/live integrasjon
uten separat godkjenning.

## Person: egen-scope og kildebruk

| Beslutning                   | Fast grense                                            | Vedtak som skal fylles ut                                   |
| ---------------------------- | ------------------------------------------------------ | ----------------------------------------------------------- |
| Personbinding                | Hentes/valideres på serveren, ikke klientens person-ID | Manglende/duplikat binding                                  |
| Egen Inquiry/tråd/svar/filer | Ingen automatisk org-/kryssrolle-synlighet             | Eksakte lese-/skrivegrenser                                 |
| Kontaktpunkt                 | Privat adresse, ingen orgfallback                      | Innsendingssnapshot eller aktuell adresse ved senere varsel |
| Adresseendring               | Eksisterende profil-/kontaktpunktmodell                | Hvem kan rette og sporingsbehov                             |
| Skjerming                    | Eksisterende ekskludering og gammel flyt bevares       | Nye og allerede opprettede meldinger                        |
| Salesforce-tilgang           | Ekstern minimumstilgang verifiseres separat            | Faktisk lisens/profil/permissions                           |

## Test- og feilkontrakt

- Aktiv representasjon gir bare vedtatt scope; ingen/tilbakekalt/utløpt
  representasjon gir avslag.
- Kildefeil gir TECHNICAL_ERROR uten operasjon, ikke godkjent cached tilgang.
- ACR uten aktuell rettighet gir ikke automatisk tilgang. En rettighet uten
  ACR må vurderes etter vedtatt kilde, ikke avvises ut fra et nytt implisitt krav.
- Privatperson får ingen virksomhetsdata fra tidligere orgvalg.
- Test direkte kall, to personer, to organisasjoner, flere roller og minimumstilgang.

## Godkjenning

| Ansvar                     | Vedtak / dato / ikke-sensitiv saksreferanse |
| -------------------------- | ------------------------------------------- |
| Representasjons-/kildeeier | Fyll ut                                     |
| Produkt-/domeneeier        | Fyll ut                                     |
| Teknisk ansvarlig          | Fyll ut                                     |
| Tilgang/personvern         | Fyll ut                                     |

G1 blokkerer partneraktivering L2, ikke arbeidsgiverbinding L1.
Personens grensebeslutninger inngår i L3–L4.
Se [register](open-questions.md) og
[originalskjema](archive/2026-12-07/Datakilder%20for%20partner-%20og%20privatpersonroller%20er%20avklart.md).
