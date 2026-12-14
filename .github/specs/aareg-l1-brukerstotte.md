# Spesifikasjon: L1 brukerstøtte for arbeidsgiver

**Status:** Utkast for gjennomgang. Besluttede produktkrav er ikke bevis på
ferdig implementering eller godkjent pilot.
**Eier:** Team Arbeidsforhold.
**Avhengighet:** [Vedlegg i L1](aareg-l1-vedlegg.md).

## Mål og avgrensning

En arbeidsgiver skal kunne sende og følge opp en brukerstøttehenvendelse med
vedlegg for riktig virksomhet. Dette gjelder både generelle henvendelser og
«Søknad under behandling». Et godkjent pilotprodukt omfatter hele kjeden,
ikke bare tekstinnsending.

Partner og privatperson inngår ikke i L1. Søknadskoblingen skal bevares, men
eksisterende søknadsløsning og pakkeeide avhengigheter skal ikke endres som
del av L1 uten egen avklaring og nødvendig godkjenning.

## Krav og akseptansekriterier

| ID | Krav |
| --- | --- |
| L1-01 | En innlogget arbeidsgiver med aktuell søknadsrettighet eller brukerstøtterettighet for virksomheten kan opprette og sende en støttehenvendelse. Serveren kontrollerer rettigheten; rollevalg, nettleserlagring og pilottilgang er ikke autorisasjon. |
| L1-02 | Bare oppretteren kan åpne, endre og sende et uferdig utkast og håndtere utkastets filer. Serveren kontrollerer oppretter, opprinnelig virksomhet, status og aktuell rettighet ved relevante handlinger. |
| L1-03 | Et nytt bundet utkast for virksomhet A flyttes ikke til B ved organisasjons- eller rollebytte. Oppretteren kan fortsette i A når serverkontrollene fortsatt består. En allerede startet innsending kan fullføres for A, aldri for B. |
| L1-04 | En søknadsrelatert henvendelse beholder koblingen til valgt søknad. Serveren kontrollerer at søknaden er tilgjengelig for brukeren og tilhører utkastets opprinnelige virksomhet. Støtterett gir ikke i seg selv søknadstilgang. |
| L1-05 | Eldre ubundne utkast gjenbrukes bare når oppretter, opprinnelig virksomhet, status og filscope kan verifiseres. Ellers må brukeren starte et nytt utkast. Ingen automatisk massebinding, kopiering eller ekstra sletting følger av overgangen. |
| L1-06 | En autorisert representant for samme virksomhet kan lese innsendt henvendelse og vedlegg og svare med vedlegg i en åpen tråd. Serveren kontrollerer aktuell meldingsrett, virksomhet, trådstatus og filscope. |
| L1-07 | Hver av arbeidsgivers søknads-, brukerstøtte- og innsynsrettighet kan gi grunnlag for meldingshandlingene i L1-06. Innsynsrettighet alene gir ikke rett til å opprette eller sende nye støtteutkast. |
| L1-08 | Eksterne brukere kan ikke endre eller slette innsendte meldinger eller filer. Feil kan korrigeres med et nytt svar i åpen tråd eller håndteres gjennom Navs rutiner. Interne prosesser og eventuelle arkiv- og personvernkrav må avklares. |
| L1-09 | Rettighetsavslag, teknisk kildefeil og uverifiserbar kontekst stopper handlingen og gir en tydelig beskjed. Direkte serverkall og fillenker kan ikke omgå kontrollene. |
| L1-10 | En gyldig intern støttelenke kan fortsette til opprinnelig side etter pålogging. Serveren kontrollerer tilgang før innhold vises; ugyldig retur og eksterne returadresser avvises. |
| L1-11 | Før bred aktivering verifiseres en selektiv pilot. Eksisterende kontaktmodell-pilottillatelse gjenbrukes, men gir ikke datarettighet. Flagg av, manglende flagg, feil og kontrollert stopp/tilbakerulling må testes uten å bryte avtalt gammel flyt. |

Vedlegg er obligatorisk funksjonalitet i leveransen; detaljer og tester står i
[vedleggsspesifikasjonen](aareg-l1-vedlegg.md).

## Dagens status og åpne porter

- L1-servergrensen og skjemaet er lokalt endret. Pilotflyten avviser og skjuler
  foreløpig vedlegg. Et tekstbasert testoppsett har vært aktivert i scratch;
  det er ikke en ferdig L1-pilot.
- Teknisk håndheving av meldingsrettigheter, direkte innganger, effektiv
  tilgang til tråd og filer, to-fane-flyt og publisert pålogging/retur er ikke
  samlet verifisert. Den faktiske Altinn-kontrakten er ikke verifisert.
- Løsning for sikkert søknadsvalg etter kontekstbytte, ekstern minimumstilgang,
  intern behandling og trygg rollback må avklares og testes.
- Eksisterende daglig opprydding beholdes etter produktbeslutningen; hva som
  teknisk skjer ved samtidig innsending og opprydding må verifiseres.

## Verifisering og ferdigkriterier

- Fokuserte Apex- og Jest-tester viser forventet positiv og negativ atferd
  gjennom offentlige grenser, inkludert direkte kall, annen bruker og
  virksomhet, tilbakekalling, kildefeil og dobbeltinnsending.
- Test begge henvendelsestyper med og uten vedlegg, riktig og utilgjengelig
  søknad, eldre utkast med og uten nødvendig bevis, samt organisasjonsbytte i
  to faner. Ingen data eller filer skal flyttes mellom virksomheter.
- Verifiser liste, detalj, svar og filtilgang med minst to relevante
  representanter når testmiljøet tillater det. Begrensninger i lisenser eller
  identiteter rapporteres; simulerte rettigheter er ikke faktisk Altinn-bevis.
- Verifiser flagg av/på, direkte lenker, eksisterende flyt og tilbakerulling.
  Sikkerhet, personvern og endringer i tilgang krever menneskelig gjennomgang.
- L1 er ikke klart for fullstendig brukertest eller pilot før de relevante
  vedleggs-, tilgangs- og ende-til-ende-gatene er oppfylt.

## Sporbarhet og arbeidsdeling

- Rettighetsdel: [GitHub #1403](https://github.com/navikt/crm-arbeidsforhold/issues/1403)
  og [CRMAAREG-347](https://nav.atlassian.net/browse/CRMAAREG-347).
- Organisasjonsbytte og tidligere vedleggsavklaringer:
  [GitHub #1305](https://github.com/navikt/crm-arbeidsforhold/issues/1305).
  Beslutningsloggen inneholder senere presiseringer for bundne L1-utkast.
- [CRMAAREG-329](https://nav.atlassian.net/browse/CRMAAREG-329) er den
  eksisterende epicen for brukerstøtte og toveis dialog og er valgt som
  overordnet spor for L1.
- [CRMAAREG-77](https://nav.atlassian.net/browse/CRMAAREG-77) gjelder
  arbeidsgiverstøtte. Vurder gjenbruk mot eksisterende beskrivelse før
  eventuelle nye saker opprettes.
- Oppdelinger som må spores uten duplikater: serverbundet utkast og
  organisasjonsbytte; meldingsrettigheter og direkte innganger; generell og
  søknadsrelatert innsending med filer; visning og svar med filer; sikker
  opprydding; pilot, regresjon og rollback.

## Grunnlag

- [Beslutningslogg](../../docs/brukerstotte_utvidelse/decision-log.md)
- [Tekniske avvik og verifiseringsgater](../../docs/brukerstotte_utvidelse/l1-tekniske-avvik-og-gates.md)
- [Beslutningsregister](../../docs/brukerstotte_utvidelse/open-questions.md)
- [Implementeringssjekkliste](../../docs/brukerstotte_utvidelse/implementation-readiness-checklist.md)
- [Eksisterende Jira-forslag](../../docs/brukerstotte_utvidelse/jira-forslag.md)
