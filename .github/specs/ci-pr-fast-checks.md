---
slug: ci-pr-fast-checks
status: in-progress
github-issue: https://github.com/navikt/crm-arbeidsforhold/issues/1431
---

# PR fast checks and summary isolation

## Purpose

Keep pull-request feedback fast, deterministic, and readable while ensuring
that local workflow-contract simulations cannot write their mock output into a
GitHub Actions runner summary.

## Evidence and current behavior

- `.github/workflows/pull_request-lwc-validation.yml` runs `npm run test:node`
  on every PR, then conditionally runs dependency-report Jest tests and LWC
  Jest tests, followed by changed-file Prettier validation.
- `scripts/tests/ci-workflows.test.cjs` executes extracted shell fragments from
  Salesforce workflows. The fragments inherit the test runner environment
  unless `GITHUB_STEP_SUMMARY` is overridden.
- `scripts/ci-scratch-plan.cjs` intentionally writes coverage Markdown to
  `GITHUB_STEP_SUMMARY` for real Salesforce validation. That reporting contract
  must not change.
- A regression test reproduced the leak: a simulated validation appended a
  90% Apex coverage table to the parent runner summary.

## Requirements

- **FAST-1:** Every simulated workflow subprocess isolates
  `GITHUB_STEP_SUMMARY`; tests that exercise summary output use a test-owned
  temporary file.
- **FAST-2:** The parent runner summary remains byte-for-byte unchanged after
  Node contract tests execute workflow fragments.
- **FAST-3:** Real Salesforce validation continues to write its route, test,
  coverage, and failure reports to the GitHub step summary.
- **FAST-4:** Keep the existing Node, dependency-report, LWC Jest, and
  formatting gates and their conditional behavior. Do not suppress failures
  or add Apex execution to the fast-check job.
- **FAST-5:** Run the regression test and the wider Node contract suite in CI
  on the supported runners that execute `npm run test:node`.

## Scope

The immediate fix is limited to the test harness and its regression test.
Changes to CI job composition, Jest coverage policy, Salesforce validation,
or branch protection are out of scope.

## Verification

- `node --test --test-name-pattern="both routes run exactly the repository test classes and enforce 85% coverage" scripts/tests/ci-workflows.test.cjs`
- `npm run test:node`
- `npm run test:dependency-report` and `npm run test:unit` when validating the
  full PR job; no Salesforce org is needed for this specification.

## Status

The summary-isolation regression is implemented on the current working branch.
The red run reproduced the leak and the focused green run confirmed the
runner-summary file stays unchanged. Full Node validation remains part of the
current task.
