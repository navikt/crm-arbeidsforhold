---
name: aareg-apex-development
description: Use when creating, refactoring, or debugging Apex classes or triggers in this repository. For behavior changes, pair this skill with the repository's Salesforce TDD workflow.
---

# Aa-registeret Apex development

Use the repository's conventions; do not transplant generic Salesforce patterns
over established Aa-registeret contracts.

## Before changing code

1. Read `CONTEXT.md`, the root `AGENTS.md`,
   `.github/instructions/salesforce-development.instructions.md`, the
   applicable Apex instructions, and `force-app/main/default/AGENTS.md`.
2. Confirm the file is in the main package, not a package-owned or
   reference-only directory. Read `.copilot/reference-only.instructions.md`
   before touching uncertain package boundaries.
3. Check `git status`, then inspect the nearest implementation, callers,
   tests, and test-data factory. Follow the established feature and integration
   structure; do not reorganize legacy code as part of a focused change.
4. For behavior changes, follow `.github/skills/tdd-salesforce/SKILL.md` and
   `.github/instructions/agentic-development.instructions.md`.

## Implementation guardrails

- Preserve public Apex and metadata contracts. Use existing namespace prefixes
  and class patterns for the owning domain or integration; do not invent a
  naming scheme.
- Default to `with sharing`. Make sharing, CRUD/FLS, data ownership, and
  transaction effects explicit at public boundaries. Respect API-version
  behavior, including user-mode defaults for API 67.0 and later.
- Bulkify all SOQL and DML; do not put either in loops. Use existing selectors,
  services, logging utilities, Custom Metadata, and test factories where
  applicable.
- Surface failures using the established error boundary. Do not add blanket
  catches, silent fallbacks, `System.debug()` logging, hardcoded IDs, URLs,
  credentials, or real personal data.
- Add ApexDoc to new or materially changed public contracts. Determine authors
  and dates from Git history when required; never invent them or list an AI
  tool as an author.
- Do not edit existing descriptions or user-facing text without user approval.
  Preserve the original wording before making an approved change.

## Validation and handoff

- Run the narrowest relevant local check first. Apex compilation and tests are
  org-dependent; run authenticated Salesforce CLI commands only through the
  approved VS Code host-terminal mechanism.
- Before any org operation, verify the explicit target is the existing
  `crm-arbeidsforhold` scratch org. Never access production or a
  production-backed Dev Hub. Other non-production orgs need fresh approval
  for the exact target and action.
- If the approved host-terminal mechanism is unavailable, report the exact
  blocked check and prerequisite. Do not claim Apex tests or deployment passed.
- Before commit, push, or PR, follow the repository's security-review gate when
  the change affects access, personal data, authentication, callouts, metadata
  access, or GitHub Actions.

Report the behavior changed, files touched, focused and broader checks with
their actual results, org-dependent blockers, and any red-zone decision needing
human review.

## Upstream reference

This repository-owned workflow was informed by Salesforce's
[Apex authoring skill](https://github.com/forcedotcom/sf-skills/tree/main/skills/platform-apex-generate).
Repository instructions and existing code remain authoritative.
