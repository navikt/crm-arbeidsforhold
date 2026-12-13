---
name: update-issue
description: Reconcile one GitHub issue and its specification against verified implementation and test evidence.
disable-model-invocation: true
---

Audit the GitHub issue number supplied by the user. This is a status-only task:
do not change product code.

1. Read the issue, comments, linked PRs, acceptance criteria, and directly
   related specification. Check actual merge and test evidence rather than
   relying on status claims.
2. Report each acceptance criterion as complete, incomplete, or blocked, with
   its evidence or exact remaining work.
3. Update the issue comment and existing labels only when the evidence supports
   the change. Close it only when every acceptance criterion is complete.
   Keep it open for pending human decisions, org verification, or follow-up
   work.
4. Change a specification status only when its full scope is satisfied. Do not
   rewrite descriptions or scope. Before editing existing specification text,
   preserve the original in the session workspace and ask before prose changes.
5. Do not access a Salesforce org unless the applicable authorization and
   approved terminal requirements are met. Never access production.

Finish with the issue state, specification state, evidence, and remaining
blockers. Do not infer completion from a merged PR alone.
