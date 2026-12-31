# Films of the website

**Related**:

> [Website](site.md): message, parts and the way of a change  
> [Style of the page](site-style.md): the look that the films share  
> [Prompts for the site](../prompts/site.md): briefs for picture, sound and review

There are two kinds. The **opening** is ten short films without sound behind the first words of the webpage, one for each thing it shows. The **tour films** are the tour of the webpage itself, filmed and set to music: 30 s for the App Store, and all of it for sharing. All look like the page: one night, one window, one shot. This guide says how they have to look and sound. The commands are beside the sources.

## Links
**Internal**:

- [website/film/README.md](../../website/film/README.md): the sources of the opening and the films, every command, and the mistakes that were made
- [website/music/README.md](../../website/music/README.md): the songs, the instruments and their licenses, every command
- [website/README.md](../../website/README.md): how to set up a new clone, and what else moves with a change
- [scripts/site_pictures.py](../../scripts/site_pictures.py): takes the app pictures that the films use
- [site-pictures.csv](site-pictures.csv): the list of these pictures

## Files
| File | Size | Length | Limit | Sound |
|---|---|---|---|---|
| `opening/PART.mp4` | 2560x1600, 60 fps | 4 to 10 s, all parts 55 to 66 s | 1,250 KB, all parts 8,600 KB | None |
| `opening/PART-small.mp4` | 1280x800, 60 fps | The same | 380 KB, all parts 2,700 KB | None |
| `opening/PART-tall.mp4` | 1280x960, 60 fps | The same | 480 KB, all parts 3,500 KB | None |
| `tour-short.mp4` | 1920x1080, 30 fps | 29.5 to 29.97 s | 8,000 KB | Yes, after the owner's choice |
| `tour.mp4`, `tour.vtt` | 1920x1080, 30 fps | 96 s | 15,000 KB on a webpage, no limit elsewhere | Yes, after the owner's choice |

The parts of the opening are in `website/shared/video/opening/`, each with a still picture for a slow line, and the webpage plays them. The light files matter most: on a slow line a visitor waits for each of them. No film is on the webpage (owner, 2026-12-28), so the tour films are in no folder of the repository: they're made again from their sources. The opening and the long film have a poster that shows the app and works on its own. 1 KB is 1000 bytes. The short film in the form that Apple asks for has about 33 MB and stays out of the repository.

## The look
- **The parts of the opening fit together in any order.** The page shows them in their order once and then by chance. So each begins and ends with the camera at home and the window at rest, shows nothing that only another part explains, and has a pointer of its own. (Owner, 2026-12-31.)
- **One shot.** Inside a part nothing is cut. A thing changes into the next one: a row opens, a window turns, frost grows over it.
- **Place.** The window stands on the right, tilted a little in space, with one soft shadow. The words stand on the left on calm, almost black ground. Frost grows from the right edge.
- **Words.** Red Hat Display 600, white, two short lines, the small ice blue bar above them. One thought at a time. They stand for at least 1.5 s. The opening has no words, because the headline of the page lies over it.
- **Camera.** Slow, with few moves. It never stops hard. It never comes so close that a picture is larger than its own pixels.
- **Keys.** A pressed key is a white cap with dark letters, the same in the opening, the tour and the films. It stands above the app, or beside it with free space around it. Dark caps close to the window looked like a part of it. (Owner, 2026-12-29.)
- **A click is a pointer and a pressed control.** The pointer of the tour glides to the button, the button lights up under it and goes down with the press. The press takes 0.2 s and ends before the click does something, so nothing covers it. No rings around the pointer. Nothing in the list selects itself: the pointer or a key does it. (Owner, 2026-12-29.)
- **Upright screens have their own cut.** The scene draws the same story with `?tall=1`, with the window in the middle and larger. A crop of the wide film left an empty half on a small phone. (Owner, 2026-12-29.)
- **What plays, moves.** A video in a preview shows its real clip, not a still with a knob that moves. The clip is the one of the test app.
- **Rest.** After each change the picture rests for at least 1.2 s. When a film gets too full, take a moment out. Don't make it faster.
- **The eye.** The eye of the fox turns green once: at the moment the screenshot lands in the list without a copy. It holds for about 2 s, then fades. It stays white before and after that, also at the end. (Owner, 2026-12-28, instead of the end of the film.)
- **A transform is used, not only shown.** The opening clicks **Replace item...**, then **Replace stored item**, and the row in the list holds the result from then on. (Owner, 2026-12-28.)
- **The app.** Real pictures, or rows set again after them. **Paste into active app** is on, so the buttons say Paste. The key that melts is a made-up one and shows dots from its first frame.
- **Lists.** Rows have a thin line between them, always, also while they move up, get filtered or make room. This was wrong once and is the first thing to check. (Owner, 2026-12-28.)

## The story
Loss, relief, use, calm. A copy is pushed out and falls. Frost holds it, and it becomes a row of History. Then the app does its daily work, one thing after the other. A screenshot arrives by itself, and the eye turns green. At the end a key melts, and the pin stays. The tour films tell it in this order. The first round of the opening begins the same way and then shows one thing the app does after the other.

A new feature of the app gets a part of its own in the opening, or a place in the middle of the tour film, only when it can be seen in three seconds without words. Everything else belongs to the page or the tutorial.

## The tour film
`website/film/tour-film/` opens the real page with a clock that stands still between two pictures, puts a film look over it and takes one picture for each frame. So the film shows exactly what the page shows, and a change of the page needs a new take, not a new scene.

- **Times.** `timeline.cjs` says which scene comes when and how fast it runs. It doesn't read the times of the page, it repeats them (`PAGE`), so somebody has to carry a change over. `follow.cjs` says when that wasn't done. The short one leaves scenes out before it makes them too fast to read: it has no **Transform**. Nothing in it runs faster than 1.75 times the page.
- **Film look.** The bar, the line with its fox, the Play button, Top, Down and the pause button are gone. Each scene has one line of two rows, and it stands for at least 1.7 s.
- **Words beside the window.** On the left they begin at the edge of the picture. On the right they stand in the middle of the free space, under the large keys, with about 150 px to the window and to the edge. Right at the window they looked squeezed, with a hole beside them. (Owner, 2026-12-29.)
- **Light or Dark** is a scene that only the films have, because the page shows the two looks below the tour. A line of light sweeps over the window, it stands in Light for a second or two, and a second line turns it Dark again. Both films need it. (Owner, 2026-12-29.)
- **The eye** turns green once, in the scene of the screenshot. The page also does it in **Edit** and **Key and pin**, and the film look holds it down there.
- **The end** is the end of the tour: **Finish setup**, the window, "Enjoy!", then the icon and the name.

**What a change of the webpage does to the films:**

| Changed in `take.js` | Films and songs |
|---|---|
| The rest at the end of a scene, the second number in `TIME` | Nothing. A film holds a scene as long as the music wants. Only `website/tools/test.cjs` repeats some of the numbers. |
| When something happens in a scene, or how long it plays | `PAGE` and `FILMS` in `timeline.cjs`, then film both again. The song only changes when an action lands on another beat. |
| A headline | `WORDS` in `timeline.cjs`, then film both again |
| The look | Film both again |

The App Store film has 899 frames, and Apple allows 30 s. More time for one scene has to come from another one, in whole beats (0.5 s), and the bar lines stay where they are. Tell the owner before you film again, because it's their film that changes.

## Sound
The owner turned down three rounds in December 2026. The first sound had a bell or a click for each small event and no line to follow. The second was calm music that ignored the picture, and it sounded muffled. The third followed the picture so closely that the harmony was lost: chords changed after 3.5, 2, 1.5 or 7 beats, the tempo bent, and echoes rang on over the next chord. So the order is turned around:

- **First the beat, then the film, then the song.** The film is a table of beats (`FILMS` in `timeline.cjs` of the film): 120 a minute, four to a bar, phrases of four bars. The tempo never bends. When picture and music disagree, move the action to a beat, never the beat to an action.
- **One chord at a time.** A chord stands for a whole bar, or half a bar before a new part. All players change on the same beat, and the pedal is lifted with the chord. No echo, no synth voices that are out of tune with each other, nothing that rings into the next chord.
- **A tune that can be hummed.** It moves by small steps, stands on tones of the chord on every beat, and comes back. The chord before home stands before Light and before Enjoy!.
- **Clicks and keys are quiet notes of the chord** that sounds at that moment, on the beat of the action. A typed letter is a sixteenth. They're a file of their own, so they can be left out. No whooshes and no noises.
- **It has an arc.** A few notes at the start, the widest place where the window turns Light, no drums for the screenshot, nearly nothing while the key melts, home at the end.
- **Where it comes from.** Music written in code, with recorded instruments that are CC0 or public domain. A finished track by another musician is fine when it has the pace of the film, it's CC0 and the license was read at its source. Whole bars may be left out where the chords go on. The source is noted beside the score. No known tunes, and nothing from a model that makes music.
- **Level.** -17 to -16 LUFS, true peak under -1.5 dBTP.

A program can't listen. The kit in `website/music/kit/` measures instead, and the owner listens before a film is published. The owner chooses among several songs on a local page, `website/music/listen.html`, that plays each one with the silent film.

| Check | Wanted | Why |
|-------|--------|-----|
| Notes against the chart (`harmony.mjs` on the song's `.json`) | No note on a beat outside its chord, no two notes a semitone apart for longer than 0.3 s, no thirds below A2 | This is what sounds wrong first |
| Share of the finished sound that fits one plain chord (`harmony.mjs` on the sound file) | 79% or more | The songs that were turned down had 62 to 78%, a professional piece of this kind has 80% |
| Attacks against the beat (`sync.mjs`) | 30 to 50 ms after the beat | A click is seen one or two frames after its beat. Sound that comes first feels wrong |
| Tuning of each recorded note | Within 10 cents | Four of the recordings were 12 to 29 cents off |
| Low and high range against a professional piece (`bright.sh`) | Below 250 Hz within 6 dB | A piano with thin basses sounds small |

The songs of the first film stay as they are on the owner's Mac, outside the repository, so the owner can always compare.

## Change something
1. Find the time. For the opening it's the list `STEPS` in `website/film/opening/index.html`, for the tour films `FILMS` in `website/film/tour-film/timeline.cjs`. Change the number, the text or the picture there.
2. Render single frames around the change first and look at them. Then render only the part that changed, from one still moment to the next.
3. Look at a sheet with two frames for each second. For the opening, look at the joins, too: the first frame of each part beside the last frame of the others. Outside the window they're the same picture.
4. Encode, check size and quality, write the poster and the captions again. A changed part of the opening needs both cuts, the wide and the upright one, and its still pictures, which visitors on a slow line see instead of the film.
5. Render the songs again when a beat moved. They read the times of the film themselves.
6. For the opening, update its description on the webpage (`#loop-text`) and the numbers in `.loop` (`data-at`, `data-back`, `data-home`, `data-far`), which come from `parts.json`. `test.cjs` compares them. The tour films use the part `freeze`, so when its times move, change `LOOP` in `timeline.cjs`, too. For a tour film, write the captions file again. People who can't see or hear the film get the same story.
7. Run `site.py check`, and play the page once at each of the three sizes.

[website/film/README.md](../../website/film/README.md) has the command for each step, and a table of the mistakes that were made with the check that finds each of them.

Three things that cost the most time so far:

- All pictures of one scene come from the same build. A window made from old and new pictures says Copy in one second and Paste in the next.
- A sheen, a flare or a caption that runs on into the rest makes the film restless. Whatever belongs to a change ends with the change.
- The names of the moments in `timeline.cjs` stay as they are, because the songs find them by their names.

## Check before you hand over
- The lines between the rows are there in every frame.
- No Copy button, no Telemetry, no Logs, no real name, no real key.
- No picture larger than its pixels, no jump of one frame, no text for less than 1.5 s.
- The eye turns green once, when the screenshot arrives.
- With the sound off everything is still clear.
- Level, peak and sync are measured, and the numbers are in the hand-over.

## App Store
Apple takes up to three previews for a Mac app: 15 to 30 s, 1920x1080, up to 30 fps, up to 500 MB. Its rules say that a preview may only use recordings of the app itself, with words and sound added. Our films are drawn after the real app, so Apple may refuse them. `tour-short.mp4` has the right form. If it's refused, record the same moments from the signed app and lay the words and the score over them.
