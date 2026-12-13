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
4. Do not create commits, rewrite history, force-push, or include unrelated
   working-tree changes. If the branch is not committed or pushed, stop and
   report the exact prerequisite rather than doing it implicitly.
5. Create the PR with `gh` only after confirming the body and target are
   accurate. Do not merge it.

Report the PR link, branch, checks, and any outstanding acceptance criteria.
