---
name: copyfrost-localize
description: >-
  Review CopyFrost English UI copy, ask which languages to translate when UI text is added or renamed, or prepare and verify a localization or release. Use for new labels, hints, accessibility text, "translate", wording checks and fallback gaps.
---

Read [the shared skill](../../../.agents/skills/copyfrost-localize/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Ask the owner with AskUserQuestion. A subagent returns the question to its caller. Ask before editing tests or implementation.
- Authorized translations go to the copyfrost-translator agent, the independent check to copyfrost-language-reviewer. Guest runs go through `scripts/guest_check.py`.
