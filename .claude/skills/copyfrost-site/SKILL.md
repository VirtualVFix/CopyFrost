---
name: copyfrost-site
description: >-
  Create, change, check, review or publish the CopyFrost web site: the product page, its texts, pictures and films, and the tutorial, answers and privacy pages. Use for "web page", "landing page", "site", "product video", "FAQ on the site" and GitHub Pages.
---

Read [the shared skill](../../../.agents/skills/copyfrost-site/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- A draft or a larger part belongs to a `copyfrost-site-curator` agent, the review to `copyfrost-site-reviewer`. The session that talks to the owner is the site manager and commits.
- Films are made by the session in the herdr tab `cl_media`. Reach it with SendMessage after checking the session list, and give it a brief file.
- Load `frontend-design:frontend-design` before you design. Where it and the guide differ, the guide wins.
- Ask the owner with AskUserQuestion before a push of `site` and before any change of the GitHub settings.
