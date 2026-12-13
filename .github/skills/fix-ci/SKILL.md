---
name: fix-ci
description: Diagnose a GitHub Actions failure and make a minimal, verified fix when it is in repository scope.
disable-model-invocation: true
---

Investigate the Actions run URL, run ID, or pull request supplied by the user.
If the target is ambiguous, ask with `ask_user`.

1. Identify the exact failed job and step. Read its logs and workflow source;
   distinguish a code regression from a runner, service, or environment failure.
2. Do not cancel running jobs. Do not rerun workflows, deploy, access an org, or
   change secrets, permissions, or authentication configuration unless the
   user explicitly authorizes that exact action.
3. If the cause is a repository code defect, inspect the relevant instructions,
   add a focused regression test where appropriate, and make the smallest fix.
   Otherwise report the evidence and safe next step without inventing a code fix.
4. Run the narrowest local check that reproduces or validates the cause. Never
   claim an Actions run passed unless GitHub reports success.

Report the failing step, root cause or unresolved hypothesis, files changed,
exact validation results, and any blocked checks.
