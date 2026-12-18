# Dokumentasjon for Arbeidsforhold og Aa-registeret

Vel inngangen som passar det du skal gjere:

- **Ny utviklar?** Følg [sf-project steg for steg](sf-project-kom-i-gang.md)
  og deretter [utviklarguiden](kom-i-gang.md).
- **Forstå løysinga?** Start med [produkt- og arkitekturhandboka](architecture/aaregisteret-handbok.md).
- **Finne ei integrasjon eller ei brukarflate?** Sjå
  [integrasjonar](integrations/README.md) eller [brukarflater](surfaces/README.md).
- **Teste, drifte eller levere?** Sjå [testing og E2E](development/testing-og-e2e.md)
  og [drift og leveranse](operations/workflows.md).
- **Finne eldre materiale?** Bruk [arkivet](archive/README.md).

## Finn fram etter behov

- **Produkt og arkitektur:** [handboka](architecture/aaregisteret-handbok.md),
  [heile løysinga](architecture/hele-loysinga.md), [domene](domain/README.md),
  [Flow-katalog](architecture/aareg-flow-katalog.md) og
  [arkitekturregisteret](architecture/README.md).
- **Integrasjonar:** [P360](integrations/p360/README.md),
  [P360-datamodell](architecture/p360-data-model-og-arkiveringsjob.md),
  [Altinn](integrations/altinn/README.md) og
  [tilgangskjeda](integrations/altinn/tilgangskjede-og-scenario.md).
- **Brukarflater:** [Admin-appen](surfaces/aareg-admin-app.md) og
  [nettstaden og Nav-dekoratøren](surfaces/aaregisteret-nettstad.md).
- **Utvikling og testing:** [utviklarhandboka](development/README.md),
  [testplan](testing/aaregisteret-scenario-testplan.md),
  [testdatastrategi](testing/aaregisteret-testdata-strategi.md),
  [kommandoar](operations/kommandoar.md) og
  [KI og agentar](development/ki-og-agentar.md).
- **Drift og leveranse:** [workflowar](operations/workflows.md),
  [metadataopprydding](operations/salesforce-metadata-cleanup-runbook.md),
  [CI-orgen](operations/reusable-scratch-org-validation.md) og
  [støtteskript](../scripts/README.md).
- **Val og standardar:** [ADR-register](adr/README.md),
  [utviklingsstandardar](utviklingsstandarder.md) og
  [dokumentasjonsansvar](arbeidsflyt-og-dokumentasjon.md).

Bruk menyen eller søk for å finne fleire sider.

## Diagramregister

[Diagramoversikta](diagramoversikt.md) samlar sjølvstendige diagram og viser
korleis du zoomar og flyttar deg i diagramma.

## Kva er kjelde, forslag og evidens?

- Kode og metadata viser kva som finst i den **undersøkte greina**, ikkje kva
  som er installert eller aktivt i eit org.
- Ein lokal test eller mock beviser berre det den konkrete testen kontrollerer.
  Ekstern arkivering eller sending krev separat mottaksevidens.
- Orgobservasjonar og testloggar gjeld den registrerte datoen, versjonen og
  handlinga. Eldre rapportar ligg i [arkivet](archive/README.md).
- ADR-ar viser arkitekturval og tilhøyrande beslutningsstatus. Planar og
  forslag er ikkje det same som levert eller godkjend funksjonalitet.
- Dokument merkte `speilkopi: ja` er kopierte frå Confluence og skal ikkje
  endrast her utan at kjelda blir oppdatert. Jira-/Confluence-spegel er
  kontekst; Issues viser arbeidsoppgåver og opne avklaringar.

Oppbevar aldri secrets, credentials eller persondata i dokumentasjonen.
[Repo-README](../README.md) er inngang til oppsett og bidrag.

## Bygg nettsida lokalt

Følg [rettleiinga for å byggje og teste dokumentasjonen](development/dokumentasjon.md).
