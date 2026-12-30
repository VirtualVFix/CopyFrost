---
name: copyfrost-site-film
description: >-
  Make or change the moving pictures of the CopyFrost web site: the silent opening of the page, the film for the App Store and for sharing, their captions, music and sounds. Use for "video", "film", "opening", "motion", "loop", "trailer", "App Store preview", "music" and "sounds".
---

Read [the shared skill](../../../.agents/skills/copyfrost-site-film/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- The owner keeps two sessions for films in the herdr tab `cl_media`: one of Claude for the picture, one of Codex for music and sounds. When they run, give each a brief file and reach them by message. When they don't, use a `copyfrost-site-film` agent.
- Codex reads its brief from a file in `reports/`, and writes there. The picture side puts the sound under the film.
- Rendering runs for many minutes. Start it in the background and go on with something else.
