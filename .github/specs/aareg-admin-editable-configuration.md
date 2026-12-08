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
- runs in user mode and fails with an explanation when access is missing;
- writes an `AAREG_Admin_Action__c` record with actor, action, target record, reason, outcome and timestamp, but no payloads or personal content;
- is bulk-safe when started from a list (maximum 200 records per action).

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
