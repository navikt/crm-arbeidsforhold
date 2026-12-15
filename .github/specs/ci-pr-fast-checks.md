---
slug: ci-pr-fast-checks
status: in-progress
github-issue: https://github.com/navikt/crm-arbeidsforhold/issues/1431
---

# PR fast checks and summary isolation

> Historical terminology: the dependency-report suite now runs in Vitest, not
> Jest. The requirements and evidence below retain the original specification;
> use the current workflow and [testing guide](../../docs/development/testing-og-e2e.md)
> for today's commands.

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
- **FAST-6:** Publish a readable job summary for setup, classification, Node
  contracts, dependency-report Jest, LWC Jest, and Prettier. Use actual test
  counts and distinguish failed, skipped, and unnecessary checks.
- **FAST-7:** Publish the summary even when a check fails; do not mask the
  original failure or show unavailable test results as successful.
- **FAST-8:** Show Jest suite results, failed test diagnostics, skipped tests,
  and the slowest tests directly in the summary. Include actionable Node,
  dependency-installation, and formatting failures when available.
- **FAST-9:** Escape untrusted report content and redact sensitive values,
  including encoded email addresses and URLs. Sanitize complete diagnostics
  before truncating them and make any omitted details explicit.

## Scope

The immediate fix covers isolated workflow simulations and reporting for the PR
fast-check job. Changes to Jest coverage policy, Salesforce validation, or
branch protection are out of scope.

## Verification

- `node --test --test-name-pattern="both routes run exactly the repository test classes and enforce 85% coverage" scripts/tests/ci-workflows.test.cjs`
- `npm run test:node`
- `npm run test:dependency-report` and `npm run test:unit` when validating the
  full PR job; no Salesforce org is needed for this specification.

## Status

Summary isolation and real fast-check reporting are implemented in the PR.
Validation includes both regression tests and the broader Node and Jest suites.
