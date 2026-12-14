---
slug: ci-scratch-org-lifecycle
status: proposed
github-issue: https://github.com/navikt/crm-arbeidsforhold/issues/1434
---

# CI scratch-org validation and maintenance

## Purpose

Keep Salesforce PR validation reliable when a registered CI scratch org is
reused, while providing a safe fallback and predictable maintenance path.

## Evidence and current behavior

- `.github/workflows/ci-reusable-scratch-org.yml` validates the registered org
  and package plan, serializes access with maintenance, and falls back to a
  temporary scratch org when reuse is unavailable or explicitly bypassed.
- The fresh route creates an org, installs the exact package plan, deploys
  source, runs repository Apex tests, checks coverage, saves minimal PR
  evidence, and attempts cleanup in an `always()` step after a successful
  create.
- `.github/workflows/ci-maintain-scratch-org.yml` checks registration,
  expiration, configuration fingerprint, installed package versions, and a
  smoke test; it may reconcile packages in the existing CI org and raises an
  issue when owner action is needed.
- Both workflows use the existing `CRM_PROD_SFDX_URL` secret for Dev Hub
  access. This review did not authenticate to or inspect any org.

## Requirements

- **ORG-1:** A reusable org is selected only when its registration, identity,
  expiration, package versions, and scratch configuration are verified.
- **ORG-2:** Any unverifiable or stale reusable-org state routes PR validation
  to a fresh scratch org before deployment begins.
- **ORG-3:** Reuse validation and mutating maintenance share one non-cancelling
  concurrency lock; state is rechecked after acquiring the lock.
- **ORG-4:** Fresh-org validation runs the same repository test classes and
  coverage policy as reuse. Cleanup runs on every exit after confirmed
  creation; ambiguous creation or cleanup failures are surfaced for operator
  follow-up rather than represented as success.
- **ORG-5:** Secrets are handled through restricted temporary files and are
  never printed, uploaded, or included in summaries.
- **ORG-6:** Maintenance never silently creates, replaces, or deletes the
  registered org. It reports the exact owner action required and keeps PR
  validation available through fresh-org fallback.
- **ORG-7:** CI-org operational documentation states the owner, registration
  contract, fallback behavior, cleanup behavior, and unverified external
  dependencies.

## Scope and boundaries

This is a read-only review specification for CI workflow follow-up. It does
not authorize Salesforce CLI commands, Dev Hub access, org creation, package
installation, or deployment. The external Dev Hub and org state remain
unverified.

## Verification

- Mocked Node contract tests for route selection, stale/incomplete
  registration, concurrency decisions, coverage enforcement, and cleanup.
- Workflow static checks for protected permissions, required timeouts, and
  shared non-cancelling concurrency.
- Approved disposable test PRs for both routes when operational validation is
  scheduled by the owning team.
