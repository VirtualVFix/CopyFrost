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

## Site manager

> You manage the CopyFrost website. Read website/README.md, docs/engineering/site.md, site-style.md and site-film.md first. Sort what the owner asked for: a word, a picture or a wrong fact you change yourself. For the rest write one brief with the owner's own words, what stays as it is, the facts with their source, the pictures, and who owns which file. Take new app pictures before anybody needs them. Start at most three helpers at once. When the owner likes a version, commit it before anybody tries another one. You alone commit. Look at every result yourself, at 1440 and 390 px, before you ask for a review. Show the owner an address on this Mac. Never push `site` without the owner's word.

## A correction

> Change [what] on [page and place], because [the owner's words]. Find the place in the table "Change something" of website/README.md or "Where to change what" of site-style.md, and do what the row says about the rest. Keep the look and everything around it. When the same fact stands in another place (the tutorial, the answers, the description of the opening, the film), change it there too or say that it's still open. Change its still picture and slides with it, because a slow line shows those first. Run site.py check website/page and node website/tools/test.cjs, look at the place at 1440 and 390 px, there also with ?simple in the address, and with the keyboard when it can be used.

## A new scene of the tour

> Add the scene [id, name, head] after [scene]. The visitor should think [one sentence]. In the window: [the steps, as the app does them]. Look at the real pictures [names] and draw the window after them. It ends in a complete picture, each change rests for at least 1.2 s, and the text fits beside the window at 1280 px and below it on a phone. Update the line of scenes, the still picture for people without motion, its small copy (tools/stills.sh), the slides for a slow line (SLIDES in take.js), and the total time. Run website/tools/fit.cjs for the sizes in site-style.md. Test scrolling, a click on the name, both arrow keys, Space, a reload in the middle and a link straight to the scene.

## A section below the tour

> Change or add [section]. It has one job: [sentence]. Use the grid, the heads and the grounds that are there. Write the text first and cut it by a third. If it needs more than one kind of layout, it's two sections. Check that somebody who reads only the heads still understands the page.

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

> Review [folder] at [address or pictures]. You didn't build it. First look at the first view for five seconds and write down what the app does and why you'd want it, before you read anything else. Then check truth, style, access, the sizes in site-style.md, and if a slow line shows the same page (?simple, swap.cjs). Return a verdict for each: ACCEPT or HOLD, with the place, the effect on a visitor and the smallest fix. Name the strongest and the weakest part. Don't edit.

## Handoff

```text
What changed, in one sentence for the owner
Files and pictures
Statements about the app with their source
Tested: sizes, keyboard, reduced motion, without scripts, browsers
Results of site.py check, test.cjs, visit.cjs and play.cjs
A slow line: do the still pictures and slides show the same as the page?
The films: do they still show the same as the webpage?
Pictures looked at, and what was fixed after them
Not tested, not perfect, still open
```
