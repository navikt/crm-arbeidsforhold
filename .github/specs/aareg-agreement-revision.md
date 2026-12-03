---
slug: aareg-agreement-revision
status: proposed
---

# Agreement revision: traceable, structured and archived

Plan: [docs/surfaces/arbeidsforhold-admin-kommandosenter.md](../../docs/surfaces/arbeidsforhold-admin-kommandosenter.md).

## Today

- The screen flow `AAREG_Agreement_revision` («Start eller stopp på revisjon») on the agreement sets `Status__c` to `Under review` and `isRevision__c` to true, or back to `Active` and false. It updates `lastRevisionDate__c` and creates a `Task` of type «Revisjon» on the Access Request.
- `AAREG_agreementRevisionLoggComment` adds comment tasks during the revision.
- `aareg_agreementRevision` shows the revision tasks. The external portal shows «Revisjon av avtalepart».
- Gaps:
  - no field history on the agreement;
  - no structured outcome;
  - the journey does not include revisions;
  - nothing is archived in P360.

## Outcome

A revision has a clear start, a structured outcome and a reason. It appears in the full lifecycle overview, and a revision note is archived in P360 when the revision ends.

## Contract

- Keep both flows and their API names. Extend them; do not replace them.
- Add field history for `Status__c`, `isRevision__c` and `lastRevisionDate__c` on `Agreement__c` (shared with [aareg-access-request-overview](aareg-access-request-overview.md)).
- Ending a revision requires an outcome and a reason:
  - **Vidareført** – the agreement continues unchanged; status returns to `Active`.
  - **Endra** – the agreement continues with changes; status returns to `Active`, and the changes are described in the reason.
  - **Avslutta** – the agreement is terminated through the existing termination path. This keeps the distribution-access deactivation and P360 termination archiving.
- New fields on `Agreement__c` (exact API names to be agreed in the PR): revision start date, last revision outcome (picklist) and last revision reason (long text, internal). The reason must not contain personal data; the help text says so.
- Starting or ending a revision from Arbeidsforhold Admin requires `AAREG_Agreement_Revision` and writes an `AAREG_Admin_Action__c` record.
- **P360:** ending a revision enqueues a `P360_Archive_Job__c` with a new event type for the revision note. The idempotency key is built from the agreement ID and the revision end timestamp. The note is a new letter kind in the configurable letter engine. It lists the agreement, organisation, period, outcome, reason and the comment tasks, and is archived on the Access Request's P360 case. It is internal (not sent to the customer) unless decided otherwise.
- The note respects the P360 switches. With archive processing off, no job is processed; with migration not completed, the job is held.

## Acceptance criteria

- Given an active agreement, when a super user starts a revision, then the status is `Under review`, history is tracked and the timeline shows «Revisjon starta».
- Given a revision in progress, when it is ended without an outcome or reason, then the flow does not complete.
- Given outcome «Vidareført», then the status is `Active`, the outcome and reason are stored, and one P360 revision-note job exists.
- Given outcome «Avslutta», then the existing termination path runs and both the revision note and the termination are archived in order.
- Given the same revision ended twice by a retry, then only one P360 job exists (idempotency).
- Apex tests cover each outcome, idempotency and access denial (`System.runAs` with minimum access). Flow changes are verified in the scratch org.

## Out of scope

- Automatic periodic revision scheduling (a candidate for the suggestions list).
- Customer-facing revision letters.
