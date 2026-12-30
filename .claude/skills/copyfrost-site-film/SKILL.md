---
name: copyfrost-site-film
description: >-
  Make, change or rebuild the moving pictures of the CopyFrost website: the silent opening of the webpage and the films of its tour for the App Store and for sharing, with their captions. Use for "video", "film", "opening", "motion", "loop", "trailer", "App Store preview", "render" and "encode". For songs and sounds use copyfrost-site-music.
---

Read [the shared skill](../../../.agents/skills/copyfrost-site-film/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- The owner keeps two sessions for films in the herdr tab `cl_media`: one of Claude for the picture, one of Codex for music and sounds. When they run, give each a brief file and reach them by message. When they don't, use a `copyfrost-site-film` agent.
- Codex reads its brief from a file in `reports/`. The picture side puts the sound under the film.
- Rendering runs for many minutes. Start it in the background and go on with something else.
