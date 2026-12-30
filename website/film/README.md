# Opening and films
Here the opening of the webpage and the films of the tour are made. A scene is one HTML page that draws the frame of a given second. `tools/render.mjs` asks a headless Chromium for one PNG per frame, ffmpeg makes the files. Nothing here records a screen or starts the app.

This guide is for the person who has to change one second of the opening or one line of the films. Read "Change a picture" or "Change a time", then "Check". For the two films read "The films of the tour". The table of mistakes near the end says what went wrong before and how to see it.

## Links
- [Playwright](https://github.com/microsoft/playwright) (Apache 2.0), only `playwright-core`, installed in `website/`
- [Lucide](https://github.com/lucide-icons/lucide) (ISC), outline of the Command key glyph
- [Red Hat Display](https://github.com/RedHatOfficial/RedHatFont) (SIL OFL 1.1), the font of the words in the films, in `../page/fonts/` with its license
- [App preview specifications](https://developer.apple.com/help/app-store-connect/reference/app-preview-specifications) (the form of the App Store video)

**Internal**:

- `../shared/app/` (pictures of the real app, 1440x1120, taken in the test Mac; `sources.json` says from which build)
- `../shared/art/` (the night with the frost and the folded fox)
- `../shared/video/` (the video files that the webpage plays)
- [../README.md](../README.md): the whole folder, and how to set it up in a new clone
- [../music/README.md](../music/README.md): the songs for the films
- [The film guide](../../docs/engineering/site-film.md): how the films have to look and sound

## What each file is
| File | What it is |
|------|------------|
| `opening/index.html` | The opening of the page: one shot, no words, no sound, a loop. Its times are the list `STEPS` near the top of the file. |
| `opening/aurora.svg`, `opening/sail.webp` | The chart of the made-up window and the pictures of the test clip. |
| `lib/appwin.js` | The History window of the opening, put together from whole parts of the real pictures. |
| `lib/night.js` | The night: frost, aurora, the fox. `lib/story.css` holds its styles. |
| `lib/rows.js`, `lib/rows.css`, `lib/items.js` | Rows of the list set again as text, for the copies in the slot and the row of the screenshot. |
| `tour-film/` | The two films of the tour. They film the webpage `../page/` itself, so nothing is drawn here. `timeline.cjs` holds the times, `clock.js` the clock the page runs on, `film.css` and `film.js` the film look, `capture.mjs` films, `encode.sh` writes the files. See "The films of the tour". |
| `tools/` | Render, encode, sound and checks. Each tool says in its first lines how to call it. The tools for the webpage are in `../tools/`. |

## Scenes and their files
| Scene | Files | Length | Size | Sound |
|-------|-------|--------|------|-------|
| `opening/` | `opening.mp4`, `opening-small.mp4`, `opening-poster.webp`, `opening-slide-1.webp` to `-4` in `../shared/video/` | 53.4 s, 60 fps, 3204 frames | 2560x1600, small 1280x800 | none |
| `opening/` with `?tall=1`, for upright screens | `opening-tall.mp4`, `opening-tall-poster.webp`, `opening-tall-slide-1.webp` to `-4` in `../shared/video/` | the same | 1280x960 | none |
| `tour-film/`, `tour` | `tour.mp4`, `tour-poster.webp`, `tour.vtt` | 96.0 s, 30 fps, 2880 frames | 1920x1080 | a song of `../music/` |
| `tour-film/`, `short` | `tour-short.mp4`, the App Store video | 29.967 s, 30 fps, 899 frames | 1920x1080 | a song of `../music/` |

The webpage plays only the opening. The two films of the tour aren't in the repository: the commands below make them again, and they join it when the owner has chosen a song and a place for them.

## How a scene works
- The page sets `window.sceneReady` (a promise), `window.renderAt(seconds)` and `window.sceneTimes = { T, DUR, STEPS }`. Time comes from the frame number only, so every frame can be rendered alone and two renders give the same picture.
- `STEPS` is a list of moments: a name and the seconds since the moment before. `T.name` is the second of a moment. Change one number and everything after it moves along.
- The window is one canvas of 1440x1120, drawn anew for each frame from states that `lib/appwin.js` builds at load. A state is a real picture, or a real picture with whole parts of other real pictures laid into it: a row, the preview, the footer, the filters. Nothing is painted inside a part. The one exception is a label that has to stand on another ground, see "The key" below.
- A row owns the 2 px line under it. A selected row is cut together with the 2 px above it, because the line above a selected row is bluer. Rows that move take their line along.
- The camera never shows the window larger than its pixels: its scale is 1 at most.
- The pictures the opening needs: `photo`, `history`, `history-search`, `code-json`, `set-docs`, `video`, `pdf`, `music`, `markdown-preview`, `link`, `history-expiry`, `menu`, `pretty-json`, `replace-json`, `json-tidy`, `tidy-history`, `edit-markdown` (all `-dark`), `history-light` and `photo-light`. A picture named `tidy` or `json-tidy` shows the list after the JSON item was replaced by the tidy one. When one of them or `replace-json-dark` is missing, the scene shows the picture with the old item in its place and prints "NOT FINAL, pictures missing".

## Change a picture
A new picture with the same name in `../shared/app/` is used at the next render. Before that, measure it, because the scenes cut rows out by pixel numbers.

```bash
node tools/rowlines.mjs ../shared/app/history-dark.webp ../shared/app/music-dark.webp
node tools/pixels.mjs ../shared/app/history-dark.webp "300,340,356"
```

- `rowlines.mjs` prints the line under each row, the height of each row and the selected row. Compare with `M`, `MV0` and the cuts in `lib/appwin.js`.
- When the footer or the toolbar of the window changed, so did the places at the top of `lib/appwin.js` (`LIST`, `FOOT`) and the cuts that use them. The tour films and `../page/img/preview.jpg` show the window, too.
- When a list has other rows or another order, `M` in `lib/appwin.js` and the selections in the scene (`S.selBrief`, `S.selSunset`, `S.selTide`, `S.selNotes`) change.
- Clicks are places in the picture: `TAPS`, `WIZ_GO` in the scene. `GLYPH` is where each letter of "review" ends in `history-search-dark`. `LINES` are the lines of `pretty-json-dark`. `VIDEO` and `SOUND` are the knob, the line and the button of the players in `video-dark` and `music-dark`.
- The opening writes a word of the note ("Studio" becomes "Launch"). That word is set as text over the real picture. When `markdown-preview-dark` or `edit-markdown-dark` is taken anew, find the size and place again:

```bash
node tools/fitline.mjs ../shared/app/edit-markdown-dark.webp 670,682,340,38 "- [ ] Review the colors" system-ui 400
```

The box has to hold the line and little else. With a box twice as wide the fit lands on a wrong size. A difference near 6 or under it is a fit.

The new word is as long as the old one, so the size "192 B" stays right. `TITLE` in `lib/appwin.js` has the size and the place of the title in the editor, in the preview and in the row. The heading of the preview is larger than `fitline.mjs` looks for by itself: let it scan 34 to 44 px.

All pictures of one scene have to come from the same build. Look at their dates before a render (`ls -lT ../shared/app`). A window made from old and new pictures says Copy in one second and Paste in the next.

## Change a time
Change the number of a moment in `STEPS` in `opening/index.html`. The number is the time since the moment before, so the rest after a moment belongs to the next one: a longer look at the screenshot after `land` is a larger number at `back`. Then print the timeline and render. If the length stayed, render from the first frame that changed to the end. If the length changed, render everything: the sky moves once around in the length of the loop, so every frame is another one.

```bash
node tools/times.mjs opening          # every moment with its second and frame
```

The loop has to close: the last frame is the frame before the first. `tools/pairs.sh` prints the seam.

How long a thing takes inside a moment is in the scene, not in the timeline: a fade, the flare of the ferns, the sheen on a window that has formed.

The rule: after a change the picture rests for 1.2 s or more.

## Render
Run this and every other command of this guide from this folder, `website/film/`, with `npm install` done once in `website/`. Frames are large (the opening has 10 GB of PNG), so write them to a temporary folder outside the project. Two jobs at a time when other people work on this Mac, three at most. One thing at a time: a render, an encode and the contact sheets started together took the load of the Mac from 12 to over 70.

```bash
F=/path/to/tmp
bash tools/render-all.sh opening $F/op/frames 2560 1600 60 2            # the whole opening
bash tools/render-all.sh opening $F/op/frames 2560 1600 60 2 2100 2300  # a part: only these frames are replaced
node tools/render.mjs opening/index.html $F/st --w 2560 --h 1600 --fps 60 --times 9.2,16.45,49.4   # single pictures
node tools/render.mjs opening/index.html $F/flat --w 1440 --h 1120 --fps 60 --times 43.2 --query flat=1
```

- A whole render clears the folder first. A part doesn't.
- `opening/index.html?tall=1` is the cut for upright screens: the same times, with another place of the window, of the camera and of the fox (`POSE`, `REST`, `DESK`, `FOX`). Render it with `node tools/render.mjs opening/index.html $F/tall --query tall=1 --w 1280 --h 960 --fps 60 --from 0 --to 3204`. A change of the opening needs both.
- `--times` writes `tNN.NN.png`. It takes seconds and is the way to look at a change before a render.
- `?flat=1` shows the window alone at its own size, without camera and night. Frames for `rowlines.mjs` are made this way.
- A job can start at any frame, so jobs can run side by side.

## Encode
The large file may have 8,000 KB, the small one 2,500 KB and the upright one 3,500 KB. `scripts/site.py check` measures them.

```bash
THREADS=2 LEVEL=5.1 POSTER=f00276.png bash tools/encode-loop.sh $F/op/frames $F/op/opening 60 1155
THREADS=2 bash tools/encode-small.sh $F/op/frames $F/op/opening-small.mp4 1280 360
THREADS=2 bash tools/encode-small.sh $F/tall $F/op/opening-tall.mp4 1280 480 4.2
cp $F/op/opening.mp4 $F/op/opening-small.mp4 $F/op/opening-tall.mp4 ../shared/video/
node tools/weight.cjs ../shared/video/opening*.mp4     # the new data-weight for ../page/index.html
bash tools/slides.sh $F/op/frames ../shared/video/opening 1920        # the poster and the slides
bash tools/slides.sh $F/tall ../shared/video/opening-tall 1080
```

`THREADS` holds an encoder, its reader and its filters to that many threads each. Leave it out when the Mac is free. `psnr.sh` reads it too. With 1,155 kbit/s the 53.4 s come to 7.8 MB. The small file is even closer to its limit, with 2,467 of 2,500 KB. A longer opening needs a lower rate for both.

**The slides** are what a visitor sees until the film is here: the poster and four more pictures, at the seconds in `data-at` of `../page/index.html`. When a time of the opening moves, choose the seconds again, each in a rest that shows one thing the app does. `slides.sh` also prints the first picture 48 px wide as text. It stands in `.slides` of `../page/take.css`, once for each cut, and fills the screen until the poster is here.

## Check
Nobody can listen or watch here, so everything is measured, and the contact sheets are looked at before anything is reported.

```bash
bash tools/pairs.sh $F/op/frames 60                   # rests, hardest cuts, jumps, the seam
python3 tools/diffbox.py $F/op/frames 1042 1064       # where frame 1042 differs from 1043
bash tools/sheets.sh $F/op/frames $F/op/sheet 30      # every 30th frame, two for each second, 32 on a sheet
bash tools/psnr.sh ../shared/video/opening.mp4 $F/op/frames 60
node tools/rowlines.mjs $F/flat/t53.40.png --at 0,0,1   # the lines between rows in a flat frame
node tools/rect.mjs opening/index.html 2560 1600 "#win,#eyeg,#bar" 4 25 32.5
```

- **Rests:** `pairs.sh` lists the stretches where the picture stands still. It counts a pair as still above 58 dB. The night moves a little on its own (the aurora, 3 to 5 levels of 255), so while the camera stands back on the desktop the scan finds no rest where the eye sees one. `diffbox.py` tells the two apart: a box in the sky with a change of 3 is the night.
- **Jumps:** a pair far under both neighbours is one frame that pops. Typed letters, a label that changes and a key press are jumps that are meant.
- **Lines between rows:** render flat frames through every move of the list, one per frame, and run `rowlines.mjs` over them. A missing line shows as a row twice as high. The detector doesn't see the two lines beside a selected row in the middle of the list, also not in the real picture `history-expiry-dark`: look at them with `pixels.mjs`. Where two lines lie 2 px apart the detector can miss one. Look at that column with `pixels.mjs`. While the list scrolls the frame is blurred on purpose, and the detector reads nothing there.
- **Against the frames:** `psnr.sh` compares a finished file with its frames. Above 45 dB on average the file looks like the frames. The lowest frame says where the picture is hardest.
- **The loop:** the seam of the opening's frames is 66 dB, of the files 44 to 52 dB.
- **The page's numbers:** `rect.mjs` prints where the window and the eye of the fox lie in the frame. The page needs them for `data-window` and `data-eye`. The eye is green while the camera stands one step back and returns, so give the page its place in both positions and the seconds between (`T.land`, `T.back`, `EYE` in the scene). `data-back` begins with these seconds, from `T.out` to `T.back` + 1.0, when the camera is home again.

Not checked by any of this: how a file plays in a browser.

## How long it takes on this Mac
Measured on 2026-12-28 with two render jobs. The load of the Mac was between 15 and 150 that day, and it shows: the same encode took 5 or 17 minutes.

| Step | Time |
|------|------|
| A few single pictures (`--times`) | 5 to 15 s |
| The opening, 3204 frames at 2560x1600 | 6 to 9 min |
| The opening's large and small file with `THREADS=3` | 5 min |
| `psnr.sh` on the opening's files with `THREADS=2` | 4 min |
| 100 flat frames for `rowlines.mjs` | 10 s |
| `pairs.sh` over 2,000 frames | 2 to 6 min |
| `times.mjs`, `cues.cjs`, `tour-film/vtt.mjs` | seconds |

## Mistakes that were made and how to see them
| Mistake | How it shows | How to find it | What prevents it |
|---------|--------------|----------------|------------------|
| Lines between rows missing | After the key had melted, the rows that moved up had no line between them | `rowlines.mjs` on flat frames: a row twice as high | A row is cut with the 2 px line under it and moves with it |
| No lines while the list forms | The four copies that become rows stood in the list for 0.4 s without a line, until the real list took their place | Frames from the moment the rows land to the swap, enlarged. A column between the number and the picture of a row crosses no text: the line is about 20 levels lighter than its ground | A row set as text has the line of the real row. It comes in while the card loses its free edge (`applyCard`) |
| The edge of the window changes in one frame | The outline went from stepped to smooth when the box of the screenshot's row came in, a jump of 60 dB that only `pairs.sh` showed | `pairs.sh`, "jumps", then `diffbox.py`: a box as large as the window with changes on its edge alone | The box `#ov` is always there. A change of state is an exact cross-fade (`over`), so the half see-through edge of the pictures never adds up |
| The melt ran over a line | Drips of the melting row covered the line under it and the row below | The same, on the frames of the melt | The melt is clipped to the 116 px of its own row |
| Rows that blink | A row or a label shows for one frame and is gone | `pairs.sh`, "jumps", then `diffbox.py` for the place | Two states change into each other over 0.25 s. Only a real label changes in one frame |
| Seam in the loop | The last frame doesn't lead into the first | `pairs.sh` prints the seam. Under 45 dB it can be seen | The scene ends in the state it begins with, and the frame after the last is frame 0 |
| Softness | The window looks soft beside the real app | Compare a still with the picture at the same size | Camera scale 1 at most, frames of 2560 px for the page, nothing enlarged |
| Soft text set anew | A word set as text was heavier or lower than the real line | `fitline.mjs`, then look at both enlarged | Give `fitline.mjs` the weight. A heavier weight can win by its width alone |
| A label as a patch | A label cut from one picture stood as a lighter box on a row of another picture | A flat still with the dark levels stretched (`colorlevels` in ffmpeg) | `inkOf` and `lay` in `lib/appwin.js` take the ink of the label alone and lay it on the new ground |
| A pale label | A label set on a blue row lost its colour, because every pixel got the colour of one light pixel | Enlarge it beside a real label of the same kind | `inkOf` keeps each pixel's own colour and uses the mean of the farthest pixels only to measure how much ink a pixel has |
| The wrong row selected | The key melted while another row was selected, so the preview showed something that wasn't protected | Watch the selection and the preview at each change of the list | The row that changes is the selected one, and the preview beside it is its own |
| Old and new pictures in one render | Copy in one second, Paste in the next | `ls -lT ../shared/app` before the render | Render only when every picture of the scene is from the same build |
| A press that nobody sees | A button was pressed for 0.1 s, or the menu it opened covered it at once, so on a phone the pointer seemed to miss it | Enlarge the frames of the last 0.3 s before each click | The pointer is there 0.28 s before the click, and the press ends before anything opens |
| Rests too short | A caret that went out, the flare of the ferns or the sheen of a window ran on into the rest | `pairs.sh`, the list of still stretches | A thing that belongs to a change ends with the change |
| A file measured against the wrong frames | PSNR of a WebM far too low | A log with `inf` or fewer lines than frames | `psnr.sh` gives both sides their time from the frame number |
| Too much at once | The load of the Mac went over 70 while a render, the sheets and an encode ran together, and other people's tests ran on it | `uptime` before and during each step | One step at a time, encoders with `THREADS=2` |
| Copy in a small picture inside a picture | The setup shows a small History window of its own, and it still said Copy | Look at every picture at full size before it goes into a scene, also at what it shows inside | Ask for the picture again. Nothing inside a picture is changed here |
| A command that stops half way | In zsh a pattern that matches nothing ends the whole line | The step after it never ran | Put steps in a bash script |

## What is real and what is drawn
Every window, row and label comes from the pictures in `../shared/app/`. A protected row shows dots from its first frame to its last.

**Drawn in the opening:**

- The slot, the four copies that fall, the frost, the night with the fox and her eye. The copies are rows set again as text (`lib/rows.js`), because they are shown larger than the pictures allow.
- The piece of menu bar with the fox and the clock, the made-up window "Sky forecast" with its chart (`opening/aurora.svg`), the crosshair, the frame, the flash, the file on the desktop and its copy flying into the list. The menu is the real picture `menu-dark`.
- The row of the screenshot (row 3), the numbers 4 to 8 of the rows under it, and the counts "All 18", "Proxies 2", "Images 2", "18 items".
- The pressed keys (⌘C, ⇧⌘4, ⌘S): the white caps of the tour. `CAPS` holds their places. They stand above the thing they belong to, with night around them, never beside the window (owner, 2026-12-29).
- The controls of the video while it plays: the knob, the blue part of its line, the pause sign and the last digit of the clock. The picture in it is the real clip that the test app has (`opening/sail.webp`, see below).
- The edit of the note: the word in the title, the selection, the caret, and "Save changes" and Undo at full strength. In `edit-markdown-dark` both are pale, because nothing is written yet, so `buildEdit` takes them out of their ground. The pale filters are a veil over the real ones.
- The melting of the key.
- The pointer, and the light and the press of each button it clicks (the way of the pointer and `PRESS` in the scene). There are no rings at the clicks (owner, 2026-12-29).
- The eye of the fox turns green once: when the screenshot stands in History as a row. It fades in over 0.3 s, holds `EYE.hold` and goes back over `EYE.back`. It is white at the end of the loop (owner, 2026-12-28).
- The replacement of the JSON item: a click on "Replace item…" in `pretty-json-dark`, the same window becomes `replace-json-dark`, a click on "Replace stored item" closes it. The two pictures are real and have one size. The change between them is a cross-fade, how the app changes the window was not seen. From that click on every view of the list is a picture with the tidy item.
- The change to Light and back to Dark: a leaning line of light crosses the window (`sweep` in `lib/appwin.js`). Both states that stand still are real pictures.
- The set "Documents" appears after one click. In the app it is a click and a choice in a menu.
- The countdown of the key is shortened: "left 7 min" when it is chosen, "left 2 min", then the label of the last seconds, then it melts. The last one read "left 37 sec" in the first pictures and "left 36 sec" in those of 2026-12-28.

**The clip:**

The video in the preview is `EveningSail.mp4` from the test app of the project (`UITestHost/Samples/` on `dev`), a drawn clip of 6 s. `../shared/video/sail.mp4` is the same clip, and the page plays it too (`playing.js`). The opening has its first 56 pictures on one sheet:

```bash
ffmpeg -i ../shared/video/sail.mp4 -frames:v 1 -vf "scale=726:408:flags=lanczos,tile=8x7" $F/sail.png
cwebp -q 80 $F/sail.png -o opening/sail.webp
```

**The key:**

The key that melts is the selected row, and the preview beside it shows a protected item. Both come from `history-expiry-dark`, where a key is selected (row 4). Three things in them are set anew by `lib/appwin.js`, so that it is the key of the long list:

- The number of the row is covered with the ground beside it, because the rows of the long list have none.
- The title is the "...nly" of the key's own row in `music-dark`, not the "...456" of the other test list.
- The label is the one of the moment: "left 7 min" from `music-dark`, "left 2 min" and "left 36 sec" from rows 5 and 6 of `history-expiry-dark`. A selected row shows the label alone, without "Protected", as row 4 does.

`inkOf` reads the ink of a title or a label from its own ground, `erase` takes the old one away, `lay` sets the ink on the new ground. Check the result enlarged beside the real label, and with the dark levels stretched. When the key has melted, the next row ("Studio notes") is selected and its preview shows. The key is chosen with a click and rests for 1.2 s before its clock counts.

**What doesn't match a real session:**

- The JSON row says 82 B and its preview 75 B before the replacement. Both are real pictures of two test lists. After it both say 107 B.
- The rows of the long list keep their own numbers, which don't count the new row of the screenshot.

## The films of the tour
`tour-film/` makes two films out of the tour of the page: `tour` with all thirteen scenes and `short`, the App Store video with seven of them. Both have one scene more that the page doesn't have, `look`: the window turns Light and Dark again. The page is filmed as it is. A scene that changes on the page changes in the films at the next run, and nothing in `../page/` is edited for them.

**How it works:**

- `clock.js` goes into the page before its own scripts. It takes the place of `performance.now`, `Date`, `requestAnimationFrame`, `setTimeout` and `setInterval`, and it holds every CSS transition and every `element.animate()` at its start and moves it by the same step. A step is 40 ms or less, because `take.js` takes at most 50 ms for one frame.
- `timeline.cjs` is the film as a table of beats: which scenes it shows, on which beat each one begins, and on which beat each action of the scene happens. The film has 120 beats a minute and four to a bar, and that never changes. Between two actions a scene runs as fast as it has to, and the speed changes softly. A scene is entered by a click on its name in the line at the bottom, as a visitor would do it. The change from one scene to the next is the page's own glide.
- The loop behind the first words is a video. `capture.mjs` stops it and sets it to the right frame for every frame of the film.
- `film.css` and `film.js` are the film look: the links, the line of names, the buttons and the small print are hidden, the headlines are set large in two lines, two scenes get a small second line, and the last card is drawn. The eye of the fox is held dark outside the scene of the screenshot. The words on the right stand in the middle between the window and the edge of the picture.
- The scene `look` is filmed in the scene Four ways. `film.js` lays a copy of the window over it, in the colors of Light, and cuts it off at a leaning line of light. `LOOK` in `timeline.cjs` has its times. The colors in `film.css` are measured in `../shared/app/photo-light.webp`.
- `follow.cjs` knows when the films are behind the page. See "After a change of the page".
- `capture.mjs` sends each frame as a PNG straight into ffmpeg, which writes one lossless file. No folder of pictures is made. The films are 0.35 GB and 0.75 GB in that form.

**Film and encode:**

```bash
F=/path/outside/the/repository
node tour-film/capture.mjs short $F/short.mkv                 # 899 frames, about 2 min
node tour-film/capture.mjs tour $F/tour.mkv                   # 2880 frames, about 6 min
mkdir -p $F/silent $F/master
bash tour-film/encode.sh $F/short.mkv $F/silent/tour-short 2080 30 $F/master/tour-short.mp4 11
POSTER=4.93 bash tour-film/encode.sh $F/tour.mkv $F/silent/tour 1380 32 $F/master/tour.mp4 16
node tour-film/vtt.mjs $F/tour.words.json $F/silent/tour.vtt
```

`capture.mjs` writes `<film>.words.json` beside the film: which words stood on the screen from when to when, read off the page while it was filmed. The caption track comes from that file, so it can't disagree with the picture. The numbers after the output name are the rate of the H.264 file in kbit/s, the quality of the AV1 file (only with `AV1=1`), and the path and quality of the master.

**Change a time:**

The times are the table `FILMS` in `timeline.cjs`. A shot is `[scene, beat it's entered at, beat its first bar begins at, { second of the scene: beat after that bar line }]`. An example: `['find', 15, 16, { 0.45: 0, 0.95: 1, ... }]` enters the scene on beat 15, the window arrives on the bar line of beat 16, and the keys go down one beat later. Four rules keep it music:

1. A scene is entered one beat before its bar line, so the glide arrives on the line.
2. An action stands on a beat. A typed letter has a quarter of a beat (`typed()` writes them).
3. The film is made of phrases of four bars. Light, the ice and Enjoy! each begin a phrase or a bar of their own.
4. No part of a scene runs faster than about 2.3 times its speed on the page. The script prints the speeds.

`PAGE` in the same file repeats the moments of `take.js`, and `LOOP` those of the opening. When a moment moves there, change it here and in `FILMS`.

```bash
node tour-film/timeline.cjs                     # both tables: shots, speeds, and every action with its bar and beat
node tour-film/cues.cjs                         # the same moments as JSON, to look at
```

**What the music needs to know:**

120 beats a minute, four to a bar. The tour has 48 bars (96 s) and the short 15 (899 frames, under the 30 s that Apple allows). A song that keeps this pace fits without a change, whether it's written or recorded. The songs start one frame late, because a click is seen one or two frames after its beat.

| Part | Tour, bars | Short, bars | What the music does |
|------|-----------|-------------|---------------------|
| Copies fall, frost, window | 0 to 3 | 0 to 2 | A few notes, one for each copy |
| Search, filters, Paste | 4 to 11 | 3 to 6 | The tune begins |
| The fox and her menu | 12 to 15 | - | Lighter. The beat stops while the app is paused |
| Screenshot | 16 to 19 | 6 to 8 | No drums in the tour, saved on the first beat of the last bar |
| Transform, edit, four views | 20 to 31 | - | The tune again, fuller |
| Light and Dark | 32 to 35 | 9 | The widest place |
| The key melts | 35 to 38 | 10 to 12 | Nearly nothing |
| Setup | 39 to 43 | 12 | Builds up on the chord before home |
| Enjoy!, the icon | 44 to 47 | 13 to 14 | Home, the last chord rings |

When a beat in `FILMS` moves, render the songs again: they read this table themselves, and the notes for clicks and keys take their beats from it. A change of the phrases needs a new chart of chords.

**After a change of the page:**

1. `node tour-film/follow.cjs` names the lists of times in `../page/take.js` and in the opening, and the headlines, that changed since the films were fitted. `timeline.cjs`, `capture.mjs` and `node ../tools/test.cjs` say the same. Change `PAGE`, `LOOP`, `WORDS` and `FILMS` in `timeline.cjs` where they are behind, then remember the new state with `node tour-film/follow.cjs --accept`. A longer rest at the end of a scene (the second number in `TIME`) isn't a change for the films: they hold a scene as long as the music wants.
2. Film both films again, each into a new file, and compare the new file with the old one frame by frame. The frames that differ have to be the ones the change was about.
3. Look at the sheets, then encode and write the caption track.
4. Render the songs again (`../music/README.md`).

**Change a word:**

The headlines are `WORDS` in `timeline.cjs`, the small second lines `NOTES`, the last card `CARD`. A line break is `\n`. Keep two lines. A headline that is not in `WORDS` is taken from the page and broken after its first sentence.

**Check:**

```bash
node tour-film/capture.mjs short $F/look --stills 0.5                     # one PNG every half second
node tour-film/capture.mjs tour $F/join --stills 1 --from 63 --to 64      # every frame of one second
ffmpeg -i $F/short.mkv -vf "select='not(mod(n\,15))',scale=640:-1,tile=4x5" -fps_mode vfr $F/sheet-%02d.png
```

- Film a film twice and compare the two files frame by frame with the `psnr` filter of ffmpeg. They have to agree to 50 dB or better in every frame. Where they don't, something in the page followed the real time.
- The word list that `capture.mjs` prints says how long each line stands. In the short no line may stand under 1.5 s.
- The eye is green only after the screenshot has landed: look at the sheet.

**Mistakes that were made:**

| Mistake | How it shows | What prevents it |
|---------|--------------|------------------|
| The frost that sweeps over the window when the view changes was missing in one take and there in the next | Two takes differ by 23 dB for 13 frames at each change of the view. The first sweep of a take was always there, the later ones mostly not | `take.js` makes the sweep with `element.animate()` on `.rime`, a layer that is clear the rest of the time. The clock holds that animation and moves it, the page reports the right opacity, and headless Chromium still draws nothing. `will-change: opacity` didn't help. `film.js` reads the value each frame and sets it as plain style with `!important`, which is drawn every time. A new effect on the page that is made with `element.animate()` on a clear layer needs the same, so compare two takes after any change to the page or the clock |
| "Enjoy!" was still fading while the name on the last card came in | Two words half there at once, 0.3 s | The page fades its words over 0.35 s by itself. `film.js` turns that off for the last card and takes the word away first |
| A sheet made with the `fps` filter showed frames up to 0.25 s off | A moment seems early or late on the sheet | Pick frames by number: `select='not(mod(n\,15))'` |
| Two films compared without setting the frame times | PSNR of 32 dB with a worst frame of 17 dB for a good file | `settb=1/30,setpts=N` on both inputs before `psnr` |

## Put a song under a film
`tools/add-sound.sh` puts a finished WAV under a silent film. `tools/encode-preview.sh` writes the form Apple asks of an app preview (H.264 High 4.0, 1920x1080, 30 fps, 10 Mbit/s, AAC 256 kbit/s stereo, about 33 MB), which stays out of the repository. `add-sound.sh` can't write over the file it reads: give it the silent film in another folder.

```bash
bash tools/add-sound.sh $F/silent/tour-short ../music/out/short/first-snow.wav $F/tour-short
node tools/audio-check.mjs ../music/out/short/first-snow.wav $F/pics $F/tour-short.mp4
```

`audio-check.mjs` prints level, true peak, mono sum and the shift of each file against the WAV. The level has to be -16 LUFS, the true peak under -1.5 dBTP.

## Compare drawn rows with the real ones
`tools/rows-check.html` puts the real rows, the drawn ones and the difference of both side by side: `node tools/render.mjs tools/rows-check.html $F/rows --times 0 --w 1960 --h 620`.
