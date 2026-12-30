# Prompts for the web site

**Process:**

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

> You manage the CopyFrost web site. Read docs/engineering/site.md, site-style.md and site-film.md first. Sort what the owner asked for: a word, a picture or a wrong fact you change yourself. For the rest write one brief with the owner's own words, what stays as it is, the facts with their source, the pictures, and who owns which file. Take new app pictures before anybody needs them. Start at most three helpers at once. When the owner likes a version, keep it and work in a copy. You alone commit in the site worktree. Look at every result yourself, at 1440 and 390 px, before you ask for a review. Show the owner an address on this Mac. Never push `site` without the owner's word.

## A correction

> Change [what] on [page and place], because [the owner's words]. Find the place in the table "Where to change what" of site-style.md. Keep the look and everything around it. When the same fact stands in another place (the tutorial, the answers, the description of the opening, the film), change it there too or say that it's still open. Run site.py check, look at the place at 1440 and 390 px, and with the keyboard when it can be used.

## A new scene of the tour

> Add the scene [id, name, head] after [scene]. The visitor should think [one sentence]. In the window: [the steps, as the app does them]. Look at the real pictures [names] and draw the window after them. It ends in a complete picture, each change rests for at least 1.2 s, and the text fits beside the window at 1280 px and below it on a phone. Update the line of scenes, the still picture for people without motion, and the total time. Run tools/fit.cjs for the sizes in site-style.md. Test scrolling, a click on the name, both arrow keys, Space, a reload in the middle and a link straight to the scene.

## A section below the tour

> Change or add [section]. It has one job: [sentence]. Use the grid, the heads and the grounds that are there. Write the text first and cut it by a third. If it needs more than one kind of layout, it's two sections. Check that somebody who reads only the heads still understands the page.

## The opening

> Change the opening: [what]. The rest of it stays as it is, frame by frame. Work in media-src/opening of the site worktree and follow its README. Rendering takes long, so show single frames of the change first and render only the part that changed. The eye turns green once, when the screenshot arrives. Check the lines between the rows and the seam of the loop. Deliver the three files, the poster, the text for #loop-text, and the beats with their seconds.

## The film

> Make [a new cut, a new scene, another language] of the film. Write the timeline first and send it before you render, because the music is written from it. Order: loss, relief, use, calm. A feature gets a place when it can be seen in three seconds without words. Captions stand for at least 1.5 s and use the words of the page. Look at a sheet with two frames for each second before you hand over.

## Music and sounds

> Compose [number] different pieces for [film], [length] s, written to its picture. Look at a sheet with one frame for each second first. The music changes where the picture changes, by the names in the timeline: [loss, find, work, widest place, break, shade, home]. A pulse carries from start to end, and one idea comes back. The pieces differ in groove, key, sound and mood, so that one second is enough to tell them apart. Whooshes for the camera go into a file of their own. Instruments: [list], CC0 or public domain only. Read the part Sound in [the film guide](../engineering/site-film.md) and meet its numbers. Hand over each piece as soon as it's done, with its tune, chords, measurements and the place you trust least. Say what nobody has heard yet.

## Review

> Review [folder] at [address or pictures]. You didn't build it. First look at the first view for five seconds and write down what the app does and why you'd want it, before you read anything else. Then check truth, style, access and the sizes in site-style.md. Return a verdict for each: ACCEPT or HOLD, with the place, the effect on a visitor and the smallest fix. Name the strongest and the weakest part. Don't edit.

## Handoff

```text
What changed, in one sentence for the owner
Files and pictures
Statements about the app with their source
Tested: sizes, keyboard, reduced motion, without scripts, browsers
Result of site.py check
Pictures looked at, and what was fixed after them
Not tested, not perfect, still open
```
