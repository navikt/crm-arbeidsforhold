---
name: next-issue
description: Find the next actionable repository issue using acceptance criteria, blockers, dependencies, and ownership evidence.
disable-model-invocation: true
---

Find an actionable issue in `navikt/crm-arbeidsforhold`. Use `gh issue list`
and read candidate issues, linked specifications, and relevant comments.

1. Exclude issues already closed, blocked on human decisions, external owners,
   production work, or an org operation that lacks the required approval.
2. Do not treat labels or issue age alone as evidence that work is ready.
   Check for testable acceptance criteria, package ownership, dependencies,
   and whether the work can be completed in this repository.
3. Rank only a small set of ready candidates. For each, report its issue link,
   expected outcome, prerequisites, risk/verification needs, and why it is
   actionable now.
4. Do not update issues, create a branch/worktree, start implementation, or
   close anything. Ask with `ask_user` if the user wants to select a candidate.

If no issue is demonstrably ready, say so and list the specific blockers rather
than choosing an unrelated task.
