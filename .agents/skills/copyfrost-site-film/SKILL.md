---
name: copyfrost-site-film
description: Make, change or rebuild the moving pictures of the CopyFrost website - the silent opening of the webpage and the films of its tour for the App Store and for sharing, with their captions. Use for "video", "film", "opening", "motion", "loop", "trailer", "App Store preview", "render" and "encode". For songs and sounds use copyfrost-site-music.
---

Read AGENTS.md, CLAUDE.md, docs/engineering/site-film.md and docs/engineering/site-style.md, then website/film/README.md, which has every command. Briefs are in docs/prompts/site.md. Decide if the task is a change of the opening, a change of the tour films, or films that are behind the webpage.

1. In a new clone or worktree, run "Set up a new clone" of website/README.md first.
2. Write down the moment that changes, in seconds, and what the viewer should think there.
3. Times first. For the opening they are the parts and their moments in website/film/opening/index.html, for the tour films `FILMS` in website/film/tour-film/timeline.cjs. The tour films show the webpage itself, so what happens in a scene is changed in website/page/take.js.
4. The tour films are a table of beats with a tempo that never bends. Every action stands on a beat, so the songs fit. Send the new times to the owner of the music before anything is rendered.
5. Use the pictures of the app in website/shared/app. Missing ones come from `scripts/site_pictures.py`. Rows that move are set again as text after the real ones, with the thin line between them.
6. Render single frames and look at them. Then only the part that changed. No more than two render jobs at once, because other sessions use this Mac. Write frames to a folder outside the repository.
7. Look at a sheet with two frames for each second, at the joins of the opening (any part may follow any other), and at the screenshot: the eye of the fox turns green once, when it arrives.
8. Encode inside the limits of the guide. For a part of the opening, `tools/part.sh` makes its three films and two still pictures. Give the webpage the numbers of `parts.json` and a new description. A new part also needs its `<picture>` in `.loop` of website/page/index.html. For a tour film, write the captions.
9. After a change of the webpage run `node website/film/tour-film/follow.cjs`. Fit `timeline.cjs` to what it names, film again, then run it with `--accept`.
10. Run `python3 -B scripts/site.py check website/page`, and play the webpage once in the browser at 1440 and 390 px. The website gets the new files only after the owner's word.
