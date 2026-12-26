---
name: copyfrost-ui-spec
description: >-
  Create, update or audit CopyFrost screen and element specs, design studio examples, control trees and workflow diagrams. Use for design documentation, prototype work and design questions.
---

Read [the shared skill](../../../.agents/skills/copyfrost-ui-spec/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Ask the owner with AskUserQuestion. A subagent returns the question to its caller.
- In a Claude setup the `cl-spec` session (agent copyfrost-spec-author) owns docs/specs and docs/ui/studio*. Other sessions send it design questions with SendMessage.
- The design authority is docs/ui/studio.html, docs/specs/*.json and docs/ui/studio/updates.md; the newest decision wins.
