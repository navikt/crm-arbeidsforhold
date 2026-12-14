---
slug: aareg-access-request-overview
status: proposed
---

# Access Request: full lifecycle overview and record page

Plan: [docs/surfaces/arbeidsforhold-admin-kommandosenter.md](../../docs/surfaces/arbeidsforhold-admin-kommandosenter.md).

## Outcome

`Access_Request__c` is the single place to see everything that has happened from the moment a user creates an application draft until the agreement is terminated. It is a tab in the application app «Aa-registeret – Søknad», and its record page clearly shows data from the application, decision and agreement.

## AK8 Full lifecycle timeline

The existing application journey (`AAREG_AdminJourneyController`) is extended to the Access Request level. One timeline covers every application under the access request.

### Events

| Phase | Events | Source |
| --- | --- | --- |
| Draft | Draft created, draft saved, attachments added, removed or selected, organisation switched | `Application__c` CreatedDate, lifecycle event log (see below) |
| Submission | Submitted, resubmitted after a request for more information, confirmation sent | `ApplicationSubmittedDate__c`, status history, email/SMS records |
| Case handling | Case handler assigned or changed, status changes, deadline set, tasks, threads, requests for more information | Lifecycle event log, `Task`, `Thread__c`; field history as a supplement |
| Decision | Decision created, approved or rejected, released to P360 | `Application_Decision__c` history |
| Agreement | Agreement created, activated, distribution access granted, revision started, revision ended with result, terminated | Lifecycle event log, revision tasks, `Application_Log__c`; `Agreement__c` history as a supplement |
| Archive | P360 case created, each document archived, responsible person updated, migration job | `P360_Archive_Job__c` |
| Integration | Altinn, distribution access, KRR, email and SMS outcomes | `Application_Log__c` without payload |

### Lifecycle event log

`ContentDocumentLink` and the file-selection state show only the current state. They do not keep deleted links or earlier selections. Field history does not record a draft save that changes no tracked field. These sources cannot rebuild the draft events.

Standard field history is not durable either. Without Field Audit Trail, Salesforce keeps it for 18 months, or 24 months through the API. An agreement lives for several years, so older status and case handler changes would disappear.

The lifecycle event log is therefore the durable source for the timeline:

- The write paths for draft save, attachment removal, attachment selection and organisation switch each write a durable, append-only, timestamped event record in the same transaction as the change.
- The write paths that change the status or case handler of `Application__c`, `Access_Request__c` or `Agreement__c`, or that start or end an agreement revision, write the same kind of event record in the same transaction.
- The event record stores the parent record, event type, timestamp and acting user. Status events also store the old and new status value. It stores no payload, file content, file name, free text or personal data.
- Event records are kept for the full lifecycle of the access request and are never deleted by field history retention.
- Events from before the log existed are shown from field history while it is still retained. Older events are shown as "not recorded". They are never reconstructed from the current state.

### Field history

Add history tracking where it is missing:

- `Agreement__c`: `Status__c`, `isRevision__c`, `lastRevisionDate__c`, `AA_ConfirmedAgreementCancellation__c`.
- `Access_Request__c`: the P360 case fields.

Keep each object below the 20-field limit. Track no free-text or personal fields.

Field history is a supplement only. It covers events from before the lifecycle event log existed, within the Salesforce retention period. The timeline never depends on it for events that the lifecycle event log records.

### Contract

- `with sharing`, user mode, bounded queries. Each page load reads at most 100 events per source and uses a fixed number of queries regardless of volume.
- The timeline is paginated per source. When a source has more history, the timeline shows a visible marker and a control that loads the next page. It never silently drops older events.
- Records the user cannot read are counted as "hidden due to access", never shown.
- Expected steps that are missing are shown as "not recorded".
- File events use the time the file was linked to the record (`ContentDocumentLink.SystemModstamp`), not `ContentDocument.CreatedDate`. A link is not edited after it is created; new file versions and title changes do not change this time (verified in scratch, see https://github.com/navikt/crm-arbeidsforhold/issues/1390).
- SMS are included when they are linked to a dialogue on a related record (`SMS__c.Thread__c` → `Thread__c.CRM_Related_Object__c`). Only creation time, status and type are read; message text and recipient are never read. SMS linked only to an inquiry have no relation to the access request and are not shown.
- Payloads and message bodies are never shown.
- Filter by phase and by source; export is not offered.

## AK10 Record page and tab

- Add `Access_Request__c` as a tab in `AAREG_application`. A change to the app's navigation order needs product-owner approval; place it after `Application__c` unless decided otherwise.
- Rebuild `Access_Request_Record_Page` with:
  - **Header:** organisation, org.nr., current status across application, decision and agreement, case handler, P360 case number.
  - **Summary cards:** latest application (status, submitted, deadline, legal basis), latest decision (result, date, released to P360), agreement (status, access types, revision state, terminated date).
  - **Tabs:** «Oversikt» (summary), «Historikk» (AK8 timeline), «P360» ([aareg-p360-case-view](aareg-p360-case-view.md)), «Relatert» (existing related lists and tasks).
- Use standard Lightning base components and SLDS. Follow Aksel's language and naming for statuses and labels, as the internal pages do today.
- Every new label uses Custom Labels with Norwegian translation.

## Acceptance criteria

- Given an access request with a draft, a resubmission, a decision and a terminated agreement, the timeline shows every phase in order, each with a timestamp, source and link.
- Given a user without access to `Agreement__c`, the agreement events are counted as hidden and are not shown.
- Given the application app, the Access Request tab is visible to users with `AAREG_Arbeidsforhold_Saksbehandling`.
- Given an access request with no agreement, the agreement card shows "Ingen avtale enno" and no error.
- Given an access request with more than 100 events in one source, the timeline shows the "more history" marker, and loading the next page shows the older events.
- Given a draft that was saved, had an attachment removed and switched organisation, the timeline shows each of these events from the lifecycle event log.
- Given an agreement status change older than the field history retention period, the timeline still shows it from the lifecycle event log.
- Given a status change from before the lifecycle event log existed and older than the field history retention period, the timeline shows it as "not recorded".
- LWC Jest tests cover empty, partial, full, paginated and access-denied states.

## Out of scope

- Changing domain data from the record page, except the existing actions.
- Changing existing labels without approval.
