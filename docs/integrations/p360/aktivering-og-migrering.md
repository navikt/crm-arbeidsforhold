# Aktivering, brytarar og migrering

Status: repoet inneheld kode for brytarane, migrering og brevkonfigurasjon.
Oppgåvene for [migrering](https://github.com/navikt/crm-arbeidsforhold/issues/1343)
og [konfigurerbare dokument](https://github.com/navikt/crm-arbeidsforhold/issues/1342)
følgjer det vidare arbeidet. At kode finst i repoet, viser ikkje at ho er
installert, aktivert eller verifisert i eit bestemt miljø.

## Mål

All ny funksjonalitet skal kunne deployast med alt av. Dagens løysing skal då verke som før, til kvar del blir
slått på med ei eiga avgjerd.

## Brytarar

Begge brytarane er postar i `Feature_Flag__mdt`. Dei ligg i pakka med `Is_Enabled__c = false`.

| Brytar                         | Styrer                                                                                                                              | Når han er av                                                                                                 |
| ------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| `P360_Archive_Processing`      | Oppretting og prosessering av arkivjobbar mot P360                                                                                  | Nye claim blir stoppa. Ein worker som ser flagget av ved start, legg claima jobbar tilbake som `Pending`.     |
| `AAREG_Customer_Letter_Copies` | Kundekopiar av søknad, avtale og avslutning, nedlastingslenker i portalen, sida `AAREG_LetterPDF` og vedtaks-PDF frå felles brevmal | Ingen kopiar blir lagra eller viste. Vedtaks-PDF-en blir laga med den gamle sida `AAREG_decisionInternalPDF`. |

Begge brytarane gjeld for heile orgen. Ein brytar med `Required_Custom_Permission__c` blir
rekna som av, fordi jobbane ikkje køyrer som sluttbrukaren. Det same gjeld når posten manglar.
Arkivporten reknar `FeatureToggleException` som av, medan brevporten reknar unntak som av.
Andre feil i arkivporten er ikkje nødvendigvis fanga. Ein worker som alt har passert
kontrollen, kan likevel fullføre og sende kall.

Klassane er `P360_ArchiveProcessingGate` og `AAREG_CustomerLetterCopyGate`.

> **Pakkeoppgradering skriv over brytarverdiar:** Postane ligg i pakka. Ei ny pakkeversjon set verdien tilbake til det som står i repoet, slik
> [utrullinga av kontaktmodellen](../../operations/utrulling-kontaktmodell.md) skildrar (R1).
> Ein brytar som skal vere på over ei oppgradering, må anten setjast til `true` i repoet før pakkebygget,
> eller slåast på att i Setup etter kvar installasjon.

## Kva som skjer når kundebrevbrytaren er av

| Stad                                           | Oppførsel                                                               |
| ---------------------------------------------- | ----------------------------------------------------------------------- |
| `AAREG_CustomerLetterCopyJob.enqueue`          | Legg ingen jobb i kø og returnerer `false`.                             |
| `AAREG_CustomerLetterCopyJob.execute`          | Gjer ingenting, også for jobbar som var i kø før brytaren gjekk av.     |
| `AAREG_CustomerLetterCopyService.render`       | Returnerer `null`, så ingen kopi blir lagra.                            |
| `AAREG_CustomerLetterCopyService.downloadUrls` | Returnerer ingen lenker. Portalen viser ingen kopiknappar.              |
| `AAREG_LetterPDF`                              | Viser berre den nøytrale meldinga «Dokumentet er ikke tilgjengelig.».   |
| `AAREG_ApplicationDecisionPDFFileService`      | Lagar PDF med `AAREG_decisionInternalPDF` og set ikkje `LetterKind__c`. |

Kopiar som vart lagra medan brytaren var på, blir verande på postane. Dei blir ikkje viste i portalen før
brytaren er på att.

`AAREG_decisionPDF` og `DecisionController` er lagde tilbake. Slettinga i
[#1341](https://github.com/navikt/crm-arbeidsforhold/issues/1341) blir utsett til ein seinare release, etter at
kundebrevbrytaren er på i produksjon.

## Rekkjefølgje for aktivering

Kvart steg er ei eiga avgjerd. Steg 3–5 krev migreringa i
[#1343](https://github.com/navikt/crm-arbeidsforhold/issues/1343).

1. Installer pakka med begge brytarane av. Kontroller at innsending, vedtak og avtale verkar som før.
2. Set opp P360-tilkoplinga etter [SIT2-runbooken](../../operations/p360-sit2-oppsett-runbook.md) eller
   [produksjonsrunbooken](../../operations/p360-prod-oppsett-runbook.md). Røyktest med `CaseService/Ping`.
3. Set `Migration_Cutoff__c` på org-standarden til første dato som ikkje skal migrerast. Køyr migreringsbatchen for
   hendingar før cutoff, sorterte på innsendingsdato.
4. Slå på `P360_Archive_Processing`. Migreringsjobbane fullfører éi søknadskjede om gongen. Nye jobbar blir lagde i
   kø, men haldne att. Ei kjede i `Manual Review` stoppar berre seg sjølv; ei kjede som står i `In Progress` eller
   ventar på nytt forsøk, held seinare kjeder att.
5. Når migreringa er ferdig og kontrollert, marker henne som ferdig. Nye jobbar blir då sende i køyrekkjefølgje.
6. Slå på `AAREG_Customer_Letter_Copies`. Kontroller kopiane og vedtaks-PDF-en i portalen.
7. I ein seinare release: slett `AAREG_decisionPDF` og `DecisionController` etter
   [runbooken](../../operations/aareg-decisionpdf-sletting-runbook.md).

Ved rollback: slå av aktuell brytar og følg med på køyringar som alt er starta.
Vurder køar, innstillingar og eventuelle dataendringar etter den godkjende
rollbackplanen. Sendte dokument blir verande i P360; sjå
[migreringsrettleiinga](migrering.md#rollback).

## Produksjonstryggleik

- Begge brytarane er av i pakkekjelda. Ei installasjon kan likevel endre metadata
  eller innstillingar; verifiser konsekvensane for målmiljøet separat.
- Den gamle vedtaks-PDF-en er urørd og blir brukt så lenge kundebrevbrytaren er av.
- Kundekopiar blir lagra i ein eigen asynkron jobb. Ugyldig brevkonfigurasjon
  kan likevel stoppe innsending ved oppretting av snapshot; sjå
  [feilsituasjonar](brevkonfigurasjon.md#feilsituasjonar).
- Sida `AAREG_LetterPDF` sjekkar lesetilgang til posten før ho viser noko.
- Agentar skal aldri aksessere produksjon. Team Platforce godkjenner endringar i produksjon og verifiserer dei.

## Testar

Testane set brytarane med `P360_TestDataFactory.setArchiveProcessingEnabled` og
`P360_TestDataFactory.setCustomerLetterCopiesEnabled`. Desse testane dekkjer oppførselen når brytaren er av:

- `AAREG_CustomerLetterCopyServiceTest.whileCustomerCopiesAreOffNoCopyIsQueuedAndNoDownloadIsOffered`
- `AAREG_LetterPdfControllerTest.whileCustomerCopiesAreOffThePageShowsOnlyANeutralMessage`
- `AAREG_ApplicationDecisionPDFFileSerTest.whileCustomerLettersAreOffTheDecisionFileKeepsThePreviousLetter`

## Brevinnhald

Felt og tekstar i søknads-, vedtaks- og avtalebreva kan styrast med Custom Metadata utan kodeendring.
Utan aktive overstyringar bruker breva standardoppsettet i kode; kontroller resultatet før utrulling.
Sjå [Brevkonfigurasjon](brevkonfigurasjon.md) for felt, variantar og
endringsprosedyre. Ugyldig konfigurasjon blir handtert ulikt ved innsending og
arkivjobb; sjå feilskildringa der. Andre jobbar kan framleis vere aktive.

## Migrering

Steg 3–5 i rekkjefølgja over er skildra i [Migrering av eksisterande saker til P360](migrering.md). Der står utval,
fast cutoff, sekvensnøkkel, prosedyre, handtering av stoppa kjeder og rollback. Migreringsjobbane blir arkiverte éin
om gongen per søknadskjede, og ei kjede blir fullført før neste startar, med `Manual Review` som dokumentert
`stop_chain`-unntak.

Så lenge `P360_Integration_Setting__c.Migration_Completed__c` ikkje er sett, blir nye jobbar haldne att.
`Migration_Cutoff__c` avgrensar migreringsjobbar og skal stå uendra gjennom alle reruns. Set migreringsmerket i orgar
som ikkje skal migrere, til dømes scratch-orgar, før arkiveringa blir testa.
