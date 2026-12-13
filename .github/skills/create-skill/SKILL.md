---
name: create-skill
description: Create or extend a repository-owned Copilot skill when asked for a reusable workflow or a slash command.
disable-model-invocation: true
---

1. Read `AGENTS.md` and search `.github/skills/` for an existing skill that covers the workflow. Extend it only when the change belongs there; avoid duplicate names, including names already exposed by installed skills.
2. Identify the intended caller, expected outcome, arguments, and any actions requiring separate approval. Keep the workflow within existing repository and environment rules.
3. Use `.github/skills/<name>/SKILL.md`, not a `.prompt.md` file. Use a lowercase kebab-case name that matches the directory and a description that says when to use the skill.
4. For a manually invoked slash command, set `disable-model-invocation: true` and explain the arguments in the body. Omit the flag only if automatic invocation is intended.
5. Write the shortest workflow that preserves required checks, decisions, approval gates, and expected output. Link to existing instructions instead of duplicating them.
6. Update the Copilot command overview in `docs/operations/kommandoar.md` for a new slash command. Check the frontmatter and links, then verify discovery and a representative invocation in the intended Copilot harness without performing unapproved actions. State separately what was checked statically and what ran in the harness.
