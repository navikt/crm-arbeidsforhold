# Portal: gammal og ny funksjonalitet

## Status og avgrensing

Dette er eit arbeidsgrunnlag, ikkje ei ferdig godkjenning av gammal/ny-modus.
Ingen nye manuelle scenario i denne guiden er køyrde i orgen.

Brukaren har avklart at den eksisterande orgveljaren allereie er i
produksjon og i bruk. Han skal stå uendra, også med oppdateringsknapp,
tomtilstand og organisasjonsval. Desse endringane skal ikkje tilbakeførast
eller leggjast bak den nye felles funksjonsbrytaren.

Den felles brytaren skal avgrense dei nye rollene, den nye førstesida,
kontaktmodellen og dei vidare endringane som høyrer til denne leveransen.
Med brytaren av skal den eksisterande produksjonsflyten vere tilgjengeleg.
Med brytaren på skal den nye flyten kunne testast, med eksisterande
delbrytarar og pilotavgrensing der det er relevant.

Dekoratøren og sjølve Experience-oppsettet skal stå. Felles CSS må likevel
ikkje utilsikta endre det gamle skjemaet. Produksjonsstatusen til orgveljaren
er opplyst av brukaren; agenten har ikkje aksessert produksjon.

## Kva historikken viser

| Referanse                                                                                   | Endring                                                                                                            | Følgje for verifisering                                                                                     |
| ------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------- |
| `f9f3d6b5`, 5. mai 2021                                                                     | Skjemakomponentar og raude kantar på ugyldige felt.                                                                | Raude kantar i seg sjølve er ikkje bevis på ei ny endring.                                                  |
| `317cb64b`, 21. juni 2021                                                                   | Kvit skjemaboks med maksbreidd 800 px og skjemastyling.                                                            | Samanlikn med original CSS, ikkje eit nytt design.                                                          |
| `fd284608`, 4. august 2026                                                                  | Mellom anna fjerning av USER_MODE i portalspørjingar.                                                              | Tilgangsrelevant eldre arbeid som krev eiga vurdering, ikkje blind tilbakeføring.                           |
| `74225a52`, 5. august 2026                                                                  | Formatering, testkrokar og testar for utkast/sanitering; ingen påvist endring av produksjonsåtferd i denne diffen. | Skal ikkje feilaktig teljast som ei ny brukarreise.                                                         |
| `52eec898`, 24. oktober 2026                                                                | Agentassistert retting av fillenkjer.                                                                              | Ein novemberreferanse inneheld allereie denne rettinga.                                                     |
| `b81d5624`, 26. oktober 2026                                                                | Ny oppdateringsknapp, tomtilstand, sortering og endra lasting/organisasjonsval på den gamle heimesida.             | Dette er synleg funksjonalitet før kontaktmodell-leveransen; ho er ikkje isolert av kontaktmodellbrytarane. |
| `407b85de`, 17. november 2026                                                               | Endra rekkjefølgje ved innsending og kontakt-/e-postkopling.                                                       | Tilstand i databasen og Flow-effektar må inngå, ikkje berre skjermbilete.                                   |
| `40c3f329`, 17. november 2026                                                               | Endra generering av søknadstekst frå varslingskontaktar.                                                           | Samanlikn også generert tekst og kontaktroller.                                                             |
| `2d398a04`, 29. november 2026                                                               | Kontaktmodell, inngangsportal og Admin.                                                                            | Forelderen `7ff4e9b8` er før denne leveransen, ikkje før alle portalendringane.                             |
| `143dc788`, 9. desember 2026                                                                | Picklist-binding, asynkron lasting, lagringspayload og synlege feil.                                               | Desse endringane har ikkje ein eigen funksjonsbrytar i søknadskomponenten.                                  |
| Uinnsjekka arbeid på [issue 1165](https://github.com/navikt/crm-arbeidsforhold/issues/1165) | Lastetilstand, metadatafeil og fleire picklist-testar.                                                             | Arbeidskopi og sist deploya scratch-versjon må skiljast frå publisert hovudgrein.                           |

Historikken over er eit endringskart, ikkje ei liste over tilbakeføringar.
`1bed74ca`, før orgveljarendringa 26. oktober, skal ikkje brukast som
referanse for den gamle flyten. Den gamle flyten skal behalde orgveljaren
som allereie er teken i bruk. Eldre backend-endringar skal heller ikkje
tilbakeførast berre fordi dei er agentassisterte.

For dei nye rollene, førstesida og kontaktmodellen er `7ff4e9b8`, før
leveransen 29. november, ein relevant kjeldereferanse. Dette er ikkje
evidens for nøyaktig kva kodeversjon som køyrer i produksjon.

Bruk `git show <referanse>` og `git log --follow -- <fil>` for å undersøkje
endringane. Ikkje køyr checkout eller deploy av heile ein gammal versjon for
å samanlikne utsjånaden i ein delt scratch-org.

## Brytarar og kjende hol

Kontaktmodellen har elleve brytarar i
[AAREG_ContactModelGate](../../force-app/contactModel/classes/AAREG_ContactModelGate.cls): ei felles masterport,
dei ni opphavlege kontaktmodellflagga og `AAREG_ContactModel_ApplicationBasis` for den utvida picklist-åtferda.
Alle er av i kjeldekoden. Alle underflagg er effektive berre når masterporten òg er på. Manglande flagg, feil eller
manglande pilotløyve gir av. [Operatørskriptet](../../scripts/contact-model.cjs) set alle elleve.

`phase dark` set alle elleve av. `phase shadow` slår på master og skuggeskriving, men held brukarfunksjonane av.
`phase pilot`, `phase broad` og `phase switch` følgjer fasetabellen i
[utrullingsrunbooken](../architecture/kontaktmodell/utrulling.md). Bruk `phase` for å sjå utrullingsstega;
`flags off|pilot|all` set alle flagga likt og er ikkje same som ein faseprofil.

| Område                                     | Kva som er bak porten no                                                                  | Attståande kontroll                                                                                                |
| ------------------------------------------ | ----------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| Nye roller, ny førsteside og profil        | Masterport pluss eigne flagg og pilotløyve.                                               | Manuell av/på-, ikkje-pilot- og direkte-URL-test er ikkje dokumentert som køyrd.                                   |
| Eksisterande orgveljar på gammal heimeside | Produksjonsorgveljaren står utanfor den nye masterporten.                                 | Kontroller at han er synleg både i `phase dark` og `phase pilot`; ikkje rull tilbake oktoberendringa.              |
| Kontaktpunkt og kontaktkopling             | `ShadowWrite`, `ContextAddress` og `LegacyMatchingOff` er under masterporten.             | Kontroller nye skrivingar og mottakar etter på → av. Slå av er ikkje datarollback.                                 |
| Søknadsskjema / issue #1165                | `ApplicationBasis` pluss masterport styrer utvida picklist-lasting og metadatafeilvising. | Dette er ikkje ein full tilbakeføring av alle eldre endringar i skjema, innsending eller payload frå 9. desember.  |
| P360 og kundebrevkopi                      | Eigne P360-brytarar og eiga cutoff; dei blir ikkje sette av kontaktmodellfasane.          | P360 les gjeldande `RelatedContact__c` når brevet blir generert. Koordiner rekkjefølgja med kontaktmodell-`APPLY`. |
| Avtaler og meldingar                       | Har eigne sider, serverkall og eventuelle integrasjonsbrytarar.                           | Kontaktmodell av er ikkje bevis for at alle avtale-/meldingsendringar eller sideeffektar er av.                    |

Gamle og nye flytar skal begge ha nødvendig autorisasjon og personvern.
Ein funksjonsbrytar skal ikkje gjenopne ei utrygg tilgangsgrense.
Eventuelle nødvendige avvik frå original funksjonalitet må førast eksplisitt. Admin-status og
kontaktmodellmigreringa er ikkje styrte av masterporten; dei krev eigne admin-/migreringsløyve.

Den eksisterande orgveljaren må ikkje forvekslast med
`AAREG_ContactModel_OrgSelector`, som høyrer til den nye kontaktmodellflyten.
Den felles brytaren sperrar runtime-underflagg på serversida, ikkje berre synleg UI. Data som er oppretta medan
funksjonane var på, blir verande når brytaren blir slått av.

## Sjå tilstandane før og etter migrering

| Tilstand                | Kontaktmodell / brukarflate                                                                                              | Data som kan endrast                                                                                                                                 | P360                                                                             |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------- |
| `phase dark`            | Gammal portalvariant; `ApplicationBasis` brukar legacy-picklist-vising. Den eksisterande orgveljaren er framleis synleg. | Ingen nye skuggeskrivingar frå innsending. Eksisterande kontaktmodellrader blir ikkje sletta.                                                        | Berre P360 sine eigne innstillingar styrer P360.                                 |
| `phase shadow`          | Brukarflata er framleis gammal.                                                                                          | Nye innsendingar kan lage/gjenbruke domenekontakt, ACR, kontaktpunkt og `Submitter`-deltaking. Historiske saker blir ikkje migrerte av dette steget. | P360 blir ikkje endra; cutoff og prosessering er uavhengige.                     |
| `phase pilot` / `broad` | Nye portal-/profilflater og utvida picklist-åtferd for pilot / alle.                                                     | Skuggeskriving held fram.                                                                                                                            | P360-flagg og jobbar blir ikkje endra.                                           |
| Kontaktmodell `PLAN`    | Ingen brukarflateendring.                                                                                                | Klassifiserer innsendte søknader A–E og lagrar planresultat; endrar ikkje domenedata.                                                                | Ingen P360-jobbar blir lagde i kø av kontaktmodellbatchen.                       |
| Kontaktmodell `APPLY`   | Ingen ny UI-endring i seg sjølv.                                                                                         | Koplar berre klasse A og lagrar backup; klasse B–E blir ikkje endra. Gamle kontaktar blir ikkje sletta.                                              | Kan endre `RelatedContact__c`-data som seinare P360-brev les.                    |
| P360-migrering          | Avhengig av P360-prosesseringsport, cutoff og migreringsmerke.                                                           | Køyrer P360-arkivjobbar for hendingar før cutoff; dette er ikkje kontaktmodellmigrering.                                                             | Berre vellykka arkivering i P360 er bevis på at dokumentet er eksternt arkivert. |

### Kva som finst før og etter kvar migrering

| Datastraum    | Før                                                                                                                                                                | Etter vellykka operasjon                                                                                                                                                                                                                                 | Kva av/på ikkje gjer                                                                                                                                   |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Kontaktmodell | Historiske `Application__c`-postar og eksisterande `RelatedContact__c`; ikkje alle søknader har domenekontakt, ACR eller kontaktpunkt.                             | `PLAN` klassifiserer A–E utan domenedataendring. `APPLY` koplar A: domenekontakt med portalbrukarens identitetsnøkkel, ACR, organisasjonskontaktpunkt frå søknadens e-post og `Submitter`-deltaking. B–E står uendra. Gamle kontaktar blir ikkje sletta. | `phase dark` eller master av fjernar ikkje data frå ein tidlegare APPLY eller skuggeskriving.                                                          |
| P360          | Historiske søknads-, vedtaks-, avtale- og avslutningshendingar ligg i Salesforce fram til cutoff. P360-jobbstatus og ekstern arkivering må vurderast kvar for seg. | P360-batchen legg arkivjobbar i kø. Når prosesseringa er aktiv og kvart eksternt svar er stadfesta, blir jobbar `Succeeded`; P360-saksnummer kan bli lagra på `Access_Request__c`. Kjelderadene i Salesforce blir ikkje sletta av denne migreringa.      | Kontaktmodellflagga endrar ikkje P360-cutoff, kø, migreringsmerke eller P360-dokument som alt er sende. P360-brytaren endrar ikkje kontaktmodellrader. |

P360-arkivbrev blir bygd frå gjeldande søknad og `RelatedContact__c` når P360-jobben blir prosessert. Kontaktmodell-`APPLY`
kan derfor endre kontaktlista i eit historisk brev dersom ho skjer før P360-arbeidaren. Samkøyr ikkje desse
migreringane utan fastsett rekkjefølgje og kontroll av generert brev. Sjå
[P360-migreringsrettleiinga](../integrations/p360/migrering.md) og detaljtesten i
[manuelle testskript, del 16](../architecture/kontaktmodell/testing/manuelle-testskript.md).

Kontaktmodell-`ROLLBACK` er ikkje verifisert som trygg; følg funnet
[#1229](https://github.com/navikt/crm-arbeidsforhold/issues/1229) før du planlegg å bruke det.
Manuelle scenario og P360-til-P360-mottak er ikkje køyrde i denne verifiseringa.

## Testdata for alle skjemavariantane

`Account.AAREG_OrganizationCategory__c` er eit **formelfelt**, ikkje eit felt
ein skal skrive kategori direkte til. Varianten kjem frå desse tre felta:

- `INT_OrganizationalStructure__c`
- `INT_IndustryCode__c`
- `INT_SectorCode__c`

Tabellen er ein fixture-spesifikasjon; desse seks fixture-namna er ikkje
oppretta eller verifiserte i scratch av denne leveransen.

| Fixture             | Organisasjonsform | Næring | Sektor | Venta kategori og skjema                                     |
| ------------------- | ----------------- | ------ | ------ | ------------------------------------------------------------ |
| PORTAL-MUNICIPALITY | KOMM              | 84.110 | 6500   | Municipality: kommuneheimlar og avhengige formål.            |
| PORTAL-COUNTY       | FYLK              | 84.110 | 6500   | County: fylkesheimlar og avhengige formål.                   |
| PORTAL-STATE        | STAT              | 84.110 | 6100   | State: statlege heimlar og avhengige formål.                 |
| PORTAL-PENSION      | STAT              | 84.300 | 6100   | Pension: pensjonsheimlar og avhengige formål.                |
| PORTAL-ELECTRICITY  | AS                | 35.130 | Tom    | Electricity Supervision: heimlar og avhengige formål.        |
| PORTAL-OTHER        | AS                | Tom    | Tom    | Other: fritekst for heimel og formål, ingen nedtrekkslister. |

Kombinasjonane følgjer
[kategoriformelen](../../force-app/main/default/objects/Account/fields/AAREG_OrganizationCategory__c.field-meta.xml).
Andre kategoriar kan også oppstå; tom kategori og ikkje-tillaten
organisasjonsform skal vere eigne negative scenario.

Dei eksisterande
[Altinn-kontofiksturane](../../bin/seed-altinn-scenario-accounts.apex)
lagar organisasjonar med `AS`, utan desse nærings- og sektorkodane. Dei
representerer derfor ikkje alle seks skjemavariantane.

### Krav før manuell innsending

1. Verifiser autorisert scratch-mål og den installerte kodeversjonen.
2. Dokumenter dei faktiske brytarverdiane og pilotløyvet for testbrukaren.
3. Opprett berre merka syntetiske fixture-data. Bruk eksisterande
   scenariomekanisme; ikkje finn på nye organisasjonsnummer eller Salesforce-ID-ar.
4. Verifiser formelkategorien etter lagring, og at den syntetiske aktøren har
   eksplisitt scenariotilgang til den aktuelle organisasjonen.
5. Kontroller aktiv scenario-provider og isolering av e-post, SMS, P360 og
   distribusjon. Manglande scenario må ikkje starte ekte Altinn-kall.
6. Gjer opprettinga trygg å gjenta. Registrer eigde postar og ta vare på
   innhaldet før ei eventuell endring av eksisterande syntetiske fixtures.
7. Ta med ein ikkje-pilotbrukar og ein aktør utan tilgang. Ikkje bruk
   administratoren som einaste aktør.

Ingen av kommandoane under opprettar desse fixture-dataa. Dei er lokale
testkommandoar, ikkje oppsett for ein komplett manuell akseptansetest.

## Manuell testmatrise

Køyr P01–P07 for kvar av dei seks kategoriane, både med avtalte brytarar
**av** og **på**, og køyr P08–P12 på tvers. Registrer avvik frå den fastsette
gamle referansen i staden for å anta at dagens hovudgrein er originalen.

| ID  | Handling                                                                              | Kontroller og lagre som evidens                                                                                                  |
| --- | ------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| P01 | Opne ny søknad med ei uttrykkeleg vald fixture-organisasjon.                          | Organisasjon, formelkategori, riktige felt, første lastetilstand og fullskjermbilete.                                            |
| P02 | Vel heimel og formål, eller fyll begge fritekstfelta for Other.                       | Berre tilhøyrande formål kan veljast. Data frå førre organisasjon skal ikkje visast.                                             |
| P03 | Byt heimel, vel Annet der denne verdien finst, og legg til eit nytt grunnlag.         | Formål blir oppdatert etter vald heimel. Kontroll av begge grunnlagsradene etter lagring.                                        |
| P04 | Lagre utkast, lukk sida og opne same utkast igjen.                                    | Tekstar, kategori, grunnlag, tilgangstype, kontaktar og vedlegg er dei same.                                                     |
| P05 | Send inn ein fullstendig syntetisk søknad i isolert testoppsett.                      | Lagra søknad, Access Request, kontaktar, filkoplingar, generert tekst, varslingskø og eventuelle jobbar.                         |
| P06 | Opne ein søknad med Additional Information Required og send inn tilleggsopplysningar. | Ingen feil organisasjonskopling, manglande kontakt eller dobbel innsending. Status blir kontrollert mot valt gammal/ny-kontrakt. |
| P07 | Opne innsend søknad i lesemodus.                                                      | Felt og tilgangstypar kan ikkje endrast. Lagrede verdiar er synlege.                                                             |
| P08 | Byt organisasjon A → B, også medan eit kall ventar.                                   | A-data flyttar ikkje til B. Pågåande innsending blir verande bunden til opphavleg organisasjon og serverkontroll.                |
| P09 | Prøv som ikkje-pilot og som brukar utan tilgang; prøv også direkte lenkje.            | Rett variant for ikkje-pilot; ingen uautorisert lesing, skriving eller nedlasting.                                               |
| P10 | Test metadatafeil og lagringsfeil i kontrollert mock-/testseam.                       | Synleg avtalt feilåtferd, ingen falsk suksess eller uregistrert fallback.                                                        |
| P11 | Lagre i ny modus, slå deretter brytarane av og opne i fersk økt.                      | Den gamle flyten kan framleis lese relevante data; nye sideeffektar stoppar. Brytar av er ikkje datarollback.                    |
| P12 | Besøk ny flate, naviger til gammal og samanlikn med ei fersk økt.                     | Ingen lekkasje frå ny CSS eller klienttilstand. Bruk same viewport, zoom, språk og data.                                         |

I tillegg skal «Mine søknader», vedtaksnedlasting, avtaler, avtalekontaktar,
støttehenvendingar, meldingar og filtilgang få eigne gammal/ny-scenario.
Matrisen over er ikkje åleine dekning for heile portalen.

## Lokale kontrollar

```sh
npm run test:unit -- -- --runInBand force-app/externalApplication
node scripts/prettier-staged.cjs --check docs/testing/portal-gammal-ny-verifisering.md mkdocs.yml
```

Jest testar DOM og hendingar med mocka Salesforce-grenser. Han beviser ikkje
faktisk Salesforce-rendering, CSS, kategori-fixtures i orgen, aktiv Flow,
innsending eller likskap med ein historisk versjon.

## Resultatskjema

Før eitt sett per testkøyring:

| Felt                              | Verdi                         |
| --------------------------------- | ----------------------------- |
| Test-ID og fixture                | Ikkje køyrd                   |
| Kodeversjon og gammal referanse   | Ikkje fastsett                |
| Brytarar og aktørløyve            | Ikkje verifisert              |
| Forventa resultat                 | Frå avtalt gammal/ny-kontrakt |
| Faktisk resultat                  | Ikkje køyrd                   |
| Evidens                           | Ingen                         |
| Opprydding og attståande testdata | Ikkje aktuelt enno            |

Statusane er **bestått**, **feila**, **blokkert** eller **ikkje køyrd**.
Hoppa-over scenario er ikkje beståtte. Ingen uavhengig agentgjennomgang er
utført; delegeringsverktøy var ikkje tilgjengeleg i denne økta.
