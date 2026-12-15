---
tittel: P360 SIF RPC kontraktsoppslag
status: PDF-derived DTO contract implemented; environment contract open
kilde: Repo-local architecture, Jira/Confluence mirrors and supplied SIF API PDF
hentet: 2026-09-12
---

# P360 SIF RPC kontraktsoppslag

> **Kontraktgrunnlag, ikkje driftsevidens:** Dokumentet omtalar planlagd
> kommunikasjon og interne kontraktar. Det beviser ikkje at Salesforce har
> kommunisert med P360. Sjå [P360-guiden](README.md) for aktuell greinsstatus
> og opne miljøavklaringar.

Dette dokumentet er et samlet oppslag for hva repoet faktisk vet om P360/SIF RPC, og hva som fortsatt må bekreftes av P360-teamet. Operasjons- og feltkontraktene er nå hentet fra `docs/integrations/p360/source/sif-api.pdf`; miljø-, auth-, mapping- og retrydetaljer er fortsatt separate avklaringer.

## Bekreftet i repoet

- Arkitekturen legg opp til direkte kommunikasjon med Public 360 utan integrasjonsplattform eller mellomvare; faktisk kommunikasjon må verifiserast i miljøet.
- SIF RPC er transportlaget. Forretningslogikk skal ligge i Salesforce-use case og integrasjonslag.
- MVP-kandidaten i Jira-/repo-materialet er `DocumentService/CreateDocument` for journalpost-/dokumentmetadata.
- Salesforce skal bruke constructor injection mot `P360_IArchiveAdapter` og `P360_IRpcClient`.
- RPC-klienten byggjer HTTP-kall med endpoint, headers og timeout og
  klassifiserer transportfeil. Kallaren leverer serialisert request-body og
  tolkar responsen; klienten kan fjerne `parameter`-konvolutten.
- Adapteren skal skjule transportdetaljer for orchestrator og domene.
- Det interne oppsettet er planlagt med maskin-til-maskin OAuth 2.0 via
  Microsoft Entra ID, basert på eit søsteroppsett. Det stadfestar ikkje
  autentiseringskrava eller oppsettet i dette målmiljøet.
- `AuthKey` og `ClientID` er omtalte som ekstra identifikasjon i
  søsteroppsettet; bruk og plassering for denne integrasjonen må stadfestast.
- P360-teamet eier arkivstruktur, sakstyper, klassifikasjon, journalposttyper, obligatoriske metadata og P360-valideringsregler.
- Korrelasjons-ID skal følge flyten og brukes for sporbarhet og trygg retry.
- Dokumentinnhold og sensitive data skal ikke logges.
- Case, Document og File service-kontrakter er dokumentert i [sif-api-kontrakter.md](sif-api-kontrakter.md).
- PDF-avleidde DTO-ar for Case-, Document- og File-kontraktar er implementerte og har round-trip-testar.
- Interne idempotensnøklar er implementerte for søknadsdokument, vedlegg, vedtaksdokument og avtaledokument.
- Dei fire opphavlege dokumenthendingane har idempotent oppretting av
  `P360_Archive_Job__c`: `ApplicationDocument`, `ApplicationAttachment`,
  `DecisionDocument` og `AgreementDocument`. Seinare jobbtypar er omtala i
  [datamodellen](../../architecture/p360-data-model-og-arkiveringsjob.md#p360_archive_job__c).

## Operasjoner som er nevnt

| Tjeneste          | Operasjon                              | Fase         | Status                                                                      |
| ----------------- | -------------------------------------- | ------------ | --------------------------------------------------------------------------- |
| `CaseService`     | `CreateCase`, `UpdateCase`, `GetCases` | MVP/recovery | Adapter og oppslag finst i kjelda; ekstern kontrakt må verifiserast         |
| `DocumentService` | `CreateDocument`, `GetDocuments`       | MVP/recovery | Adapter og dokumentoppslag finst i kjelda; ekstern kontrakt må verifiserast |
| `FileService`     | `Upload`                               | MVP-kandidat | Filparameter finst; separat `Upload`-flyt er ikkje stadfesta her            |
| `SupportService`  | `GetCodeTableRows`                     | Senere fase  | Ikke implementer før kodeverk- og responskontrakt er bekreftet              |
| Ikke bekreftet    | `GetEntitiesExternalIds`               | Senere fase  | Tjeneste, request, response og recovery-strategi mangler                    |
| Ikke bekreftet    | `UploadStream`                         | Senere fase  | Storfilstrategi og transportkontrakt mangler                                |

<span id="dette-trenger-vi-bekreftet-før-implementasjon"></span>

## Dette trenger vi bekreftet for ekstern bruk

### Operasjon og endpoint

- Er `DocumentService/CreateDocument` faktisk første MVP-kall?
- Hva er det eksakte tjenestenavnet og operasjonsnavnet i SIF?
- Hvilket endpoint brukes i test og produksjon? URL-ene skal lagres som miljøkonfigurasjon, ikke i kode.
- Hvilken HTTP-metode, content type, RPC-envelope og protokollversjon gjelder?

### Request

- Komplett request-eksempel uten hemmeligheter.
- Eksakte feltnavn, nesting og datatyper.
- Obligatoriske og valgfrie felter.
- Tillatte enumverdier, dato-/tidssoner, null-regler og maksimal lengde.
- Hvordan journalpost, dokument, sak og eventuelle vedlegg representeres.
- Om `recno` skal brukes, hva det betyr, og hvem som eier verdien.

### Response

- Komplett suksessrespons uten sensitive data.
- Feltnavn og format for P360 case ID, document ID, document number og status.
- Hvordan delvis suksess eller warnings representeres.
- Hvordan correlation ID returneres eller videreføres.

### Feil og retry

- HTTP-/RPC-feilkoder og P360-felkoder.
- Skillet mellom validerings-, kontrakt-, auth-, timeout-, transport- og funksjonelle feil.
- Hvilke feil som kan retries.
- Timeout, rate limit, backoff og eventuell Retry-After-semantikk.
- P360-duplikatrespons og trygg ekstern gjenopptaking. Salesforce-nøkkel og unik jobb er implementert internt.

### Auth og headers

- Entra ID audience og scope.
- Eksakte header-/feltnavn for `AuthKey` og `ClientID`.
- Om `AuthKey` og `ClientID` sendes som headers, envelope-felter eller begge deler.
- Hvilken Named Credential/External Credential-modell som skal brukes. **Modellvalg gjort internt** (2026-09), basert på et eksisterende søsteroppsett (`NKS P360 Integration`) som allerede bruker OAuth 2.0 Client Credentials mot Entra ID via External Credential med `authkey`/`clientid` som custom headers på Named Credential. Selve endepunkt-URL, scope-verdi og secrets for denne integrasjonen er ikke bekreftet. Se `P360_Integration_Setting__c` (Custom Setting) og `P360_RPC_Callout_Access` (Permission Set) i `docs/integrations/p360/teknisk-oversikt.md`.
- Hvilke headers som er påkrevd for correlation ID og teknisk sporbarhet.

## Ikke bekreftet og skal ikke gjettes

- Faktiske miljø-URL-er.
- Customer-specific RPC URL and endpoint configuration.
- Exact RPC auth header name and how it maps to Salesforce credential configuration.
- OAuth scope, audience eller konkrete credential-verdier.
- JSON/XML-feltnavn og envelope-format.
- P360-spesifikke feilkoder.
- `ADContextUser` sin tillatte bruk i målmiljøet; PDF-en skildrar valfri
  impersonering og frårår bruk med RPC, sjå [operasjonsoppslaget](sif-rpc-operasjonar.md#adcontextuser).
- `recno` sitt format og livsløp.
- Endelig mapping mellom Salesforce Application, P360-sak, journalpost og dokument.

## Forespurt kontraktpakke

For å verifisere og eventuelt aktivere den eksisterande `CreateDocument`-implementasjonen trenger teamet en versjonert, ikke-hemmelig kontraktpakke med:

1. operasjons- og endpointbeskrivelse for testmiljø
2. request- og response-eksempler
3. feltkatalog med obligatoriske felter og datatyper
4. auth- og headerbeskrivelse uten hemmeligheter
5. feilkatalog med retryklassifisering
6. idempotens- og correlation-ID-regler
7. mappingansvar for sak, journalpost, dokument og vedlegg
8. testscenarioer eller en tilgjengelig P360 teststub

## Kilder i repoet

- [P360 SIF RPC-operasjoner og kontraktsstatus](sif-rpc-operasjonar.md)
- [P360 SIF RPC-forståelse](sif-rpc-forstaelse.md)
- [Overordnet rammeverk](overordnet-rammeverk.md)
- [Lagdeling og navnestandard](lagdelt-struktur-og-namnestandard.md)
- [CRMAAREG-215 journalpost](../../context/p360/jira/crmaareg-215-journalpost.md)
- [CRMAAREG-180 sikkerhet](../../context/p360/jira/crmaareg-180-sikkerheit.md)
- [CRMAAREG-267 feil, idempotens og retry](../../context/p360/jira/crmaareg-267-feilhandtering.md)
- [GitHub issue #995](https://github.com/navikt/crm-arbeidsforhold/issues/995)

## Arbeidsregel

Inntil kontraktpakken er bekrefta, må eksisterande RPC-envelope, mapping,
auth-header og P360-feilkodar ikkje reknast som miljøverifiserte. Vidare
arbeid skal skilje intern kode og mocktestar frå ekstern kontraktsverifikasjon.
