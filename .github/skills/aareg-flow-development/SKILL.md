---
name: aareg-flow-development
description: Use when creating, changing, or debugging Salesforce Flow metadata in this repository.
---

# Aa-registeret Flow development

## Before changing a Flow

1. Read `CONTEXT.md`, the root `AGENTS.md`,
   `.github/instructions/salesforce-development.instructions.md`, the
   metadata instructions, and relevant architecture or domain guidance.
2. Confirm the Flow's source path and package ownership. Read the existing
   Flow, its caller or triggering metadata, related subflows, and nearby tests
   before editing.
3. Check `git status` and preserve unrelated work. Keep the change limited to
   the requested behavior; do not activate or deploy a Flow as an incidental
   part of editing its source.
4. Clarify ambiguous entry criteria, execution timing, record scope, fault
   behavior, or user-facing outcomes before encoding them.

## Design and change guardrails

- State the Flow type, entry conditions, transaction context, records it may
  read or change, and expected success and fault outcomes.
- Keep entry criteria explicit. Reuse an existing subflow or shared business
  rule when appropriate instead of duplicating logic in another Flow.
- Check for recursion, unintended repeated updates, ordering dependencies,
  bulk behavior, and fault paths. Do not silently drop failures.
- Preserve existing Flow API names, descriptions, labels, and user-facing
  wording unless the user approves a change. Keep a copy of existing wording
  before an approved edit.
- Treat access, personal data, callouts, and metadata visibility as red-zone
  decisions requiring human review.
- Do not rely on external MCP generation workflows that are not installed and
  authorized in this repository. Work from checked-in metadata and local
  project conventions.

## Validation and handoff

- Add or update a focused behavioral test when the affected behavior has an
  executable seam. Use the repository's TDD workflow.
- Use local checks first. Flow metadata validation may require an authenticated
  Salesforce org; run it only through the approved VS Code host-terminal
  mechanism and only after verifying the explicit target is the existing
  `crm-arbeidsforhold` scratch org.
- Never access production or a production-backed Dev Hub. Any other
  non-production org requires fresh approval of the exact target and action.
- If org validation cannot run, say so plainly and identify the prerequisite.
  Do not treat XML inspection as proof that a Flow deploys or behaves correctly.

Report the changed Flow behavior, affected metadata, checks and their actual
results, unresolved behavior decisions, and required human review.

## Upstream reference

This repository-owned workflow was informed by Salesforce's
[Flow generation skill](https://github.com/forcedotcom/sf-skills/tree/main/skills/automation-flow-generate).
Its MCP-only generation and XML constraints are not adopted; repository rules
and checked-in Salesforce metadata are authoritative here.
