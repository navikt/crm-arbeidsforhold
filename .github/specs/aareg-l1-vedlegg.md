# Spesifikasjon: vedlegg i L1 brukerstøtte

**Status:** Utkast for gjennomgang; sikkerhets- og integrasjonsgatene er åpne.
**Eier:** Team Arbeidsforhold.
**Overordnet:** [L1 brukerstøtte for arbeidsgiver](aareg-l1-brukerstotte.md).

## Brukerbehov

Som arbeidsgiver vil jeg legge ved filer når jeg sender en generell eller
søknadsrelatert henvendelse, slik at Nav mottar dokumentasjonen sammen med
meldingen. Autoriserte representanter for samme virksomhet skal kunne se
vedlegg ved riktig melding og legge ved nye filer i svar på en åpen tråd.

## Krav og akseptansekriterier

| ID | Krav |
| --- | --- |
| V-01 | Begge henvendelsestyper kan sendes med og uten vedlegg. Skjemaet viser opplasting og tydelig feil hvis en fil ikke kan brukes. Bekreftelse vises ikke når innsendingen mislykkes. |
| V-02 | Bare oppretteren med aktuell støtterett kan håndtere filer i sitt uferdige utkast. Serveren verifiserer filens proveniens og binding til oppretter, utkast og opprinnelig virksomhet. Fil-ID eller klientkontekst alene er ikke bevis. |
| V-03 | Opplasting før serverkontroll må ikke gjøre filen tilgjengelig for uvedkommende eller knytte den til feil virksomhet. Privat mellomlagring er en godkjent retning som må verifiseres i faktisk Experience Cloud; eksakt mekanisme er ikke ferdig godkjent. |
| V-04 | Innsendingen kontrollerer alle filer, oppretter riktig tråd og melding og ferdigstiller henvendelsen med nødvendige filkoblinger. Feil etterlater ingen delvis innsendt henvendelse eller falsk suksess. En separat privat opplasting kan gjenstå for sikker opprydding. |
| V-05 | En søknadsrelatert henvendelse beholder riktig søknad. Vedlegg knyttes til tråden etter kontroll mot det bundne utkastet, og det må finnes pålitelig kobling fra vedlegg til riktig melding. |
| V-06 | Autoriserte representanter kan se og laste ned riktige innsendte filer etter aktuell serverkontroll. Annen virksomhet, manglende eller tilbakekalt rettighet og direkte filkall utenfor scope avvises. Alternative filkoblinger må inngå i vurderingen. |
| V-07 | Nye filer kan legges ved svar i en åpen tråd av en representant med nødvendig svarrett. Innsendte filer kan ikke endres, erstattes eller slettes av eksterne brukere. |
| V-08 | Vedlegg vises ved meldingen de tilhører. Eldre vedlegg uten sikker meldingskobling vises separat som «Eldre vedlegg – melding ukjent» bare når proveniens og tilgang kan verifiseres; tilhørighet skal ikke gjettes. |
| V-09 | Innsendte filer må ikke være utsatt for sletting fra den eksisterende daglige Draft-oppryddingen. Test samtidig opprydding, innsending, feil og alle relevante koblinger. |
| V-10 | Private restfiler etter avbrutt eller avvist opplasting kan ryddes tidligst 24 timer etter opplasting. Sletting krever pålitelig proveniens og kontroll av at filen ikke er delt eller har fått andre koblinger. Ved usikkerhet slettes den ikke. Dette er adskilt fra eksisterende Draft-opprydding. |
| V-11 | Brukeren får informasjon om gjeldende filgrenser. Eksisterende skjerm angir maksimalt 10 filer, 10 MB per fil og formatene PDF, DOCX, XLSX, PNG, JPG og JPEG; verifiser at server og portal håndhever avtalt grense før aktivering. |

## Avhengigheter og åpne avklaringer

- Eksisterende viewer er pakkeeid. Faktisk visning, nedlasting og vedlegg i
  svar er ikke verifisert. Undersøk en løsning innenfor dette repoet og stopp
  for avklaring hvis pakkeeid kode må endres.
- Valg av lagring, pålitelig proveniens, sharing og samtidighetsvern må få
  menneskelig sikkerhetsgjennomgang. `Visibility=AllUsers` er ikke godkjent
  som generell løsning.
- Én servertransaksjon for tråd, melding, filkoblinger og ferdigstilling er
  anbefalt i det tekniske grunnlaget, men løsningen er ikke ferdig godkjent.
- Utform opprydding slik at delte, innsendte eller uavklarte filer ikke
  slettes. Avklar interne arkiv- og personvernkrav.
- Teknisk tilgang til riktig søknad og melding må verifiseres uten å utvide
  rettighetene i eksisterende søknadsløsning.

## Foreslått privat filbinding

**Status:** Retningen er valgt for videre undersøkelse. Mekanisme, tilgangsmodell
og produksjonsimplementering er ikke godkjent eller verifisert.

1. Filen lastes opp privat uten `ContentDocumentLink` til Draft. En separat,
   servereid registrering skal ved opplasting binde den konkrete filversjonen
   og dokumentet til utkastet, oppretteren og den opprinnelige virksomheten.
   Brukeren må ikke kunne opprette eller endre registreringen direkte.
2. Registreringen må bygge på verifiserbar informasjon fra selve opplastingen.
   En senere registrering basert på fil-ID, opplaster eller klientkontekst
   alene er ikke tilstrekkelig: Samme bruker kan ha flere utkast.
3. Ved innsending kontrollerer serveren aktuell rettighet for den opprinnelige
   virksomheten, utkastets status og alle filregistreringer på nytt. En annen
   versjon, uavklart deling eller inkonsistent binding avvises. De godkjente
   filene knyttes til riktig melding og tråd i samme transaksjon som
   innsendingen; feil skal ikke gi delvis innsending eller falsk kvittering.
4. Eksisterende Draft-opprydding beholdes. Private restfiler omfattes av V-10.
   Hvis utkast eller binding slettes, må eventuell videre håndtering fortsatt
   bygge på tilstrekkelig servereid proveniens. Ved manglende bevis eller
   uavklart deling skal filen ikke slettes automatisk.

En opplastingsmarkør via `lightning-file-upload` og behandling ved opprettelse
av `ContentVersion` er én mulig mekanisme, ikke et bevist design. Undersøk om
serveren kan validere markøren og etablere bindingen atomisk uten å lagre
token i klartekst eller eksponere det i logger. Avklar nødvendige felt,
tilganger og eventuelle triggere, og hvordan løsningen påvirker eksisterende
filopplasting. Flere filer i én opplasting, gjenbruk av markøren og nye
filversjoner krever særskilt vern; én engangsmarkør kan ikke uten videre
antas å fungere for hele flerfilopplastingen.

Et enklere alternativ med `lightning-input` av type `file` og Apex oppfyller
ikke dagens mål om 10 MB per fil: Salesforce dokumenterer en grense på 3,5 MB
for denne komponenten. Dette er ikke et vedtak om å redusere filgrensen.

### Nødvendig verifisering før aktivering

- Test ved den offentlige opplastings- og innsendingsgrensen med to utkast
  for samme bruker, annen bruker og virksomhet, tilbakekalt rettighet og
  organisasjonsbytte. Bevis at en fil ikke kan flyttes mellom utkast.
- Test gjenbruk av markør og fil, eksisterende dokument, ny versjon, endret
  filinnhold eller eierskap og alternative koblinger. Test at innsendte filer
  ikke kan erstattes, endres eller slettes av eksterne brukere.
- Test flere samtidige opplastinger, innsending, fjerning og opprydding,
  inkludert feil og gjentatte kall. Avklar låserekkefølge og callout/DML-grense
  før binding og rettighetskontroll anses som trygge.
- Verifiser faktisk privat opplasting, markørens levetid og serverbinding i
  Experience Cloud med syntetiske data. Tidligere scratch-test beviste bare
  privat opplasting i den undersøkte situasjonen, ikke denne bindingen.
- Verifiser visning og nedlasting for en annen autorisert representant og avslag
  via alle relevante tilgangsveier. Vurder også den eksisterende filens
  opplasterkobling, ikke bare nye koblinger til melding og tråd.
- Gjennomfør menneskelig sikkerhetsreview av proveniens, metadata, tilganger,
  datalivssyklus og restfilopprydding. Filsperren beholdes til disse og øvrige
  gater i spesifikasjonen er oppfylt.

## Testmatrise

1. Positiv generell og søknadsrelatert innsending med én og flere tillatte
   filer, samt uten filer. Kontroller riktig utkast, virksomhet, søknad, tråd,
   melding, filkoblinger og brukerens kvittering.
2. Avvis annen brukers fil, feil utkast eller virksomhet, ugyldig fil,
   overskredet grense, tilbakekalt rettighet og kildefeil. Test direkte kall.
3. Test organisasjonsbytte, samtidige opplastinger, innsending og fjerning,
   dobbeltinnsending og feil mellom transaksjonssteg. Ingen feilaktig suksess
   eller filflytting til ny virksomhet.
4. Test visning og nedlasting for oppretter og annen autorisert representant,
   avslag for uvedkommende, ugyldig fillenke og annen filkobling; test svar
   med vedlegg og avslag ved lukket tråd.
5. Test restfil før og etter 24 timer, manglende eierskapsbevis, deling og nye
   koblinger, samt sikker håndtering ved samtidig innsending/opprydding.
6. Kjør fokuserte Jest- og Apex-tester og deretter faktisk nettlesertest i
   verifisert scratch-org med syntetiske data. Dokumenter manglende lisens,
   tilgang eller annen blokkering uten å erstatte faktisk test med en mock.

## Nåværende evidens og begrensning

- L1-pilotens eksisterende skjema skjuler opplastingen, og servergrensen
  avviser utkast med filer. Dette er en midlertidig sperre, ikke oppfyllelse
  av vedleggskravet.
- En tidligere isolert Apex-test viste at en fil teknisk kan kobles til både
  tråd og melding. Andre isolerte delingstester er ikke bevis for faktisk
  portalvisning, Altinn-kontroll eller sikker tilgang via alle filkoblinger.
- En avgrenset Apex-probe uten Experience-nettverkskontekst feilet på
  `NetworkId`. Det er ikke bevis på at nettleseropplasting feiler. En tidligere
  probe med nettverksmedlemskap ga begrenset positiv evidens for privat fil,
  men ikke for faktisk `lightning-file-upload` eller hele brukerreisen.
- En isolert nettlesertest i scratch lastet opp én syntetisk fil med
  `lightning-file-upload` uten `record-id`. Filen hadde én versjon, syntetisk
  opplaster, nettverkskontekst og én observert filkobling til opplasteren.
  `FirstPublishLocationId` var opplasteren. Filkoblingen hadde `ShareType=I`
  og `Visibility=AllUsers`; dette beviser ikke effektiv tilgang for andre.
  Et søk forankret i opplasterens filkobling fant filen, mens direkte tittelsøk
  ikke gjorde det. Originalkomponenten ble gjenopprettet og kontrollert.
- Testen beviser ikke binding til utkast eller virksomhet, tilgang for andre
  representanter, sikker innsending, opprydding eller hele brukerreisen.
- En senere isolert scratch-test brukte en syntetisk markør og midlertidig
  `ContentVersion`-trigger. En fokusert Apex-validering feilet først som
  forventet og bestod deretter uten deploy. I faktisk portalopplasting ble
  to syntetiske dokumenter funnet; begge hadde én versjon, syntetisk opplaster,
  nettverkskontekst og én observert kobling til opplasteren. Begge hadde
  indikatoren som testtriggeren setter når den mottar markøren.
- Testfeltet ble fjernet før den lagrede markørverdien ble kontrollert.
  Resultatet beviser derfor ikke at markøren ble fjernet før lagring, at
  filene er utilgjengelige for andre, eller at filbindingen er sikker.
  Testkomponenten ble gjenopprettet og testmetadata fjernet og kontrollert.
  De to syntetiske filene er ikke slettet; V-10 gjelder for eventuell senere
  opprydding.
- En ny isolert portaltest 17. desember 2026 fant én ny syntetisk fil ved
  sammenligning med opplasterens eksisterende dokumenter. Testtriggeren
  observerte markøren, og markørfeltet var tomt i den lagrede filversjonen.
  Filen hadde én versjon, syntetisk opplaster, nettverkskontekst og én
  observert kobling til opplasteren med `ShareType=I` og
  `Visibility=AllUsers`. Originalkomponenten ble gjenopprettet, testmetadata
  ble fjernet og eksisterende filtriggere ble kontrollert. Filen ble ikke
  slettet. Testen beviser ikke sikker filbinding eller effektiv tilgang for
  andre; de øvrige verifiseringsgatene gjelder fortsatt.

## Kilder

- [Beslutningsloggen](../../docs/brukerstotte_utvidelse/decision-log.md)
- [L1s tekniske avvik og gater](../../docs/brukerstotte_utvidelse/l1-tekniske-avvik-og-gates.md)
- [GitHub #1305: organisasjonsbytte og filopplasting](https://github.com/navikt/crm-arbeidsforhold/issues/1305)
- [CRMAAREG-75: vedlegg i henvendelser](https://nav.atlassian.net/browse/CRMAAREG-75) er en eksisterende brukerhistorie for alle brukergrupper.
- [Daglig utkastopprydding](../../force-app/main/default/flows/AAREG_deleteDraftInquiriesANDrelatedDocuments.flow-meta.xml)
- [Salesforce: lightning-file-upload](https://developer.salesforce.com/docs/platform/lightning-component-reference/guide/lightning-file-upload.html)
- [Salesforce: lightning-input for filvalg](https://developer.salesforce.com/docs/platform/lightning-component-reference/guide/lightning-file-selector.html)
