---
name: copyfrost-step
description: >-
  Deliver one authorized CopyFrost Swift change: scoped ownership, red and green tests, independent review, guest evidence, handoff. Use for "implement this", "fix this bug", a package assignment, a fix cycle or a review HOLD.
---

Read [the shared skill](../../../.agents/skills/copyfrost-step/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Ask the owner with AskUserQuestion. A subagent returns the question to its caller.
- Roles are the agents in `.claude/agents`, started with the Agent tool: copyfrost-curator, copyfrost-tests, copyfrost-implementer, copyfrost-reviewer, copyfrost-privacy. Talk to other sessions with SendMessage.
- The package lives in `~/projects/CopyFrost-worktrees/<package>` on `claude/<package>`. The curator commits there each time a change is finished; the manager merges it into `dev` and pushes `dev`. Neither asks first.
- Guest runs go through `scripts/guest_check.py`: fast check per package, `full` per batch.
- One review pass per batch, a second only on a HOLD.
