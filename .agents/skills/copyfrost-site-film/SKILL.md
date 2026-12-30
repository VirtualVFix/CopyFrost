---
name: copyfrost-site-film
description: Make or change the moving pictures of the CopyFrost website - the silent opening of the page, the film for the App Store and for sharing, their captions, music and sounds. Use for "video", "film", "opening", "loop", "trailer", "App Store preview", "music" and "sounds".
---

Read AGENTS.md, CLAUDE.md, docs/engineering/site-film.md and docs/engineering/site-style.md, then the README in `media-src/` of the site worktree. Briefs are in docs/prompts/site.md. Decide if the task is a small change of a film, a new film, or only its sound.

1. Write down the moment that changes, in seconds, and what the viewer should think there.
2. Timeline first. Change the times in `timeline.cjs` of the scene and write its events again. Send the timeline to the owner of the sound before anything is rendered.
3. Use the pictures of the app in `shared/app/`. Missing ones come from `scripts/site_pictures.py`. Rows that move are set again as text after the real ones, with the thin line between them.
4. Render single frames and look at them. Then only the part that changed. No more than two render jobs at once, because other sessions use this Mac.
5. Look at a sheet with two frames for each second, at the seam of the opening, and at the screenshot: the eye of the fox turns green once, when it arrives.
6. First the beat, then the film, then the song. The film is a table of beats with a tempo that never bends, every action stands on one, and the music has one chord for each bar. Follow the part Sound in [the film guide](../../../docs/engineering/site-film.md). Make several different tracks for the owner before you fit one to a film, and play them with the silent film on a local page, from the start at every switch, without rendering a video for each. Say plainly that nobody has listened yet.
7. Encode inside the limits of the guide, write poster and captions, and give the page its new description of the opening.
8. Run `site.py check` for the page that uses the film. Play it once in the browser at 1440 and 390 px.
9. Sources and scores are kept in `media-src/`, so that the next change starts from them. The branch `site` gets only the video files the webpage plays, and only after the owner's word.
