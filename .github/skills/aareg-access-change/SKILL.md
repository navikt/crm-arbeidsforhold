---
name: aareg-access-change
description: Use when changing or assessing Salesforce permission sets, object or field access, sharing rules, public groups, record visibility, or Experience Cloud access in this repository.
---

# Aa-registeret Salesforce access changes

Access changes are red-zone work. This workflow does not authorize an access
change, deployment, permission assignment, or org operation.

## Before changing access

1. Read `CONTEXT.md`, the root `AGENTS.md`,
   `.github/instructions/salesforce-development.instructions.md`, the metadata
   instructions, and relevant access-control ADRs. For Admin record
   visibility, follow
   `docs/adr/0010-synlegheit-i-admin-med-public-groups-og-sharing-rules.md`.
2. Confirm source ownership and inspect `git status`. Read the exact
   permission set, object/field metadata, group, sharing rule, and consuming
   surface before proposing changes.
3. Identify the user/persona, records and fields, operation, business purpose,
   and minimum access required. If any of these are unclear, stop and ask for
   clarification rather than broadening access.
4. Confirm metadata names and references from checked-in source. Do not invent
   permissions, fields, groups, sharing targets, or Salesforce IDs.

## Security guardrails

- Apply least privilege. Do not use `View All`, `Modify All`, `View All Data`,
  `Modify All Data`, system-mode Apex, or role hierarchy to bypass the
  repository's access model.
- For the Admin sharing model, use public groups and criteria-based sharing
  rules as defined in ADR-0010. Do not share through roles or include bosses
  in groups.
- Keep object access, FLS, Apex class access, record sharing, and
  Experience Cloud visibility distinct; one does not imply the others.
- Do not add permissions just to satisfy a deployment error. Identify the
  dependency and obtain explicit owner/security review.
- Preserve existing descriptions and user-facing text. Get user approval and
  retain the original wording before changing it.
- If the request is to find exploitable vulnerabilities, invoke the
  `security-review` skill first and do not perform a direct security review.

## Review and validation

- Require human review by the relevant product/access owner before commit or
  deployment. Apply the repository's security-review gate before commit, push,
  or PR when access control or metadata visibility changes.
- Add or update a focused test for observable access behavior where possible.
  Static inspection alone does not prove record visibility.
- Run org-dependent validation only through the approved VS Code host-terminal
  mechanism and only after verifying the target is the existing
  `crm-arbeidsforhold` scratch org. Never access production or a
  production-backed Dev Hub. Other non-production orgs need fresh approval
  for the exact target and action.
- Metadata deletion or renaming requires the full runbook and separately
  approved SIT2 verification; Team Platforce performs production verification.

Report the persona, intended access, metadata changed, evidence and checks,
remaining uncertainty, and the human review still required. Never claim access
is correct without verification evidence.

## Upstream reference

This repository-owned workflow was informed by Salesforce's
[permission set generation skill](https://github.com/forcedotcom/sf-skills/tree/main/skills/platform-permission-set-generate).
Repository ADRs and access boundaries are authoritative.
