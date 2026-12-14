---
name: aareg-data-model-change
description: Use when changing Salesforce objects, fields, relationships, validation rules, or custom metadata definitions in this repository.
---

# Aa-registeret Salesforce data model changes

## Before changing metadata

1. Read `CONTEXT.md`, the root `AGENTS.md`,
   `.github/instructions/salesforce-development.instructions.md`, the
   metadata instructions, and relevant architecture decisions.
2. Confirm the target metadata is owned by this repository and is not
   package-owned or reference-only. Do not edit dependency directories without
   explicit approval.
3. Check `git status`; read the target object, related fields, references,
   labels/translations, permission sets, automation, and tests that depend on
   the schema.
4. Establish the exact API name, type, relationship, requiredness, and intended
   behavior from repository metadata or an approved source. Do not infer or
   invent Salesforce APIs, fields, IDs, or dependency capabilities.

## Change guardrails

- Prefer the smallest schema change that satisfies the requirement. Preserve
  deployed API names and existing public contracts; renames require an
  approved migration plan and runbook.
- Follow repository naming, label, translation, and source-format patterns.
  Check relationship constraints, formula/read-only behavior, and downstream
  Flow, Apex, LWC, report, and permission-set usage.
- Do not change existing descriptions or user-facing text without user
  approval. Before an approved edit, preserve the original wording.
- Treat Custom Metadata Types (`__mdt`) separately from business-record
  objects, even though both use a `CustomObject` XML root. Inspect the type,
  field, and record files in their existing locations; do not copy regular
  object elements such as `sharingModel`, `nameField`, or `deploymentStatus`
  into a Custom Metadata Type.
- For Custom Metadata relationships and record values, follow the local
  `__mdt` examples and verify type-specific Metadata API constraints. Do not
  model a Custom Metadata relationship as an ordinary Lookup field.
- When changing an existing validation rule, read its current formula and
  distinguish a requested replacement from an additive condition. Clarify
  ambiguous wording before editing. Follow the local XML pattern; do not apply
  generic serialization advice without checking the repository and current
  Metadata API requirements.
- Do not silently rewrite an existing validation rule's description or error
  message. Get approval for copy changes and preserve the original wording
  before an approved edit.
- Keep access changes separate and follow
  `.github/skills/aareg-access-change/SKILL.md` for CRUD/FLS, sharing, or
  Experience Cloud visibility.
- For deletion or renaming, stop unless the required cleanup runbook lists
  affected API names, approvals, scripts, rollback, and verification evidence.
  Follow `.github/skills/metadata-cleanup-check/SKILL.md`; preflight is not
  authorization to execute the change.

## Validation and handoff

- Update focused tests for behavior affected by the schema change and follow
  the repository TDD workflow where an executable seam exists.
- Run local checks first. Metadata deploy preview is org-dependent and must
  use the approved VS Code host-terminal mechanism after verifying the explicit
  target is the existing `crm-arbeidsforhold` scratch org.
- Never access production or a production-backed Dev Hub. Other
  non-production orgs require fresh approval of the exact target and action.
- Report blockers honestly; local XML checks do not prove org compilation,
  packageability, or runtime behavior.

## Upstream reference

This repository-owned workflow was informed by Salesforce's
[custom object](https://github.com/forcedotcom/sf-skills/tree/main/skills/platform-custom-object-generate),
[custom field](https://github.com/forcedotcom/sf-skills/tree/main/skills/platform-custom-field-generate),
[validation rule](https://github.com/forcedotcom/sf-skills/tree/main/skills/platform-validation-rule-generate),
and [Custom Metadata Type](https://github.com/forcedotcom/sf-skills/tree/main/skills/platform-custom-metadata-type-generate)
skills. Repository instructions and existing metadata remain authoritative.
