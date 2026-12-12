---
slug: ci-scratch-org-offline-summary
status: in-progress
github-issues:
  - https://github.com/navikt/crm-arbeidsforhold/issues/1437
  - https://github.com/navikt/crm-arbeidsforhold/issues/1438
---

# Feature Specification: Offline CI summaries

## Scope Baseline

The offline workflow has three regression jobs: Windows, Ubuntu and macOS.
All three and the push-only classification job are in scope. Salesforce org
operations and other workflows are out of scope.

## User Scenarios & Testing

### User Story 1 - Understand a successful run (Priority: P1)

A contributor can see what each platform checked and the actual results.

**Independent test:** Run each supported job and compare its summary with its
test results.

1. **Given** a successful job, **when** its summary is opened, **then** each
   applicable check and its result are visible.
2. **Given** a PR on Ubuntu, **when** Node contracts are not run there,
   **then** the summary distinguishes that decision from a failure.

### User Story 2 - Diagnose a failed run (Priority: P1)

A contributor can identify the failing test and available diagnostics directly
in the affected job's summary.

**Independent test:** Supply failing test results and inspect the summary.

1. **Given** a failed test, **when** the job finishes, **then** its name and
   available diagnostic details are visible without opening the job log.
2. **Given** a failure before results are produced, **when** the summary is
   created, **then** unavailable details are identified explicitly.

### User Story 3 - Trust the results (Priority: P1)

A contributor can rely on the same failure gates and safe presentation on
every platform.

**Independent test:** Exercise failed commands, unavailable output and
untrusted test text.

1. **Given** a failing check, **when** reporting runs, **then** the job remains
   failed.
2. **Given** untrusted result text, **when** it appears in the summary,
   **then** markup is escaped and sensitive values are redacted.

### Edge Cases

- Setup fails before a test can run.
- A test fails before it produces its final counts.
- A test is deliberately skipped or not required for the event.
- Output is too large to include in full; omissions are explicit.
- A runner cannot check out the reporting script.

## Requirements

### Functional Requirements

- **REQ-001:** Publish a distinct summary for every executed Windows, Ubuntu
  and macOS regression job, including after failed checks.
- **REQ-002:** Show each applicable setup and test stage as passed, failed,
  cancelled, skipped or not run without inventing results.
- **REQ-003:** Show actual passed, failed and skipped counts where supplied by
  the test harness, and identify the applicable platform and shell.
- **REQ-004:** Show failed test names and available actionable diagnostics in
  the summary; explicitly state when diagnostics are unavailable or truncated.
- **REQ-005:** Explain that Ubuntu Node contracts are deliberately omitted on
  PRs because the separate fast-check job runs them.
- **REQ-006:** Preserve test exits, platform requirements, trigger conditions,
  summary isolation, permissions and existing CI gates.
- **REQ-007:** Escape untrusted markup and redact sensitive values, including
  encoded email addresses and URLs. Sanitize complete diagnostics before
  truncating or publishing them.
- **REQ-008:** If a successful test result is missing or invalid, report the
  reporting error and do not present it as a valid success.
- **REQ-009:** If checkout prevents reporting, publish a minimal explicit
  failure notice instead of claiming the job was successful.
- **REQ-010:** When the push-only classification job executes, report whether
  offline regression is required, unnecessary or could not be determined.

### Assumptions

- Counts describe harness assertions or Node tests as labelled, not Salesforce
  deployment or Apex coverage.
- Only information already produced by offline tests is used; no live org is
  accessed.

## Success Criteria

### Measurable Outcomes

- **SC-001:** All three executed platform jobs publish an identifiable
  summary for both successful and failing test scenarios.
- **SC-002:** Every applicable test stage is represented with an accurate
  status; no missing result is represented as a successful result.
- **SC-003:** Representative failed tests expose their names and diagnostic
  details directly in the summary.
- **SC-004:** Existing workflow gates and cross-platform regression coverage
  remain intact.
