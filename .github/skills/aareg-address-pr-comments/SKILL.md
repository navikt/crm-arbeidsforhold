---
name: aareg-address-pr-comments
description: Resolve actionable review feedback on the active pull request with focused fixes and verification.
disable-model-invocation: true
---

Address review feedback on the active pull request.

1. Invoke the `address-pr-comments` skill and follow its refresh procedure.
2. Read every unresolved review thread and actionable review comment before
   editing. Group related requests and make only the smallest changes needed.
3. If feedback is unclear or conflicts with the specification, ask with
   `ask_user` rather than guessing.
4. Run the focused checks for the changes. Resolve only threads that were
   addressed or deliberately answered; leave blocked or unanswered threads
   open.

Summarize addressed, intentionally unchanged, and remaining comments, plus
validation evidence.
