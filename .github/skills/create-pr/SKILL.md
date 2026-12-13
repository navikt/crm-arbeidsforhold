---
name: create-pr
description: Prepare and create a pull request using repository evidence and the required PR template.
disable-model-invocation: true
---

Create a pull request for the current branch when the user invokes this
command.

1. Invoke the `create-pull-request` skill. Confirm the branch, base, diff,
   related issue, and that the branch contains the intended changes only.
2. Read `.github/PULL_REQUEST_TEMPLATE.md` and `.github/PULL_REQUEST_TEMPLATE/`.
   If a template exists, preserve its headings, comments, checklist items, and
   order. Replace placeholders with verified facts.
3. Read the relevant test instructions, run feasible focused checks, and
   include each exact command and result. State clearly what was not run.
4. Do not rewrite history or force-push. If the branch is not committed or
   pushed, create the issue-specific commit and push it; stop rather than
   including unrelated working-tree changes. When an implementation skill
   delivered the work, it should normally create the commit and PR before
   handing back.
5. Create the PR with `gh` only after confirming the body and target are
   accurate. Do not merge it.

Before commit, push, and PR creation, state **Tenkt**. After each step, state
**Utført** with evidence and end with **Neste**. If the user says `neste` or
`next`, continue from the current PR-ready state without repeating completed
work.
