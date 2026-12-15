---
slug: p360-f2-validation-status
status: completed
jira-epic: CRMAAREG-83
jira-user-story: CRMAAREG-89
jira-subtask: CRMAAREG-100
github-issue: 1006
---

# P360 F2 validation status

> Historical F2 slice: the transport and adapter boundaries described below
> are not a statement of today's implementation. See the
> [P360 technical overview](../../docs/integrations/p360/teknisk-oversikt.md)
> for current source and the limits of environment verification.

## Current implementation status

The P360 F2 skeleton boundaries are implemented and focused-test validated. The code intentionally stops before the unresolved external P360/SIF transport contract.

## Verified boundaries

- Application and Agreement domain services return the bounded typed ID contexts described below; full archive-field loading remains outside this slice.
- Archive orchestrator validates required Application context and supports a mock-compatible injected-adapter path.
- Application domain service returns a typed internal context containing the verified `Application__c.Id`.
- Agreement domain service returns a typed internal context containing the verified `Agreement__c.Id`.
- Archive adapter validates request and external ID before transport, then stops at its explicit unresolved-contract boundary.
- Stub archive adapter returns controlled local responses without callouts.
- RPC client stops at the unresolved transport boundary.
- Command/result objects preserve internal use-case context.
- Temporary archive and RPC DTO wrappers survive JSON round-trip serialization.
- Test factory provides minimum-access users and request/response builders.
- Exception hierarchy is verified through runtime type relationships.

## Validation evidence

- Scratch org: `crm-arbeidsforhold`
- Full focused test run: `707RR00001XXAp3`
- Result: 22 passed, 0 failed

This run is the historical completion evidence for the F2 boundary. Newer P360 tests are maintained through the `P360` Apex test suite and have separate run evidence.

Source and live Jira reconciliation on 2026-11-05 confirmed F2 and all twelve subtasks remain complete for this bounded scope. Class names match the implementation. No org was accessed or new Apex test run during this reconciliation; the historical 22/22 result is not fresh validation.

## Remaining implementation blockers

- Environment-confirmed P360/SIF wire contract for the implemented DTOs.
- Endpoint and RPC envelope.
- Auth header and Entra audience/scope contract.
- Mapping between Salesforce Application/Agreement and P360 case/document model.
- External error codes, duplicate semantics and retry recovery. Internal idempotency keys and the first archive-job creation slice are implemented.

## Rule

Do not replace the controlled transport boundary with guessed RPC behavior. Continue with tests and internal boundaries until the external contract is confirmed. P360 reference fields not present in the target-org schema remain outside this domain slice.
