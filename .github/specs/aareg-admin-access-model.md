---
slug: aareg-admin-access-model
status: proposed
---

# Arbeidsforhold Admin access model

Plan: [docs/surfaces/arbeidsforhold-admin-kommandosenter.md](../../docs/surfaces/arbeidsforhold-admin-kommandosenter.md). Builds on [aareg-admin-app](aareg-admin-app.md).

## Outcome

Five permission set groups give role-based access to Arbeidsforhold Admin. No group contains `View All`, `Modify All`, `View All Data` or `Modify All Data`. Nav internal user support can see who has Aa-registeret access and can grant or remove access to the application app and the external-support app for ordinary users.

## Roles

| PSG API name | Label | Assigned to | Assigned where |
| --- | --- | --- | --- |
| `AAREG_Admin_Support` | Arbeidsforhold Admin – Brukarstøtte | Nav internal user support | Admin app (by Full admin/Platforce) or Setup |
| `AAREG_Admin_Super_User` | Arbeidsforhold Admin – Superbrukar | Super users in Team Arbeidsforhold | Admin app (by Full admin/Platforce) or Setup |
| `AAREG_Admin_Administrator` | Arbeidsforhold Admin – Admin | Product administrators | Admin app (by Full admin/Platforce) or Setup |
| `AAREG_Admin_Full` | Arbeidsforhold Admin – Full admin | Team Arbeidsforhold developers | Setup only |
| `AAREG_Admin_Platforce` | Arbeidsforhold Admin – Team Platforce | Team Platforce | Setup only |

`AAREG_Admin_Platforce` has the same component permission sets as `AAREG_Admin_Full`. It exists so audits can tell platform access from product access.

## Component permission sets

Each component has one responsibility. Actions are gated by custom permissions that Apex checks before every write.

| Permission set | Contents | Support | Super | Admin | Full | Platforce |
| --- | --- | :-: | :-: | :-: | :-: | :-: |
| `AAREG_Admin_Viewer` (existing) | App, tabs, admin Apex classes, read on domain objects | ✓ | ✓ | ✓ | ✓ | ✓ |
| `AAREG_Admin_P360_Read` | Apex access for P360 case view, custom permission `AAREG_P360_Case_View` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `AAREG_Admin_P360_File_Download` | Custom permission `AAREG_P360_File_Download` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `AAREG_Admin_Access_Overview` (existing) | List users with Aa-registeret access | ✓ | ✓ | ✓ | ✓ | ✓ |
| `AAREG_Admin_User_Access_Manage` | Custom permission `AAREG_Manage_Basic_Access` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `AAREG_Admin_Operations` | Custom permissions `AAREG_P360_Job_Retry`, `P360_Archive_Release` (existing), `AAREG_Change_Case_Handler`, `AAREG_Agreement_Revision` | | ✓ | ✓ | ✓ | ✓ |
| `AAREG_Admin_Letter_Edit` | Custom permissions `AAREG_Letter_Propose`, `AAREG_Letter_Approve` | | ✓ | ✓ | ✓ | ✓ |
| `AAREG_Admin_Settings_Edit` | Custom permission `AAREG_Settings_Edit` | | | ✓ | ✓ | ✓ |
| `AAREG_Admin_Role_Manage` | Custom permission `AAREG_Manage_Admin_Roles` | | | | ✓ | ✓ |
| `AAREG_Admin_Full_Tools` | Custom permissions `AAREG_Migration_Run`, `AAREG_P360_Ping`; access to diagnostics | | | | ✓ | ✓ |

Existing P360 runtime permission sets (`P360_Archive_Job_Processing`, `P360_RPC_Callout_Access` and so on) remain for the integration user and are not added to these groups.

## Contract

### General

- Every component permission set has `viewAllRecords`, `modifyAllRecords` and `viewAllFields` set to `false` for every object. It has no `ViewAllData`, `ModifyAllData`, `ManageUsers`, `CustomizeApplication` or `AuthorApex`.
- A repository test (Node, run in CI) parses every `AAREG_Admin_*` permission set and fails if any of these permissions is `true`.
- A user with only the minimum-access profile and one PSG sees only the pages that PSG allows. Every hidden page shows an access explanation instead of an error.
- `AAREG_Permission_Guide__mdt` gets one record per new permission set and PSG.

### Record visibility without View All (decision required)

`Application__c`, `Agreement__c` and `Inquiry__c` have `Private` OWD, and there are no sharing rules in the repository. An ADR chooses one option before AK1 is built:

1. **Sharing rules to public groups.** One public group per tier, criteria- or owner-based read sharing rules on the private objects, and group membership kept in step with PSG assignment by the AK2 service. Visibility follows the platform. Rule recalculation costs time on large volumes.
2. **System-mode read services.** Admin read services run `without sharing` only after `FeatureManagement.checkPermission('AAREG_Admin_Read_All')`, return only fields the user has FLS for (`Security.stripInaccessible`), and never return records in bulk exports. This is faster and simpler, but visibility is decided by code instead of sharing.

Recommendation: option 1 for record pages and list views, combined with option 2 only for aggregated counts.

### AK2 Access management from the app

- Support (custom permission `AAREG_Manage_Basic_Access`) can assign and remove only the PSGs and permission sets on the allowlist `AAREG_Assignable_Access__mdt`. The initial allowlist covers access to the application app (`AAREG_application`) and the external-support app (`AAREG_support`). It contains the exact API names agreed with Team Arbeidsforhold; the agent does not invent them.
- Full admin (custom permission `AAREG_Manage_Admin_Roles`) can also assign `AAREG_Admin_Support`, `AAREG_Admin_Super_User` and `AAREG_Admin_Administrator`.
- `AAREG_Admin_Full` and `AAREG_Admin_Platforce` can never be assigned from the app.
- A user cannot change their own access.
- Only active internal users (Standard user type) can be targets.
- Every assignment and removal writes an audit record with the actor, target user, permission set or PSG, action, reason (required free text, max 255 characters) and timestamp.
- The service runs in system mode only for the `PermissionSetAssignment` DML, after all checks have passed. It is `with sharing` otherwise and logs no personal data beyond user IDs.
- Alternative to evaluate in the ADR: Salesforce Delegated Administration with the same allowlist.

### AK3 Phase out View All in existing permission sets

- Inventory: `AAREG_Arbeidsforhold_Support` (NavUnit__c), `AAREG_Arbeidsforhold_Saksbehandling` (NavUnit__c), `AAREG_NADA` (Agreement__c) and `AAREG_ContactModel_Admin` (AAREG_Contact_Migration_Run__c, AAREG_Contact_Point__c).
- For each one, document why View All was added, who depends on it, and the sharing alternative.
- Remove View All only after the replacement visibility is verified in SIT2. This is a red-zone change that requires approval by Team Arbeidsforhold, and Team Platforce for production.

## Acceptance criteria

- Given each PSG, when a test user with the minimum-access profile opens Arbeidsforhold Admin, then exactly the pages and actions in the role table are available.
- Given any `AAREG_Admin_*` permission set with `viewAllRecords`, `modifyAllRecords`, `ViewAllData` or `ModifyAllData`, when CI runs, then the permission test fails.
- Given a Support user, when they assign the application-app access to another active internal user with a reason, then the assignment exists and an audit record is written.
- Given a Support user, when they try to assign `AAREG_Admin_Administrator` or change their own access, then the service rejects it and nothing changes.
- Given any user, when they try to assign `AAREG_Admin_Full` or `AAREG_Admin_Platforce` from the app, then the service rejects it.

## Out of scope

- Production assignment. Team Platforce approves and performs human assignment.
- Changing profiles or org-wide defaults.
