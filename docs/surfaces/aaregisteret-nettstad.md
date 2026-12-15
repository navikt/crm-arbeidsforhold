---
tittel: Aa-registeret-nettstaden og Nav-dekoratøren
kilde: Repoet — crm-arbeidsforhold
oppdatert: 2026-11-30
speilkopi: nei
---

# Aa-registeret-nettstaden og Nav-dekoratøren

Den eksterne nettstaden «Aa-registeret» er Experience Cloud-bundlen `Aa_registeret1`. Han brukar Nav-dekoratøren
(felles header og footer for nav.no) gjennom `c:decoratorHeader` og `c:decoratorFooter` frå `crm-community-base`.
Denne sida skildrar korleis oppsettet heng saman, kva som må vere på plass i orgen, og korleis det blir verifisert.
Kvifor bundlen ligg i Git og blir deploya automatisk, står i
[ADR-0009](../adr/0009-experience-bundle-i-git-med-auto-deploy.md).
Praktiske steg før og etter utrulling til SIT2 og PROD står i
[utrullingsrunbooken](../operations/utrulling-aaregisteret-nettstad.md).

Innhaldet byggjer på ein tidlegare manuell oppskrift på greina `decorator`. Det som gjaldt manuelt byte i Experience
Builder og mellombels endring i `.forceignore`, er erstatta av deploy-oppsettet under. Ein ny org kan
krevje separate deployar slik det er skildra nedanfor.

## Kvar ting ligg

| Kva                                   | Stad                                                                                              |
| ------------------------------------- | ------------------------------------------------------------------------------------------------- |
| Bundlen                               | `force-app/unpackagable-with-auto-deploy/experiences/Aa_registeret1`                              |
| Network, Site og siteDotCom (scratch) | `force-app/unpackagable` (`Aa-registeret`, `Aa_registeret`, `Aa_registeret1`)                     |
| Unntak frå `**/experiences`           | `.forceignore` (`!force-app/unpackagable-with-auto-deploy/experiences`)                           |
| Miljøbyte Dev/Prod og CSP-postar      | `replacements` i `sfdx-project.json`                                                              |
| Miljøvariablar ved deploy             | `SFDX_ENV` i `helper_deploy_to_production.yml`, `helper_deployment1.yml` og `package-install.yml` |
| Locker og CSP-nivå                    | `config/mainAppPage.json` (`isLockerServiceEnabled: false`, `isRelaxedCSPLevel: true`)            |
| CSP Trusted Sites                     | `config/aaRegisteret.json`                                                                        |
| Dekoratøren per side (`env`, context) | `views/*.json`                                                                                    |

## Miljø og replacements

Header-komponenten har to attributt som må stemme med miljøet:

- `env` vel kvar dekoratøren blir henta frå: `Dev` gir `https://dekoratoren.ekstern.dev.nav.no/`, og `Prod` gir
  `https://www.nav.no/dekoratoren`. Feil verdi gir feil i innlogging, navigasjon, CORS og CSP.
- `context` vel målgruppa i dekoratøren. Dei fleste sidene brukar `Privatperson`, medan `mineAvtaler` og
  `mineKontaktpersoner` brukar `Arbeidsgiver`.

I Git står `env` alltid som `"Dev"`. Når workflowen set `DEPLOY_DESTINATION=PROD`, byter replacements `"Dev"` til
`"Prod"` i alle visingar med dekoratør, og ein regex set dev- og testpostane i CSP-lista til `isActive: false`.

| Workflow                        | `SFDX_ENV`                                                                           |
| ------------------------------- | ------------------------------------------------------------------------------------ |
| `[HELPER] Deploy to Production` | `HEADER_ENV_REPLACER='"Prod"' DEPLOY_DESTINATION=PROD DEV_TRUSTED_SITE_ACTIVE=false` |
| `[HELPER] Deployment`           | `HEADER_ENV_REPLACER='"Dev"' DEPLOY_DESTINATION=DEV`                                 |
| Pakkeinstallasjon               | `HEADER_ENV_REPLACER='"Dev"' DEPLOY_DESTINATION=DEV`                                 |

**Ny side med dekoratør:** Legg visinga inn i `replacements` i `sfdx-project.json`. Elles vil PROD vise
dev-dekoratøren. Legg òg `c:mainContent` rett før headeren. Testen i
[Universell utforming](#universell-utforming-main-content) fangar begge.

`sf project convert` brukar ikkje replacements. Kontroller dei med
`sf project deploy start --dry-run --json` og feltet `result.replacements`.

## Namn på nettstaden

API-namna i repoet er ExperienceBundle `Aa_registeret1`, Network `Aa-registeret` og CustomSite
`Aa_registeret`. Desse namna vart dokumenterte for PROD i 2026; det er ikkje ei ny miljøverifisering.
Auto-deploy treffer berre ein org der nettstaden har desse namna. Scratch-orgar får dei frå
`force-app/unpackagable`. SIT2 og andre sandkassar må ha nettstaden med same namn før deploy, elles feilar han.

Kontroller namna i målorgen før deploy. Byt ut `SETT_INN_GODKJENT_ALIAS`
med aliaset til den verifiserte målorgen:

```sh
sf org list metadata --metadata-type ExperienceBundle --target-org "SETT_INN_GODKJENT_ALIAS"
sf org list metadata --metadata-type Network --target-org "SETT_INN_GODKJENT_ALIAS"
sf org list metadata --metadata-type CustomSite --target-org "SETT_INN_GODKJENT_ALIAS"
```

### Runbook: få PROD-namna i SIT2

SIT2 hadde `Aa_registret1`, `Aa-registret` og `Aa_registret` då PR #1319 vart laga. Tabellen viser den
opphavlege planen for omdøypinga; PR-en er no fletta. Planen er ikkje evidens for at stega er utførte eller
for dagens SIT2-tilstand. Før eventuell ny omdøyping må ansvarleg avklare faktisk tilstand, godkjenningar,
backup, rollback og verifisering.

| Steg | Kva                                                                                                                                                                 | Ansvar                                 |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------- |
| 1    | Hent backup av noverande nettstad i SIT2: `sf project retrieve start --metadata "ExperienceBundle:Aa_registret1" "Network:Aa-registret" "CustomSite:Aa_registret"`. | Team Arbeidsforhold, etter godkjenning |
| 2    | Vel metode og avklar han med Team Platforce: refresh av SIT2 frå PROD, eller omdøyping/ny oppretting av nettstaden i SIT2.                                          | Team Arbeidsforhold og Team Platforce  |
| 3    | Gjennomfør metoden. Får nettstaden ny NetworkId, må ID-en inn i `IdPortenSidController.cls` gjennom ein PR i `crm-community-base`.                                  | Team Arbeidsforhold                    |
| 4    | Kontroller med kommandoane over at SIT2 har `Aa_registeret1`, `Aa-registeret` og `Aa_registeret`, og at gamle namn er borte.                                        | Team Arbeidsforhold                    |
| 5    | Køyr PR-valideringa og deploy til SIT2, publiser og verifiser etter [Verifisering](#verifisering).                                                                  | Team Arbeidsforhold                    |
| 6    | Rollback: deploy backupen frå steg 1 og publiser på nytt.                                                                                                           | Team Arbeidsforhold                    |

Registrer godkjenning, org, dato og resultat for kvart steg i
[issue #1322](https://github.com/navikt/crm-arbeidsforhold/issues/1322).

Ein scratch-org som framleis har dei gamle namna, treng eiga vurdering før han blir erstatta.
Oppretting eller erstatting er ei uttrykkeleg handling; kontroller først planen og
`communityName` i den lokale `sf-project.config.json`.

I ein ny org kan ikkje ExperienceBundle opprettast i same deploy som Network. Då feilar deployen med «The value for
urlPathPrefix in ExperienceBundle isn't valid». `sf-project` deployerer derfor resten av `force-app` først og
`experiences`-mappene etterpå. Feilar første deploy, blir ikkje Experience-bundlane deployerte. Ved manuell deploy
må du halde same rekkjefølgje.

## Føresetnader i orgen

Desse delane ligg ikkje i bundlen og må vere på plass i kvar org:

1. **`crm-community-base`** er installert med Decorator Header og Decorator Footer.
2. **ID-porten:** NetworkId for nettstaden står i `communitiesUsingNewDecorator` i
   [`IdPortenSidController.cls`](https://github.com/navikt/crm-community-base/blob/7cf3dbb57253abe7cd0fc55aef2100baedd19da4/force-app/IdPorten/classes/IdPortenSidController.cls#L88-L97).
   Klassen er eigd av `crm-community-base`, og ei endring der krev ein PR i det repoet. Finn NetworkId med
   `SELECT Id, Name FROM Network` i målorgen.
3. **Site Visualforce Pages:** `NavLoginService` og `IdPortenSid` er lagde til nettstaden.

Lightning Locker av, relaxed CSP og CSP Trusted Sites kjem med bundlen. Dekoratøren publiserer krava sine på
`https://www.nav.no/dekoratoren/api/csp`. Lista der brukar `*.nav.no`, men PROD har i dag berre `https://www.nav.no`
og `https://www.nav.no/dekoratoren` frå nav.no. Bundlen har likevel `https://*.nav.no` aktiv i alle miljø, slik at alle
vertane dekoratøren kan bruke (til dømes `cdn.nav.no` og `login.nav.no`) er dekte. Posten dekkjer òg
`*.dev.nav.no`, og dette er godteke som risiko i
[inngangsportalen](../architecture/kontaktmodell/inngangsportal.md#deploy-av-experience-sidene).

## Lokal utvikling og CORS

Dekoratøren tillèt CORS berre frå `*.nav.no`, `localhost` og dei namngitte sandboxane SIT2 og UAT HOT. Scratch-nettstader
på `*.scratch.my.site.com` blir derfor stoppa med CORS-feil. Domenet kan ikkje opnast i dekoratøren, fordi kven som
helst kan opprette ein scratch-org.

Bruk `npm run portal:scratch` for å sjå nettstaden med dekoratør i scratch. Erstatt
plasshaldaren med ID-en til den verifiserte scratch-orgen før du køyrer:

```sh
export AAREG_SCRATCH_ORG_ID="SET_INN_ORG_ID"
npm run portal:scratch                              # forsida
npm run portal:scratch -- /aaregisteret/s/min-profil
```

Kommandoen verifiserer scratch-målet og loggar inn som den seeda portalbrukaren. Deretter opnar han ein
Playwright-Chromium der kall til `dekoratoren.ekstern.dev.nav.no` blir henta utanfor nettlesaren. CORS-headerane blir
lagde til berre for scratch-nettstaden. Same route blir brukt i E2E-testane for portalen. Sesjonssjekken mot
`login.ekstern.dev.nav.no` feilar framleis, så dekoratøren viser alltid «Logg inn».

Ikkje slå av CORS-kontrollen i nettlesaren med `--disable-web-security`. Det slår av same-origin-vernet for alle
nettstader i profilen.

## Deploy og publisering

Når deploy inngår i etterstega, deployerer `sf-project project configure` Experience-bundlen etter resten av
`force-app`, som skildra over.
Deploy av berre bundlen feilar dersom pakkekomponentane han brukar (til dømes `c:aaregRolePage`) ikkje finst i orgen.
Publiser etter deploy. Byt ut `SETT_INN_GODKJENT_ALIAS` med aliaset til den verifiserte målorgen:

```sh
sf community publish --name "Aa-registeret" --target-org "SETT_INN_GODKJENT_ALIAS"
```

Endringar gjorde i Experience Builder må hentast inn i Git med `sf project retrieve start`. Elles blir dei
overskrivne ved neste deploy.

## Universell utforming: Main content

`c:mainContent` er usynleg og gir lenkja «Hopp til hovudinnhald» i dekoratøren for tastatur- og
skjermlesarbrukarar. I bundlen ligg han i header-seksjonen, rett før `c:decoratorHeader`, på kvar side med
dekoratør.

`scripts/tests/experience-bundle.test.cjs` (del av `npm run test:node`) feilar dersom ei vising med dekoratør manglar
`c:mainContent` eller ikkje står i `replacements`.

## Verifisering

Etter deploy og publisering i SIT2: Logg inn via ID-porten med TestID og kontroller at:

- [ ] ny header og footer blir viste på alle sidene med dekoratør
- [ ] navigasjonen fungerer etter innlogging
- [ ] konsollen (F12) ikkje viser CORS- eller CSP-feil frå dekoratøren
- [ ] gammal og ny header/footer ikkje blir viste samstundes
- [ ] «Hopp til hovudinnhald» kjem fram med `Tab` på sider med `c:mainContent`

Registrer kva org, dato og resultat i PR-en eller saka. Verifisering i PROD blir gjord av menneske etter
gjeldande produksjonsrutine.

## Feilsøking

| Symptom                                     | Sjekk                                                                                                        |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| Dekoratøren blir ikkje vist                 | CSP- eller CORS-feil i konsollen. Lokalt er CORS venta. Kontroller at Locker er av.                          |
| Innlogging feilar eller går i loop          | NetworkId i `IdPortenSidController.cls`, og `NavLoginService`/`IdPortenSid` under Site VF Pages.             |
| Dev-dekoratøren blir vist i PROD            | Visinga manglar i `replacements`, eller workflowen sette ikkje `DEPLOY_DESTINATION=PROD`.                    |
| Endringar frå Builder forsvinn etter deploy | Dei er ikkje henta inn i Git.                                                                                |
| Deploy av bundlen feilar på nettstadnamnet  | Målorgen har ikkje `Aa_registeret1`. Sjå [Namn på nettstaden](#namn-på-nettstaden).                          |
| `urlPathPrefix ... isn't valid` i ny org    | Network og bundle i same deploy. Deploy bundlen etter resten, sjå [Namn på nettstaden](#namn-på-nettstaden). |

## Kjelder

- [Experience Cloud på Confluence](https://confluence.adeo.no/spaces/PTC/pages/500537629/Experience+Cloud)
- [navikt/nav-dekoratoren](https://github.com/navikt/nav-dekoratoren)
- [`IdPortenSidController.cls` i crm-community-base](https://github.com/navikt/crm-community-base/blob/7cf3dbb57253abe7cd0fc55aef2100baedd19da4/force-app/IdPorten/classes/IdPortenSidController.cls#L88-L97)
- [Tidlegare oppskrift på greina `decorator`](https://github.com/navikt/crm-arbeidsforhold/blob/9bd96aef7e0b8a6f8c2065940f5bd88e14098b86/docs/nye-dekoratoren.md)
