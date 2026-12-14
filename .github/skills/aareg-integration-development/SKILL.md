---
name: aareg-integration-development
description: Use when designing or changing Salesforce-side integrations, including HTTP callouts, Named or External Credentials, Platform Events, Change Data Capture, external contracts, or integration metadata.
---

# Aa-registeret Salesforce integration development

Integration, authentication, personal-data, and live-system changes are
red-zone work. This skill does not authorize credential changes, live
integration tests, deployment, or access to another org.

## Before changing an integration

1. Read `CONTEXT.md`, the root `AGENTS.md`,
   `.github/instructions/salesforce-development.instructions.md`, relevant
   architecture decisions, and the current integration documentation under
   `docs/integrations/<system>/`.
2. Check `git status`, confirm the source path and package owner, and inspect
   the current implementation, contracts, tests, and adjacent metadata.
   Do not modify package-owned dependency directories without explicit
   approval.
3. Establish what is implemented versus proposed, mocked, or documented as
   future work. For P360 and Altinn, use their integration `README.md` as the
   entry point and verify current status in the active docs, not archived
   reports.
4. Confirm the external contract, auth model, sync/async requirement, data
   classification, idempotency, timeout, retry, and failure behavior. Ask
   when a missing decision could affect correctness or external side effects.

## Architecture and security guardrails

- Follow the shared layering in ADR-0001: entry point, orchestration, domain,
  mapping, adapter, and transport client have distinct responsibilities.
  Keep external DTOs and transport details out of the Salesforce domain.
- Use the repository's established interfaces, dependency injection, factories,
  logging, and error classification. Do not add a generic integration framework
  or global service locator without an approved design.
- Keep secrets out of source, tests, logs, prompts, and output. Use the
  repository-approved credential model; never invent credential names,
  endpoints, scopes, headers, or authentication configuration.
- Keep sensitive payloads out of logs. Minimize transmitted personal data and
  make authorization and data ownership explicit.
- Do not perform synchronous callouts from triggers. For asynchronous work,
  define timeout, retry, idempotency, and reconciliation behavior; never retry
  a non-idempotent operation without a confirmed contract.
- Never call a live external system from tests. Use focused mocks, stubs, or
  fakes and cover success, non-success responses, timeouts, and retryable
  failures where applicable.
- Do not treat a stub, scratch receipt, or local test as proof that an external
  system accepted data. Any live integration or credential/auth configuration
  operation requires explicit approval and an approved operational path.
- Route Apex behavior to `aareg-apex-development`, access changes to
  `aareg-access-change`, and org work to `aareg-org-operations`.

## Validation and handoff

Use the repository's TDD workflow for behavior changes. Run deterministic
local checks first. Org-dependent tests require the approved VS Code
host-terminal mechanism and verified authorized scratch org; live-system tests
are not part of that authorization.

Report the integration pattern, contract and auth assumptions, files changed,
mocked versus real evidence, failure/recovery safeguards, blockers, and any
human owner or approval still required. Apply the shared Trusted/Easy/Adaptable
and DORA guidance in
`.github/instructions/salesforce-development.instructions.md`.

## Upstream reference

The integration workflow is grounded in this repository's ADR-0001 and the
P360 and Altinn integration documentation. It selectively adapts
[Salesforce's integration skill](https://github.com/forcedotcom/sf-skills/tree/main/skills/integration-connectivity-generate);
repository contracts and safety boundaries take precedence.
