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

Nettstaden «Aa-registret» skal bruke den nye Nav-dekoratøren (felles header og footer). Den gamle oppskrifta
(greina `decorator`) bad om å byte komponentar manuelt i Experience Builder i kvar org og å fjerne `**/experiences`
frå `.forceignore` mellombels ved retrieve. Det gjorde at SIT2, PROD og scratch-orgar kunne bli ulike, og at
endringar ikkje vart sporbare i Git.

Dekoratøren krev òg at sida køyrer utan Lightning Locker og med relaxed CSP. Han må hentast frå dev-dekoratøren i
testmiljø og frå `www.nav.no` i PROD. CSP-lista krev `https://*.nav.no`.

Experience-bundlar kan ikkje liggje i ei unlocked package. Repoet har allereie mappa
`force-app/unpackagable-with-auto-deploy`, som dei delte deploy-workflowane deployar som kjeldekode etter
pakkeinstallasjon.

## Beslutning

1. Bundlen `Aa_registret1` ligg i `force-app/unpackagable-with-auto-deploy/experiences` og er unnateken frå
   `**/experiences` i `.forceignore`. Han blir deploya til SIT2, PROD og utviklingsorgar saman med pakka.
2. I Git står dekoratøren alltid med `env: "Dev"`, og CSP-lista har dev- og testpostane aktive.
3. `replacements` i `sfdx-project.json` byter til `"Prod"` og slår av dev- og testpostane når `SFDX_ENV` i
   workflowen set `DEPLOY_DESTINATION=PROD`.
4. `https://*.nav.no` står aktiv i alle miljø fordi dekoratøren krev han, sjølv om han òg dekkjer `*.dev.nav.no`.
5. Lightning Locker er av og relaxed CSP er på for nettstaden.
6. Endringar gjorde i Experience Builder må hentast inn i Git. Git er fasit.

## Alternativer vurdert

- **Manuelt byte i Builder per org:** Krev ingen pipeline-endring, men gir ulike orgar og ingen sporbarheit.
  Forkasta.
- **Eigne bundlar for Dev og Prod:** Unngår replacements, men gir to kopiar som glir frå kvarandre. Forkasta.
- **Smalare CSP-post enn `*.nav.no`:** Ville stengt ute dev-domene i PROD, men stoppar dekoratøren. Forkasta
  inntil dekoratøren kan klare seg med smalare domene.

## Konsekvenser

- Alle miljø får same nettstad frå same kjelde, og endringar blir sporbare og kan reviewast.
- Kvar ny vising med dekoratør må leggjast inn i `replacements`. Elles viser PROD dev-dekoratøren. `scripts/tests/experience-bundle.test.cjs` fangar dette, og at `c:mainContent` manglar.
- Ein deploy overskriv endringar som berre er gjorde i Experience Builder.
- Lightning Locker av og `*.nav.no` i CSP er godtekne risikoar. Dei må vurderast på nytt om dekoratøren endrar krava
  sine.
- NetworkId i `IdPortenSidController.cls` og Site Visualforce-sidene ligg utanfor bundlen og må framleis setjast
  opp per org.

## Oppfølging

- Verifisere dekoratøren i SIT2 med TestID etter merge: [issue #1321](https://github.com/navikt/crm-arbeidsforhold/issues/1321).
