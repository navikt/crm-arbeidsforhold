---
name: review-pr
description: Review a pull request against repository standards and its originating specification.
disable-model-invocation: true
---

Review the pull request number supplied by the user. This is read-only unless
the user separately asks for fixes.

1. Invoke the `code-review-two-axis` skill before reviewing.
2. Confirm the PR, base branch, merge base, changed files, and originating
   issue/specification. Read applicable `AGENTS.md` and scoped instructions.
3. Review standards and specification coverage separately. Prioritize
   actionable correctness, access-control, privacy, reliability, and test
   findings; distinguish confirmed defects from judgement calls.
4. Do not modify files or resolve review threads during this review.

Report findings first, ordered by severity, with file links and concise
evidence. State checks run, checks blocked, and residual risks. If no findings
are supported, say so plainly.
