# [PR] Validate

This workflow determines whether a pull request needs Salesforce validation and
preserves the required checks **Compile Metadata**, **Run Apex Tests** and
**Validate 85% Code Coverage**. The Salesforce validation runs only when it is
needed; a successful required check does not always mean an org was used or
Apex tests were run.

## Triggers and supported pull requests

The workflow is triggered for pull requests to any branch when they are opened,
updated, reopened, marked ready, converted to draft, or labelled. A label event
starts validation only for `ci:fresh-org`. Runs for the same PR are serialized
without cancelling an active run.

Salesforce validation supports open, non-draft PRs from this repository to
`main`. Fork PRs and PRs targeting another branch cannot run the Salesforce
validation route. For such PRs, a Salesforce-relevant change fails the required
compile gate; a change classified as not Salesforce-relevant can pass the gates
without an org. Draft PRs do not start validation.

## Trusted classification and required checks

The caller first verifies supported PR invocations using scripts from the
captured base revision. The reusable `Salesforce validation` workflow then
classifies the change using `scripts/ci-changes.cjs` from that trusted base,
not the PR's version. If the classifier is absent on the base, the workflow
requests full validation. A failed or invalid classification fails the compile
gate.

If no Salesforce validation is needed, the Salesforce job is skipped and the
required gates can succeed without an org. If Salesforce validation is needed,
the supported route must succeed before the gates pass:

1. **Compile Metadata** checks classification, source and validation status.
2. **Run Apex Tests** depends on the compile gate.
3. **Validate 85% Code Coverage** depends on the compile gate.

Documentation files ending in `.md` (case-insensitive) do not require Salesforce
validation on their own, including under package directories. Markdown inside
static resources remains relevant because it can be deployed as application
content. Other relevant changes in the same PR still require validation. The
approved base version of the classifier controls the result, so this rule takes
effect after it reaches the base branch. The separate package-creation workflow
can still run after a merge that changes Markdown under `force-app/`.

The latter two gates report the outcome of the preceding validation; they do not
run Apex or calculate coverage themselves. Their success messages can also
appear when Salesforce validation was not required. Check the classification
and Salesforce validation job or report to determine whether tests actually ran.
LWC tests and formatting run separately in `[PR] LWC tests and formatting`.

## Salesforce validation routes

Before org authentication, the workflow checks that the PR is still open,
non-draft and current, then verifies the captured merge snapshot and candidate
source. It repeats the current-PR check after waiting for the reusable-org lock
or before creating a fresh org. Trusted scripts come from the captured base;
candidate metadata comes from the captured merge commit.

- **Reusable org:** The workflow checks the registered CI scratch org and its
  package plan under the shared lock. If usable, it performs a check-only
  deployment with the repository's Apex test classes and coverage.
- **Fresh org:** The workflow selects a one-time scratch org when
  `ci:fresh-org` is present, when at least two other PRs wait for the reusable
  org, or when the registered org cannot be used. It installs the validated
  package plan, deploys the source, then runs the repository's Apex tests and
  coverage check.

An actual reusable-org validation failure fails the job; it is not silently
retried on a fresh org. The fresh route attempts to delete the one-time org
after confirmed creation, even when a later step fails. A failed deletion fails
the job. The reusable org is not deleted by PR validation. See
[reusable scratch-org validation](../reusable-scratch-org-validation.md) for
registration, fallback and operational follow-up.

## Coverage and reports

Both routes enforce at least 85% aggregate coverage for repository Apex source.
Changed Apex sources without coverage records are included as 0% using an
estimated line count. Salesforce can impose additional per-class coverage
requirements for the chosen test mode.

The validation report provides test, coverage and package information in the
job summary and uploads PR evidence as an artifact retained for seven days.
The report sanitizes diagnostics; raw Salesforce output and credentials should
not be published. Reports or evidence may be unavailable when validation
fails before the relevant reporting step.

## Secrets and local verification

The caller passes `CRM_PROD_SFDX_URL` for the Dev Hub,
`CI_SCRATCH_ORG_AUTH_URL` for the registered CI org, and `CRM_PACKAGE_KEY` for
packages that require it. These are explicitly mapped rather than inherited
wholesale. The outer reusable workflow can also be called for unsupported
non-draft PRs, with secrets mapped at that call boundary; GitHub's own secret
availability rules still apply. The Salesforce job runs only for relevant
changes from this repository targeting `main`, and its preparation checks the
PR before org authentication. The reusable route also uses registration
variables from the `ci-scratch-org` environment. Do not copy secret values
into logs, reports or issues.

The following local contract tests exercise classification, supported routes,
current-PR checks, gates and sanitized reporting without accessing an org:

```sh
node --test scripts/tests/ci-changes.test.cjs scripts/tests/ci-pr-guard.test.cjs scripts/tests/ci-workflows.test.cjs scripts/tests/ci-scratch-plan.test.cjs scripts/tests/ci-validation-report.test.cjs
```

These tests do not verify GitHub's branch protection, secrets or environment
settings, nor do they replace live route verification by the owning team.
