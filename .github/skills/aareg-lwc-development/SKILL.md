---
name: aareg-lwc-development
description: Use when creating, changing, or debugging Lightning Web Components in this repository, including their Jest tests and Salesforce-facing behavior.
---

# Aa-registeret LWC development

## Before changing code

1. Read `CONTEXT.md`, the root `AGENTS.md`,
   `.github/instructions/salesforce-development.instructions.md`, the
   applicable LWC instructions, and any relevant surface guidance.
2. Confirm the component belongs to the main package and the correct domain,
   integration, or internal/external surface. Do not edit package-owned or
   reference-only content without explicit approval.
3. Check `git status`; inspect the component, its callers, nearby Jest tests,
   mocks, and existing shared utilities before choosing a pattern.
4. For behavior changes, use the observable component boundary and follow
   `.github/skills/tdd-salesforce/SKILL.md`.

## Implementation guardrails

- Keep state transitions and event contracts explicit. Prefer Salesforce base
  components and existing repository utilities over custom replacements.
- Use Salesforce base components' documented accessibility APIs, such as
  `label` and `alternative-text`; avoid redundant labels or ARIA that conflicts
  with the component's built-in semantics.
- Treat Apex, wire, URL, file, and user input as untrusted. Handle loading,
  empty, success, and error states deliberately; do not mask backend failures.
- Keep markup semantic and keyboard-operable. Preserve labels, focus behavior,
  and accessible error messaging. Avoid manual DOM mutation when a reactive
  template expresses the behavior.
- Keep tests focused on rendered output, user interaction, Apex or wire
  outcomes, and relevant error and accessibility behavior. Do not assert
  implementation details.
- Do not add dependencies or introduce a different UI framework for an LWC.
- Do not edit existing descriptions or user-facing text without user approval.
  Preserve the original wording before making an approved change.

## Validation

Run the focused Jest test first:

```sh
npm run test:unit -- -- --runInBand <path-to-test>
```

Then run the relevant broader local tests and formatting check. Jest does not
validate Apex compilation, Salesforce access, Flow behavior, or deployment.
Report those checks as org-dependent if they apply; do not claim they passed
without a completed command against the verified authorized scratch org.

## Upstream reference

This repository-owned workflow was informed by Salesforce's
[LWC development](https://github.com/forcedotcom/sf-skills/tree/main/skills/experience-lwc-generate)
and [accessibility review](https://github.com/forcedotcom/sf-skills/tree/main/skills/experience-accessibility-validate)
skills.
Repository instructions and the component's existing surface remain
authoritative.
