---
slug: ci-package-deployment-release
status: proposed
github-issue: https://github.com/navikt/crm-arbeidsforhold/issues/1435
---

# Package, deployment, and release workflows

## Purpose

Make package creation, installation, promotion, release, and deployment
boundaries explicit and reviewable, especially where local workflows delegate
to an externally owned reusable workflow.

## Evidence and current behavior

- Package creation and quick package creation call
  `navikt/crm-workflows-base` reusable workflows pinned to a commit SHA, with
  `secrets: inherit`.
- Helper deployment and production deployment also call the external
  `deployPackage.yml` workflow with inherited secrets. The local production
  helper is restricted to `main`, uses a protected `production` environment,
  validates package-ID shape, and queues production deployments without
  cancelling an active run.
- Package promotion runs PREPROD installation before production promotion.
  UAT installation is a separate job after input validation; it is
  intentionally independent and must not become a prerequisite for production
  promotion.
- The external workflow implementations and their transitive actions are not
  defined in this repository; local SHA pinning does not prove their internal
  permissions, secrets usage, or approval configuration.

## Requirements

- **REL-1:** Keep package creation, package promotion, GitHub release creation,
  and deployment as distinct operations. Preserve automatic package creation
  for relevant pushes to `main` and its manual trigger. Preserve manual
  promotion and deployment triggers, release creation following promotion,
  and protected production approval.
- **REL-2:** Keep production deployment restricted to `main`; preserve the
  non-cancelling serialized production queue.
- **REL-3:** UAT installation remains independent of production promotion and
  does not block the promotion job.
- **REL-4:** Replace broad secret inheritance with explicit minimum secret
  pass-through wherever the external reusable-workflow contract permits it.
- **REL-5:** Record which external team owns each reusable workflow, which
  local workflow invokes it, and which behaviors cannot be validated locally.
- **REL-6:** Pin supported external workflow/action references immutably;
  document an explicit owner-approved exception when that is not supported.
- **REL-7:** Static and mocked checks validate package-ID input guards,
  branch/environment gates, permission scopes, secret mappings, UAT
  independence, and concurrency without running deployments.

## Scope and boundaries

This specification authorizes inspection and issue tracking only. It does not
authorize production access, package creation/promotion, deployment, changes
to secrets/environments, or edits in the external repository. UAT independence
is a confirmed behavior and must be preserved.

## Verification

- Local workflow contract tests and static workflow validation.
- Review of the external workflow contract with its owning team before
  changing secret pass-through or reusable-workflow references.
- No package operation, org login, deployment, release, or production
  verification is part of local validation.
