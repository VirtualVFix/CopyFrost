---
name: copynest-spec-review
description: >-
  Audit CopyNest and CopyFrost specifications for errors, omissions and drift. Use for "review the specs", any app review, or after a batch of spec edits.
---

Read [the shared skill](../../../.agents/skills/copynest-spec-review/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Ask the owner with AskUserQuestion. A subagent returns the question to its caller.
- The independent pass is the copynest-spec-reviewer agent. It has no shell, so pass it the output of `python3 -B scripts/check_specs.py --review` and the changed-file list.
- The design authority is docs/ui/studio.html, docs/specs/*.json and docs/ui/studio/updates.md; the newest decision wins.
