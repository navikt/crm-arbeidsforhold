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

Kontaktmodellen har ni brytarar i
[AAREG_ContactModelGate](../../force-app/contactModel/classes/AAREG_ContactModelGate.cls).
[Operatørskriptet](../../scripts/contact-model.cjs) set alle ni, sjølv om
eldre rettleiingar omtalar fem. `phase dark` og `flags off` gjeld desse ni,
ikkje alle nye funksjonar i heile løysinga.

| Område                                     | Eksisterande mekanisme                                      | Attståande kontroll                                                                         |
| ------------------------------------------ | ----------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| Nye roller, ny førsteside og profil        | Kontaktmodellbrytarar og pilotløyve.                        | Må også respektere den felles brytaren; test av, på, ikkje-pilot og direkte URL.            |
| Eksisterande orgveljar på gammal heimeside | Eksisterande produksjonsfunksjonalitet, utanfor isoleringa. | Skal fungere uendra med felles brytar både av og på; ingen tilbakeføring til oktoberkode.   |
| Kontaktpunkt og kontaktkopling             | ShadowWrite, ContextAddress og LegacyMatchingOff.           | Ingen nye skrivingar når relevante brytarar er av; kontroll etter på → av.                  |
| Søknadsskjema og lagring                   | Delar av flyten brukar kontaktmodellbrytarar.               | Endringane frå 9. desember og issue 1165 er ikkje isolerte som ein eigen gammal/ny-variant. |
| P360 og kundebrevkopi                      | Eigne brytarar.                                             | Verifiser separat; kontaktmodell av er ikkje bevis på at P360 eller e-post er av.           |
| Avtaler og meldingar                       | Nokre portalflater er endra etter kontaktmodell-leveransen. | Kartlegg serverkall, radtilgang og sideeffektar før gammal/ny-likskap blir godkjend.        |

Gamle og nye flytar skal begge ha nødvendig autorisasjon og personvern.
Ein funksjonsbrytar skal ikkje gjenopne ei utrygg tilgangsgrense.
Eventuelle nødvendige avvik frå original funksjonalitet må førast eksplisitt.

Den eksisterande orgveljaren må ikkje forvekslast med
`AAREG_ContactModel_OrgSelector`, som høyrer til den nye kontaktmodellflyten.
Den felles brytaren må sperre nye serverkall og nye skrivingar/sideeffektar,
ikkje berre skjule rollene eller førstesida. Dei ni delbrytarane utgjer ikkje
i seg sjølve ein implementert felles av/på-brytar.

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
