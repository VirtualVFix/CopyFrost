---
name: copyfrost-site
description: >-
  Create, change, check, rebuild, review or publish the CopyFrost website: the product page and its tour, its texts and app pictures, and the tutorial, answers and privacy pages. Use for "webpage", "website", "landing page", "site", "tour", "FAQ on the site", "publish the site" and GitHub Pages. For the opening and films use copyfrost-site-film, for songs and sounds copyfrost-site-music.
---

Read [the shared skill](../../../.agents/skills/copyfrost-site/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Make a correction yourself. A new scene, a section or a larger part belongs to a `copyfrost-site-curator` agent, the review to `copyfrost-site-reviewer`. The session that talks to the owner is the site manager and commits.
- Load `frontend-design:frontend-design` before you design a new part. Where it and the style guide differ, the style guide wins.
- Ask the owner before a push of `site` and before any change of the GitHub settings.
