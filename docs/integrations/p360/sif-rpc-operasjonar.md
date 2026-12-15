---
tittel: P360 SIF RPC-operasjonar og kontraktsstatus
kilde: Jira-speil og repo-lokal P360-arkitektur
hentet: 2026-09-12
speilkopi: delvis
status: open contract
---

# P360 SIF RPC-operasjonar og kontraktsstatus

Dette dokumentet samler P360-operasjoner som er nevnt i Jira-materialet, og skiller mellom det som er relevant for første arkiveringsflyt og det som er fremtidig arbeid.

Fleire operasjonsnamn og felt er henta frå den tilgjengelege SIF-PDF-en og
representerte i interne DTO-ar. Inventaret inneheld òg ikkje stadfesta
operasjonar frå Jira. Repoet har adapter- og HTTP-klientkode for fleire
operasjonar, men dette stadfestar ikkje ein ekstern produksjonskontrakt eller
at eit org er konfigurert. Miljø, auth, RPC-envelope, mapping, feilkodar og
timeout-/rate-limit-forventningar må stadfestast av P360-teamet.

## Operasjonsinventar

| Tjeneste          | Operasjon                | Kilde               | Fase         | Repo-status                                                                       |
| ----------------- | ------------------------ | ------------------- | ------------ | --------------------------------------------------------------------------------- |
| `CaseService`     | `CreateCase`             | CRMAAREG-200 / C2   | MVP-kandidat | Adapter og RPC-klient er implementerte; ekstern kontrakt er ikkje verifisert her. |
| `CaseService`     | `UpdateCase`, `GetCases` | CRMAAREG-208 / X3   | Recovery     | Adapter for oppdatering og saksvising med oppslag finst i kjelda.                 |
| `DocumentService` | `CreateDocument`         | CRMAAREG-221 / J2   | MVP-kandidat | Adapter og RPC-klient er implementerte; ekstern kontrakt er ikkje verifisert her. |
| `DocumentService` | `GetDocuments`           | CRMAAREG-229 / J3   | Recovery     | Saksvisinga inneheld kode for dokumentoppslag.                                    |
| `FileService`     | `Upload`                 | CRMAAREG-242 / FLS2 | MVP-kandidat | Filparameter finst; separat `Upload`-flyt er ikkje stadfesta her.                 |
| `SupportService`  | `GetCodeTableRows`       | CRMAAREG-175 / K5   | Senere fase  | Kodeverkstyper og responsformat må avklares.                                      |
| Ikke bekreftet    | `GetEntitiesExternalIds` | CRMAAREG-266 / X3   | Senere fase  | Tjeneste, request, response og recovery-strategi mangler.                         |
| Ikke bekreftet    | `UploadStream`           | CRMAAREG-250 / FLS3 | Senere fase  | Storfilstrategi og transportkontrakt mangler.                                     |

## MVP-grense

Første implementasjonsløp bør begrenses til den operasjonen som trengs for journalpost-/dokumentmetadataflyten:

- `DocumentService/CreateDocument`
- mapping fra Salesforce journalpostkontekst til P360-dokumentmetadata
- kobling til eksisterende eller opprettet P360-sak via avklart ekstern ID-strategi
- validering før callout
- lagring av P360-referanse og arkivstatus etter vellykket respons

Små filer blir serialiserte inline i implementasjonen. Reell
filoverføring, kodeverksoppslag og external-ID recovery må avklarast og
verifiserast før dei blir ein godkjend ekstern transportkontrakt.

## Produksjonskontrakt som mangler

Følgjande må stadfestast før DTO-ane kan brukast som wire-kontrakt i produksjon:

- eksakt SIF RPC-endepunkt og tjenestenavn
- requeststruktur og feltnavn
- responsstruktur og feltnavn
- obligatoriske og valgfrie felter
- format og betydning for `recno`
- tillatt bruk og eventuell kilde for `ADContextUser` i målmiljøet
- feilkoder og klassifisering
- timeout og rate limits
- P360 si duplicate-, recovery- og retry-semantikk; interne Salesforce-nøklar er implementerte
- korrelasjons-ID og eventuelle påkrevde transportheaders
- hvordan P360-identifikatorer og document number returneres

Ingen AuthKey-, ClientID-, token- eller miljøverdier skal lagres i dette dokumentet.

## Begreper som krever P360-avklaring

### `recno`

`recno` er nevnt som et felt i Salesforce Custom Metadata-modellen for P360-kodeverk. Det er ikke dokumentert i de tilgjengelige P360-speilkopiene hva feltet identifiserer, hvem som tildeler verdien, eller om det skal sendes i SIF RPC-requester.

Feltet skal derfor ikke brukes i DTO-er eller mapping før P360-teamet har bekreftet format, eierskap og livsløp.

**Status i repoet:** Rådet over er ei eldre tilråding. Fleire DTO-ar har no
`recno`-felt, mellom anna
[`P360_CreateDocumentResponseDto`](../../../force-app/integration/p360/classes/contract/dto/P360_CreateDocumentResponseDto.cls),
og saksvisinga brukar `recno` ved filoppslag. Dette stadfestar ikkje den
eksterne kontrakten eller kva verdiar som kan brukast i eit miljø.

### `ADContextUser`

SIF-PDF-en, avsnitt 2.8, beskriver `ADContextUser` som en valgfri brukeridentitet som kan brukes til impersonering med særskilt rettighet. PDF-en fraråder bruk med RPC og anbefaler en dedikert integrasjonsbruker. Uten feltet brukes konteksten som er konfigurert for tjenesten.

Dette er en sikkerhets- og sporbarhetsavklaring i rød sone. Repoet skal ikke innføre eller kopiere en `ADContextUser`-verdi før P360-teamet har bekreftet tillatt bruk og autentiseringsoppsettet i målmiljøet.

## Repo-konsekvens

Inntil miljøkontrakten er bekrefta skal repoet bruke transportklassane som tydelege, men ikkje ferdige grenser. DTO-ane dokumenterer PDF-avleidd struktur, men skal ikkje behandlast som miljøverifisert wire-kontrakt.

Vidare transportarbeid skal starte med å verifisere `CreateCase`, `CreateDocument` og `Upload` mot ei versjonert kontraktpakke og testmiljø. Implementasjonen skal ikkje gjette auth, envelope, mapping eller feilkodar.

## Relaterte repo-dokumenter

- [Public 360 (SF)](README.md)
- [Overordnet rammeverk](overordnet-rammeverk.md)
- [P360 SIF RPC-forståelse](sif-rpc-forstaelse.md)
- [CRMAAREG-215 journalpost](../../context/p360/jira/crmaareg-215-journalpost.md)
- [CRMAAREG-236 filhåndtering](../../context/p360/jira/crmaareg-236-filhandtering.md)

<span id="åpen-issue"></span>

## Oppgåvestatus og vidare avklaringar

[Kartleggingsoppgåva](https://github.com/navikt/crm-arbeidsforhold/issues/995)
er avslutta. Det stadfestar ikkje kontrakten for eit målmiljø; dei eksterne
avklaringane ovanfor står framleis att.
