---
name: post-merge
description: Safely finish post-merge cleanup, update related issues and specs, and prepare the next actionable issue.
disable-model-invocation: true
---

Run the repository's post-merge routine for the merged pull request supplied by
the user. If no PR number is supplied, identify the latest merged PR only when
the conversation makes it unambiguous; otherwise ask which PR to process.

Work only in `navikt/crm-arbeidsforhold`. Read the repository instructions and
the applicable workflow/specification guidance before making changes.

## Verify the merge and evidence

1. Use `gh` to confirm the PR is merged into `main`, capture its merge commit,
   changed files, linked issues, and final required-check results.
2. Do not infer completion from a merge alone. Check the PR body, issue
   acceptance criteria, reviewer feedback, and relevant specification.
3. If checks are pending or failed, report that and do not call the PR fully
   verified.

## Reconcile specifications and issues

1. Inspect only specifications and issues directly related to the PR.
2. Update a specification's status to `completed` only when all requirements
   in that specification are satisfied and supported by evidence. Preserve the
   repository's status vocabulary. Do not mark an umbrella specification
   complete while phases, decisions, or verification remain open.
3. Before editing existing specification prose, preserve its original content
   in the session workspace. Change only status or evidence that the user has
   asked to update; ask before rewriting existing descriptions or scope.
4. For each related issue, record the merge and relevant verification evidence.
   Close it only when every acceptance criterion is complete. Keep it open,
   identify the exact remaining work, and apply existing `needs-*` labels when
   human decisions or org validation remain.
5. Do not close an issue merely because it is linked to a merged PR. If its
   remaining status is unclear, leave it open and ask for clarification.

## Clean up safely

1. Check `git status`, the current branch, `main`, and `git worktree list`.
   Never stash, discard, reset, or overwrite user changes.
2. Fetch and prune remote-tracking refs. Fast-forward local `main` only when
   the working tree is clean and `main` is not checked out in another worktree.
3. Delete only the merged PR's local or remote head branch, and only after
   confirming its commits are in `origin/main` and it is not checked out in
   any worktree. Leave all unrelated, backup, or active branches untouched.
4. Do not create a branch for the next issue until its scope is understood.
   Prefer the next actionable issue by repository priority and dependencies.
   If it is blocked by an owner decision, record the blocker and select another
   clearly actionable issue; ask the user if the choice is ambiguous.

Finish with a concise report listing:

- merge and required-check status;
- issue and specification statuses, including any remaining acceptance
  criteria;
- branches/worktrees cleaned up and anything deliberately preserved;
- the next issue/branch started, or the exact blocker preventing that step.
