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
| Draft | Draft created, draft saved, attachments added, removed or selected, organisation switched | `Application__c` CreatedDate, field history, `ContentDocumentLink`, existing file-selection state |
| Submission | Submitted, resubmitted after a request for more information, confirmation sent | `ApplicationSubmittedDate__c`, status history, email/SMS records |
| Case handling | Case handler assigned or changed, status changes, deadline set, tasks, threads, requests for more information | Field history, `Task`, `Thread__c` |
| Decision | Decision created, approved or rejected, released to P360 | `Application_Decision__c` history |
| Agreement | Agreement created, activated, distribution access granted, revision started, revision ended with result, terminated | `Agreement__c` history, revision tasks, `Application_Log__c` |
| Archive | P360 case created, each document archived, responsible person updated, migration job | `P360_Archive_Job__c` |
| Integration | Altinn, distribution access, KRR, email and SMS outcomes | `Application_Log__c` without payload |

### Field history

Add history tracking where it is missing:

- `Agreement__c`: `Status__c`, `isRevision__c`, `lastRevisionDate__c`, `AA_ConfirmedAgreementCancellation__c`.
- `Access_Request__c`: the P360 case fields.

Keep each object below the 20-field limit. Track no free-text or personal fields.

### Contract

- `with sharing`, user mode, bounded queries (max 100 per source, fixed number of queries regardless of volume).
- Records the user cannot read are counted as "hidden due to access", never shown.
- Expected steps that are missing are shown as "not recorded".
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
- LWC Jest tests cover empty, partial, full and access-denied states.

## Out of scope

- Changing domain data from the record page, except the existing actions.
- Changing existing labels without approval.
