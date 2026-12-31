---
name: copyfrost-site-step
description: >-
  Use when a change of the CopyFrost website is more than a word, a picture or a wrong fact: a new behavior, scene, section, style, event or animation, a fix of a fault, a website package, or a website review that said HOLD. Goes from the brief over tests, building, simplify, checks and review to the merge. For how to write a page use copyfrost-site.
---

Read [the shared skill](../../../.agents/skills/copyfrost-site-step/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- The session that talks to the owner is the site manager. It writes the brief and starts the agents with the Agent tool: `copyfrost-site-curator`, `copyfrost-site-tests`, `copyfrost-site-film`, `copyfrost-site-reviewer`. An agent that was added after the session started isn't in its list yet. Start `general-purpose` with the model of the delivery guide then, and tell it to read the agent file first.
- A change that one session can hold in its head doesn't need a curator. The site manager builds it, and the tests and the review still come from others.
- Reach the manager session with SendMessage for the merge, and give it the commit ids, the verdicts and the last line of `check.cjs`.
- For a fault use `superpowers:systematic-debugging` before step 3, so that the test shows the cause and not the effect.
