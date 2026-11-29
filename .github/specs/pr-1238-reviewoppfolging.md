# Spesifikasjon: oppfølging av review på PR #1238

**Status:** Første rettingar er implementerte lokalt; data- og brukarval krev avklaring og review.
**Omfang:** [PR #1238](https://github.com/navikt/crm-arbeidsforhold/pull/1238), inkludert
regresjonar oppdaga ved merge frå `main`.
**Eigar:** Team Arbeidsforhold.

## Mål og rekkjefølgje

Brukaren skal ikkje sjå éin organisasjon og lagre data på ein annan. Scratch-verktøy skal
ikkje slette eller endre andre data enn dei sjølve har oppretta. Feil og historiske
beskrivingar skal ikkje villeie brukar eller administrator.

| Prioritet | Arbeid | Issue | Avhengnad eller avgjerd |
| --- | --- | --- | --- |
| 1 | Rett organisasjon ved meldingsutkast og innsending | [#1305](https://github.com/navikt/crm-arbeidsforhold/issues/1305) | Stopp ved byte og be om nytt val eller stadfesting. |
| 1 | Trygg skjerming og tilbakerulling i scratch | [#1302](https://github.com/navikt/crm-arbeidsforhold/issues/1302) | Avklar korleis operasjon og tidlegare kopling blir identifiserte. |
| 1 | Trygg testlab-reset og tapte testar | [#1307](https://github.com/navikt/crm-arbeidsforhold/issues/1307) | Stopp heile nullstillinga ved konflikt; avklar eigarskapsbevis. |
| 2 | Gjenopprett P360-backfill som forsvann i merge | [#1301](https://github.com/navikt/crm-arbeidsforhold/issues/1301) | Behald tryggleiksforbetringane og testane frå `main`. |
| 2 | Slå av autentisert Playwright-trace | [#1306](https://github.com/navikt/crm-arbeidsforhold/issues/1306) | Implementert lokalt; skjermbilete og rapportar er framleis sensitive. |
| 2 | Kunngjer dynamiske feil og åtvaringar | [#1304](https://github.com/navikt/crm-arbeidsforhold/issues/1304) | Profil, rolleside og navigasjonsåtvaring er retta lokalt; skjermlesartest står att. |
| 2 | Bevar legacy-vising og reduser dupliserte portalkall | [#1303](https://github.com/navikt/crm-arbeidsforhold/issues/1303) | Unngå forelda organisasjonskontekst ved delt lasting. |
| 2 | Rett P360-feltbeskrivinga | [#1300](https://github.com/navikt/crm-arbeidsforhold/issues/1300) | Godkjend og retta lokalt; originalen er kopiert. |
| 3 | Arkiver den daterte tryggleiksrapporten | [#1308](https://github.com/navikt/crm-arbeidsforhold/issues/1308) | Godkjend og arkivert lokalt; originalane er kopierte. |

Alle opne reviewtrådar må svarast ut med konkret evidens før PR-en blir vurdert som klar
for merge. Ei eventuell utsetjing må vere ei eksplisitt avgjerd med dokumentert restrisiko.

## Kontraktar

### Organisasjonskontekst

- Når ei side viser organisasjon A, skal ikkje utkast, vedlegg eller innsending bli
  knytte til B etter eit byte i ei anna fane utan at brukaren får beskjed.
- Serveren må kontrollere autorisasjon og kontekst ved aktuelle skriveoperasjonar,
  også for eksisterande utkast og samtidige endringar. Ein verdi frå nettlesaren er ikkje
  tilstrekkeleg tilgangskontroll.
- `Inquiry__c.CreatedByOrganizationNumber__c` kan redigerast av portalbrukaren og kan
  derfor ikkje åleine vere bevis på bindinga. Den aktive support-flowen brukar feltet
  ved oppretting; også kontokoplinga han set, må inngå i verifiseringa.
- Når organisasjonsbyte blir oppdaga før ein operasjon, skal vidare lagring og innsending
  stoppe, og brukaren skal få beskjed om å velje eller stadfeste organisasjonen på nytt.
  Ei innsending som alt er i gang, kan etter godkjende serverkontrollar fullføre for
  organisasjonen skjemaet er bunde til, også om byte skjer samtidig. Ho skal aldri
  flyttast til den nye organisasjonen. Eksisterande utkast og vedlegg skal ikkje
  slettast automatisk; handter ulagrede endringar eksplisitt.
- Vel brukaren ein annan organisasjon, skal eit tomt skjema opnast etter åtvaring om
  ulagret tekst, slik at teksten kan kopierast manuelt før bytet. Sjølve bytet skal
  ikkje flytte eller slette utkastet eller vedlegga til den opphavlege organisasjonen.
- Avvis endring både før oppretting av utkast og seinare ved relevante skriveoperasjonar,
  også for meldingar knytte til ei søknad. Bevar eksisterande flyt når flagget er av.
- `lightning-file-upload` lagrar vedlegg før `uploadfinished` blir kalla. Ein kontroll
  berre etter opplasting kan derfor ikkje sikre at opplasting stoppar ved organisasjonsbyte.
- Brukaren har godkjent å prøve privat mellomlagring: Ei ny fil blir lasta opp utan
  kopling til verksemd eller utkast. Serveren kontrollerer tilgang og kontekst før
  fila kan knytast til utkastet. Eksisterande filstorleik og legacy-flyt skal bevarast.
- Ei avbroten eller avvist opplasting kan etterlate ei privat fil. Utform og test ei
  opprydding som berre rører filer frå denne prosessen og ikkje slettar filer som
  høyrer til utkast eller er delte med andre postar. Eigarskapsbevis, tidsgrense,
  samtidige endringar og Experience Cloud-åtferd må avklarast og verifiserast; ved
  usikker tilstand må oppryddinga stoppe utan sletting.
- Brukaren har valt at slike avbrotne eller avviste private opplastingar kan ryddast
  tidlegast 24 timar etter opplasting. Ei dagleg jobb kan ta dei ved første køyring
  etter grensa. Dette endrar ikkje oppryddinga av eksisterande utkast.
- Ein Apex-test i verifisert scratch-org oppretta ei fil utan postkopling som
  Experience Cloud-brukar. Berre opplastaren var kopla til fila, og ein annan
  syntetisk portalbrukar kunne ikkje lese dokumentet. Valideringsdeployen køyrde
  éin test utan feil og lagra ikkje testdata. Dette beviser ikkje nettlesaropplasting,
  opprydding eller tryggleik ved samtidige endringar.
- Salesforce støttar `file-field-name` og `file-field-value` for å setje eit
  `ContentVersion`-felt under opplasting. Undersøk om dette kan merke avbrotne
  opplastingar; ein verdi frå nettlesaren er ikkje åleine bevis for eigarskap.
  Kombinasjonen med privat opplasting må testast i Experience Cloud.
- Repoet inneheld ein aktiv, dagleg Flow som slettar `Draft`-utkast og heile
  `ContentDocument`-postar for tilknytte filer. Brukaren har valt å behalde denne
  daglege oppryddinga, så utkast kan bli sletta seinare sjølv om byte ikkje slettar
  dei. Det er ikkje lova at meldingsutkast kan opnast att etter at skjemaet er forlate.
  Korleis delte filer skal vernast, må vurderast. Tilstanden i produksjon er ikkje
  verifisert.
- Test to faner, byte før første input, byte etter oppretta utkast, byte før innsending,
  samtidige kall, manglande tilgang og feil i oppslag.
- Ei scratch-validering avviste `SELECT ... FOR UPDATE` på `User` med
  `SObject type does not allow locking rows`. Ein kontroll av `LastUsedOrganization__c`
  utan låsing kan ikkje garantere at organisasjonen er uendra under heile transaksjonen.
  Bind derfor kvar operasjon til den serverkontrollerte organisasjonen for skjemaet,
  ikkje til ein ny verdi lesen etterpå. Test samtidige byte og verifiser at ingen data
  kan bli lagra eller delte på den nye organisasjonen. Bindinga er ikkje ferdig eller
  aktivert før heile utkast-, vedleggs- og innsendingflyten er kontrollert.
- Første lokale skive opprettar eit utkast og ei serverskriven binding til organisasjonen.
  Ein test for utkastbinding feila på manglande metode før implementering. Deretter
  bestod ein scratch-valideringsdeploy med seks Apex-testar, mellom anna for at utkastet
  og kontokoplinga blir verande på A etter eit byte til B. Testen er sekvensiell og
  beviser ikkje samtidigheit, seinare lagring, vedlegg eller innsending.
- Ei breiare scratch-validering køyrde sju testar for den nye tenesta saman med 24
  eksisterande kontrollertestar: 31 testar utan feil. Éin av dei nye testane kontrollerer
  at portalbrukaren med testoppsettet ikkje kan endre organisasjonen på bindinga direkte.
  Dette dokumenterer ikkje tilgang for alle lisens- og rettskombinasjonar.

### Scratch-skjerming

- Før endring må både identiteten til målet og at det faktisk er ein scratch-org vere
  kontrollert. `IsSandbox` åleine er ikkje nok, og direkte Apex-køyring må ikkje omgå vernet.
- Tilbakerulling skal berre fjerne personen som den samsvarande operasjonen oppretta,
  og gjenopprette den dokumenterte tidlegare kontokoplinga. Lik namnverdi er ikkje bevis
  på eigarskap.
- Ukjent eller endra tilstand, kollisjon og gjentatt køyring skal ikkje gi datatap.
  Test også at urelaterte personar og personkontoar blir verande.

### Testlab-reset

- Kvar sletta post må ha påliteleg eigarskapsbevis. Namneprefikset på ein konto
  beviser ikkje at alle søknader, vedtak, jobbar, filer og andre tilknytte postar er
  syntetiske testlabdata.
- Undersøk kaskadesletting og delte relasjonar før DML. Ved konflikt eller manglande
  eigarskapsbevis skal heile nullstillinga stoppe og forklare kvifor, utan å slette
  nokon av postane.
- Behald testane frå `main` og gjenopprett dei to reset-testane som forsvann i merge,
  tilpassa den endelege tryggleikskontrakten. Legg til testar for umerkte underordna
  og delte postar.

### P360-kvitteringar

- Undersøk og gjenopprett ved behov kontrakten til `describeExisting()` og testen som
  vart fjerna i merge. Eldre scratch-kvitteringar skal kunne få lesbare felt, sakskopling
  og opnbare filer utan eksterne kall, og gjentatt køyring skal vere trygg.
- Behald strengare kvitteringskontroll frå `main`. Handter ulesbare eller delvis behandla
  data eksplisitt utan å skjule feil eller opprette doble filer.
- Tilbakefylling blir berre starta med ein eigen kommando etter at ein operatør har
  kontrollert at dataa er syntetiske. Ein ulesbar eller delvis behandla kvittering
  skal stoppe heile køyringa utan endringar og identifisere kva som må undersøkast.
  Køyringa må ikkje overlappe med endring av kvitteringar eller filer.
- Allereie behandla kvitteringar blir kontrollerte mot lagra førespurnad, siste
  filversjon og sakskopling før andre kvitteringar kan oppdaterast.
- Når `Use_Mock_Transport__c` er aktiv, vel fabrikken mock-adapteren. Elles vel eit
  tomt `Rpc_Client_Class__c` `P360_RpcClient`, der `send()` kastar
  `P360_TransportException`: dette er ikkje ein fungerande transport.

### Portal og tilgjenge

- Dynamiske feil og åtvaringar skal bli annonserte med semantikk som passar alvoret;
  suksess skal framleis ha `role="status"`. Tekst og visuelt uttrykk er uendra.
- Inngangsportalen har ein permanent live-region også medan sida lastar, slik at ei
  navigasjonsåtvaring som alt ligg i sidetilstanden blir sett inn etter regionen.
  Faktisk opplesing må verifiserast med skjermlesar før tilgjengeoppgåva blir lukka.
- Banner og brødsmular ventar på portalkonfigurasjonen, også når flagget er av, for å
  unngå eit glimt av gammal navigasjon på pilotsider. Dersom flaggoppslaget feilar,
  blir legacy-visinga brukt; med flagget på skal rett pilotnavigasjon visast.
- Reduser like portalkall berre dersom invalidasjon ved organisasjonsbyte, navigasjon og
  feil er definert. Ei delt, evigbufra organisasjonsverdi er ikkje akseptabel.
- Banner og legacy-brødsmular deler berre eit pågåande flaggoppslag for same side.
  Navigasjonen deltek i det same pågåande flaggoppslaget, men hentar organisasjonen
  separat. Resultatet blir ikkje delt etter fullføring eller feil, og nye sideoppslag
  ignorerer seine svar frå den førre sida.
- Dersom flagget er på, men det separate navigasjonsoppslaget feilar eller melder at
  portalen er av, blir ei feilmelding og ein prøv-igjen-knapp viste i staden for ei
  tom navigasjon eller ein usikker organisasjon. Ved nytt forsøk blir organisasjonen
  henta på nytt utan å endre den allereie viste flaggtilstanden på sida.
- Dette løyser ikkje kontrollen av utkast og vedlegg ved organisasjonsbyte. Arbeidet
  i [#1305](https://github.com/navikt/crm-arbeidsforhold/issues/1305) er framleis
  nødvendig før PR-en kan vurderast som trygg å merge.

### Autentisert testbevis

- Den autentiserte Playwright-suiten skal ikkje lage trace ved feil som standard.
  Ein lokal test skal lese den faktiske suitekonfigurasjonen utan å logge inn.
- Skjermbilete og rapportar kan framleis innehalde sensitivt innhald og skal ikkje
  delast ukritisk. Gamle trace-filer blir ikkje sletta av denne endringa. Ei seinare
  opning for trace, inkludert eksplisitte CLI-overstyringar, krev sanitering og godkjenning.

### Historisk rapport

- Ein datert gjennomgang av éin workflow skal ikkje presenterast som ein gjeldande
  tryggleiksgjennomgang for heile repoet. Bevar originalen som historisk materiale
  etter godkjenning og med tydeleg arkivreferanse.

## Verifisering og grenser

- Bruk test først: demonstrer feil ved offentleg LWC-, Apex- eller konfigurasjonsseam,
  implementer minste retting og køyr same test på nytt.
- Køyr fokuserte Jest- og Node-testar lokalt, deretter relevante breiare sjekkar.
  Skjermlesaropplesing krev også manuell verifisering.
- Apex-testar, deploy-preview og to-fane-testar mot Salesforce krev verifisert
  `crm-arbeidsforhold` scratch-org og godkjend VS Code-vertsterminal. Andre
  ikkje-produksjonsorgar krev fersk godkjenning for kvar operasjon. Produksjon er
  ikkje tilgjengeleg for agentar.
- Ikkje køyr dagens skjermingsskript eller testlab-reset før tryggleiken er avklart.
  Ei grønn CI-køyring for ein eldre commit er ikkje evidens for seinare endringar.
- Ta kopi og få godkjenning før eksisterande beskrivingar eller dokumentasjonstekst
  blir endra. Ikkje endre package-eigde avhengigheiter.
