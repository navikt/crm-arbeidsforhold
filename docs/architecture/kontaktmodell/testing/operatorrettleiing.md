# Operatørrettleiing for kontaktmodellen

Operatørskriptet `scripts/contact-model.cjs` arbeider berre mot den verifiserte scratch-orgen
`crm-arbeidsforhold`. Det stoppar dersom `AAREG_SCRATCH_ORG_ID` manglar eller ikkje stemmer med
målet. Det kan ikkje brukast mot SIT2 eller produksjon.

```bash
npm run contact-model -- <modus> [argument]
```

| Modus                   | Gjer                                                                                                    |
| ----------------------- | ------------------------------------------------------------------------------------------------------- |
| `status`                | Viser brytarane, dei fem siste køyringane og tal på kontaktpunkt og deltakingar.                        |
| `setup`                 | Tildeler kontaktmodellrettar og opprettar ved behov standardkontakt, org-innstilling og primærkonto.    |
| `seed`                  | Endrar ei Setup-innstilling, deployar og tildeler eit seed-permission-set og lagar syntetiske testdata. |
| `flags off\|pilot\|all` | Set alle elleve kontaktmodellbrytarane i scratch til same omfang. Repoet held dei av.                   |
| `phase <fase>`          | Set brytarprofilen for ein utrullingsfase: `dark`, `shadow`, `pilot`, `broad` eller `switch`.           |
| `plan`                  | Klassifiserer søknadene utan å endre dei, men lagrar køyring og resultatpostar.                         |
| `apply`                 | Koplar klasse A og tek backup av alle verdiar som blir endra.                                           |
| `verify`                | Kontrollerer at siste APPLY framleis stemmer.                                                           |
| `rollback`              | Prøver å setje tilbake verdiane frå siste APPLY og fjerne postar som køyringa oppretta.                 |

Køyringane `plan`, `apply`, `verify` og `rollback` ventar til batchen er ferdig, i opptil ti
minutt, og skriv ut resultatet per klasse.
`seed` opnar Chromium for å endre Setup-innstillinga.

> **Ikkje rekn tilbakerulling som verifisert.** Dagens rollback kontrollerer
> ikkje alle resultata frå delvise slettingar og oppdateringar. `rolledBack`
> kan derfor vere lik `linked` sjølv om endringar ikkje vart rulla tilbake.
> Ikkje køyr APPLY eller ROLLBACK når du er avhengig av trygg tilbakerulling
> før [det registrerte funnet](https://github.com/navikt/crm-arbeidsforhold/issues/1229#issuecomment-7732687009)
> er retta og verifisert.

## Første oppsett

Dette føreset at pakkane er installerte i den verifiserte scratch-orgen. Sjå
planen før du deployar; deployen endrar metadata i orgen:

```bash
sf-project project configure --target-org crm-arbeidsforhold --post-steps deploy --skip-packages --dry-run
sf-project project configure --target-org crm-arbeidsforhold --post-steps deploy --skip-packages
npm run contact-model -- setup
npm run contact-model -- seed
npm run contact-model -- flags pilot
npm run contact-model -- status
```

«Min profil» ligg i Experience-nettstaden, som òg må publiserast etter deploy. Sjå
[Deploy av nettstaden](#deploy-av-nettstaden).

## Brytarar

| Omfang  | Verknad                                                  |
| ------- | -------------------------------------------------------- |
| `off`   | Alle elleve flagga er slått av.                          |
| `pilot` | Flagga krev custom permission `AAREG_ContactModelPilot`. |
| `all`   | Flagga er på utan dette pilotkravet.                     |

Brytarane er Custom Metadata (`Feature_Flag__mdt`) og er stengde dersom posten manglar. Rekkjefølgja
for utrulling står i [runbooken for utrulling](../utrulling.md). Bruk `phase dark|shadow|pilot|broad|switch`
for dei dokumenterte profilane. `phase pilot` held masterporten og skuggeskrivinga globale, medan brukarfunksjonane
er avgrensa til pilotløyvet. `flags pilot` set derimot alle elleve flagga til pilot og er ikkje same profil.
Eit aktivt flagg gir ikkje i seg sjølv datatilgang eller garanti for at ei rolle eller side er synleg.

`AAREG_ContactModel_Master` er den felles porten for dei ti underflagga, inkludert
`AAREG_ContactModel_ApplicationBasis`. Alle flagg er av i kjeldekoden. Avhengigheita `feature-toggle` blir brukt
gjennom `FeatureToggleBase`; den les Custom Metadata gjennom `CustomMetadataDAO`-avhengigheita. Sjå
[implementasjonsdetaljane](../utrulling.md).

## Migrering og tilbakerulling

Same handlingar finst på admin-sida «Kontaktmodell» i appane Arbeidsforhold Admin, Aa-registeret
Kontaktmodell, Aa-registeret – Søknad og Aa-registeret – Brukerstøtte. Admin-sida krev stadfesting før
APPLY og ROLLBACK.

1. `plan`: Kontroller fordelinga på klassar. Berre klasse A blir kopla automatisk.
2. `apply`: Backup av gamle verdiar blir lagra per rad i `AAREG_Contact_Migration_Item__c`.
3. `verify`: Avvik skal vere 0.
4. Ved feil: ikkje legg til grunn at `rollback` eller like teljingar
   gjenopprettar data. Følg oppgåva ovanfor og avklar trygg handtering før
   eventuell tilbakerulling.

Adminmigreringa er ikkje styrt av masterporten. Ho koplar berre klasse A og påverkar ikkje P360-køen direkte.
P360-migreringa har eiga cutoff og eiga prosesseringsport, men P360-brev blir bygde frå gjeldande
`RelatedContact__c`-data. Koordiner difor rekkjefølgja dersom begge migreringane skal køyrast; sjå
[samspel med P360](../utrulling.md#kontaktmodellmigrering-og-p360) og
[P360-migreringsrettleiinga](../../../integrations/p360/migrering.md).

Rapportane og dashboardet «Aa-registeret Kontaktmodell» viser køyringar, klassar, saker til
manuell vurdering, kontaktpunkt og roller.

## Deploy av nettstaden

Bundlen ligg i `force-app/unpackagable-with-auto-deploy/experiences` og er unnateken frå `**/experiences` i
`.forceignore`. Komponentane må finnast i orgen før bundlen blir deploya. `sf-project` deployar derfor
resten av kjelda først og Experience-bundlen etterpå. For ein eksisterande scratch-org med pakkane
installerte, gjennomgå planen og publiser deretter nettstaden:

```bash
sf-project project configure --target-org crm-arbeidsforhold --post-steps deploy --skip-packages --dry-run
sf-project project configure --target-org crm-arbeidsforhold --post-steps deploy --skip-packages
sf community publish --name "Aa-registeret" --target-org crm-arbeidsforhold
```

Sida blir då tilgjengeleg på `/aaregisteret/s/min-profil`.

## Kjende fallgruver

| Symptom                                            | Årsak og tiltak                                                                                                  |
| -------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| `seed` feilar på `CreatedById` eller `CreatedDate` | Audit-felta må vere slått på. `seed` gjer dette sjølv via Setup. Køyr på nytt.                                   |
| `seed` feilar på portalbrukarar                    | Seed-brukarane bruker High Volume Customer Portal-lisensen. Kontroller at det finst ledige lisensar.             |
| «Set opp primærkonto» blir vist på admin-sida      | `setup` er ikkje køyrd.                                                                                          |
| VERIFY og ROLLBACK er grå                          | Vel ei fullført APPLY-køyring i nedtrekkslista først.                                                            |
| Brytarane er av etter ein deploy                   | Deploy av `force-app` tek med brytarpostane frå repoet, som er av. Køyr `flags pilot` eller `flags all` på nytt. |
| Profilsida seier «ikkje tilgjengeleg»              | `AAREG_ContactModel_Profile` er av, eller brukaren manglar pilotløyvet.                                          |
| Organisasjonslista er tom i scratch                | Altinn er ikkje kopla til. «Meg selv» kan framleis testast.                                                      |

### Windows: STOP etter at brytarane er sette

Eldre utgåver kunne vise `STOP: Unsafe Windows Salesforce CLI argument.` under
statusvisinga etter `phase` eller `flags`. Brytarane kan då allereie vere endra;
STOP rullar ikkje deployen tilbake. Oppdater til utgåva med denne rettinga og køyr
`npm run contact-model -- status` før neste steg.

Skriptet sender no SOQL via mellombelse filer med `sf data query --file`, slik at
`%` og `!=` ikkje blir tolka av Windows-skalet. Filene blir sletta når kommandoen
er ferdig, også ved feil. Windows-sperra og verifikasjonen av scratch-målet er uendra.
