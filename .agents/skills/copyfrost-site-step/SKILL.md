---
name: copyfrost-site-step
description: Use when a change of the CopyFrost website is more than a word, a picture or a wrong fact, when a website package or a fix is assigned, or when a website review said HOLD. For how to write a page use copyfrost-site.
---

# Deliver one change of the website

This is the way of `copyfrost-step`, fitted to a page. The page runs in browsers on this Mac, so it needs no test Mac. Half of the result is a look, and a look can't be tested, only seen, so the owner accepts it.

Read "The way of a change" in docs/engineering/site.md first. It has the sizes of a change, the roles, and the table of what proves which change. The forms are in docs/prompts/site.md. How to write the page itself is in `copyfrost-site`.

1. **Brief.** Copy the owner's words. Number what has to be true, and mark each point `rule` or `look`. A rule is something a program can find out: what starts, stops, loads, fits, or happens on a date. A look is something the owner has to see. Add what stays as it is, who owns which file, and the slow side: what a visitor on a bad line sees instead. When the owner's words can mean two things, take the likelier one and say so in the report.
2. **Variants, only for a new look.** Build three to five, put all of them on the drafts page of the owner with a link to each in its real place, and name the one you'd take. The owner picks. After that the others leave the page, and steps 3 to 9 are for the chosen one. While the choice is open, commit the work on the package branch, but don't call it finished.
3. **Red.** Each rule gets a test that fails before the code is there, for the reason you expect, with a case beside it that passes. The site manager starts `copyfrost-site-tests` for them, before anybody builds. When the code was there first, break the rule in a copy of the source and see the test fail. A test that was never red proves nothing.
4. **Green.** The smallest page that makes them pass. Then take the pictures, look at them, and repeat until nothing is left to fix.
5. **Simplify.** Read the whole diff once more and take out what isn't needed: a switch nobody uses, a second way to do the same, a value that stands in two places, a comment that repeats the code. The page has 155 KB for the code of one visitor. In Claude Code use `/simplify`. Then run the tests again.
6. **The slow side and the documents.** The still pictures, the slides and the first look without scripts show the same as the page. The style guide, website/README.md and the list in scripts/branch-files.json (for a new file) match. So does the design gallery, when the fox, the ice, the buttons or a style changed (docs/ui/gallery-guide.md). Then commit.
7. **Checks.** `node website/tools/check.cjs` after each change, `node website/tools/check.cjs full` before the review. Copy its last line into the handoff. It names the tree, so commit first. When a browser is missing, use "Set up a new clone" in website/README.md.
8. **Review.** One pass by `copyfrost-site-reviewer` on that commit, by nobody who built it. It returns ACCEPT or HOLD for each point. A HOLD is fixed with a test that shows the fault first, or a picture when it's a look, as a new commit, and only the changed part is looked at once more. If it still holds, the site manager decides or asks the owner.
9. **Show and merge.** The owner sees it on the drafts page, always at the same address. A change with a point marked `look` waits for their yes, one with rules only doesn't. The handoff goes to the manager, who merges it into `dev` and pushes `dev`. A push of `site` needs the owner's word each time.

## Signs that a step was left out
| You think | Do |
|---|---|
| "It's only CSS, no test needed" | Then it's a look: pictures before and after in both sizes. If it can cover, cut or move something, it's also a rule for `fit.cjs`. |
| "The test passes, so it's right" | Was it red? |
| "I looked at it at 1440 px" | 390 px, `?style=simplify`, reduced motion, each season in `events.js`, and the change from one to the next |
| "It moves well here" | Cut it off in the middle, start it twice, leave the page open for a minute. `fox.cjs` and the case `clock` of `swap.cjs` do that. |
| "The reviewer can find that" | A reviewer sees one tree once. Give it one that you'd show the owner. |
| "The checks were fine before the last fix" | The last line of `check.cjs` names a tree. Is it this one? |
| "The owner can look at my port" | One address for the owner, the drafts page |
