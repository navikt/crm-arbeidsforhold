---
name: aareg-security-review
description: Run a defensive, read-only security review of a specified repository scope.
disable-model-invocation: true
---

Review the repository scope or change supplied by the user. This is read-only
unless the user separately requests fixes.

1. Invoke the `security-review` skill first. Do not perform the review before
   invoking it.
2. Review only the requested scope and report substantiated vulnerabilities,
   not speculative hardening suggestions. Do not access Salesforce orgs or
   reproduce exploitation against a target.
3. Use this findings table, with exactly these severity indicators:

| # | Severity | File | Lines | Vulnerability | Confidence |
|---|----------|------|-------|---------------|------------|

Use 🔴 CRITICAL, 🟠 HIGH, 🟡 MEDIUM, or ⚪ LOW in each finding row. If there are
no findings, keep the header and state that no substantiated vulnerabilities
were found.
4. If findings exist, use `ask_user` to offer: fix highest severity, fix all,
   or commit a summary. Do not implement fixes unless the user chooses one.
