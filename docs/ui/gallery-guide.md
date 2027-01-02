# Changing the design gallery

**Related pages**:

> [Design](README.md): what the gallery and the studio show, and how to open them  
> [Making the pictures](frost/README.md): the comparison page, and the screenshots of the app  
> [Website](../engineering/site.md): how a change of the webpage is made, checked and published  
> [Style of the webpage](../engineering/site-style.md): what the ice, the fox and the buttons have to look like

The gallery is [gallery.html](gallery.html), opened from the disk. It's the one place where the owner looks at a design, so it shows what is there today. A change of the design and its place in the gallery are one change.

## What belongs in it
| You change | In the same change |
|---|---|
| A screen of the app | The modules of the studio, its record, [updates.md](studio/updates.md), and then `snapshot.js`, which `python3 -B docs/ui/studio/build.py` makes again. The studio page shows nothing new without it. The steps are in [spec maintenance](../engineering/spec-maintenance.md). |
| An act of the small fox | Its button in `ACTS` in `website/gallery.js`, in the group where somebody would look for it |
| A style of the webpage | A card in **The line of the tour**, one in **The rows**, one in **The buttons**, and a button with `data-style` in **What the fox does** and in **All kinds of ice** |
| The ice of the webpage, for another kind | The former ice becomes an old kind, and the new one is **On the page now** |
| The shape, the cracks or the drops of the ice | The same change in `website/pale.js`, which draws the other pale kinds, and their cards |
| A button that freezes | The button in `buttons()` in `website/stage.js` |
| The time rows | The same line in `ROWS` in `website/stage.js` |
| Something new, such as a third kind of picture | Ask if it gets a block. The webpage has one block and no second one. |

The stages run the scripts of `website/page/` itself. So how something on the page moves or looks is right without any work, and only names, texts, cards and pictures need you. The kinds of ice that aren't on the page have drawings of their own, in `website/pale.js` and `website/old/`.

## A block of the gallery
All blocks have the same form, and the order is fixed: studio, comparison, artwork, initial design, webpage. Copy this one. `test_gallery.py` compares the tags of each block with the first one.

```html
<article data-card="NAME">
  <img src="assets/gallery/NAME.webp" width="960" height="540" alt="What the picture shows, in one line">
  <div class="text">
    <div class="head"><h2><a href="PAGE.html">Title</a></h2>
      <span class="date">Updated <time data-paths="FILES THAT MAKE IT" datetime="2027-01-01">1 Jan 2027</time></span></div>
    <p class="about">What is there, then what it's good for. Two or three short sentences.</p>
    <nav class="more" aria-label="What the links lead to">
      <a href="PAGE.html#part">Part</a>
    </nav>
  </div>
</article>
```

- **Title:** what it is, in two to five words. The whole block is a link to its page.
- **Picture:** 960 x 540 px, WebP, under `assets/gallery/` with the name of the block. It shows the real thing of today, without words added to it. Only the picture of the initial design shows something old.
- **Date:** the day of the last change, written as `1 Jan 2027`. `data-paths` names the files it comes from, and `refresh.py gallery` reads the day of their last commit. So commit the change first, then run the script and commit the date.
- **Dates of another kind:** two blocks have no `data-paths`, and that's on purpose. The comparison has `id="compare-date"`, and the script takes that day from `compare.html`. The initial design has two fixed days, because a small fix in an old page doesn't make it new.
- **Description:** plain words, no praise, no count that gets old. The count of the comparison is filled in by the same script.
- **Links:** three to six, each with one to three words. They lead to a part of the page.

## A page behind a block
- It begins with **Back to the gallery**, then its title and one or two sentences.
- Colors, type and widths are those of `gallery.html`, in Light and Dark. `website/gallery.css` has them for the webpage.
- It works from the disk: no server, no `fetch`, no reading of points from a picture file. A browser treats each file on the disk as foreign to the others, so a page talks to the stage in it with `postMessage` only.
- It fits 1440 and 390 px. Nothing moves the page sideways.
- A control is a button with one name for one thing. The chosen one has `aria-pressed="true"`.

## The page of the webpage
[website.html](website.html) has six sections: **What the fox does**, **The line of the tour**, **The rows**, **The buttons**, **The seasons**, **All kinds of ice**. It shows design and animations only. The webpage itself, or a copy of it, doesn't belong there. (Owner, 2027-01-01.)

Each window is a stage, `website/stage.html`, and its address says what stands on it:

| In the address | Shows |
|---|---|
| `show=` | `line`, `rows`, `both`, `fox`, `top`, `motion` (the fox on the button Pause motion), `buttons` or `clock`, the window of the seasons |
| `style=` | `ice`, `light-snow`, `wet` or `snow`, the styles of `website/page/events.js` |
| `ice=` | A kind of ice: `now-ice`, `pale-NAME`, or `FILE-NAME` for a file in `website/old/` |
| `line=` | An older line of the tour: `fire`, `fox` or `plain` |

The styles always stand in the order **Ice, Light snow, Thaw, Snow** (`STYLES` in `website/page/events.js`). Each season of the webpage wears one of them. Ice comes first, because it's the usual one. A card has a title, one sentence about what is special in it, and the stage.

## A kind of ice
In **All kinds of ice** the ice of the webpage stands first, alone under **On the page now**. Below it are the other kinds, the newest group first. They stay there after a choice, so the owner can come back to one.

To add a kind:

1. Draw it in a file with the form of `website/page/ice-looks.js`. A pale one is a set of tones in `website/pale.js`. A dark one goes into `website/old/`.
2. Let it follow `age`. In each kind the first row has melted most: it's wet, full of cracks and hangs in drops. The last one hasn't melted at all. (Owner, 2027-01-01.)
3. Look at it in all four styles and on a phone. Words need a contrast of 4.5 to 1. In `old/`, `kinds.js` fits a file that only draws to the line, the rows and the fox of today, and `dark.js` gives it light words and steps.
4. Add a line to `ICE` in `website/gallery.js`: the name in the address, a name of two to four words, and one sentence that says what is different.
5. Make its card with `pictures.cjs`, see below. The card shows all five rows.

When the owner chooses one for the webpage:

1. Move its drawing into `website/page/ice-looks.js`, with steps, scratches and plain rows that fit it, and take it out of the gallery's own files.
2. Keep the former `ice-looks.js` as a file in `website/old/`. Say in its sentence until which day it was on the page.
3. Change the line under **On the page now**, its card and the picture of the block.

## Make the pictures
| Command | Makes |
|---|---|
| `node docs/ui/website/pictures.cjs ice now-ice` | The card of this kind of ice. A new kind needs its name here. Without a name it makes all cards that are there already. |
| `node docs/ui/website/pictures.cjs block` | The picture of the webpage's block. Look at it, because the fox is somewhere else each time. |
| `python3 -B docs/ui/website/art.py` | The ferns of the frost as text, after a change of their picture |
| `python3 -B docs/ui/frost/refresh.py gallery` | The dates of all blocks, and the counts of the comparison. It needs `compare.html`. |

The first two need the set-up of [the website](../../website/README.md) and `cwebp`.

## Check it
1. `python3 -B docs/ui/frost/test_gallery.py` finds a block in another form, a dead link, a page without a way back, a style, an act or a kind of ice that is missing, a card without its picture, and rows that aren't the ones of the webpage.
2. Open `gallery.html` and `website.html` from the disk at 1440 and 390 px, in Light and Dark. Click each kind of ice, and each style on two of them. The console stays empty.
3. Show it to the owner in this folder after the merge into `dev`. Before that, the drafts page has a copy of it.
