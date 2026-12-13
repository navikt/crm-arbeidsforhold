---
name: aareg-legacy-ui-development
description: Use when changing legacy Salesforce Aura components or Visualforce pages/components in this repository.
---

# Aa-registeret legacy Salesforce UI development

Use this skill for existing Aura and Visualforce surfaces. Preserve their
contracts and behavior; do not migrate them to LWC unless the user explicitly
requests a migration.

## Before changing a legacy surface

1. Read `CONTEXT.md`, the root `AGENTS.md`,
   `.github/instructions/salesforce-development.instructions.md`, applicable
   metadata/LWC instructions, and relevant surface documentation.
2. Verify the source path and package ownership. Read
   `.copilot/reference-only.instructions.md` before touching an uncertain
   boundary; do not edit package-owned content without explicit approval.
3. Check `git status`, then inspect the full component/page, its controller,
   events, callers, metadata, tests, and browser-visible behavior before
   choosing a change.
4. Clarify changes to public page routes, Aura events, controller contracts,
   access, or user-facing text before implementation.

## Implementation guardrails

- Make a focused change using the surface's established patterns; avoid
  opportunistic rewrites or framework migrations.
- Keep controller/domain logic in Apex services rather than adding business
  rules to page markup or Aura handlers. Follow
  `aareg-apex-development` for Apex behavior changes.
- Preserve keyboard operation, labels, focus behavior, and meaningful error
  states. Treat URL, controller, and user-provided data as untrusted.
- Do not bypass CRUD/FLS, record sharing, or Experience Cloud boundaries;
  route access changes through `aareg-access-change`.
- Do not add new dependencies or assert that a page works from metadata
  inspection alone.

## Validation and handoff

Use focused behavior tests where the repository has a test seam and follow the
TDD workflow for behavior changes. Run local validation first. Org-dependent
checks must follow `aareg-org-operations`; report any browser or org validation
that could not be completed.

Report the preserved surface contract, changed behavior, files, actual checks,
and any remaining human review. Apply the shared Trusted/Easy/Adaptable and
DORA guidance in
`.github/instructions/salesforce-development.instructions.md`.
