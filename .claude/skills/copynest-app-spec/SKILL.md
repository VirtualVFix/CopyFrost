---
name: copynest-app-spec
description: >-
  Create, update or audit CopyNest whole-app and component specs, data flows, lifecycle diagrams, privacy boundaries and source-to-test traceability. Use for behavior documentation and gap analysis.
---

Read [the shared skill](../../../.agents/skills/copynest-app-spec/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Ask the owner with AskUserQuestion. A subagent returns the question to its caller.
- Authoring is the copynest-spec-author agent (opus, medium; sonnet for small edits); the independent audit is copynest-spec-reviewer.
- The `cl-spec` session owns docs/specs.
