# P360 Apex-klasser

Denne mappa inneheld Apex-kode for P360-integrasjonen.

Apex-koden er delt etter teknisk ansvar for å halde flyt, domene, mapping, transport og kontraktar skilde.

## Struktur

```text
classes/
  orchestration/
  domain/
  adapter/
  client/
  mapper/
  document/
  contract/
    dto/
  exception/
  codetable/
  job/
  view/
```

## Plasseringsregel

Nye Apex-klasser skal plasserast etter ansvar, ikkje etter kven som opprettar dei.

## Lag

### orchestration

Styrer use case-flyten.

### domain

Inneheld grunnlag for intern arkivkontekst. Dei noverande domenetenestene
kontrollerer at søknaden eller avtalen finst og returnerer ID-en; dei hentar
ikkje resten av datagrunnlaget.

### adapter

Eksponerer forretningsnære P360-operasjonar.

### client

Handterer låg-nivå transport mot P360 RPC.

### mapper

Transformerer mellom intern modell og P360-kontrakt.

### document

Byggjer HTML-arkivdokument (bokmål) for søknad, endringssøknad, vedtak og avtale
via `P360_HtmlDocument`. Konvertering til PDF/A i P360 er ikkje stadfesta og
må verifiserast i målmiljøet; sjå
[PDF og arkivformat](../../../../docs/integrations/p360/pdf-og-arkivformat.md).
Salesforce lagar òg PDF-ar i andre dokumentflytar.

### contract

Inneheld tekniske kontraktsobjekt.

### exception

Inneheld P360-spesifikke feilklassar.

### codetable

Slår opp P360-kodeverk (`P360_Code_Table_Value__mdt`) via `P360_ICodeTableService`.

### job

Opprettar, planlegg og handsamar arkivjobbar.

### view

Hentar P360-saksinformasjon til vising.

## Reglar

- Entry point og orchestration skal ikkje gjere HTTP-kall direkte.
- Domain service skal ikkje kjenne P360 DTO-ar.
- Mapperar skal ikkje gjere SOQL, DML eller callouts.
- Adapter skal skjule transportdetaljar.
- Client skal ikkje kjenne Aa-registeret-domene eller use case-logikk.
- DTO-ar skal vere enkle dataobjekt.
