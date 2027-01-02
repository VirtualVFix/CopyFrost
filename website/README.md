# The website and its sources
Everything the website is made from: the webpage, its opening, the films of its tour and their songs. Start here to change or rebuild any of it.

## Links
- [The website](https://virtualvfix.github.io/CopyFrost/)

**Internal**:

- [Guide to the website](../docs/engineering/site.md): message, rules, app pictures, publishing
- [Style](../docs/engineering/site-style.md): color, type, motion, words, and which line of code does what
- [Films](../docs/engineering/site-film.md): how the opening, the films and the music have to look and sound
- [film/README.md](film/README.md): commands for the opening and the films
- [music/README.md](music/README.md): commands for the songs, and where the instruments come from
- [Prompts](../docs/prompts/site.md): briefs for AI sessions

## What is where
| Folder | Holds |
|--------|-------|
| `page/` | The webpage. `index.html` is the page with the tour. `tutorial.html`, `faq.html` and `privacy.html` are made from the documents of the app, never by hand. |
| `shared/app/` | Pictures of the real app, taken in the test Mac. The webpage and the films use them. `sources.json` says how each was taken. |
| `shared/art/`, `shared/video/` | The drawn night, and the video files that the webpage plays |
| `film/` | The opening of the webpage, and the program that films the tour |
| `music/` | The songs, written in code, and the page to listen to them |
| `tools/` | Checks of the webpage in real browsers |

Not in git, because a tool brings or makes them: `node_modules/`, the fonts in `page/fonts/`, the instruments in `music/samples/`, the songs and films in `music/out/`. The last film with sound isn't here either: the owner hasn't chosen a song yet.

## Set up a new clone
Run this once, in the top folder of the repository:

```sh
git fetch origin site:refs/remotes/origin/site
python3 -B scripts/site.py fonts website/page
cd website && npm install && PLAYWRIGHT_SKIP_BROWSER_GC=1 npx playwright-core install chromium-headless-shell webkit firefox
```

`PLAYWRIGHT_SKIP_BROWSER_GC=1` keeps the browsers of other projects, which Playwright would delete. So when a check says that a browser is missing, run the last line again, and not the one that Playwright prints. `webkit` and `firefox` are for `check.cjs full`, and its check `fit` uses Google Chrome from the Applications folder. You need Node 22 or later. `ffmpeg` and `cwebp` (`brew install ffmpeg webp`) are only for films and songs, and the songs also need `python3 -I website/music/samples.py`, which fetches 400 MB of instruments.

## Look at it and check it
From the top folder. The first command stays open and prints the address, `http://127.0.0.1:8791/page/`.

```sh
python3 -B scripts/site.py serve website
python3 -B scripts/site.py check website/page
```

When 8791 is taken by another program, give `serve` a free port: `serve website 8793`. The checks below look at 8791, so tell them, too, or they check the other copy: `ADDRESS=http://127.0.0.1:8793/page/ node tools/visit.cjs`.

**All checks with one command**, from the top folder. It shows this copy on a port of its own, so nothing else has to run:

```sh
node website/tools/check.cjs
node website/tools/check.cjs full
```

The first one takes under a minute and belongs after every change. `full` takes up to an hour, for everything larger than a correction. Its last line names the tree it checked. A name runs only that check, such as `check.cjs play,press`. The single tools, from `website/` with `serve` still open:

| Command | What it finds | Time |
|---------|---------------|------|
| `node tools/test.cjs` | Faults in the scrolling of the tour, in the order and loading of the motion (`opening.test.cjs`), in the ring of the seasons, their days and their history (`events.test.cjs`), films or slides that are behind the page, and pictures that load too early. No browser. | 12 s |
| `node tools/fox.cjs 7` | A small fox that stays in the middle of a turn, jumps from side to side, looks the wrong way after an act, or runs twice in one picture. It plays all she can do on a clock of its own. Another number plays another order. | 5 s |
| `node tools/visit.cjs` | Broken pictures, errors, dead tabs, requests to other servers, pages that are too wide | 1 min |
| `node tools/play.cjs` | If the first scroll plays the tour and the next one stops it, with a wheel, a trackpad and a finger | 1.5 min |
| `node tools/fit.cjs OUT chrome 1440x790,390x664t` | Words that are cut or covered, at any window size. It also saves a picture of each scene, so look at them. It uses the installed Chrome. | 40 s a size |
| `node tools/press.cjs OUT` | If the pointer of the tour hits what it presses, and the control shows that it's pressed, in 14 sizes. It saves a picture of every press. | 1 min |
| `node tools/swap.cjs` | If a slow line shows the same page and keeps showing it: first a still picture for each scene, then slides, then the moving tour, without a jump and without an empty stage. Also after a press on **Play the tour** or **Pause**, a scroll or a key before the scripts are here, a reload, **Top**, a turn of the phone, when the pictures of **Customize** come slowly, when a script or a picture is missing, when the frost on the buttons comes slowly, when the visitor goes back up before the opening is here, and with reduced motion. Also if a season comes on its days, follows the one before, and changes nothing but its own things, and if `?style=simplify` loads nothing more. It looks at every frame. Behind the size stands the name of a case, such as `node tools/swap.cjs chromium 390x844t tread`: `ice` measures the contrast on the ice and its cracks, `heat` looks where a button begins to get warm, `perch` and `tread` watch the fox and the snow on **Top**, `corner` watches **Top** leave the tour, `season` turns the window of the seasons, `store` looks at what the fox does on a long and on a small button, `melt` watches the snow and the water on the buttons while a season goes over into the next, and `clock` counts what runs in one picture. | 2 min |
| `node tools/swipe.cjs chromium 390x664t` | If a swipe to the side leads through the tour and the pictures below it, and if the picture is in view after each choice | 1 min a size |
| `node tools/slow.cjs` | How the webpage loads on a bad line: when the words, the first picture, the motion and the tour are there, and which parts of the motion were seen as stills and as films | 1.5 min |

`visit.cjs`, `play.cjs` and `fit.cjs` take another browser and size, see their first lines. Safari and Firefox come with `PLAYWRIGHT_SKIP_BROWSER_GC=1 npx playwright-core install webkit firefox`. On a busy Mac `play.cjs` and `fit.cjs` can report a fault that isn't there, so run that case again alone. `check.cjs` does that by itself. `play.cjs firefox swipe` does so about every third time, also for a page that didn't change.

On phones `fit.cjs` always names **Find**, **Filter**, **Transform** and **Edit**: there the camera is near on purpose, and the window covers the words for some seconds. To see if a message is new, run it on the live website, too, with `ADDRESS=https://virtualvfix.github.io/CopyFrost/`.

## The scenes of the tour
This table repeats the headlines of `index.html`. No check compares them, so change them here, too.

| `id` in `index.html` | Name in the line | Headline | In the short film |
|---|---|---|---|
| `top` | - | You copied over it. It’s still here. | Yes |
| `kept` | Kept | The clipboard holds one thing. CopyFrost keeps the rest. | Yes |
| `find` | Find | Type a word. There it is. | Yes |
| `filter` | Filter | Only what you need. |  |
| `paste` | Paste | Pick it. It’s pasted. | Yes |
| `menu` | Menu | Click the fox. |  |
| `screenshot` | Screenshot | A screenshot saves itself. | Yes |
| `transform` | Transform | Messy in. Clean out. |  |
| `edit` | Edit | Fix it before you paste it. |  |
| `views` | Four views | Four ways to look at it. |  |
| `key` | Key and pin | The key melts. The pin stays. | Yes |
| `customize` | Customize | Customize it for the way you work. |  |
| `enjoy` | Enjoy | Enjoy! | Yes |

## Change something
| You want to change | Change it in | Then |
|---|---|---|
| Words of a scene | `page/index.html`, the `<section>` with the `id` above | For a headline: the table above, the same words in `WORDS` of `film/tour-film/timeline.cjs`, then both films and their captions again. `node tools/test.cjs` compares only the words, not the films. |
| Words below the tour | `page/index.html` | The same fact in the tutorial, the answers or `PRIVACY.md` |
| Tutorial, answers, privacy | `docs/release/docs/tutorial.md`, `faq.md`, `PRIVACY.md` | `python3 -B scripts/site.py pages website/page` |
| How long a scene rests | `TIME` in `page/take.js`, the second number | The same number in `tools/test.cjs`, which repeats some of `TIME`. The films stay: they hold a scene as long as the music wants. |
| What happens when in a scene | `page/take.js`, see the table in the [style guide](../docs/engineering/site-style.md) | `PAGE` and `FILMS` in `film/tour-film/timeline.cjs`, then both films and the songs again |
| A part of the motion behind the first words | `film/opening/index.html`, the moments of that part | Its films and stills in both cuts, the numbers and the description on the page: see [film/README.md](film/README.md) |
| Which part of the motion comes next | `CFOpening.next` in `page/opening.js` | `node tools/test.cjs`, and `node tools/swap.cjs chromium 1440x900 motion` |
| How long a season lasts | `stays` in `SEASONS` of `page/events.js`, the shortest and the longest time in minutes | `node tools/test.cjs` |
| Where a visit begins on some days, such as Christmas | A line in `EVENTS` of `page/events.js`: a name, the first and the last day, the season | `node tools/test.cjs` |
| A season, or the look of one | `SEASONS` in `page/events.js` says which style it wears. A new look is a line in `STYLES`, and its scripts get `data-only="NAME"` in `page/index.html`. Its sign is in `SIGNS` of `page/seasons.js`. | A look with `?season=NAME`, and `node tools/swap.cjs chromium 1440x900,390x664t season` |
| What the small fox does, and where | `ACTS` in `page/pup.js`, `TRICKS` in `page/take.js` for the tour, `page/stairs.js` for the time rows, `page/perch.js` for the buttons **Pause motion** and **Top** | `node tools/fox.cjs`, and large pictures of it. All she can do is under "What moves" in the [style guide](../docs/engineering/site-style.md). |
| The ice, or the snow on the buttons | `page/ice-looks.js`, `page/snow-caps.js` | `node tools/swap.cjs chromium 1440x900 ice,caps,tread`, and a look with `?style=ice` and `?style=snow` |
| Snow or water on the ice, or mist and water on the buttons | `page/dust.js`, `page/water.js`, `page/dew.js` | The same with `over,calm` added, and a look with `?style=light-snow` and `?style=wet` |
| What a slow line sees first (`?style=simplify` in the address holds it) | `page/index.html`, the `<figure class="still">` of a scene, and `SLIDES` in `page/take.js` | `bash tools/stills.sh` for the small pictures, then `node tools/swap.cjs` |
| What loads when | `page/opening.js`, `page/later.js` and the end of `page/take.js` | `node tools/slow.cjs`. The order is under "Loading" in the [style guide](../docs/engineering/site-style.md). |
| The films | `FILMS` in `film/tour-film/timeline.cjs` | The songs again |
| A song | `music/songs/NAME.mjs` | [music/README.md](music/README.md) |
| A picture of the app | `docs/engineering/site-pictures.csv` | "Pictures of the app" in the [guide](../docs/engineering/site.md) |
| The picture that chats show for a link | `node tools/preview.cjs OUT.png` | The command in its first lines |

A visitor on a slow line sees the same page as slides first, so a change of the page changes them, too. "The page on a slow line follows the page" in the [style guide](../docs/engineering/site-style.md) says what belongs to what.

After every change: `node website/tools/check.cjs`, and a look at 1440 and 390 px, once more with `?style=simplify` in the address. Everything larger than a correction goes the way in the [guide](../docs/engineering/site.md): a brief, tests first, the change, a review by somebody else.

## Words for the address
They work on the public website, too, and change nothing for other visitors. Without them the page goes on with the seasons where the visitor left it. The checks always begin with the season of the day and stay in it, by `steady()` in `tools/browser.cjs`.

| Behind the address | Shows |
|---|---|
| `?season=winter` | The page in this season, and it stays there. The names are in `SEASONS` of `page/events.js`. |
| `?pace=10` | Each season lasts ten seconds. With `?season=` the page doesn't go on by itself, so use it alone or with `?date=`. |
| `?style=snow`, `?style=ice` | The same by the name of the look: the first season that wears it |
| `?style=light-snow`, `?style=wet` | The usual ice with a little snow on it, or melting, with puddles, drops and misted buttons |
| `?style=simplify` | The page as a very slow line shows it: still pictures and slides, no frost and no fox. It has no clock window, and it keeps the season it began with. The rest is never loaded, except the film of the preview **Video**, when you pick it. |
| `?date=12-25` | A first visit on that day. With a year, too: `?date=2027-03-01`. |
| `?line=NAME` | Another ground for the small fox. The names are in `LINES` of `page/events.js`. |
| `?cursor=chase` | The fox runs to the pointer on snow, too, where she hunts it otherwise |
| `?simple=10` | The slides for ten seconds, then the moving page |

Join two of them with `&`, as in `?style=snow&cursor=chase`.

## Put it online
A push of the branch `site` changes the public website at once. It needs the owner's yes each time. The steps are in "Publish" of the [guide](../docs/engineering/site.md).

## License
The website is under the [GNU GPL v3 or later](../LICENSE), like the app. The fonts Albert Sans and Red Hat Display are under the SIL Open Font License, with its text in `page/fonts/`. The instruments of the songs are in the public domain, see [music/README.md](music/README.md).
