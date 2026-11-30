---
adr: 0009
tittel: Experience-bundlen i Git med automatisk deploy og miljøbyte
status: Foreslått
dato: 2026-11-30
---

# ADR-0009: Experience-bundlen i Git med automatisk deploy og miljøbyte

**Status:** Foreslått
**Dato:** 2026-11-30
**Issue og PR:** [PR #1319](https://github.com/navikt/crm-arbeidsforhold/pull/1319) og
[issue #1320](https://github.com/navikt/crm-arbeidsforhold/issues/1320)
**Skildring av oppsettet:** [Aa-registeret-nettstaden og Nav-dekoratøren](../surfaces/aaregisteret-nettstad.md)

## Kontekst

Nettstaden «Aa-registeret» skal bruke den nye Nav-dekoratøren (felles header og footer). Den gamle oppskrifta
(greina `decorator`) bad om å byte komponentar manuelt i Experience Builder i kvar org og å fjerne `**/experiences`
frå `.forceignore` mellombels ved retrieve. Det gjorde at SIT2, PROD og scratch-orgar kunne bli ulike, og at
endringar ikkje vart sporbare i Git.

Dekoratøren krev òg at sida køyrer utan Lightning Locker og med relaxed CSP. Han må hentast frå dev-dekoratøren i
testmiljø og frå `www.nav.no` i PROD. Dekoratøren publiserer CSP-krav med `*.nav.no`, men PROD har i dag berre
`https://www.nav.no` og `https://www.nav.no/dekoratoren` frå nav.no.

PROD har allereie den nye dekoratøren, sett opp manuelt. Nettstaden heiter `Aa_registeret1` (Network
`Aa-registeret`, CustomSite `Aa_registeret`) i PROD, men `Aa_registret1` i SIT2 og i repoet før denne ADR-en.

Experience-bundlar kan ikkje liggje i ei unlocked package. Repoet har allereie mappa
`force-app/unpackagable-with-auto-deploy`, som dei delte deploy-workflowane deployar som kjeldekode etter
pakkeinstallasjon.

## Beslutning

1. Bundlen `Aa_registeret1` ligg i `force-app/unpackagable-with-auto-deploy/experiences` og er unnateken frå
   `**/experiences` i `.forceignore`. Han blir deploya til SIT2, PROD og utviklingsorgar saman med pakka.
2. Repoet brukar PROD-namna på bundlen, Network, CustomSite og siteDotCom. Andre orgar må ha same namn før deploy.
   Sider som alt finst i PROD, brukar ID-ane frå PROD.
3. I Git står dekoratøren alltid med `env: "Dev"`, og CSP-lista har dev- og testpostane aktive.
4. `replacements` i `sfdx-project.json` byter til `"Prod"` og slår av dev- og testpostane når `SFDX_ENV` i
   workflowen set `DEPLOY_DESTINATION=PROD`.
5. `https://*.nav.no` står aktiv i alle miljø for å dekkje alle vertane dekoratøren kan bruke, sjølv om han òg
   dekkjer `*.dev.nav.no`.
6. Lightning Locker er av og relaxed CSP er på for nettstaden.
7. Endringar gjorde i Experience Builder må hentast inn i Git. Git er fasit.

## Alternativer vurdert

- **Manuelt byte i Builder per org:** Krev ingen pipeline-endring, men gir ulike orgar og ingen sporbarheit.
  Forkasta.
- **Eigne bundlar for Dev og Prod:** Unngår replacements, men gir to kopiar som glir frå kvarandre. Forkasta.
- **Smalare CSP-postar enn `*.nav.no`, som i PROD i dag:** Ville stengt ute dev-domene i PROD, men lista må
  haldast oppdatert kvar gong dekoratøren tek i bruk ein ny vert. Forkasta for no.
- **Behalde `Aa_registret1` og døype om i workflowen før PROD:** Lèt SIT2 vere som før, men gir ulik kjelde for
  PROD og ei ekstra omforming som er vanskeleg å teste. Forkasta.

## Konsekvenser

- Alle miljø får same nettstad frå same kjelde, og endringar blir sporbare og kan reviewast.
- Kvar ny vising med dekoratør må leggjast inn i `replacements`. Elles viser PROD dev-dekoratøren. `scripts/tests/experience-bundle.test.cjs` fangar dette, og at `c:mainContent` manglar.
- Ein deploy overskriv endringar som berre er gjorde i Experience Builder.
- Lightning Locker av og `*.nav.no` i CSP er godtekne risikoar. Dei må vurderast på nytt om dekoratøren endrar krava
  sine.
- NetworkId i `IdPortenSidController.cls` og Site Visualforce-sidene ligg utanfor bundlen og må framleis setjast
  opp per org.
- SIT2 må få PROD-namna før merge, etter
  [runbooken](../surfaces/aaregisteret-nettstad.md#runbook-få-prod-namna-i-sit2):
  [issue #1322](https://github.com/navikt/crm-arbeidsforhold/issues/1322). Eksisterande scratch-orgar må
  lagast på nytt.
- Ein ny org kan ikkje få Network og ExperienceBundle i same deploy. Scratch-skripta deployar derfor
  `experiences`-mapper i eit eige steg til slutt.

## Oppfølging

- Verifisere dekoratøren i SIT2 med TestID etter merge: [issue #1321](https://github.com/navikt/crm-arbeidsforhold/issues/1321).
- Gi nettstaden i SIT2 PROD-namna: [issue #1322](https://github.com/navikt/crm-arbeidsforhold/issues/1322).
