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
4. Ask with `ask_user` which candidate to use.
5. After selection, continue end-to-end: create an issue-specific branch,
   implement only the selected scope using the applicable TDD skill, run
   focused and relevant broader validation, review the result, commit, push,
   and create a pull request.
6. Stop and report the exact blocker instead of guessing if the issue requires
   a human decision, external owner, production work, org approval, or another
   unavailable prerequisite.
7. Do not close the issue while acceptance criteria or required verification
   remain incomplete.
8. Communicate before meaningful phases and after phase boundaries using
   **Tenkt**, **Utført**, and **Neste**. If the user says `neste` or `next`,
   continue from the selected issue without repeating candidate search.

If no issue is demonstrably ready, say so and list the specific blockers rather
than choosing an unrelated task.
