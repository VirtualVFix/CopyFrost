---
name: copyfrost-site
description: Create, change, check or review the public CopyFrost web site, its texts, pictures and films, and show it on this Mac. Use for the product page, the help pages made from the documents, and publishing.
---

Read AGENTS.md, CLAUDE.md and docs/engineering/site.md. Briefs and the handoff form are in docs/prompts/site.md. Decide if the task is a new draft, a change of the accepted page, a help page, a film or a review.

1. Text first. Write what the visitor should think after each part, then the words. Take facts only from docs/release/docs/tutorial.md, docs/release/docs/faq.md, PRIVACY.md or the code, and keep the source of each. No prices, no other apps, no invented praise, no promise about all secrets.
2. Use real windows from the native pictures. Take new ones only through the Tart guest and the guide for pictures. Never start or record the app on the host.
3. Build in the site worktree at `~/projects/CopyFrost-worktrees/site`, in the folder you own. Plain files, nothing loaded from another server, no storage, no clipboard access.
4. Change tutorial.html, faq.html and privacy.html only through their documents and `python3 -B scripts/site.py pages SITE`.
5. Look before you say it's done: `site.py shoot SITE OUT`, open the pictures, fix, repeat. Then `site.py check SITE` until it's clean.
6. Show it with `site.py serve SITE`. It answers on this Mac only.
7. Commit on `site` only what the owner accepted. A push publishes the page, so ask the owner each time.
