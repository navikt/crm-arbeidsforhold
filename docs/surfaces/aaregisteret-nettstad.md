---
tittel: Aa-registeret-nettstaden og Nav-dekoratøren
kilde: Repoet — crm-arbeidsforhold
oppdatert: 2026-11-30
speilkopi: nei
---

# Aa-registeret-nettstaden og Nav-dekoratøren

Den eksterne nettstaden «Aa-registret» er Experience Cloud-bundlen `Aa_registret1`. Han brukar Nav-dekoratøren
(felles header og footer for nav.no) gjennom `c:decoratorHeader` og `c:decoratorFooter` frå `crm-community-base`.
Denne sida skildrar korleis oppsettet heng saman, kva som må vere på plass i orgen, og korleis det blir verifisert.
Kvifor bundlen ligg i Git og blir deploya automatisk, står i
[ADR-0009](../adr/0009-experience-bundle-i-git-med-auto-deploy.md).

Innhaldet byggjer på ein tidlegare manuell oppskrift på greina `decorator`. Det som gjaldt manuelt byte i Experience
Builder og mellombels endring i `.forceignore`, er erstatta av auto-deployen under.

## Kvar ting ligg

| Kva                                   | Stad                                                                                              |
| ------------------------------------- | ------------------------------------------------------------------------------------------------- |
| Bundlen                               | `force-app/unpackagable-with-auto-deploy/experiences/Aa_registret1`                               |
| Unntak frå `**/experiences`           | `.forceignore` (`!force-app/unpackagable-with-auto-deploy/experiences`)                           |
| Miljøbyte Dev/Prod og CSP-postar      | `replacements` i `sfdx-project.json`                                                              |
| Miljøvariablar ved deploy             | `SFDX_ENV` i `helper_deploy_to_production.yml`, `helper_deployment1.yml` og `package-install.yml` |
| Locker og CSP-nivå                    | `config/mainAppPage.json` (`isLockerServiceEnabled: false`, `isRelaxedCSPLevel: true`)            |
| CSP Trusted Sites                     | `config/aaRegistret.json`                                                                         |
| Dekoratøren per side (`env`, context) | `views/*.json`                                                                                    |

## Miljø og replacements

Header-komponenten har to attributt som må stemme med miljøet:

- `env` vel kvar dekoratøren blir henta frå: `Dev` gir `https://dekoratoren.ekstern.dev.nav.no/`, og `Prod` gir
  `https://www.nav.no/dekoratoren`. Feil verdi gir feil i innlogging, navigasjon, CORS og CSP.
- `context` vel målgruppa i dekoratøren. Dei fleste sidene brukar `Privatperson`, og `kontaktpersoner` brukar
  `Arbeidsgiver`.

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

## Føresetnader i orgen

Desse delane ligg ikkje i bundlen og må vere på plass i kvar org:

1. **`crm-community-base`** er installert med Decorator Header og Decorator Footer.
2. **ID-porten:** NetworkId for nettstaden står i `communitiesUsingNewDecorator` i
   [`IdPortenSidController.cls`](https://github.com/navikt/crm-community-base/blob/7cf3dbb57253abe7cd0fc55aef2100baedd19da4/force-app/IdPorten/classes/IdPortenSidController.cls#L88-L97).
   Klassen er eigd av `crm-community-base`, og ei endring der krev ein PR i det repoet. Finn NetworkId med
   `SELECT Id, Name FROM Network` i målorgen.
3. **Site Visualforce Pages:** `NavLoginService` og `IdPortenSid` er lagde til nettstaden.

Lightning Locker av, relaxed CSP og CSP Trusted Sites kjem med bundlen. Dekoratøren publiserer krava sine på
`https://www.nav.no/dekoratoren/api/csp`. `https://*.nav.no` må stå aktiv i PROD, fordi dekoratøren krev han. Han
dekkjer òg `*.dev.nav.no`, og dette er godteke som risiko i
[inngangsportalen](../architecture/kontaktmodell/inngangsportal.md#deploy-av-experience-sidene).

## Lokal utvikling og CORS

Dekoratøren tillèt berre kall frå `*.nav.no`. Frå ein scratch-org eller sandbox på `*.salesforce.com` eller
`*.force.com` kan nettlesaren derfor stoppe dekoratøren med CORS-feil. Det er venta og ikkje ein feil i bundlen.

For å sjå dekoratøren lokalt kan du bruke ein eigen testprofil i nettlesaren med CORS-kontroll slått av, for
eksempel Chrome med `--disable-web-security` og `--user-data-dir` til ei eiga mappe. Bruk aldri ein slik profil til
anna nettlesing.

## Deploy og publisering

Deploy av heile `force-app` tek med bundlen. Deploy av berre bundlen feilar dersom pakkekomponentane han brukar
(til dømes `c:aaregRolePage`) ikkje finst i orgen. Publiser etter deploy:

```sh
sf community publish --name "Aa-registret" --target-org <godkjent-ikkje-produksjonsalias>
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

| Symptom                                     | Sjekk                                                                                            |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| Dekoratøren blir ikkje vist                 | CSP- eller CORS-feil i konsollen. Lokalt er CORS venta. Kontroller at Locker er av.              |
| Innlogging feilar eller går i loop          | NetworkId i `IdPortenSidController.cls`, og `NavLoginService`/`IdPortenSid` under Site VF Pages. |
| Dev-dekoratøren blir vist i PROD            | Visinga manglar i `replacements`, eller workflowen sette ikkje `DEPLOY_DESTINATION=PROD`.        |
| Endringar frå Builder forsvinn etter deploy | Dei er ikkje henta inn i Git.                                                                    |

## Kjelder

- [Experience Cloud på Confluence](https://confluence.adeo.no/spaces/PTC/pages/500537629/Experience+Cloud)
- [navikt/nav-dekoratoren](https://github.com/navikt/nav-dekoratoren)
- [`IdPortenSidController.cls` i crm-community-base](https://github.com/navikt/crm-community-base/blob/7cf3dbb57253abe7cd0fc55aef2100baedd19da4/force-app/IdPorten/classes/IdPortenSidController.cls#L88-L97)
- [Tidlegare oppskrift på greina `decorator`](https://github.com/navikt/crm-arbeidsforhold/blob/9bd96aef7e0b8a6f8c2065940f5bd88e14098b86/docs/nye-dekoratoren.md)
