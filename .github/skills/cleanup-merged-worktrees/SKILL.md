---
name: cleanup-merged-worktrees
description: Review Git worktrees and remove only a specific clean, merged worktree after explicit user confirmation.
disable-model-invocation: true
---

Review worktrees using `npm run worktree:status`. The status report is
read-only and identifies only potential candidates; it does not prove that a
PR is merged, that a worktree is no longer needed, or that its branch can be
deleted.

1. Refresh the relevant Git references only if the user has authorized that
   network operation. Never access a Salesforce org.
2. For each proposed candidate, verify its exact path and branch, confirm its
   PR is merged or the branch is otherwise intentionally disposable, and
   inspect whether the worktree has any staged, unstaged, or untracked changes.
3. Preserve the current worktree, dirty worktrees, locked worktrees, detached
   worktrees, active branches, and any path whose owner or purpose is unclear.
   Do not infer safety from a clean working tree or local ancestry alone.
4. Before any removal, use `ask_user` to show the exact path and branch and
   request confirmation for that individual worktree. Without confirmation,
   provide a preview only.
5. Remove only the confirmed worktree. Do not delete its branch unless the
   user separately confirms that exact branch deletion. Never run broad prune,
   wildcard, recursive-delete, reset, or checkout commands.

Report each candidate as retained, removed with confirmation, or blocked, and
include the reason. Never silently discard work.
