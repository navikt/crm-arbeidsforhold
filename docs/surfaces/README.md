---
tittel: Brukerflater (SF)
kilde: Repoet — crm-arbeidsforhold
oppdatert: 2026-11-28
speilkopi: nei
---

# Brukerflater (SF)

Denne siden samler dokumentasjon for brukerflater i Aa-registeret Salesforce-løsningen.

Brukerflater er det mennesker møter direkte, enten de er NAV-ansatte eller eksterne kunder/konsumenter.

Vi skiller mellom interne og eksterne brukerflater.

## Finn brukarflata

- [Aa-registeret-nettstaden](aaregisteret-nettstad.md): ekstern nettstad og Nav-dekoratør.
- [Admin-appen](aareg-admin-app.md): historisk plan og seinare kode for den interne flata.
- [Admin-kommandosenteret](arbeidsforhold-admin-kommandosenter.md): oppgåver og status.

## Interne flater

Interne flater er brukerflater for NAV-ansatte, for eksempel saksbehandlere og støttepersonell.

Eksempel:

- saksbehandlerflater
- arkiveringshandlinger
- statuspanel
- interne oversikter
- interne flows og Lightning-sider

## Eksterne flater

Eksterne flater er brukerflater for kunder, konsumenter eller andre utenfor NAVs interne saksbehandlerflate.

Eksempel:

- søknadsflater

## Hva hører hjemme her?

- LWC-komponenter
- Lightning pages
- Screen flows
- Brukerflyt
- Synlig status og feilmeldinger
- Rollebasert tilgang knyttet til brukerflate

## Hva hører ikke hjemme her?

- Integrasjonsklienter
- DTO-er
- Ekstern API-kontrakt
- Domeneregler som bør ligge under [Domene](../domain/README.md)

## Sider i repoet

- [Aa-register Admin: plan og implementasjon](aareg-admin-app.md)
- [Aa-registeret-nettstaden og Nav-dekoratøren](aaregisteret-nettstad.md)
- [Gjennomgang av CRMAAREG-323 mot crm-arbeidsforhold](../context/ekstern-brukerflate/crmaareg-323-gjennomgang.md)
- [Prompt: harmoniser Jira-saker under CRMAAREG-323](../context/ekstern-brukerflate/prompt-harmoniser-jira.md)

## Eierskap til denne siden

Siden er repo-eid fra 2026-11-28, ikke en speilkopi fra Confluence.
Den ble opprinnelig hentet fra Confluence-siden «Brukerflater (SF)» 2026-09-08.
Confluence må lenke hit og beskrive kildeansvaret. Inntil oppfølgingen i
[#1289](https://github.com/navikt/crm-arbeidsforhold/issues/1289) er utført,
kan Confluence ha en eldre beskrivelse.

## Merknader fra speilingen 2026-09-08

- Kilden har «LWC-komponenterLightning pages» som ett punkt. Dette er tolket som to punkter, «LWC-komponenter» og «Lightning pages», og delt opp her. Verifiser mot Confluence.
