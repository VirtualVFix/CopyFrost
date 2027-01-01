# Prompts for the website

**Process:**

> [website](../../website/README.md): the sources, and which file to change  
> [site](../engineering/site.md): message, parts, rules and checks  
> [site-style](../engineering/site-style.md): the look of the page  
> [site-film](../engineering/site-film.md): the opening, the film and the sounds  
> [copyfrost-delivery](../engineering/copyfrost-delivery.md): roles and models

Fill in the brackets. The rules of the guides apply to each of these and aren't repeated here.

## Links
**Internal:**

- [.claude/agents/copyfrost-site-curator.md](../../.claude/agents/copyfrost-site-curator.md)
- [.claude/agents/copyfrost-site-film.md](../../.claude/agents/copyfrost-site-film.md)
- [.claude/agents/copyfrost-site-reviewer.md](../../.claude/agents/copyfrost-site-reviewer.md)
- [.claude/agents/copyfrost-site-tests.md](../../.claude/agents/copyfrost-site-tests.md)
- [.agents/skills/copyfrost-site-step/SKILL.md](../../.agents/skills/copyfrost-site-step/SKILL.md)

## Site manager

> You manage the CopyFrost website for the owner. Read website/README.md, docs/engineering/site.md, site-style.md and site-film.md first, then go the way of the skill copyfrost-site-step. Sort what the owner asked for. A word, a picture or a wrong fact you change yourself. For everything else write a brief with the form below. For a new look prepare three to five variants first and let the owner pick. Take new app pictures before anybody needs them. Start at most three helpers at once, each on a branch and worktree of its own, with the model named. Look at every result yourself, at 1440 and 390 px and with ?style=simplify, before you ask for a review. Show the owner one address, the drafts page. When the review accepted a commit, hand it to the manager session, who merges and pushes dev. Never push `site` without the owner's word.

## The brief

```text
Package: claude/[package], worktree, based on dev [commit]
The owner's words, copied:
What the visitor gets, in one sentence:
Points, numbered, each marked rule or look:
  1. rule: ...
  2. look: ...
What stays as it is:
Facts about the app with their source:
Files you own:                 Files of others:
What a slow line sees instead:
Styles and events it has to fit (events.js):
Reuse, don't build again:
```

## The assignment of a curator

> Own the package [name] on the branch claude/[package] in [worktree]. The brief is [below or file]. The tests for the points marked rule are in [files] and fail now: [their messages]. Follow copyfrost-site-step from step 4 on: the smallest page that makes them pass, then your own pictures, then simplify, then the slow side and the documents. Commit each finished part. If a point can't be done as written, say so with the reason and the nearest thing that can, and go on with the rest. Hand over with the form at the end of this file.

## The tests of a change

> Write the tests for the points [numbers] of [brief]. The sources are [files], the change is [described, there, or still missing]. Rules only, no looks. Choose the cheapest place: test.cjs and its neighbors for what needs no browser, a case in swap.cjs, play.cjs, swipe.cjs or press.cjs for what does. Show each test red for the reason you expect: before the code is there, or with the rule broken in a copy of the source. Put a case beside it that passes. You own [test files] and nothing else. Return a table: point, test, how it was made red, the message it gave, green now or not. If a test is red because the page is wrong, leave it red and name the fault.

## Simplify

> Read the diff of [commits] on [branch]. Look for four things: something that the page can already do, a switch or value that nobody uses, the same number or word in two places, and a comment that repeats the code. Keep what the visitor sees and what the tests check exactly as it is. Change it, run node website/tools/check.cjs, and list what went, with the size of the page before and after.

## Variants for the owner

> The owner wants to choose [what]. Build [three to five] variants that differ in one thing each, and that the owner can tell apart in a second. All of them work in the real place, on a phone, with reduced motion and with everything around them unchanged. Make each reachable by a value in the address, such as ?line=NAME. Put them on the drafts page side by side, each with its name, one sentence about it, and a link to the place in the webpage. Say which one you'd take and why. Keep the one that is there now in the list.

## A correction

> Change [what] on [page and place], because [the owner's words]. Find the place in the table "Change something" of website/README.md or "Where to change what" of site-style.md, and do what the row says about the rest. Keep the look and everything around it. When the same fact stands in another place (the tutorial, the answers, the description of the opening, the film), change it there too or say that it's still open. Change its still picture and slides with it, because a slow line shows those first. Run node website/tools/check.cjs, look at the place at 1440 and 390 px, there also with ?style=simplify in the address, and with the keyboard when it can be used.

## A new scene of the tour

> Add the scene [id, name, head] after [scene]. The visitor should think [one sentence]. In the window: [the steps, as the app does them]. Look at the real pictures [names] and draw the window after them. It ends in a complete picture, each change rests for at least 1.2 s, and the text fits beside the window at 1280 px and below it on a phone. Update the line of scenes, the still picture for people without motion, its small copy (tools/stills.sh), the slides for a slow line (SLIDES in take.js), and the total time. Run website/tools/fit.cjs for the sizes in site-style.md. Test scrolling, a click on the name, both arrow keys, Space, a reload in the middle and a link straight to the scene.

## A section below the tour

> Change or add [section]. It has one job: [sentence]. Use the grid, the heads and the grounds that are there. Write the text first and cut it by a third. If it needs more than one kind of layout, it's two sections. Check that somebody who reads only the heads still understands the page.

## A season, its look, or an event

> [Season] gets a look of its own: [what]. Or: on [event], from [day] to [day], a visit begins with [season]. An event is one line in EVENTS of website/page/events.js, with the season where a visit begins, and that's all. A season is a line in SEASONS with the style it wears and how long it stays. A new look is a line in STYLES: what the small fox walks on, and with `over` what lies on the ice, such as snow or water. Its sign for the clock window is in SIGNS of seasons.js. A script that only this look needs stands in index.html with data-for="style" and data-only="[name]" (several names with a space between them), and its file in scripts/branch-files.json. It may come while the page is open and may have to leave again, so it listens to the event `season` and does both in a way that is seen. It adds to the page and changes no words, no order and no times. Add the rules to events.test.cjs, for an event with the first and last day and the days beside them. Look at the page with ?season=[name], at the change to it and away from it with a click on the clock window, with reduced motion and on a slow line.

## Something the small fox does

> The small fox should [do what] when [what happens], [on the line, on the time rows, on the button Top, on the first button of the page]. Read "What moves" in site-style.md first, and use an act that is there if one fits. A new act is a list in ACTS of pup.js, made of poses that exist or of new ones in POSES. It begins and ends with her on her feet, stays within the room she has there, lasts a few seconds, and can be cut off at any moment. She never covers words, never takes a click and never waits for the visitor. Run website/tools/fox.cjs with five different numbers, then the case of swap.cjs for that place. Take twelve large pictures of the act at 1440 and at 390 px, in each style, and look at her legs, her thickness and her feet on the ground.

## The opening

> Change the part [name] of the opening: [what]. The other parts stay as they are. It begins and ends with the window at the same place as all others, because any part may follow any other. Work in website/film/opening and follow website/film/README.md. Rendering takes long, so show single frames of the change first and render only the part that changed. The eye turns green once, when the screenshot arrives. Check the lines between the rows and the joins with the other parts. Deliver the three films and two still pictures of the part, parts.json, the text for #loop-text, and the moments with their seconds.

## The film

> Make [a new cut, a new scene, another language] of the tour film. Follow website/film/README.md. Change the table of beats in tour-film/timeline.cjs first and send it before you film, because the music is written from it. Order: loss, relief, use, calm. A feature gets a place when it can be seen in three seconds without words. Captions stand for at least 1.5 s and use the words of the page. Look at a sheet with two frames for each second before you hand over.

## The films are behind the webpage

> The webpage changed, and the tour films still show the old state. Run node website/film/tour-film/follow.cjs. Carry each thing it names over into timeline.cjs: the moments into PAGE and LOOP, the headlines into WORDS. Keep every action on a beat and the short film under 30 s. Film both, compare them with the old ones frame by frame, and name the parts that differ. Render the songs again when a beat moved. Accept the new state with --accept when everything fits.

## Music and sounds

> Compose [number] different pieces for [short, tour or both], in website/music/songs. Follow the skill copyfrost-site-music. Look at a sheet with one frame for each second first, and at the table of bars in website/film/README.md. The music changes where the picture changes: [parts]. One chord for each bar, one idea that comes back. The pieces differ in instruments, key, pulse and mood, so that one second is enough to tell them apart. Meet the numbers in website/music/README.md. Hand over each piece as soon as it's done, with its tune, chords, measurements and the place you trust least. Say what nobody has heard yet.

## A song for a film

> The owner chose [song] for [film]. Render it for this film, mix it with the small notes [or without them], and put it under the silent film with website/film/tools/add-sound.sh. Measure the file with audio-check.mjs. Write in website/music/README.md which song is under which film. For the App Store make the form that encode-preview.sh writes.

## Put the website online

> Put the accepted state online. Follow "Publish" in docs/engineering/site.md: merge into dev first, write the branch site, look at it on this Mac, and tell the owner in one sentence what a visitor will see now. Ask for the yes. Then commit, push site, wait for GitHub, and run website/tools/visit.cjs against the live address.

## Review

> Review the commit [id] on [branch] in [worktree], shown at [address]. The points are [brief]. You didn't build it. Do it in this order. First: look at the first view for five seconds and write down what the app does and why you'd want it, before you read anything else. Then use what changed as a visitor would, at 1440 and 390 px, with keys, with a finger, twice in a row, with reduced motion, and with ?style=simplify. Look at each style in events.js that the change touches. Then compare truth, style, access and the sizes in site-style.md. Last read the diff with its tests: would a test fail if this point broke, was it seen red, what happens when a script is late or missing, and is there code that nobody needs? Don't edit and don't fix.

```text
Commit and address
First five seconds: what I understood, what I'd do next
Points: number, ACCEPT, HOLD or UNVERIFIED, evidence (picture, test, line)
Findings, worst first: place, what the visitor sees, how to repeat it, the smallest fix, HOLD or later
Strongest part, weakest part
Checks I ran myself, and what I couldn't check
```

## After a HOLD

> The review of [commit] said HOLD for [points]. For each one: show the fault with a test that fails, or with a picture if it's a look. Find the reason before you change something. Fix it in a new commit, run the checks again, and hand over only the changed part. If you think that the reviewer is wrong, say so with evidence and don't change the page.

## Handoff

```text
What changed, in one sentence for the owner
Package, branch, worktree, commits, based on dev [commit]
Points: number, rule or look, how it was proven, red first (test and message) or pictures
Statements about the app with their source
Checks: the last line of check.cjs full, and what slow and fit said
A slow line: do the still pictures and slides show the same as the page?
The films: do they still show the same as the webpage?
Pictures looked at, and what was fixed after them
Simplified: what went out
Models: who did what
Not tested, not perfect, still open
```
