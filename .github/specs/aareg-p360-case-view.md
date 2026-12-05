---
slug: aareg-p360-case-view
status: proposed
---

# P360 case view on Access Request

Plan: [docs/surfaces/arbeidsforhold-admin-kommandosenter.md](../../docs/surfaces/arbeidsforhold-admin-kommandosenter.md). Contracts: [docs/integrations/p360/sif-api-kontrakter.md](../../docs/integrations/p360/sif-api-kontrakter.md).

## Outcome

On an Access Request, an internal user sees the P360 case, every document under it and every file under each document, live from P360. Users with permission can view or download a file.

## Contract

### Data source

- **Live on demand:** `CaseService/GetCases` (by `P360_Case_Number__c`, falling back to external ID = Access Request `Name`) and `DocumentService/GetDocuments` (by case number, with file metadata included).
- The call is made when the P360 tab is opened or "Oppdater" is pressed. Lists and timelines never call P360.
- **Fallback:** when P360 does not answer, times out or the transport is off, show the stored data (case number and ID, document numbers on Application, Decision and Agreement, and `P360_Archive_Job__c` status) and the reason, for example «P360 svarte ikkje. Viser lagra data frå 03.12.2026 14:02».
- Calls go through the existing P360 client, adapter and transport (`P360_RpcClient`) and their Named Credential. No new endpoint, credential or header is introduced.

### Display

- **Case:** number, title, status, responsible person, external reference, created and last changed, link to P360 when a URL pattern is configured in `P360_Integration_Setting__c`.
- **Documents:** number, title, category, date, direction, status, sender and recipient, and whether Salesforce created it (matched by document number).
- **Files:** title, format, size, version and relation type.
- Documents that P360 has but Salesforce does not know are marked «Oppretta utanfor Salesforce».

### File download

- Requires custom permission `AAREG_P360_File_Download`.
- The file is fetched on click, streamed to the browser and never stored in Salesforce (no `ContentVersion`).
- Each download writes an audit record (`AAREG_Admin_Action__c`: actor, case number, document number, file title, timestamp). No file content is logged.
- If the SIF API cannot return file content in the configured profile, the button is hidden, and the reason is documented in the spike result.

### Security

- `with sharing`; the service checks `AAREG_P360_Case_View` and read access to the Access Request before calling.
- The response is mapped to view DTOs; raw JSON is never sent to the browser.
- Errors are logged with correlation ID and status code only.
- The service enforces a timeout and makes at most two P360 calls per load.

## Acceptance criteria

- Given an Access Request with a P360 case and three documents with files, when the user opens the P360 tab, then the case, documents and files are shown.
- Given a P360 timeout, then stored data and the reason are shown, with no unhandled error.
- Given a user without `AAREG_P360_File_Download`, then no download button is shown and the Apex method rejects a direct call.
- Given a download, then an audit record exists and no `ContentVersion` was created.
- Apex tests use `HttpCalloutMock` for success, empty case, timeout and HTTP 500. LWC Jest tests cover loading, data, fallback and access-denied states.
- One verified run in the P360 test environment from the scratch org, with case and document numbers recorded in the test log.

## Out of scope

- Editing P360 data from Salesforce.
- Showing cases that are not linked to an Access Request.
