---
name: copyfrost-site
description: Create, change, check, rebuild, review or publish the public CopyFrost website, its texts and pictures, and show it on this Mac. Use for the webpage and its tour, the help pages made from the documents, new app pictures, and putting the website online. For the opening and the films use copyfrost-site-film, for songs and sounds copyfrost-site-music.
---

Read AGENTS.md, CLAUDE.md, website/README.md, docs/engineering/site.md and docs/engineering/site-style.md. Briefs and the handoff form are in docs/prompts/site.md. Decide if the task is a correction, a new scene of the tour, a section, a help page, new pictures, a review or a push of the website. Anything larger than a correction goes the way of copyfrost-site-step: brief, tests first, building, simplify, checks, review.

1. In a new clone or worktree, run "Set up a new clone" of website/README.md first. The source of the webpage is `website/page/`. The branch `site` is written by a tool, so never edit it by hand.
2. Look at the place first: `python3 -B scripts/site.py serve website`, then the browser at 1440 and 390 px. The look is settled. A change stays inside it, and a new look is a decision of the owner.
3. Find the file in the table "Change something" of website/README.md, or in "Where to change what" of the style guide. The same row says what else moves.
4. Text first. Write what the visitor should think, then the words. Take facts only from docs/release/docs/tutorial.md, docs/release/docs/faq.md, PRIVACY.md or the code, and keep the source of each. No prices, no other apps, no invented praise, no promise about all secrets.
5. Use real windows. Take them with `python3 -B scripts/site_pictures.py`, which runs the test Mac. Paste into active app is on in them. Never start or record the app on the host, and never show the list on the left of Settings.
6. Plain files, nothing loaded from another server, no storage, no clipboard access. When the owner likes a version, commit it before you try another one.
7. Change tutorial.html, faq.html and privacy.html only through their documents and `python3 -B scripts/site.py pages website/page`.
8. When a fact changes, change it everywhere: the webpage, the documents, the drawn window, the description of the opening. `node website/tools/test.cjs` says when the films are behind the webpage. List them as open when they show the old state.
9. A slow line shows the same page as slides, so change them in the same commit: still pictures, `SLIDES`, the slides of the opening. The table "The page on a slow line follows the page" in the style guide says what belongs to your change. Look at the place with `?style=simplify`, too. A style for some days of the year, such as snow at Christmas, is a line in `events.js`: look at each of them (`?style=ice`, `?style=snow`, `?style=light-snow`, `?style=wet`).
10. Something that moves is in the table "What moves" of the style guide: where it is, when it begins and ends, which file. Keep the table true. The line of the tour, the time rows, the buttons, the fox and the ice are in the design gallery, too: docs/ui/gallery-guide.md says what to add there in the same change. After a change of the small fox run `node website/tools/fox.cjs`, and look at large pictures of what she does.
11. Look before you say it's done: `site.py shoot website/page OUT`, open the pictures, fix, repeat. Run `node website/tools/check.cjs`, and `check.cjs full` for more than a correction. A new file at the top of the page needs its name in `scripts/branch-files.json`.
12. Put online only what the owner accepted, with the steps under "Publish" in docs/engineering/site.md. A push of `site` is public at once, so ask the owner each time. Look at the live website afterwards.
