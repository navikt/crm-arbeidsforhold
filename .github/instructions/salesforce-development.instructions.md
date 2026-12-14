---
applyTo: "force-app/**"
---

# Salesforce development quality

These are shared quality gates for all Salesforce changes in this repository.
Follow the root `AGENTS.md`, package-specific `AGENTS.md`, and file-type
instructions as well; this file does not override them.

## Design and delivery

- For design-sensitive changes, assess the impact on Trusted, Easy, and
  Adaptable from the root `AGENTS.md`. State the important trade-off and the
  evidence behind the choice.
- Prefer the smallest cohesive change that preserves public contracts and
  fits the existing architecture. Do not add layers, frameworks, or patterns
  without a concrete responsibility they serve.
- Keep changes small and feedback fast: run deterministic local checks first,
  add focused behavior tests, and preserve the repository's review and
  deployment gates. Do not trade security, reliability, accessibility, or
  recovery for a faster release.
- Apply DORA's five delivery metrics at the application/team level:
  change lead time, deployment frequency, failed deployment recovery time,
  change fail rate, and deployment rework rate. They are improvement signals,
  not per-change scores or targets. Never infer or claim a metric without
  measured delivery data. See
  [DORA's metrics guide](https://dora.dev/guides/dora-metrics/).

## Anti-pattern and risk check

Before calling an implementation complete, check the relevant risks:

- Apex: unbounded work, SOQL/DML in loops, hidden privilege escalation,
  swallowed failures, hardcoded IDs/URLs/secrets, or an inappropriate
  transaction boundary.
- Flows: unclear entry criteria, repeated updates or recursion, missing fault
  handling, unbounded record work, or duplicated business rules.
- Integrations: transport mixed into domain logic, retries without an
  idempotency contract, missing timeout/failure classification, or sensitive
  request/response data in logs.
- UI: inaccessible interactions, conflicting ARIA, manual DOM mutation where
  reactive rendering is appropriate, or masked loading/error states.
- Metadata: unverified API names or dependencies, accidental changes to
  user-facing descriptions, or edits outside this repository's ownership.

Do not treat this list as a substitute for the applicable specialist
instructions, threat review, or human approval.

## Evidence

- Validate the behavior at the narrowest meaningful seam, then run relevant
  broader local checks. Use org-dependent validation only under the
  repository's org-safety rules.
- Report the exact checks and outcomes. Distinguish local evidence from
  org, deployment, access, and live-integration evidence; do not claim a
  result that was not observed.
