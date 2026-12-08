# Risiko og teststrategi

**Oppdatert:** 8. desember 2026.
Faktiske resultater står i [verifiseringsrapporten](verifisering.md).
Nedenstående nye scenarioer er testkrav, ikke allerede beståtte tester.

## Prioritering besluttet 8. desember 2026

L1 er første utviklingsleveranse. Prioriter eksisterende risikoer for
arbeidsgiverregresjon, feil utkast-/filscope, kontekstbytte og gamle ubundne
utkast. Valget endrer ikke risikovurderingen eller godkjenner konkrete
akseptansekriterier. L1s testkontrakt konkretiseres etter operasjonsmatrisen;
fullført ekstern brukerreise kreves før leveransen godkjennes.
Partner- og personscenarioene beholdes for sine senere leveranser.
Ingen nye tester eller orgkontroller er kjørt ved denne prioriteringen.

## Risikoer og mottiltak

| Risiko                                   | Konkret observasjon                                                       | Mottiltak / leveranse                                                   |
| ---------------------------------------- | ------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| Eksisterende arbeidsgiverflyt endres     | Søknader, avtaler, støtte og tråder bruker fortsatt organisasjonskontekst | Regresjon med ny vei av og på; L1/L5                                    |
| Partner gis for mye tilgang              | Partner kopierer arbeidsgivers ressursmetadata                            | Godkjent kilde og lese-/skrivematrise før aktivering; L0/L2             |
| Persondata arver gammel virksomhet       | Støtteskjema, trådlisteserver og Flows er organisasjonsorienterte         | Eksplisitt personbinding og Flow-/liste-/filtest; L3/L4                 |
| UI forveksles med serververn             | Rollestyring finnes, operative kall er bare delvis koblet                 | Test samme offentlige grense direkte; L1–L4                             |
| Utkast/filer får feil scope              | Serverbinding finnes, produktkall til opprettelse mangler                 | Koble beginDraft og verifiser hele kjeden; L1/L3                        |
| Søknadsstøtte omgår bundet utkast        | Separat `createThreadForApplication`-gren sender ikke `uploadedFiles`     | Bevar søknadskobling, autoriser søknad/org og verifiser filforelder; L1 |
| Varsling sendes til feil adresse         | Støtteflow bruker Inquiry-kontakt som TargetObjectId                      | Godkjent kontaktpunkt/snapshotregel gjennom faktisk Flow/kø; L3         |
| Personlig liste skjuler viewerhull       | Detalj/svar/filer er pakkeeid og ikke fullt tilgjengelig lokalt           | Pakke- og orgkontrakt, negativ direkte record-/filtest; L0/L4           |
| Skjermet gammel flyt brytes              | Ny kontaktmodell/portal har eksisterende ekskludering                     | Bevar gammel flyt; avklar nye/eksisterende persondata; L0/L3/L5         |
| Pilot aktiverer alle nye roller          | Faseprofiler setter alle brukerflagg                                      | Selektiv konfigurasjon, før-/etterverdier, oppgraderingstest; L5        |
| Rollback etterlater utilgjengelig dialog | Personhenvendelser kan ikke flyttes til gammel orgliste                   | Avtalt sikker oppfølging og faktisk rollback-test; L4/L5                |
| Feil skjules som tomt resultat           | Brede catches/fail-closed-fallbacks finnes i eksisterende kode            | Skill avslag/teknisk feil og følg etablert logging uten persondata      |
| UI/server-gates avviker                  | Private profilpanel og profilserver har ikke identisk gateplassering      | Test kombinasjoner av rolle-/profil-/adresseflagg; L3/L5                |
| Metadata antas lik org                   | Repo viser private OWD og flagg av, ikke effektiv kjøring                 | Lesende avstemming og ekstern minimumstilgang; L0                       |

## Eksisterende fundament som skal gjenbrukes

### Vedtatt rettighetsgrunnlag for L1 – 8. desember 2026

Bevaring av støtteadgang skal testes separat med bare søknadsrettighet og bare
brukerstøtterettighet for aktuell virksomhet. Test også ingen rettighet,
tilbakekalling, rettighet bare for annen virksomhet og teknisk kildefeil.
Dette reduserer risikoen for utilsiktet innstramming når serverbinding kobles
til skjemaet. Testene er krav, ikke gjennomførte resultater.
Utkasteierskap er avklart nedenfor; øvrig operasjonsmatrise er fortsatt åpen.

### Påfølgende vedtak samme dag – personlige utkast i L1

Utkasteierskap er deretter avklart: bare oppretteren med aktuell
virksomhetsrettighet kan åpne, redigere, sende og håndtere utkastets vedlegg.
Test negativt med en annen ekstern bruker som har rettighet for samme
virksomhet, også gjennom direkte server- og filkall.
Test positivt at oppretteren fortsatt kan bruke den godkjente flyten.
Ingen kollegaovertakelse inngår; det reduserer kompleksitet, men innebærer at
utkast ikke kan overtas ved fravær. Tilgang til innsendte henvendelser og
intern behandling er ikke avgjort gjennom dette vedtaket.

### Påfølgende vedtak samme dag – innsending ved kontekstbytte

En allerede startet innsending kan fullføres for opprinnelig virksomhet etter
bytte hvis ny serverkontroll fortsatt godkjenner handlingen. Den flyttes aldri
til ny virksomhet. Oppretteren kan også gjenoppta et nytt, serverbundet utkast
i opprinnelig kontekst etter bytte dersom ny serverkontroll består. Test
tillatt fullføring/redigering i opprinnelig scope og avslag ved
tilbakekalt/utløpt rettighet, endret status, annen bruker eller ugyldig scope.
Verifiser at ingen Inquiry-/Thread-/filbinding bruker ny valgt virksomhet og
at utkastet ikke vises i ny kontekst. For eldre, ubundne utkast er policyen
besluttet: videre bruk bare når serveren kan verifisere oppretter, opprinnelig
virksomhet, status og filscope; ellers start nytt utkast. Test begge utfall
uten massebinding eller migrering. Den tekniske kartleggingen av hvilke
historiske utkast som kvalifiserer gjenstår. Dette er krav, ikke testbevis.

L1 omfatter også «Søknad under behandling». Test at serveren kontrollerer at
valgt søknad tilhører den opprinnelige virksomheten og at brukeren har den
eksisterende tilgangen som kreves; `SUPPORT` alene skal ikke gi ny
søknadslesetilgang. Oppdragsgiver har valgt Thread som mål for vedlegg; test at
serveren først validerer filenes binding til utkast/oppretter, at tråden
beholder søknadskoblingen og at viewer/tilgang faktisk viser Thread-filer.
Thread er ikke implementeringsklart før denne pakkegrensen er verifisert.
Dette er krav, ikke testbevis.

Portal- og rolleside-Jest dekker allerede blant annet navigasjon, valg og
feiltilstander. Kontaktmodell-/Experience-script-tester kontrollerer lokale
kontrakter. MessageUploadService har egne Apex-tester for binding. Dette
erstatter ikke produktkobling, Flow-kjøring, ekstern deling eller viewer-evidens.

Finn de nærmeste eksisterende testfilene før en skive startes. Oppdater dem
med noen få atferdstilfeller som ville feilet uten endringen; ikke bygg et
parallelt testsett eller tester som bare gjentar metadata-konstanter.

## Vertikale testskiver

| Skive | Offentlig testseam                                            | Viktige positive/negative scenarioer                                                                                     |
| ----- | ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| L1    | Støtteskjema → controller → beginDraft → fil → ferdigstilling | Gyldig org, annen bruker/org, feil/slettet rettighet, orgbytte etter start (opprinnelig scope), gamle utkast og flagg av |
| L2    | RoleAccessService og faktisk operativ controller              | Godkjent partnerkilde, kildekonflikt, tilbakekalling, to organisasjoner, avtale-lesing kontra endring                    |
| L3    | Personlig innsending gjennom server og faktisk automatisering | Ingen org, gammel org valgt, privatadresse mangler, adresseendring, skjerming, tråd-/e-postkøbinding                     |
| L4    | Trådliste og pakketjenestens detalj/svar/filer                | To personer, to roller, direkte record/fillenk, lukket tråd, saksbehandlersvar                                           |
| L5    | Publisert nettsted med godkjent ekstern testbruker            | Login/direkte lenke, valgt kontekst, to faner, flagg-/permissionmatrise, rollback                                        |

Test både at uautoriserte handlinger avvises og at godkjent bruker fortsatt
kan utføre riktig handling. Mocks skal gi eksplisitte avslag og tekniske feil,
ikke suksessformede standardresultater.

## Tilgang og personvern

- Apex tester bruker `System.Assert.*`, `System.Test.*` og relevante
  `System.runAs`-scenarioer etter lokale instrukser.
- Intern `Minimum Access - Salesforce` brukes der atferden ikke krever mer.
  Den er **ikke** automatisk en gyldig ekstern Experience Cloud-profil.
- Verifiser faktisk ekstern lisens, profil, Apex Class Access, permission sets,
  CRUD/FLS og record-/fildeling separat. Ingen View All/Modify All for å få
  brukerreisen til å «virke».
- ACR og sessionStorage er ikke autorisasjon. Scope testes ved lesing,
  opprettelse, endring, svar, opplasting, sletting og nedlasting.
- Bruk syntetiske data, ingen persondata i logger, skjermbilder eller repo.
  Ingen live Altinn/P360-kall i denne analyse-/testplanen.

## Cache, kontekst og feil

`aaregPortalFlag` deler pågående forespørsel, ikke en varig tilgangsbeslutning.
MyThreadsController er cacheable; test faktisk oppfrisking ved bytte.
Autorisasjon gjøres på serverhandlingen uavhengig av tidligere GRANTED/UI.

Test trygg rolle-/URL-allowlist, manglende org der den kreves, org der den ikke
skal brukes, ukjent rolle, avslag, teknisk feil og avgrenset retry.
Pågående innsending skal aldri flyttes til ny organisasjon.

## Valideringsrekkefølge

1. Fokusert lokal Jest-/Node-test ved relevant skive.
2. Fokusert formatteringskontroll av endrede filer.
3. Godkjent målverifisering og fokuserte Apex-/Flow-/metadata-kontroller.
4. Ekstern minimumstilgang og full brukerreise for den ferdige rollen.
5. Selektiv pilot og faktisk rollback før bredere aktivering.

Manglende orgtilgang blokkerer Apex og runtime-evidens, ikke et dokumentert
lokalt testresultat. Registrer kommando, resultat, revisjon og blokkert
forutsetning i [verifiseringsrapporten](verifisering.md).
