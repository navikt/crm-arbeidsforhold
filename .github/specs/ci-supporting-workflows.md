---
slug: ci-supporting-workflows
status: proposed
github-issue: https://github.com/navikt/crm-arbeidsforhold/issues/1432
---

# Supporting CI workflows

## Purpose

Keep documentation publishing, cross-platform offline regressions, Copilot
environment setup, and post-merge review auditing predictable, least-privilege,
and documented as one coherent supporting-CI area.

## Evidence and current behavior

- `.github/workflows/docs-pages.yml` builds and checks documentation on
  relevant changes; publication is restricted to `main`, requires the
  `github-pages` environment, checks that the commit is still current, and
  uses Pages-specific write permissions only in the deploy job.
- `.github/workflows/scratch-org-offline.yml` tests relevant scripts on
  Windows, Ubuntu, and macOS system Bash. It runs the Node contract suite on
  Windows for relevant PRs and on Ubuntu for non-PR events; the separate PR
  fast-check workflow runs Node contracts on every PR.
- `.github/workflows/copilot-setup-steps.yml` installs Node 22 and npm
  dependencies for Copilot setup.
- `.github/workflows/post-merge-review-audit.yml` checks merged commits and
  has narrowly scoped issue-write permission to create follow-up issues.

## Requirements

- **SUP-1:** Documentation path filtering fails closed on Git/API errors and
  does not skip unpublished `main` changes after an earlier run is cancelled.
- **SUP-2:** Only the Pages deploy job gets `pages: write` and
  `id-token: write`; PR builds remain read-only and cannot publish.
- **SUP-3:** Offline regression jobs keep their supported operating-system
  and shell coverage, timeouts, and summary isolation for any Node workflow
  simulation.
- **SUP-4:** Copilot setup remains limited to dependency installation and
  required environment setup; it does not gain deployment, org-auth, or
  write permissions.
- **SUP-5:** The post-merge review audit retains per-merge execution and only
  the permissions required to read PR reviews and create/resolve follow-up
  issues.
- **SUP-6:** Workflow documentation lists triggers, ownership, permissions,
  cancellation/queue behavior, and local versus external validation limits.

## Scope and boundaries

This specification covers supporting automation only. It does not authorize
Pages publication, modification of repository settings, org operations,
workflow dispatches, or broad workflow redesign.

## Verification

- Node workflow-contract tests for triggers, permissions, cancellation,
  timeouts, and summary isolation.
- Documentation unit tests/build/link checks for documentation changes.
- Static review of YAML and permissions; no workflow is dispatched as part of
  local verification.
