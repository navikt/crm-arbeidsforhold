---
name: aareg-org-operations
description: Use whenever a task requires authenticated Salesforce CLI, org inspection, metadata retrieval or deployment, Apex test execution, or other Salesforce org operations in this repository.
---

# Aa-registeret Salesforce org operations

This skill governs Salesforce CLI operations. It does not grant authorization
for an org, deployment, package release, or external integration.

## Before every org operation

1. Read the Salesforce operation guidance in `AGENTS.md`,
   `.github/instructions/agentic-development.instructions.md`, and
   `docs/operations/kommandoar.md`. For repo scripts, also read the relevant
   instructions in `bin/README.md`, `bin/COMMANDS.md`, or `scripts/README.md`.
2. Run deterministic local checks first when applicable, such as
   `npm run verify:changed`. Inspect `git status` and avoid overwriting local
   work with retrieved metadata.
3. Use the approved VS Code host-terminal mechanism and Salesforce CLI
   2.158.7. Do not substitute another shell, sandbox, MCP, or authentication
   mechanism if that terminal is unavailable.
4. For each org-access command, verify the explicit target and independently
   confirm that it is the existing authorized `crm-arbeidsforhold` scratch
   org. Use the documented
   [`sf org display` check](../../../docs/scratch-org-steg-for-steg.md) to
   confirm scratch status and target identity; an alias or URL alone is not
   proof. For another explicitly authorized non-production org, verify that
   exact target and its approval instead. If the target cannot be confirmed,
   stop before the operation.

## Hard boundaries

- The verified existing `crm-arbeidsforhold` scratch org is the only org
  covered by the standing authorization in this repository.
- Any other non-production org requires fresh confirmation of the exact
  target and action before each org-access command.
- Never access production or a production-backed Dev Hub, even if asked.
- Org creation or replacement, package creation or promotion, CI/auth changes,
  and live external integrations require explicit approval and the applicable
  human process.
- Never modify Salesforce authentication, encryption settings, Keychain
  entries, credential files, or Salesforce CLI auth state. Never include
  tokens, auth URLs, or credential output in prompts, logs, artifacts, or PRs.
- Do not read or change real personal data for convenience. Use synthetic
  test data and the narrowest necessary operation.
- Do not assume that a script, `--dry-run`, alias, or previous approval makes
  an operation offline or safe. Inspect documented side effects first.

## Safe execution

- Prefer local tests and formatting before org checks. Use the narrowest
  source path and focused test set that cover the change.
- Run a deploy preview before a requested deployment. A preview does not
  deploy; do not start a deployment unless the user requested that action.
- Retrieve only the requested source and to a deliberate destination. Do not
  overwrite uncommitted edits or retrieve into package-owned directories.
- Keep setup, data-reset, mock-toggle, and cleanup scripts out of routine
  validation; inspect their side effects and require the specific requested
  operation.
- For deletions or renames, require the repository runbook, rollback plan, and
  separately approved SIT2 verification. Team Platforce performs production
  verification.

Report the exact action and target type, command outcome, test or preview
evidence, and anything blocked. Never claim a test, deployment, or org change
passed unless the command completed successfully. Apply the shared
Trusted/Easy/Adaptable and DORA guidance in
`.github/instructions/salesforce-development.instructions.md`.
