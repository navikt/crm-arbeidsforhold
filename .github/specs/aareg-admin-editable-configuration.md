---
slug: aareg-admin-editable-configuration
status: proposed
---

# Editable configuration and operations in Arbeidsforhold Admin

Plan: [docs/surfaces/arbeidsforhold-admin-kommandosenter.md](../../docs/surfaces/arbeidsforhold-admin-kommandosenter.md). Access: [aareg-admin-access-model](aareg-admin-access-model.md).

This spec replaces the "packaged components are read-only" rule in [aareg-admin-app](aareg-admin-app.md) **only** for the actions listed here. Everything else stays read-only.

## Outcome

Users with the right permission can see and change everything about P360, letters, documents and settings directly from Arbeidsforhold Admin. Every change is gated by a custom permission, validated, audited and reversible.

## AK0 Spike: Metadata API from Apex

Goal: prove that Apex can update `AAREG_Letter_Element__mdt` and other admin-owned Custom Metadata records through `Metadata.Operations.enqueueDeployment` in the `crm-arbeidsforhold` scratch org, and document exactly what that requires.

Questions to answer with evidence:

1. Which org setting is required (for example "Deploy Metadata from Non-Certified Package Versions via Apex") and whether it can be enabled in SIT2 and production.
2. Which user permissions the running user needs. Is the deployment accepted for a user without `Customize Application`?
3. How the deploy callback reports success and failure, and how long it takes.
4. Whether package upgrades overwrite records changed this way (protected vs public CMDT, subscriber-editable fields).

Exit: a short ADR. If the answer requires `Customize Application` for super users, or an org setting Platforce will not approve, use the **fallback**: editable override records in a custom object `AAREG_Config_Override__c` (key, value, status, version), with CMDT and Apex defaults below them. The letter engine already reads Apex defaults with CMDT overrides; the fallback adds one more layer.

Decision: [ADR-0011](../../docs/adr/0011-redigerbar-konfigurasjon-med-overstyringspostar.md) chooses the fallback, with scratch evidence.

## AK4 P360 centre

Depends on the switches, the configurable letters and the migration from #1326, #1344 and #1345. Those PRs must be merged first.

A "P360" area in the app with:

- **Switches:** `P360_Archive_Processing` feature flag, mock transport, migration marker `Migration_Completed__c`, batch size and retry thresholds. Each value has an explanation and its current state.
- **Migration:** progress per status, stopped chains with reason, the next sequence key, and a run button (Full admin, `AAREG_Migration_Run`).
- **Archive jobs:** list by status with filters. Actions: retry, skip (with reason) and release a decision (existing `P360_Archive_Release`).
- **Code tables:** `P360_Code_Table_Value__mdt` read view, edit through AK0.
- **Connectivity:** "Test P360 connection" (Ping) for Full admin only (`AAREG_P360_Ping`). The result is logged; credentials are never shown.

## AK5 Letters and documents

- List every letter kind (application, decision, agreement, termination, customer copy, migration variant and revision note) and every variant and channel.
- Preview any combination with synthetic test data, using the same renderer as P360 archiving.
- Show which text and fields come from the Apex default and which from a CMDT override.
- **Change flow (four-eyes principle):** a user with `AAREG_Letter_Propose` creates a change request (`AAREG_Config_Change__c`) with old value, new value and reason. Another user with `AAREG_Letter_Approve` approves or rejects it. The proposer cannot approve their own request. On approval the change is deployed (AK0 path or fallback). The request stores the deploy result.
- Rollback: create a new change request with the previous value prefilled.

## AK6 Settings

- `P360_Integration_Setting__c`, admin thresholds in `AAREG_Admin_Setting__mdt`, feature flags and notification metadata are editable with `AAREG_Settings_Edit`.
- Changing a P360 switch shows a confirmation that describes the effect (for example "Live jobs are held until migration is completed").
- Each change uses the same `AAREG_Config_Change__c` audit record. Settings do not need a second approver unless the setting is marked `Requires_Approval__c`.

## AK7 Operations with audit trail

| Action | Custom permission | Effect |
| --- | --- | --- |
| Retry P360 job | `AAREG_P360_Job_Retry` | Sets the job to Pending and clears the next attempt date |
| Skip P360 job | `AAREG_P360_Job_Retry` | Uses the existing `Manual_Release_*` fields; reason required |
| Release decision to P360 | `P360_Archive_Release` | Existing release action |
| Change case handler | `AAREG_Change_Case_Handler` | Updates `CasehandlerOwner__c`; the P360 responsible person follows the existing handler |
| Start or end agreement revision | `AAREG_Agreement_Revision` | See [aareg-agreement-revision](aareg-agreement-revision.md) |

Every action:

- checks the custom permission in Apex, not only in the UI;
- runs in user mode and fails with an explanation when access is missing (AK7 deviates for the writes; see the delivery status below);
- writes an `AAREG_Admin_Action__c` record with actor, action, target record, reason, outcome and timestamp, but no payloads or personal content;
- is bulk-safe when started from a list (maximum 200 records per action).

### AK7 delivery status

Delivered behind the feature flag `AAREG_Admin_Operative_Actions` (off by default; Apex fails closed and the UI shows no buttons while it is off):

- `AAREG_AdminActionService` implements retry P360 job, release decision, change case handler and end agreement revision. `AAREG_AdminActionController` exposes them to `aaregAdminIntegrationMonitor` (retry selected jobs) and `aaregAdminOperativeActions` inside the application journey (case handler, release, end revision).
- Every action requires a justification (maximum 500 characters; the dialog warns against personal data), checks the flag and then the custom permission before any target is read, and writes one `AAREG_Admin_Action__c` per target with action, target, outcome, reason code, detail (previous job status, new handler Id or revision outcome) and justification. A user without the custom permission gets one aggregated `Denied` record per request, without target. Requests rejected before the permission check (flag off, missing or too long justification, more than 200 records) are not audited.
- Access model, a deliberate deviation from "runs in user mode": the targets and the case handling group membership are read in user mode, but only the action fields are written in system mode, `with sharing`, so record-level edit access still applies. No admin permission set grants edit access to the target objects or fields, so the same change cannot be made from the ordinary record page without justification and audit. `AAREG_AgreementRevisionService.endRevision(requests, AccessLevel)` lets Admin end a revision this way; the invocable method still updates in user mode.
- Retry only accepts `Failed` and `Manual Review` jobs that are not migration jobs. It sets `Pending` and clears the next attempt and lease dates; the attempt counter is kept.
- Release is refused while `P360_Archive_Processing` is off and for decisions that are already released. The existing trigger creates the archive job.
- Change case handler only accepts active users who are direct members of `AAREG_Casehandling` or `group_4534`. It updates `CasehandlerOwner__c` and `applicationOwner__c` only.
- End revision calls `AAREG_AgreementRevisionService.endRevision` with the outcomes `Continued` and `Changed`, and requires `AAREG_Agreement_Revision_Outcome`.
- `AAREG_Admin_Operations` grants only the custom permissions and Read on `P360_Archive_Job__c.Is_Migration__c`. `AAREG_Admin_Viewer` reads `AAREG_Admin_Action__c`; no permission set grants Create, Edit or Delete on it, so only Apex writes audit records. A criteria sharing rule shares the audit records of the four actions (`Action__c`) Read to `AAREG_Admin_Read`; other audit records, such as P360 downloads, stay private. Deploying the rule to production recalculates sharing and requires Team Platforce approval.

Follow-up, not delivered in AK7:

- Skip P360 job with `Manual_Release_*`: `P360_ArchiveJobClaimService` does not yet skip jobs based on these fields ([#1368](https://github.com/navikt/crm-arbeidsforhold/issues/1368)).
- `P360_Archive_Job__c` has the org-wide default Public Read/Write, so every user with object edit access through other permission sets can still change jobs directly. Changing the org-wide default is out of scope for AK7.
- Start agreement revision: only the screen flow has this logic today. The `Terminated` outcome needs the termination flow.
- Change case handler does not set status, send e-mail or create the task that the case handler flow does, and nested group membership is not supported.
- Retry from a list filtered by error type (bulk retry with dry run).

## Acceptance criteria

- Given the AK0 ADR, the team can state the exact permission and org setting needed, with scratch evidence.
- Given a super user, when they propose a letter text change, then nothing changes until another approver approves; after approval the preview shows the new text, and the change request shows the deploy result.
- Given the proposer, when they try to approve their own change, then it is rejected.
- Given an Admin, when they turn on P360 archive processing, then the confirmation explains the effect and the change is audited.
- Given a Support user, when they open the P360 centre, then they see everything but no action buttons.
- Given a super user, when they retry a failed P360 job, then the job is Pending and an action record exists.

## Out of scope

- Editing Apex defaults. They change only by code and deployment.
- Writing secrets or credentials from the app.
- Live P360 calls other than Ping and the case view in [aareg-p360-case-view](aareg-p360-case-view.md).
