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

`AAREG_Admin_Platforce` shares the Full admin components except `AAREG_Admin_P360_Migration`. It exists so audits can tell platform access from product access.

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
| `AAREG_Admin_Full_Tools` | Custom permission `AAREG_P360_Ping`; access to diagnostics | | | | ✓ | ✓ |
| `AAREG_Admin_P360_Migration` | Custom permission `AAREG_Migration_Run`; app start also requires an active Full admin group assignment | | | | ✓ | |

Existing P360 runtime permission sets (`P360_Archive_Job_Processing`, `P360_RPC_Callout_Access` and so on) remain for the integration user and are not added to these groups.

The P360 case-view component also needs org-specific access to the P360 External Credential principal on `AAREG_Admin_P360_Read`. The External Credential and principal grant are not packaged. After credentials exist, the scratch setup applies the grant with `npm run admin:scratch -- p360-principal`; other orgs follow their approved setup runbook.

## Contract

### General

- Every component permission set has `viewAllRecords`, `modifyAllRecords` and `viewAllFields` set to `false` for every object. It has no `ViewAllData`, `ModifyAllData`, `ManageUsers`, `CustomizeApplication` or `AuthorApex`.
- A repository test (Node, run in CI) parses every `AAREG_Admin_*` permission set and fails if any of these permissions is `true`.
- A user with only the minimum-access profile and one PSG sees only the pages that PSG allows. Every hidden page shows an access explanation instead of an error.
- `AAREG_Permission_Guide__mdt` gets one record per new permission set and PSG.

### Record visibility without View All (decided: public groups and sharing rules)

Decision: [ADR-0010](../../docs/adr/0010-synlegheit-i-admin-med-public-groups-og-sharing-rules.md). Visibility comes from public groups and sharing rules. The role hierarchy is not used, and no system-mode read service bypasses sharing.

- Public groups in the main package, both with `doesIncludeBosses=false`:
  - `AAREG_Admin_Read`: members of all five PSGs.
  - `AAREG_Admin_Edit`: members of Super user, Administrator, Full admin and Platforce.
- Criteria-based sharing rules:
  - `Application__c`: Read to `AAREG_Admin_Read`, Read/Write to `AAREG_Admin_Edit` (change case handler).
  - `Agreement__c`: Read to `AAREG_Admin_Read`, Read/Write to `AAREG_Admin_Edit` (revision).
  - `Inquiry__c`: Read to `AAREG_Admin_Read`.
  - `Application_Decision__c` follows `Application__c` (`ControlledByParent`).
  - `Access_Request__c` and `P360_Archive_Job__c` already have `ReadWrite` OWD and need no rule.
- Each rule's criteria must cover every record. This is verified in scratch by comparing the record count a group member sees with the system-mode total.
- No sharing rule shares to `role`, `roleAndSubordinates` or `roleAndSubordinatesInternal`. External (Experience Cloud) users are never members.
- Group membership is data. The AK2 service updates PSG assignment and `GroupMember` in the same transaction; both are setup objects, so there is no mixed DML. The audit record is written asynchronously.
- A reconciliation check in Arbeidsforhold Admin lists users whose PSG assignment and group membership differ, for example after manual assignment in Setup. Full admin can fix the difference from the app.
- Aggregated counts on the admin overview use `with sharing` queries like everything else.
- Deploying new rules triggers sharing recalculation. Production deploy happens outside working hours after Team Platforce approval.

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
- Given a minimum-access user in `AAREG_Admin_Read` without View All, when they query `Application__c`, `Agreement__c` and `Inquiry__c` with sharing, then they see every record and cannot edit them.
- Given a minimum-access user in `AAREG_Admin_Edit`, when they change the case handler on an application they do not own, then the update succeeds.
- Given a minimum-access user in no `AAREG_Admin_*` group, when they query the same objects, then they see no records they do not own.
- Given a public group in the main package with `doesIncludeBosses=true`, or a sharing rule that shares to a role, when CI runs, then the metadata test fails.
- Given Support assigns or removes an admin PSG through the AK2 service, when the transaction completes, then the user's group membership matches the PSG.

## Out of scope

- Production assignment. Team Platforce approves and performs human assignment.
- Changing profiles or org-wide defaults.
