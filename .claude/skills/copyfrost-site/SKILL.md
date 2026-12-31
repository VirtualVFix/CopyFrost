---
name: copyfrost-site
description: >-
  Create, change, check, rebuild, review or publish the CopyFrost website: the product page and its tour, its texts and app pictures, and the tutorial, answers and privacy pages. Use for "webpage", "website", "landing page", "site", "tour", "FAQ on the site", "publish the site" and GitHub Pages. For the opening and films use copyfrost-site-film, for songs and sounds copyfrost-site-music.
---

Read [the shared skill](../../../.agents/skills/copyfrost-site/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Make a correction yourself. Everything larger goes through `copyfrost-site-step`, with `copyfrost-site-tests`, `copyfrost-site-curator` and `copyfrost-site-reviewer`. The session that talks to the owner is the site manager.
- Load `frontend-design:frontend-design` before you design a new part. Where it and the style guide differ, the style guide wins.
- Ask the owner before a push of `site` and before any change of the GitHub settings.
