---
name: copyfrost-site
description: Create, change, check or review the public CopyFrost web site, its texts and pictures, and show it on this Mac. Use for the product page, its tour, the help pages made from the documents, new app pictures, and publishing. For the opening, films and sounds use copyfrost-site-film.
---

Read AGENTS.md, CLAUDE.md, docs/engineering/site.md and docs/engineering/site-style.md. Briefs and the handoff form are in docs/prompts/site.md. Decide if the task is a correction, a new scene of the tour, a section, a help page, new pictures or a review.

1. Look at the place first, in the browser, at 1440 and 390 px. The look is settled. A change stays inside it, and a new look is a decision of the owner.
2. Text first. Write what the visitor should think, then the words. Take facts only from docs/release/docs/tutorial.md, docs/release/docs/faq.md, PRIVACY.md or the code, and keep the source of each. No prices, no other apps, no invented praise, no promise about all secrets.
3. Use real windows. Take them with `python3 -B scripts/site_pictures.py`, which runs the test Mac. Paste into active app is on in them. Never start or record the app on the host, and never show the list on the left of Settings.
4. Build in the site worktree at `~/projects/CopyFrost-worktrees/site`, in the files you own. Plain files, nothing loaded from another server, no storage, no clipboard access. A version that the owner likes is kept, and the work goes on in a copy.
5. Change tutorial.html, faq.html and privacy.html only through their documents and `python3 -B scripts/site.py pages SITE`.
6. When a fact changes, change it everywhere: the page, the documents, the drawn window, the description of the opening. List the film as open when it shows the old state.
7. Look before you say it's done: `site.py shoot SITE OUT`, open the pictures, fix, repeat. Use the keys and the scroll wheel with real events. Then `site.py check SITE` until it's clean.
8. Show it with `site.py serve FOLDER`. It answers on this Mac only.
9. Publish only what the owner accepted, with `site.py publish` as the guide describes. A push of `site` is public at once, so ask the owner each time. Look at the live page afterwards.
