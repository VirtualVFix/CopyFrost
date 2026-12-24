---
name: copynest-native-review
description: >-
  Compare the real CopyFrost macOS app with the approved design. Use for "compare the app to the design", native screenshot evidence review or a product desktop walkthrough.
---

Read [the shared skill](../../../.agents/skills/copynest-native-review/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Ask the owner with AskUserQuestion. A subagent returns the question to its caller.
- Live capture is the copynest-ui agent through `scripts/guest_check.py`; the independent comparison is the copynest-native-reviewer agent, which reads saved evidence only.
