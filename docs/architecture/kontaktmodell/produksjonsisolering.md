# Isolering, produksjonssikkerhet og evidenskrav

**Avstemt:** 7. desember 2026.
Dette er et vurderingsgrunnlag, ikke en garanti eller produksjonsgodkjenning.
Agenter har ikke undersøkt produksjon og skal aldri gjøre det.

## Hva dagens kildegrunnlag viser

- Kontaktmodellens ni Feature_Flag-records er av i repoet.
- Ny portal faller tilbake til gammel forside ved av/mangler/relevant feil.
- Rolle- og personpolicy håndheves på serveren; synlig side er ikke tilgang.
- Skyggeskriving, profil/adresse og legacy-skifte har egne eksisterende gates.
- Skjermet gammel flyt må fortsatt bevares.

Dette er **ikke** bevis for at en samlet pakke-/metadataoppgradering ikke endrer
eksisterende atferd. Tillatelser, Flows, historikk, sharing og ExperienceBundle
må vurderes på faktisk revisjon og mot målmiljøets konfigurasjon.

## Tidligere vurdering er historikk

[Originalvurderingen](arkiv/2026-12-07/produksjonsisolering.md) gjaldt
kontaktmodellbranchen og evidens omtalt 25. november 2026.
Den inneholder tidligere menneskelig rapporterte miljøkontroller.
Disse er ikke nye, uavhengig verifiserte produksjonsfakta i dette arbeidet.

Ikke viderefør som dagens garanti:

- tidligere «ja, ingen eksisterende atferd endres»;
- påstand om aktuell produksjonsverdi for P360-flagg eller andre miljøverdier;
- generell garanti om hva enhver pakkeoppgradering gjør med Setup-flagg;
- at Experience-sider alltid må deployeres manuelt;
- at en gammel PR-test sertifiserer dagens partner-/personstøtte.

ExperienceBundle ligger nå i `unpackagable-with-auto-deploy`, utenfor 2GP,
med repoets auto-deploy-oppsett. Kildeoppsettet er ikke bevis for en faktisk
deploy eller publisering. Se [nettstedsveiledningen](../../surfaces/aaregisteret-nettstad.md).

## Krav før senere leveranse og aktivering

1. Fastsett eksakt revisjon, godkjent scope og berørte kilde-/metadatadeler.
2. Verifiser mørk deploy og eksisterende brukerflyt i godkjent ikke-produksjonsmiljø.
3. Registrer faktisk flagg-/permission-/publiseringskonfigurasjon og førverdier.
4. Test oppgraderingens effekt på relevante miljøverdier; ikke anta bevaring.
5. Verifiser operativ tilgang, ekstern minimumstilgang og full rolle-/filkjede.
6. Aktiver bare ferdig rolle med selektiv konfigurasjon og avtalte stoppkriterier.
7. Prøv rollback, inkludert direkte lenker/kall og allerede sendte personhenvendelser.
8. Overlat all produksjonsutføring og -verifisering til mennesker etter
   rotinstruksens krav og Team Platforce-godkjenning.

Publisering kan ta med andre ventende Builder-endringer. Kontroller disse
med eier først. Metadatafjerning/navneendring trenger egen runbook og
SIT2-evidens; Team Platforce utfører produksjonsverifisering/sletting.

## Aktuell status

Ingen produksjon, SIT2, deploy, pakkeinstallasjon eller publisering er
utført i denne analysen. Scratch-målet er nå verifisert, metadata er hentet
og 68 fokuserte Apex-tester er bestått. Alle 9 flagg er på i scratch uten
pilotpermission; dette er et dokumentert miljøavvik, ikke en sikkerhets- eller
produksjonsgodkjenning. Community-permission har 2 avvik.
Se [verifiseringsrapporten](../../brukerstotte_utvidelse/verifisering.md)
og [leveranseplanen](../../brukerstotte_utvidelse/implementation-plan.md).
