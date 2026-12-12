---
slug: ci-salesforce-pr-validation
status: proposed
github-issue: https://github.com/navikt/crm-arbeidsforhold/issues/1433
---

# Salesforce pull-request validation

## Purpose

Define the trusted, fail-closed contract for deciding whether a PR needs
Salesforce validation and for reporting its result without changing required
status-check names.

## Evidence and current behavior

- `.github/workflows/pull_request-validation1.yml` accepts PR lifecycle events,
  but its validation route is restricted to open, non-draft, same-repository
  PRs targeting `main`; validation is serialized per PR without cancelling an
  active run.
- `.github/workflows/salesforce-validation.yml` classifies changes using the
  trusted base revision and retains the required compile, Apex-test, and 85%
  coverage gates.
- `.github/workflows/ci-reusable-scratch-org.yml` verifies PR freshness and
  source snapshots, emits sanitized reports/evidence, and selects a reusable
  org or a fresh-org route.
- The PR validation documentation still describes an older always-new-org
  flow and older setup/cleanup job names; it should be reconciled with current
  workflow behavior before being treated as an operator guide.

## Requirements

- **SFPR-1:** Unsupported PRs and draft PRs cannot reach Salesforce secrets or
  org-authentication steps.
- **SFPR-2:** Change classification uses trusted base-commit code. If the
  classifier is absent, run full validation; if classification fails, fail
  the validation gate.
- **SFPR-3:** No-Salesforce-change PRs pass required gates without org
  creation; Salesforce changes on supported PRs require successful validation.
- **SFPR-4:** Preserve the externally required gate names and the 85% aggregate
  repository coverage threshold. Preserve any per-class threshold imposed by
  Salesforce for the selected test mode.
- **SFPR-5:** Reports and artifacts contain useful diagnostics while excluding
  credentials, org-auth URLs, identity data, and raw sensitive CLI output.
- **SFPR-6:** Correct the PR-validation operator documentation to match
  current triggers, trusted checks, reusable/fresh routing, coverage, evidence,
  and cleanup behavior, preserving existing text until an approved edit is
  made.

## Scope and boundaries

This specification covers workflow routing, gate semantics, and reporting.
It does not authorize org access, deployment, changes to branch protection,
or weakening validation to reduce runtime. The `CRM_PROD_SFDX_URL` secret is
used by the workflow as a Dev Hub credential; its external org configuration
and ownership are not verified here.

## Verification

- Node contract tests for workflow routing, source snapshots, gates, and
  report sanitization.
- A test PR exercising both reusable-org and fresh-org routes after an
  approved workflow change.
- Documentation review against the workflow definitions; no org operation is
  part of local verification.
