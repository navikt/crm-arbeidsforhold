---
tittel: Utrulling av Aa-registeret-nettstaden
kilde: Repoet — crm-arbeidsforhold
oppdatert: 2026-11-30
speilkopi: nei
---

# Utrulling av Aa-registeret-nettstaden

Denne runbooken gjeld utrulling av Experience Cloud-bundlen `Aa_registeret1` til SIT2 og PROD. Ho utfyller
[oversikta over nettstaden og dekoratøren](../surfaces/aaregisteret-nettstad.md).

## Viktige grenser

- **Ikkje deploy før API-namna i målorg samsvarer med kjelda.** Før første utrulling må omdøypinga i SIT2 vere
  fullført og verifisert. Følg [runbooken for PROD-namna i SIT2](../surfaces/aaregisteret-nettstad.md#runbook-få-prod-namna-i-sit2)
  og registrer stega i [issue #1322](https://github.com/navikt/crm-arbeidsforhold/issues/1322).
- **Agentar skal aldri aksessere PROD.** PROD-stega nedanfor er for ein autorisert menneskeleg utførar etter
  godkjenning frå Team Platforce. Team Platforce har ansvar for produksjonsverifisering og sletting.
- **SIT2 krev fersk godkjenning for kvar agentkommando.** Stadfest eksakt mål og handling før kvar operasjon.
- **Deploy publiserer ikkje Experience Cloud-nettstaden.** Publisering er eit eige steg etter metadata-deploy.
- **Ikkje overskriv endringar frå Experience Builder.** Hent dei inn i Git, samanlikn og review dei før deploy.
- Lagre backup utanfor Git og på ein godkjend stad. Ikkje legg org-auth, brukardata eller credentials i backupen.

## API-namn

| Metadata         | SIT2 og PROD etter omdøyping |
| ---------------- | ---------------------------- |
| ExperienceBundle | `Aa_registeret1`             |
| Network          | `Aa-registeret`              |
| CustomSite       | `Aa_registeret`              |

Ved den tidlegare kartlegginga hadde SIT2 `Aa_registret1`, `Aa-registret` og `Aa_registret`. Dagens tilstand og
eventuell gjennomført omdøyping må stadfestast før utrulling. Stopp dersom metadata-listinga viser dei gamle namna.
Ikkje prøv å rette dette ved å endre deploy-pakka eller ved å deploye bundlen under eit anna namn.

## Før kvar utrulling

Utfør kontrollane for målmiljøet før du startar workflowen:

1. **Avklar ansvar og mål**
    - SIT2: Team Arbeidsforhold eig utrullinga og evidensen.
    - PROD: få godkjenning frå Team Platforce og avtal ein autorisert menneskeleg utførar.
    - Stadfest at `sit`-miljøet i GitHub Actions faktisk peikar på SIT2 før du vel det.
2. **Kontroller kjelda**
    - PR-en er mergea til `main`, naudsynte reviewar er godkjende, og relevante CI-sjekkar er grøne.
    - Finn rett pakke-ID og release. Bruk same pakkeversjon i planlagt utrulling.
    - Kontroller at `sfdx-project.json` har replacements for alle sider med dekoratør.
3. **Kontroller målorgen**
    - List ExperienceBundle, Network og CustomSite, og stadfest namna i tabellen over. Byt ut plasshaldaren med
      verifisert og godkjend målalias før kvar kommando.
        ```sh
        sf org list metadata --metadata-type ExperienceBundle --target-org "SETT_INN_GODKJENT_ALIAS"
        sf org list metadata --metadata-type Network --target-org "SETT_INN_GODKJENT_ALIAS"
        sf org list metadata --metadata-type CustomSite --target-org "SETT_INN_GODKJENT_ALIAS"
        ```
    - Stadfest at `crm-community-base` med Decorator Header/Footer er installert.
    - Stadfest at nettstaden sin NetworkId er konfigurert i `communitiesUsingNewDecorator` i
      `IdPortenSidController` og at `NavLoginService` og `IdPortenSid` er lagde til som Site Visualforce Pages.
      For SIT2 kan NetworkId kontrollerast med følgjande kommando, etter at plasshaldaren er bytt ut:
        ```sh
        sf data query --query "SELECT Id, Name FROM Network WHERE Name = 'Aa-registeret'" --target-org "SETT_INN_GODKJENT_SIT2_ALIAS"
        ```
    - For PROD skal kontrollen utførast av den godkjende menneskelege utføraren/Team Platforce; agentar skal ikkje
      hente eller kontrollere PROD-metadata.
4. **Ta metadata-backup**
    - Bruk dei API-namna som faktisk finst i målorgen. Etter verifisert omdøyping, byt ut målalias og backupmappe:

        ```sh
        sf project retrieve start \
          --metadata "ExperienceBundle:Aa_registeret1" \
          "Network:Aa-registeret" \
          "CustomSite:Aa_registeret" \
          --target-org "SETT_INN_GODKJENT_ALIAS" \
          --target-metadata-dir "SETT_INN_BACKUPMAPPE" \
          --unzip
        ```

    - Kontroller at retrieve-status er `Succeeded`, at alle tre metadata-typane er med, og lagre backupen på godkjend
      stad. Registrer plassering og kontrollsum i utrullingssaka. Ikkje commit backupen.
    - Ved første omdøyping i SIT2 må ansvarleg stadfeste backupen med dei gamle namna i
      [saka om omdøyping](https://github.com/navikt/crm-arbeidsforhold/issues/1322). Bruk den godkjende
      metoden i omdøyperunbooken; ikkje køyr denne kommandoen med nye namn før metadata finst der.
5. **Samanlikn backup og kjelde**
    - Samanlikn ExperienceBundle med Git, særleg visingar, ruter, header/footer, `c:mainContent` og miljøverdiane.
    - Ta inn godkjende Builder-endringar i Git og få dei reviewa. Stopp dersom diffen ikkje er forklart.
    - Network- og CustomSite-backupen er kontrollgrunnlag; ikkje deploy dei som del av den vanlege pakkeutrullinga.
6. **Kontroller replacements**
    - SIT2 skal få `env: Dev`; PROD skal få `env: Prod` og slå av dei definerte dev-/testpostane.
    - Kontroller at workflowen brukar rett `SFDX_ENV`, som vist i
      [workflowdokumentasjonen for deployment](workflows/helper_deployment.md).

## Deploy til SIT2

1. Opne GitHub Actions → **[HELPER] Deployment** og køyr workflowen manuelt frå `main`.
2. Vel pakke-ID-en frå kontrollert release og org `sit`. Stadfest først at `sit` er SIT2.
3. Kontroller at workflowen fullfører både pakkeinstallasjonen og metadata-deployen frå
   `force-app/unpackagable-with-auto-deploy`. Denne workflowen set `HEADER_ENV_REPLACER='"Dev"'` og
   `DEPLOY_DESTINATION=DEV`.
4. Publiser nettstaden manuelt etter vellukka deploy. Byt ut plasshaldaren med verifisert og godkjend SIT2-alias:

    ```sh
    sf community publish --name "Aa-registeret" --target-org "SETT_INN_GODKJENT_SIT2_ALIAS"
    ```

5. Gå gjennom sjekklista under [Etter deploy i SIT2](#etter-deploy-i-sit2).

## Deploy til PROD

Berre ein godkjend menneskeleg utførar skal køyre dette steget, etter eksplisitt Team Platforce-godkjenning.
Agentar skal ikkje logge inn i, lese frå eller deploye til PROD.

1. Stadfest at SIT2 er godkjend etter TestID-verifisering, og at pakke-ID-en er den kontrollerte versjonen som skal
   til PROD.
2. Frå `main`, opne **[HELPER] Deploy to Production** og køyr workflowen manuelt med den godkjende pakke-ID-en.
3. Følg godkjenningssteget for GitHub `production`-environment. Workflowen set
   `HEADER_ENV_REPLACER='"Prod"'`, `DEPLOY_DESTINATION=PROD` og `DEV_TRUSTED_SITE_ACTIVE=false`.
4. Kontroller at pakkeinstallasjonen og deployen frå `force-app/unpackagable-with-auto-deploy` er fullførte.
5. Publiser nettstaden med Team Platforce si godkjende produksjonsrutine. Publisering skjer ikkje automatisk i
   workflowen.
6. Team Platforce utfører og dokumenterer produksjonsverifiseringa. Kontroller etter godkjend produksjonsrutine at:
    - Prod-header og footer blir viste, og dekoratøren blir lasta frå produksjonsendepunktet.
    - Navigasjon og innlogging fungerer.
    - Nettlesarkonsollen ikkje viser CORS- eller CSP-feil, og det ikkje blir vist Dev-dekoratør eller dobbel header/footer.
    - «Hopp til hovudinnhald» er tilgjengeleg med tastatur på sider med `c:mainContent`.
      Ikkje bruk SIT2/TestID-stega som erstatning for godkjend PROD-verifisering.

## Etter deploy i SIT2

Etter deploy og publisering, logg inn via ID-porten med TestID og kontroller:

- [ ] Ny header og footer blir viste på alle sider med dekoratør.
- [ ] Navigasjonen fungerer etter innlogging.
- [ ] Nettlesarkonsollen viser ikkje CORS- eller CSP-feil frå dekoratøren.
- [ ] Gammal og ny header/footer blir ikkje viste samstundes.
- [ ] «Hopp til hovudinnhald» kjem fram med `Tab` på sider med `c:mainContent`.
- [ ] Miljøet brukar `Dev`-dekoratøren, ikkje `Prod`.

## Evidens og stoppkriterium

Legg resultatet i [issue #1322](https://github.com/navikt/crm-arbeidsforhold/issues/1322) og lenk til det frå PR-en.
Registrer:

- målmiljø, dato/tid og workflow-køyring
- pakke-ID/release og commit
- ansvarleg utførar og godkjenning
- backup-plassering og kontrollsum
- publiseringsstatus
- SIT2 TestID-resultat eller Team Platforce si PROD-verifisering
- avvik, avgjerd og eventuell rollback

Stopp og avklar før vidare arbeid dersom API-namna ikkje stemmer, backup/retrieve feilar, Builder-diffen er uforklart,
NetworkId ikkje samsvarer med `IdPortenSidController`, replacements er feil, workflowen feilar, eller publisering/
verifisering ikkje kan fullførast.

## Rollback

Backupen er grunnlag for gjenoppretting, ikkje ei automatisk rollback-handling.

- Ved innhaldsfeil medan API-namna er uendra: avklar rollback med ansvarleg, gjenopprett den godkjende ExperienceBundle
  frå backup gjennom ein kontrollert kjelde-/deployprosess, publiser på nytt og køyr verifiseringa att.
- Ved API-namnbyte: ikkje berre deploy backupen med dei gamle namna. Det kan opprette gamle metadata att utan å
  fjerne dei nye. Omdøyping/sletting krev ein eigen godkjend runbook med alle API-namn, ansvar, godkjenningar,
  skript, rollback og verifikasjon. SIT2-sletting krev særskild godkjenning; Team Platforce utfører
  produksjonsverifisering og sletting.
- For PROD skal rollback planleggjast og utførast av Team Platforce/autoriserte menneske etter
  produksjonsrutina. Agentar skal ikkje utføre rollback i PROD.
