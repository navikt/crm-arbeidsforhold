# Sikkerhetsgjennomgang: personlige støtteutkast

**Dato:** 22. desember 2026

**Status:** Åpne funn. Ingen rettinger er verifisert.

## Omfang og begrensninger

Gjennomgangen gjelder de lokale L3-endringene for personlige støtteutkast,
personbinding og aktiveringsbryter, samt eksisterende servergrenser og
community-tillatelser. Endringene for personutkast og den nye L3-bryteren var
ikke committet eller deployet ved gjennomgangen. En tidligere endring for
portalens kontaktinitialisering var deployet til scratch. Denne rapportens
commit inneholder ingen av kodeendringene.

Funnene bygger på kildekodeanalyse. Effektiv tilgang, automatisering og faktisk
utnyttbarhet er ikke verifisert i en Salesforce-org. Ingen org-operasjoner ble
utført under sikkerhetsgjennomgangen.

## Funn

| Nr. | Alvorlighet | Funn                                                                                                       | Sikkerhet |
| --- | ----------- | ---------------------------------------------------------------------------------------------------------- | --------- |
| 1   | Middels     | Eldre trådkall kan forsøkes med en personbundet henvendelse uten den nye bindingskontrollen.               | 9/10      |
| 2   | Middels     | Direkte endring av henvendelser kan omgå Apex-kontrollen dersom brukeren har effektiv API- og posttilgang. | 8/10      |

### 1. Eldre trådkall kontrollerer ikke personbindingen

`createThreadForApplication` i
[AAREG_contactSupportController.cls](force-app/dialog/classes/AAREG_contactSupportController.cls)
tar imot en ID som tekst. Den felles trådopprettelsen kan behandle en
`Inquiry__c`-ID uten å kalle den nye kontrollen i
[AAREG_MessageUploadService.cls](force-app/dialog/classes/AAREG_MessageUploadService.cls).
Når L1-bryteren er av, kan et eksisterende personbundet utkast derfor forsøkes
brukt gjennom denne eldre grensen, også etter at L3-bryteren er slått av.

Faktisk opprettelse av tråd og melding krever blant annet effektiv tilgang,
korrekt konfigurasjon og at orgens automatisering godtar operasjonen. Dette er
ikke testet. Kontroller alle eldre tråd- og innsendingsgrenser med syntetiske
brukere og utkast, inkludert etter at bryteren er slått av.

### 2. Direkte endring av henvendelse går utenom Apex-kontrollen

[AAREG_CommunityPermission](force-app/main/default/permissionsets/AAREG_CommunityPermission.permissionset-meta.xml)
gir Create/Edit på `Inquiry__c` og redigering av blant annet kontakt,
organisasjonsnummer og status. Direkte DML eller API-tilgang til en skrivbar
henvendelse bruker ikke `validateDraft` og dens bindingskontroll.

Det er ikke fastslått at en aktuell bruker har effektiv API- og posttilgang,
at endringene godtas av validering og automatisering, eller at andre får innsyn.
Verifiser dette med syntetiske brukere og vurder en serverhåndhevet
personbinding som ikke svekker eksisterende virksomhetsflyt.

## Videre kontroll

- Hold den nye L3-bryteren avslått inntil tilgang og hele flyten er verifisert.
- Test direkte kall for utkast, tråd, melding og filer for egen og annen person.
- Verifiser kontakt, privat varslingsadresse og e-postkø gjennom faktisk
  automatisering uten live e-post.
- Innhent gjennomgang fra relevant tilgangs- og personvernansvarlig før deploy.
