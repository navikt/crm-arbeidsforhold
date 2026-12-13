---
name: aareg-metadata-development
description: Use for Salesforce metadata changes in this repository that are not primarily Apex, LWC, Flow, data-model, or access-control work; includes apps, tabs, layouts, pages, labels, translations, reports, and related configuration.
---

# Aa-registeret Salesforce metadata development

Use the repository's metadata patterns and ownership boundaries. This skill
does not authorize deployment, deletion, renaming, or org access.

## Route to a specialist when

- The main change is an object, field, relationship, validation rule, or
  Custom Metadata definition: use `aareg-data-model-change`.
- The change is a Flow: use `aareg-flow-development`.
- The change grants or changes access, sharing, or visibility: use
  `aareg-access-change`.
- The change is Apex or LWC source: use the corresponding development skill.
- The task needs an org operation: use `aareg-org-operations`.
- The metadata implements an external integration contract: use
  `aareg-integration-development`.

This skill covers other owned metadata, including apps, tabs, page layouts,
Lightning pages, record types, custom labels and translations, reports,
report types, and similar configuration.

## Before changing metadata

1. Read `CONTEXT.md`, the root `AGENTS.md`, the metadata instructions, and
   `.github/instructions/salesforce-development.instructions.md`.
2. Check `git status` and verify the exact metadata path and owning package.
   Read `.copilot/reference-only.instructions.md` before touching an uncertain
   boundary. Never edit package-owned directories without explicit approval.
3. Inspect the target metadata, its references and consumers, relevant tests,
   and nearby examples. Confirm API names and type-specific XML requirements
   from checked-in source or current Salesforce documentation; do not invent
   fields or Metadata API structure.
4. Clarify intended behavior and dependencies before editing. Preserve API
   names, descriptions, labels, and user-facing text unless the user approves
   a text change; retain the original wording before an approved change.

## Change and validation guardrails

- Make the smallest coherent metadata change and preserve source format,
  existing contracts, and API versions.
- Check dependencies across Apex, LWC, Flow, permissions, reports, and other
  metadata. Do not make unrelated permission changes to resolve a deployment
  error.
- Deletion or renaming requires the repository's cleanup runbook and
  verification gates. A preview is not authorization to execute either.
- Run local checks first. For org validation, follow
  `aareg-org-operations`; never deploy or retrieve merely to make local XML
  appear valid.
- Apply the shared Trusted/Easy/Adaptable and DORA guidance in
  `.github/instructions/salesforce-development.instructions.md`.

Report the metadata types and behavior affected, checks actually completed,
org-dependent blockers, and any human review still required.

## Upstream reference

This repo-owned workflow selectively adapts ideas from
[Salesforce's sf-skills](https://github.com/forcedotcom/sf-skills/tree/main).
Repository instructions, checked-in metadata, and ownership boundaries are
authoritative.
