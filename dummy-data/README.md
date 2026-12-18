# How to use dummy data with SFDX

For current setup and safe use of `sf-project`, start with the
[scratch-org guide](../docs/scratch-org-steg-for-steg.md) and
[test-data strategy](../docs/testing/aaregisteret-testdata-strategi.md).
The export examples use Salesforce CLI and read from an org, then write local
files. Verify the explicit target and authorization first. Use only approved
synthetic data; never export real personal data into Git.

## Exporting with record types

The older export workflow used `RecordType.DeveloperName` to identify record
types. Do not assume that `sf-project` translates record type IDs during
import; verify the data and its references for the intended scratch org.

## Exporting data from an org

For exporting with lookups, the easiest method is to export the parent and use relationship queries. (e.g., `SELECT Name, RecordType.DeveloperName, (SELECT LastName FROM Contacts) FROM Account`). Replace the query and folder placeholders with an approved synthetic-data query and a suitable folder before running:

```sh
sf data export tree --target-org crm-arbeidsforhold --query "SETT_INN_SOQL" --output-dir "dummy-data/SETT_INN_MAPPENAMN" --plan
```

Use a name for the feature this data is suitable for, OR the name of the object.

Sometimes, you'll need to export from the child with numerous parents (many lookups).

- Export the child records with `--plan`.
- Export each parent using the same explicit target and output directory, but
  omit `--plan`. Check the generated filenames before combining the plan.

You'll then **_rename_** `dummy-data/[name]/[Child sObject]s-plan.json` to **ONLY be plan.json** (in the same folder). Then edit the file, and make sure each json file containing data is present in the plan. The plan.json file is the plan for what is imported.

```json
[
    {
        "sobject": "[Parent sObject]",
        "saveRefs": true,
        "resolveRefs": false,
        "files": ["[Parent sObject]s.json"]
    },
    {
        "sobject": "[Child sObject]",
        "saveRefs": false,
        "resolveRefs": true,
        "files": ["[Child sObject]s.json"]
    }
]
```

Because the json file containing data for the parent contains a `referenceId`, `saveRefs` is set to true for the parent above and `resolveRefs` is true for the child, you can have lookup relationships without actual IDs.

That means you'll have to edit `[Child sObject]s.json` (the data for the child records) to include the lookup by having `"[Parent sObject]": "@[Parent sObject]RefX"` (example below). Because `resolveRefs` is set to true on the child sObject, the SFDX import function automatically creates the lookup.

Example `myFeature-plan.json`:

```json
[
    {
        "sobject": "Account",
        "saveRefs": true,
        "resolveRefs": false,
        "files": ["myFeature-Accounts.json"]
    },
    {
        "sobject": "Case",
        "saveRefs": false,
        "resolveRefs": true,
        "files": ["myFeature-Cases.json"]
    }
]
```

Example `myFeature-Accounts.json`:

```json
{
    "records": [
        {
            "attributes": {
                "type": "Account",
                "referenceId": "AccountRef1"
            },
            "BillingState": "Wyoming",
            "ShippingState": "Wyoming",
            "BillingCity": "Cheyenne",
            "ShippingCity": "Cheyenne",
            "Name": "Yadel"
        }
    ]
}
```

Example `myFeature-Cases.json`:

```json
{
    "records": [
        {
            "attributes": {
                "type": "Case",
                "referenceId": "CaseRef1"
            },
            "Account": "@AccountRef1",
            "Name": "My first case"
        }
    ]
}
```

## File and folder structure

Keep related dummy data self-contained and ensure the import plan references
the required JSON files. Adding a folder or a `plan.json` file alone does not
make `sf-project` discover it automatically.

The `data` post-step imports the plan configured by `dummyDataPlan` in
[`sf-project.config.json`](../sf-project.config.json). The checked-in default
is `dummy-data/Plan.json`; inspect that plan and its referenced files before
changing the data or choosing another plan.

## Importing dummy data

The configured `data` post-step imports the configured plan, not every plan in
this directory. A repeated import can create duplicates. Review the selected
target and plan before running it; see the scratch-org guide.

## Test users (`User.json`)

`User.json` is **not** part of `Plan.json` (Record Ids such as `ProfileId` are org-specific, so a `ProfileId` exported from one org would not exist in a freshly created scratch org). The CLI processes the configured dummy-user file separately when the `data` post-step runs:

1. Resolves the `Standard User` profile Id dynamically for the target org (no hardcoded Id involved).
2. Imports only the users from `User.json` that don't already exist in the target org (matched by `Username`), so the step is safe to re-run.
3. Assigns the correct permission sets to each user via `sf org assign permset --on-behalf-of`, skipping any assignment that already exists.

`User.json` contains four test users, split by role:

| User                  | Username                     | Role          | Permission sets assigned                                                 |
| --------------------- | ---------------------------- | ------------- | ------------------------------------------------------------------------ |
| Per Saksbehandler 1   | `persaksbehandler1@nav.no`   | Saksbehandler | `AAREG_Arbeidsforhold_Saksbehandling`                                    |
| Hanna Saksbehandler 2 | `hannasaksbehandler2@nav.no` | Saksbehandler | `AAREG_Arbeidsforhold_Saksbehandling`                                    |
| Kari Brukerstøtte 1   | `karibrukerstotte1@nav.no`   | Brukerstøtte  | `AAREG_Arbeidsforhold_Support`, `AAREG_Arbeidsforhold_Support_Read_Only` |
| Ola Brukerstøtte 2    | `olabrukerstotte2@nav.no`    | Brukerstøtte  | `AAREG_Arbeidsforhold_Support`, `AAREG_Arbeidsforhold_Support_Read_Only` |

The user file, profile name and permission-set assignments are configured in the `dummyUsers` section of [`sf-project.config.json`](../sf-project.config.json). Check the active configuration before running the step.

To preview the data post-step against the existing scratch org, without recreating the org or reinstalling packages:

```bash
sf-project project configure --target-org crm-arbeidsforhold --post-steps data --skip-packages --dry-run
```

Remove `--dry-run` only after verifying the scratch org, target and plan. This
imports the configured data plan as well as processing dummy users; it is not
a users-only operation.

## Altinn community scenario users

The default `postSteps` also runs `altinn-scenario-users` after publishing the
configured community. This creates two synthetic external users for S01 (Permit)
and S03 (Deny), their linked accounts and contacts, community memberships,
scenario permission assignments, and per-user scenario settings. The seed uses
org-specific usernames and synthetic identities, is safe to rerun, and does not
set passwords or make the users browser-authenticatable by itself.

Salesforce requires each portal user's Account owner to have a role. The seed
therefore assigns the lowest available role to the existing `Standard User`
scratch test user `persaksbehandler1@nav.no` when needed; it does not consume
another internal user license. This changes that scratch test user's role
hierarchy access and must not be run against a shared or production org.

To run only this seed against an existing scratch org, after deploying the Altinn
metadata and publishing the configured community:

```bash
sf-project project configure --target-org crm-arbeidsforhold --post-steps altinn-scenario-users --skip-packages --dry-run
```

Review the target and plan, then remove `--dry-run` to execute. The seed is
scratch setup data; do not use it against shared or production orgs.

Available configured post-steps include `deploy`, `permsets`, `data`,
`community` and `altinn-scenario-users`.
