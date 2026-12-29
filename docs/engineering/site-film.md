# Films of the web site

**Related**:

> [Web site](site.md): message, parts and the way of a change  
> [Style of the page](site-style.md): the look that the films share  
> [Prompts for the site](../prompts/site.md): briefs for picture, sound and review

There are three kinds of films. The **opening** runs without sound behind the first words of the page. The **tour film** is the tour of the page itself, filmed: 30 s for the App Store and the whole of it for sharing. The **film** came before it and tells the same story with scenes of its own. All look like the page: one night, one window, one shot. This guide says how they look and sound, and how to change one second without a new film.

## Links
**Internal**:

- `media-src/` in the site worktree: scenes, scores and tools, with a README that has every command
- [scripts/site_pictures.py](../../scripts/site_pictures.py): takes the app pictures that the films use
- [site-pictures.csv](site-pictures.csv): the list of these pictures

## Files
| File in `shared/video/` | Size | Length | Limit | Sound |
|---|---|---|---|---|
| `opening.mp4`, `opening.webm` | 2560x1600, 60 fps | 40 to 54 s | 8,000 KB each | None |
| `opening-small.mp4` | 1280x800, 60 fps | The same | 2,500 KB | None |
| `opening-tall.mp4` | 1280x960, 60 fps | The same | 3,500 KB | None |
| `tour-short.mp4` | 1920x1080, 30 fps | 29.5 to 29.97 s | 8,000 KB | Yes, after the owner's choice |
| `tour.mp4`, `tour.webm`, `tour.vtt` | 1920x1080, 30 fps | 80 to 88 s | 15,000 KB each | Yes, after the owner's choice |
| `film.mp4`, `film.webm`, `film.vtt` | 1920x1080, 30 fps | 55 to 66 s | 15,000 KB each | Yes |
| `film-short.mp4` | 1920x1080, 30 fps | 15 to 30 s | 8,000 KB | Yes |

The opening and the film have a poster that shows the app and works on its own. 1 KB is 1000 bytes. The short film in the form that Apple asks for has about 33 MB and stays out of the repository.

## The look
- **One shot.** Nothing is cut. A thing changes into the next one: a row opens, a window turns, frost grows over it.
- **Place.** The window stands on the right, tilted a little in space, with one soft shadow. The words stand on the left on calm, almost black ground. Frost grows from the right edge.
- **Words.** Red Hat Display 600, white, two short lines, the small ice blue bar above them. One thought at a time. They stand for at least 1.5 s. The opening has no words, because the headline of the page lies over it.
- **Camera.** Slow, with few moves. It never stops hard. It never comes so close that a picture is larger than its own pixels.
- **Keys.** A pressed key is a white cap with dark letters, the same in the opening, the tour and the films. It stands above the app, or beside it with free space around it. Dark caps close to the window looked like a part of it. (Owner, 2026-12-29.)
- **A click is a pointer and a pressed control.** The pointer of the tour glides to the button, the button lights up under it and goes down with the press. No rings around the pointer. Nothing in the list selects itself: the pointer or a key does it. (Owner, 2026-12-29.)
- **Upright screens have their own cut.** The scene draws the same story with `?tall=1`, with the window in the middle and larger. A crop of the wide film left an empty half on a small phone. (Owner, 2026-12-29.)
- **What plays, moves.** A video in a preview shows its real clip, not a still with a knob that moves. The clip is the one of the test app.
- **Rest.** After each change the picture rests for at least 1.2 s. When a film gets too full, take a moment out. Don't make it faster.
- **The eye.** The eye of the fox turns green once: at the moment the screenshot lands in the list without a copy. It holds for about 2 s, then fades. It stays white before and after that, also at the end. (Owner, 2026-12-28, instead of the end of the film.)
- **A transform is used, not only shown.** The film clicks **Replace item...**, then **Replace stored item**, and the row in the list holds the result from then on. (Owner, 2026-12-28.)
- **The app.** Real pictures, or rows set again after them. **Paste into active app** is on, so the buttons say Paste. The key that melts is a made-up one and shows dots from its first frame.
- **Lists.** Rows have a thin line between them, always, also while they move up, get filtered or make room. This was wrong once and is the first thing to check. (Owner, 2026-12-28.)

## The story
Loss, relief, use, calm. A copy is pushed out and falls. Frost holds it, and it becomes a row of History. Then the app does its daily work, one thing after the other. A screenshot arrives by itself, and the eye turns green. At the end a key melts, and the pin stays.

A new feature of the app gets a place in the middle part only when it can be seen in three seconds without words. Everything else belongs to the page or the tutorial.

## The tour film
`media-src/tour-film/` opens the real page with a clock that stands still between two pictures, puts a film look over it and takes one picture for each frame. So the film shows exactly what the page shows, and a change of the page needs a new take, not a new scene.

- **Times.** `timeline.cjs` says which scene comes when and how fast it runs. The short one leaves scenes out before it makes them too fast to read: it has no **Transform**. Nothing in it runs faster than 1.75 times the page.
- **Film look.** The bar, the line with its fox, the Play button, Top, Down and the pause button are gone. Each scene has one line of two rows, and it stands for at least 1.7 s.
- **Words beside the window.** On the left they begin at the edge of the picture. On the right they stand in the middle of the free space, under the large keys, with about 150 px to the window and to the edge. Right at the window they looked squeezed, with a hole beside them. (Owner, 2026-12-29.)
- **Light or Dark** is a scene that only the films have, because the page shows the two looks below the tour. A line of light sweeps over the window, it stands in Light for a second or two, and a second line turns it Dark again. Both films need it. (Owner, 2026-12-29.)
- **The eye** turns green once, in the scene of the screenshot. The page also does it in **Edit** and **Key and pin**, and the film look holds it down there.
- **The end** is the end of the tour: **Finish setup**, the window, "Enjoy!", then the icon and the name.

A change of `TIME`, `PACE`, `HANDS`, `FINISH` or `OPEN` in `take.js` moves the film, and with it the music. Say so before you change one.

## Sound
The owner turned down two rounds on 28 December 2026. The first sound had a bell or a click for each small event and no line to follow. The second was calm music that ignored the picture: only 8 of the 24 changes on the screen had a strong moment in it, and it sounded muffled. Since then:

- **The music is written to the picture.** Something in the music itself changes where the picture changes: a new chord, a bass note, drums that come in or stop, a filter that opens. At least 9 of 10 picture changes have a strong accent within 60 ms. The melting key is the exception, there things stop.
- **Small actions are played, too.** A typed letter, a pick in a list, a step of the setup or a second of the countdown gets a note, a chord or a drum of the song itself. `cues.cjs` writes them into `cues.json` as `acts`, beside the big changes.
- **It has a pulse and never falls apart.** Between two changes something always carries on. No click, bell or tick is laid on top of a small event.
- **It has an arc.** Thin at the start, the widest place where the window turns Light, a break for the screenshot, nearly nothing while the key melts, home at the end.
- **It's as bright as a finished production**, within 6 dB in every range. A soft piece is soft in its notes, not in its highs.
- **The tempo follows the film.** Find a pace where every change falls on a beat or between two beats within 50 ms, and bend it by 1 to 2 percent. More is heard as stumbling. Drums, chords and bass use the same grid, or an attack is heard twice.
- **Whooshes for the camera are a file of their own**, in the key of the music and quiet, so that they can be left out. The piece has to fit without them.
- **Where it comes from.** Music written in code, with recorded instruments that are CC0 or public domain. A finished track by another musician is fine when it's CC0 and the license was read at its source. The source is noted beside the score. No known tunes, and nothing from a model that makes music.
- **Level.** -17 to -16 LUFS, true peak under -1.5 dBTP.

Nobody here can listen. So the match with the picture, doubled attacks, jumps in the tempo, wrong notes and the color are measured, and the owner listens before a film is published. The owner chooses among several tracks on a local page that plays each one with the silent film, from the start at every switch.

**One song, several films.** A song is written again for each film, action by action. It keeps its key, its sound, its groove and its tune. Cutting a finished song to another film was tried and turned down: a cut puts a bar line on a scene, but it can't play a click or a letter. (Owner, 2026-12-29.) The original and the film it was written for stay as they are, so the owner can always compare. No song plays with a film it wasn't written for.

The score is a table with one cell for each action: the chord, the bass, the notes struck with it, the tune after it, how full the groove is and how loud. An action that a film doesn't have is left out, and a phrase ends where the next cell begins. So one table makes the song of the long film and of the short one, and a change of the film moves the music with it.

The score takes its times by name from the timeline of the picture. When a time changes, both follow, and a piece can move to another film.

## Change something
1. Find the time in `timeline.cjs` of the scene. Change the number, the text or the picture there.
2. Render single frames around the change first and look at them. Then render only the part that changed, from one still moment to the next.
3. Look at a sheet with two frames for each second, and at the seam of the opening: last frame beside the first one.
4. Encode, check size and quality, write the poster and the captions again. A change of the opening needs both cuts, the wide and the upright one.
5. Write the score again and compare the events, when the film has sound.
6. Update the description of the opening in the page (`#loop-text`) and the captions file. People who can't see or hear the film get the same story.
7. Run `site.py check`, and play the page once at each of the three sizes.

The README in `media-src/` has the command for each step, and a table of the mistakes that were made with the check that finds each of them.

Three things that cost the most time so far:

- All pictures of one scene come from the same build. A window made from old and new pictures says Copy in one second and Paste in the next.
- A sheen, a flare or a caption that runs on into the rest makes the film restless. Whatever belongs to a change ends with the change.
- The names and the order of the events stay as they are, because the scores find their moments by them.

## Check before you hand over
- The lines between the rows are there in every frame.
- No Copy button, no Telemetry, no Logs, no real name, no real key.
- No picture larger than its pixels, no jump of one frame, no text for less than 1.5 s.
- The eye turns green once, when the screenshot arrives.
- With the sound off everything is still clear.
- Level, peak and sync are measured, and the numbers are in the hand-over.

## App Store
Apple takes up to three previews for a Mac app: 15 to 30 s, 1920x1080, up to 30 fps, up to 500 MB. Its rules say that a preview may only use recordings of the app itself, with words and sound added. Our films are drawn after the real app, so Apple may refuse them. `tour-short.mp4` has the right form. If it's refused, record the same moments from the signed app and lay the words and the score over them.
