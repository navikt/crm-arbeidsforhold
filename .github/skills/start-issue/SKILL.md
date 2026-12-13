---
name: start-issue
description: Understand and implement a repository issue with its specification, tests, and safe Git workflow.
disable-model-invocation: true
---

Start work on the issue number supplied by the user. If it is missing or the
issue is ambiguous, ask with `ask_user`.

1. Read the issue, comments, linked specification, relevant repository
   instructions, and the nearest implementation and tests.
2. Identify acceptance criteria, package boundaries, red-zone concerns, and
   dependencies. If a human decision or approval blocks the work, document the
   blocker and do not guess.
3. Check `git status` and worktrees. Preserve all existing changes. Create an
   issue-specific branch from current `origin/main` only when safe; use a
   separate worktree or stop if the current worktree is dirty.
4. Implement only the requested scope. Use the applicable TDD skill for
   behavior changes, and run the narrowest relevant check before broader
   validation.
5. Update the issue and directly related specification with evidence. Do not
   close the issue while any acceptance criterion or required human/org
   verification remains incomplete.
6. Follow the Salesforce org rules in `AGENTS.md`. Never access production;
   verify the explicit target before any authorized scratch-org operation.
7. After implementation is green, apply the two-axis review before delivery.
8. Commit only the issue-specific changes with a conventional commit and the
   required Copilot co-author trailer.
9. Push the branch and create a pull request against `main` unless the issue
   is blocked, the working tree contains unrelated changes, or a required
   human/org action is incomplete.
10. Before changing files, state **Tenkt**. At each major phase boundary,
    state **Utført** with evidence and end with **Neste**. If the user says
    `neste` or `next`, continue the existing issue/branch and do not restart
    issue discovery or ask for the issue number again.

Finish with the issue status, files changed, checks run, PR link, and exact
remaining blockers. Never report a deployment or org test as passed unless
the command actually completed successfully.
