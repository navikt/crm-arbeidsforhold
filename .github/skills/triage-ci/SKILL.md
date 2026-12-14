---
name: triage-ci
description: Diagnose a GitHub Actions run and identify its first actionable failure without changing the repository or rerunning the workflow.
disable-model-invocation: true
---

Investigate the Actions run URL, run ID, or pull request supplied by the user.
If the run is ambiguous, ask with `ask_user`.

1. Use `gh run view` to identify the exact workflow, commit, failed job, and
   first failed step. Read only the relevant failed-job logs with
   `gh run view <run-id> --log-failed`.
2. Read the corresponding workflow and test configuration. Separate the
   original failure from downstream failures, log-summary noise, retries, and
   skipped jobs. Do not treat log volume or an Apex-related label as proof that
   the Jest job ran Apex.
3. If logs contain credentials, personal data, org identifiers, or other
   sensitive values, do not repeat them. Summarize the affected field and
   redact the value.
4. Do not edit files, rerun or cancel workflows, access Salesforce, or change
   secrets, permissions, or authentication. If the user asks for a fix, hand
   off to `/fix-ci` after reporting the diagnosis.

Report the run and job, first failing step, concise evidence, whether the
failure is a test defect or infrastructure/reporting issue, and one safe
reproduction command. Mark anything that could not be verified.
