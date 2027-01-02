# Style of the website

**Related**:

> [Website](site.md): message, parts, checks and publishing  
> [Films](site-film.md): the same style in moving pictures  
> [Prompts for the site](../prompts/site.md): briefs for a change

The page is one night with one window in it. Everything new has to look as if it had always been there. The owner chose this look on 2026-12-28 from many drafts, so a change of the page stays inside it. A new look is a decision of the owner.

## Color
| Name in `take.css` | Value | Use |
|---|---|---|
| `--night` | `#010a20` | The ground |
| `--deep` | `#04173a` | A section that stands out from the ground |
| `--ice` | `#f3f8ff` | Heads and what matters most |
| `--haze` | `#b4c9e6` | Quiet text |
| `--dim` | `#8fabd2` | The least important words |
| `--blue` | `#8fd0ff` | Accents: the bar above a head, marks, focus |

- The page is dark, whatever the Mac is set to, and so is the app in it. The opening shows Light once, and **What else it does** has a group **Light and dark** that turns the app's window from one to the other. The page itself never changes its look and never names System as a theme. (Owner, 2026-12-28 and 2026-12-29.)
- **Green belongs to the fox.** Her eye turns green at the moment something is saved, first of all a screenshot. Nothing else that the page draws is green, except a switch that is on. It looks like the switch in the menu of the app (`#1fae4b`, off a half clear grey). (Owner, 2026-12-28, the switch 2026-12-29.)
- Small text has a contrast of 4.5 to 1 or more, controls and marks 3 to 1.

## Type
Red Hat Display for heads, Albert Sans for text, no third font. Heads are short, two sentences at most, with the small bar in ice blue above them (30 x 3 px). Text columns have 45 to 70 characters. Keys are written as `kbd`. No capitals as labels, no small labels above heads, no single word of a head in another color.

## Space and order
- All sections share one grid: the same left edge, the same place for the head, the same distance to the content and to the next section.
- One thing per section. Somebody who reads only the heads understands the page.
- Space and the ground tell sections apart. Boxes and lines around everything don't.
- No grid of equal cards, no three columns of prose.

## Pictures of the app
- Real windows, large enough to read, with one soft shadow. Take them with `scripts/site_pictures.py`, never by hand. The list is in [site-pictures.csv](site-pictures.csv).
- **Paste into active app** is on in every picture, so the buttons say Paste. Only the first sections of the tutorial show Copy, because that's how the app starts. The page says once that the option is off at first. (Owner, 2026-12-28.)
- Never show the list on the left of Settings: the test app is a developer build and lists pages that no released app has. The tool cuts it off.
- The windows in the tour are drawn by `window.js`, so that they can move. They follow the real pictures closely. When the app changes, change both.
- On a phone, and beside the list in a small horizontal window, a picture is cut to the part that matters.
- **On a phone the tour shows the whole window**, about as large as the pictures in **What else it does**, and the camera moves near for what matters in a scene. A window cut at the edge of the screen hid the part that the words were about. (Owner, 2026-12-29.)

## Motion
- Slow and soft. Things change into each other. After a change the picture rests for at least 1.2 s.
- The page moves only when the visitor asks for it. **Play the tour**, the Play button and Space start it. A scroll from the top of the page starts it, too: it goes on by itself from the scene where that scroll ends. Any later scroll, the arrow keys and a click on a step move to a scene, play it once and stay there. (Owner, 2026-12-28 and 2026-12-30.)
- **The motion behind the first words is ten short parts.** Each shows one thing the app does, and one dissolves into the next. A visitor sees them in their order first. After that chance decides: a part that was seen less often has a better chance, and none comes back before three others were seen. Whoever stays gets something new, and whoever comes back doesn't start from zero. (Owner, 2026-12-31.) Any part may follow any other, so each begins and ends with the window at the same place.
- **A finger can also go to the side.** On a phone or a tablet a swipe to the left leads to the next scene and one to the right leads back, with the same rules as a scroll. In **What else it does** it leads through all pictures, from one group to the next. What the finger moves follows it a little. Up and down always stays with the page, a finger on the line of scenes leads the fox, and a swipe from the edge of the screen belongs to the browser. (Owner, 2026-12-30.)
- **Top leads to the top and shows nothing on the way.** Where the scenes stand one below the other it jumps, it doesn't drive past them. (Owner, 2026-12-30.)
- Nothing fades in while the visitor scrolls the lower part.
- **Nothing holds the visitor back.** The page scrolls as far and as fast as they want, also through all scenes at once. A small push leads to the next one. No scroll snapping. (Owner, 2026-12-28.)
- **The tour has an end.** The last scene presses **Finish setup**, the small preview grows into the History window, and the page says "Enjoy!". **Down** beside **Top** leads past the tour at any time. (Owner, 2026-12-29.)
- **Top is in one place, and never rides along.** In the tour **Top** and **Down** are two words at the end of the line, and they move up with it. The button **Top** has its place in the corner of the window. When the line has left that corner, the two words fade out and the button comes, so nobody sees two of them, or one that follows the page. (Owner, 2026-12-31.)
- **Play is glass in winter.** Frost creeps over the button while the tour rests, and it melts when it plays, first where the pointer or the finger is. The button **Pause motion** in the opening does the same. It stands in the lower right corner, where **Top** and **Down** are in the tour, so it doesn't cover the app. On a phone it's a sign without words. It's frost on a pane, not a block of ice, and the word stays easy to read. (Owner, 2026-12-29.)
- **All buttons freeze, not only Play.** Frost grows on a button when it has been in full view for a moment, one after the other in a row, and it melts under the pointer, the focus or a finger. A chosen tab stays clear, so the choice is easy to see. A button that leaves the screen starts again the next time. (Owner, 2026-12-29.)
- **A small fox walks on the line of the tour.** The line is ice, and her steps melt into it: a row of paw prints is a scene, a gap is the leap to the next one. She slides when she stops, and at the end she slides in on her belly. She sniffs, listens, hops or shakes herself where the scene gives a reason, and she reacts to the pointer. After a pause she sits down and falls asleep. She's about 20 px high, never covers words, and sits still with reduced motion. (Owner, 2026-12-29 and 2026-12-31.)
- **The ice is pale blue, with fine cracks, and it melts.** The owner chose it from many kinds. The line of the tour and the time rows are the same ice, drawn by the same code. No line in it is straight and no corner is sharp: its upper side is wavy, its lip is round, and its lower edge hangs down in drops. The upper side is lighter than the front, because the light comes from above. A crack is a blue line with a white one beside it. Snow lies on the ice only in the styles with snow. (Owner, 2026-12-31 and 2027-01-01.)
- **Words on ice are dark, words on buttons are light.** The ice is as light as the blocks under snow, so the rows keep one color of words in every style. The buttons stay dark glass. The ferns of frost grow only on them, never on the ice she walks on. (Owner, 2027-01-01.)
- **A row looks as old as it is.** Secrets has nearly melted: it's thin, wet, full of cracks, and it drips. Each next row is harder and bluer and has fewer cracks, and the last one is ice of a hundred years, straight, nearly whole and full of layers. The plain rows, which a slow line sees, follow the same order in their colors. (Owner, 2026-12-31 and 2027-01-01.)
- **The small fox is always somewhere, and only once.** On the first screen she's on the button of the App Store, in the tour on the line, in **How long a copy stays on ice** on the rows, and everywhere else on the button **Top**. She climbs up from behind a button: first her paws and ears, then a look at the visitor, then all of her, and now and then she slips once. When the page scrolls on, she jumps down in front of the button and is gone below the screen. Only then she's seen somewhere else. She needs 25 px between it and the words above it. Small phones on their side (667 x 375 and less) don't have them, and there she stays away. Apart from that jump, nothing she does reaches further than a paw over the ends of the button. She never takes a click from the button or from what lies behind her, and after a while she sleeps. (Owner, 2026-12-31, the first screen 2027-01-01.)
- **What she does on a button depends on its size, and on chance.** On a long one (more than 160 px, such as the button of the App Store) she gets around with every second thing she does: she walks here and there, runs to and fro, hops along it or takes one long leap. On a small one like **Top** that would look strange, so there she stays on the spot, in every season: she licks the ice, jumps, taps it with a paw, goes after her tail, stretches, yawns or howls, and in the snow she rolls. The order is another one on each visit. She never jumps into the words above the long button: each jump is only as high as the room below their letters, so on a phone her jumps are lower. (Owner, 2027-01-02.)
- **She feels the frost, and she loves the warmth.** When the button under her freezes, she sees it come, lifts her paws and shivers. While it's warm under the pointer she enjoys it with her eyes shut: she lies flat on it, treads like a cat, rolls on her back, or sits and smiles. She looks up when other buttons freeze or melt, and in the tour she shivers beside Play. (Owner, 2026-12-31.)
- **Snow lies on a button, and never beside it.** It bends down around the round corners and covers them, in deep snow with a soft tip at each end. It reaches a pixel past the sides and no further, because an end that sticks out straight looks as if it hangs in the air. (Owner, 2027-01-01.)
- **The snow gives way under her.** On a button she treads a trench where she walks, with a small bank beside it. She stands on what is left of the snow, not above it. Flakes fly where she runs and lands, and a lump falls from the edge when she climbs up. After about half a minute new snow has filled her steps. The line and the time rows keep her prints instead. (Owner, 2026-12-31.)
- **She turns like a sheet of paper, in a moment.** She looks to the left or to the right, and between them she's thin only while she turns. Whatever cuts off a turn, she ends it. The owner once saw her stop halfway and do everything else that thin. (Owner, 2026-12-31.)
- **The small fox has one size.** She and her steps are as large on the line of the tour as on the time rows and on the button, on every screen (`--u` in `pup.css`). (Owner, 2026-12-31.)
- **Her steps are seen on every ice.** They have melted into it: deep blue, with a light rim below, and a fresh one glows. What is in the ice is faint where she walks and under words, and the puddles are shallow and light, so her steps are seen in them, too. A step has a contrast of at least 3.6 to 1, and a word 4.5 to 1, on a button with frost, too. So the frost is thinner in the band where words stand, and only fine beads of water lie there. `node website/tools/swap.cjs chromium 1440x900 ice` measures it for every age, and `SAY=1` in front of it shows the numbers. (Owner, 2026-12-31 and 2027-01-01.)
- **The page goes through the seasons while it's open.** Four of them stand in a ring, one for each look: **Frost**, **First snow**, **Winter** and **Thaw**. Each one lasts between 2 and 10 minutes, and the next one always follows from the one before: ice, a little snow, deep snow, wet, and ice again. Over a whole round ice gets a little more than half of the time (`SEASONS` in `events.js`). Another four with a look of their own may come later. A season adds to the page. It changes no words, no order and no colors of the page. (Owner, 2027-01-01 and 2027-01-02.)
- **The day says only where the ring begins.** A first visit begins with Frost, from 15 November with First snow, from 20 December to 7 January with Winter, and from 1 March to 15 April with Thaw (`EVENTS`). On each new day of an event a visit begins there again. Every other visit goes on where the last one ended. (Owner, 2027-01-01.)
- **The seasons turn behind a window, like the date on a watch.** It stands at the top right and is as small as one: 32 x 22 px on every screen, with one sign in it. The button around it is larger, for a finger. A small disc with the signs of the seasons turns behind it, with the clock, so a sign moves on an arc and leans as it goes, and never slides sideways. When a season begins, its sign comes up from the left and stops upright in the middle of the window. While the season lasts it creeps on a little to the right, and then the disc turns on by one place. A click turns it to the next season at once. Whoever holds the window and moves the pointer or a finger sideways turns the disc by hand, forward and back. The sign stays under the pointer, and the disc snaps to the nearest season when it's let go. The page follows then and not before. However a season came, its sign stands in the middle and it has its whole time, and the order of the ring stays. The names are never seen, only a screen reader says them. A hint, **Change the season**, shows under a mouse, while the window is held, and with the focus of the keyboard. In the tour it's the last sign of the menu bar. At 640 px or less the head of the tour has no room for it, so there it's only on the first screen. (Owner, 2027-01-01 and 2027-01-02.)
- **Each season grows out of the one before.** Nothing is cleared away first. A little snow on a button gets deeper until it's the snow of winter, and the fox stays on it. In the thaw that snow sinks and melts away in patches, a drop falls now and then, and only when it's gone the water comes. When it gets cold again the water freezes as it is and fades under the growing frost. So a button never draws snow and water at the same time, one button begins after the other, and slow changes take every second picture. Only the pointer, a finger or the focus throws snow off. On the line of the tour deep snow rises over the ice and sinks into it again. The rows fade from one ground into the next. (Owner, 2027-01-02.)
- **A change of season is seen, and it disturbs nobody.** First the disc turns, then the page follows. The words stay where they are, and so does the small fox, who looks at the new ground. Nothing changes while the page scrolls or while nobody looks at it. With reduced motion only a click changes it, at once. (Owner, 2027-01-01.)
- **The seasons are the only thing that the page keeps.** They stay in the browser of the visitor: which ones, and when each began and ended, the last 16. A tab that is behind doesn't write over a season of another tab that still lasts. What the address asks for, such as `?season=`, is neither kept nor does it use the history. (Owner, 2027-01-01.)
- **Snow lies on everything that nobody uses.** In winter, the style `snow`, the line and the time rows are covered with it, the fox leaves prints in it, and it falls off a button when the pointer, the focus or a finger comes. (Owner, 2026-12-31.)
- **Two styles are made of the usual ice.** `light-snow` is the ice with a little snow on it, thick in some places and gone in others. Her steps and slides clear it away, so the ice shows on her path. It flies when she runs and lands, she pushes a small heap in front of her where she slides, and she shakes it out of her fur. The buttons wear a thin edge of snow. `wet`, for the thaw, is the same ice when it melts: puddles stand on it, water runs down its front, and drops fall from the icicles into the puddles of the next row. (Owner, 2026-12-31.)
- **Water does what water does.** A puddle is a row of points on springs, so a step makes a wave that runs to its edge and comes back, and a drop draws a ring. How much splashes depends on how fast she is and on how she lands. She plays only where there's water: she jumps into a puddle, splashes with a paw and drinks next to one. When her coat is wet she shakes it dry, and the drops fly. A button is wet like a cold glass. (Owner, 2026-12-31.)
- **In the wet style no button freezes.** It mists over instead: a pale breath with fine drops comes in about three seconds, and beads sit in it. A bead that runs down leaves a clear path, and the path closes after a few seconds. When somebody uses the button, the mist goes from that place on and all the water runs off, also after a tap. Then it stays dry for two seconds. With reduced motion the mist stands still, and it's gone at once while the pointer is on the button, so the words stay easy to read. The chosen tab stays dry. (Owner, 2027-01-01.)
- **The time rows are stairs.** The words stand in the blocks of ice in **How long a copy stays on ice**: what it is at the beginning, how long at the end, in one line on every screen. The blocks are thin, so the list is small. They grow in steps that get larger from **10 minutes** to **30 days** (`--least` and `--more` in `below.css`), so the difference is clear on a phone, too. It's no exact scale. The fox jumps onto the shortest one, slides to its end, looks down and hops to the next one, and leaves her prints. Then she follows the pointer or a touch from step to step, around the end of the block above. She does it for about 12 seconds, then she's tired and sleeps where she is until the pointer has left the list and comes again. Only her last 20 prints stay. (Owner, 2026-12-29 to 2026-12-31.)
- **The part about privacy fits one screen.** On a laptop its heading, the times and the four facts below them are seen at once. A fact is a name with one short line, and the rest opens on a click. On a phone only the names stand there, except in the first row: the 25 items are a limit, so they're always seen. (Owner, 2026-12-30.)
- **A zoomed page keeps its scene.** Whoever has zoomed in with two fingers looks around, and that isn't a way through the tour. (`zoomed()` in `flow.js`.)
- **Nothing in the tour selects itself.** A pointer goes to the row or the button and presses it, also in the first and the last scene. (Owner, 2026-12-29.)
- **The picture is in view after each choice.** The list and the picture of **What else it does** stand side by side in windows over 1000 px, from 600 px on if they're wider than high, and on a small phone on its side. In all others the picture stands above the list, in the middle. If it can't stay in view while the list scrolls, the page goes to it after a choice. (Owner, 2026-12-30.)
- **A preview that can play, plays.** In **What else it does** the previews **Video** and **Audio** start when the visitor picks them, once and without sound. A click plays and pauses. With reduced motion they wait for the click. (Owner, 2026-12-29.)
- **A press is seen.** The pointer reaches the control about 0.3 s before it lets go, and in that time the control lights up in the color of ice and gets a little smaller. On a phone the change is stronger. What the click does comes after the press, never on top of it. The row that is clicked is always in view: `state()` names it with `bring` when it isn't the selected one. (Owner, 2026-12-30.)
- **The clock in the menu bar is the visitor's.** The menu bar of the tour shows the real day and time, a phone shows the time alone, and below 336 px there's no room for it. Without scripts, and in the films, it's Sunday 21:08. (Owner, 2026-12-30.)
- With reduced motion every scene stands still in its complete picture, and all controls still work.

## What moves
Everything that moves on the page, for whoever changes one of them or adds a new one. With reduced motion none of it begins by itself, and a very slow line gets it last or never.

| What | Where, and when | Begins and ends | File |
|---|---|---|---|
| The motion in ten parts | Behind the first words | When a part is here. **Pause motion** stops it. | `opening.js` |
| The scenes | The tour | **Play the tour**, Play, Space, the first scroll. A scene ends in a picture that stands. | `take.js`, `window.js`, `menu.js` |
| The night, the big fox and her eye | The tour | With the camera of a scene. The eye turns green when something is saved. | `night.js`, `sky.js`, `take.js` |
| The ice that melts | **Key and pin** | With its scene | `ice.js` |
| The seasons | The clock window at the top right, and with it the line, the rows and all buttons | The disc creeps on all the time and jumps when a season is over, after 2 to 10 minutes, or after a click. The page follows within a second. | `events.js`, `seasons.js` |
| Frost and heat | All buttons, the chosen tab stays clear. In the style `wet` only the heat | Grows when a button is in view, melts when it's pointed at, touched or in focus, or when Play starts. It melts from the pointer or the finger outward, and for the keyboard from the middle. The glow and the mist of `wet` do the same. | `rime.js`, `.thaws` in `take.css` |
| Snow on the buttons | Styles `snow` and, thinner, `light-snow` | Settles when a button is in view, falls off when it's used | `snow-caps.js` |
| Snow on the ice | Style `light-snow`: the line and the time rows | It lies there from the start. She treads it away, and new snow covers a hollow or a heap after about ten seconds. | `dust.js` |
| Water on the ice | Style `wet`: the line and the time rows | It drips all the time while it's in view, also when she sleeps | `water.js` |
| Mist and water on the buttons | Style `wet` | A button mists over when it's in view, beads grow, and one runs down every few seconds. All of it goes when the button is used. Out of view it stands still. | `dew.js` |
| The small fox on the line | The tour | She follows the seconds of the scene | `pup.js`, `trail.js` |
| The small fox on the time rows | **How long a copy stays on ice** | When most of the rows are in view | `pup.js`, `stairs.js` |
| The small fox on a button | The first button of the page on the first screen, and **Top** everywhere else | She climbs up when the button comes and jumps down when it goes | `pup.js`, `perch.js` |
| Video and Audio | **What else it does** | When they're chosen, without sound | `playing.js` |

### What the small fox can do
An act is a list in `OWN` of `pup.js`, or in `SLICK` if she does it only on ice, or it comes with the snow or the water on the ice (`CFPup.more`): a pose, its seconds, and what else happens (`face`, `back`, `shut`, `shake`, `wag`, `hop`, `tongue`, `steam`). The poses are angles of her joints in `POSES`.

| When | Acts |
|---|---|
| In the tour, one for each scene (`TRICKS` in `take.js`) | `sniff`, `listen`, `hop`, `nap`, `flinch`, `shake` and others, `joy` when it's over, `caught` when she slides in at the end |
| By herself, on the line and the rows | Sits, looks at the visitor, looks for them (`seek`), sleeps. On ice she looks down into it (`mirror`), licks it (`lick`), and one paw slips (`loose`). On the edge of a row she looks down (`peer`). |
| On a button | `lick`, `bounce`, `tap`, `spin`, `shake`, `howl`, `listen`, `yawn`, `hop`, in the snow `pace`, `romp` and `roll`, too, and on the long one `pace`, `romp` and `stroll` in every season |
| Up to **Top** and down again | `climb`, every third time `slips`, then `leap()` in front of the button, or `drop` when she still hangs there |
| The button under her melts | `bask`, `knead`, `roll`, `toast` |
| The button under her freezes, or another one does | `chill`, `heed` |
| In light snow | `catch` (she jumps for a flake and eats it), `sneeze`, `sweep`, and `dust` when her fur is full of it |
| In the water | `paddle`, `plop`, `drink`, `fuss` (she shakes her paws), and `dry` when her coat is wet |
| She was clicked | `joy` |

After a new act or a new way to cut one off, run `node website/tools/fox.cjs` with a few numbers behind it. It plays every act, every act cut off and 1500 situations in some seconds, and finds a fox that stays in the middle of a turn, jumps from one side to the other, or looks the other way afterwards. How an act looks is for the eye: take twelve pictures of it, large, at both sizes.

## Loading
A visitor on a train sees the words within a second or two, then pictures, and never a frozen film. (Owner, 2026-12-30.) The page loads in this order:

1. The words, their styles, the fonts and one still picture of the opening. No script is here yet, but the page has its final layout already: the scenes, their line and **Play** stand where they do later, and a small picture (`img/still/`, about 20 KB) stands where the window will be. It comes when the visitor gets to its scene. The names in the line, **Play the tour**, **Play**, Space and the arrow keys work, and a scroll leads from scene to scene. A browser goes to the name in the address only when all scripts are here, so the name goes as soon as the visitor does something, or they would be taken back. The page keeps the place for a reload instead. Back leaves the page, as it does in the tour.
2. The scripts of the tour. Now it runs with the same scenes, words and seconds, but it shows slides: the window and what lies around it stand still and change softly from one moment of the scene to the next (`SLIDES` in `take.js`). After the page has loaded, the opening is a slide show, too. Swipes, the keys, the menu and the switch in **Paste** work. When a press on **Play** or the first scroll from the top came before the scripts, the tour plays from there. A scene that the visitor has read already, or has stopped, goes on showing its end. **Customize** is the exception: only the first of its seven steps has been seen, so it goes on from there, and after **Pause** it waits there. Below the tour the first title in view stays where it was while **What else it does** folds. `CFPlace` in `index.html` measures it, and a reload uses the same place. Don't measure a heading for that, it sticks to the window.
3. The pictures that the tour needs to move. Then the slide on the stage begins to move from the moment that it shows, so nobody sees a change. It doesn't matter if the tour plays or rests.
4. The films of the motion behind the first words, one after the other: the next part first, and no more than three parts ahead, because a visitor may leave soon. A film plays only when all of it is here, so it never stops on the way. Until then its part is a still picture. A film that arrives while its still is seen starts at once, and one that came too late gets the next turn after a still. So a slow line shows a mix of stills and films. With two films here, no two stills follow each other, and a single film comes back after three stills at most. When the line breaks, the parts that are here go on, sooner than the rule of three allows if there's nothing else. What was lost is asked for again as soon as the line is back. A very slow line isn't a broken one, and the page tells them apart by what still arrives. On a slow one a new part that isn't here yet lets one or two others go first, and then it has its turn. A slower line gets the small files, also when a large one turns out to need more than 3.5 seconds. The parts of step 5 wait while the next film isn't here, but never for one of which nothing has come for ten seconds. With Save Data one still picture stays until the visitor presses **Play motion**. Under 220 kbit/s the stills go on, and the films come last, or after **Pause motion** and **Play motion**.
5. The frost, the fox, the night and the ice, one after the other, each when the motion doesn't need the line, or when the visitor has left the first screen. A film that isn't whole by then is dropped, because the line is for the tour now. The films that are here stay. These parts add to the page, nothing waits for them.
6. The large pictures of **Customize**, and those below the tour when the visitor gets near them. Whoever goes to **Customize** earlier gets small ones first (`img/still/setup-*`, about 30 KB each), and a step waits for its picture.
7. The next films of the motion. They load while the visitor is in the tour, so something moves when they go back up. (Owner, 2026-12-31: the opening didn't come back on a bad line.) Below the tour they wait, nobody needs them there, and whoever opens a link such as `#privacy` never gets them.

It's one page for every line, and a slow one only takes longer from step to step. (Owner, 2026-12-30.) The classes on `<html>` say where it is: `moves` (the page is the tour), with `early` in step 1, `posing` in step 2 and `runs` from step 3 on, then `frosted` and `loaded`. Others say where the visitor is: `touring`, `at-top`, and `lined` while the line of the tour is where the button **Top** stands. `snowed` and `pale` belong to the style. With reduced motion, without scripts, or when a script is missing, there's no `moves`: the scenes stand one below the other with their full pictures.

**To see the slides on a fast line**, put `?style=simplify` behind the address. The page stays in step 2 then (`posing`) and never loads the rest, also not after a press on **Play**. Only the preview **Video** below the tour gets its film, when somebody picks it. With `?simple=10` it begins to move after ten seconds.

A script with `data-only="NAME"` belongs to one style or one line, and nobody else loads it. It can name several, with a space between them. The page loads the scripts of a style when its season comes, and never before. `site.py check` weighs what one style loads, so a new one costs the others nothing. A style's own scripts are the group `style`, which loads after the frost and the fox.

A rule for all scenes, such as `.moves .scene>.say`, hits the first screen too. The size and place of the still pictures in step 1 repeat what `measure()` in `take.js` calculates (`--s`, `--edge`, `--beside`), so change both. `node tools/swap.cjs` holds each step back and lets it come. It looks at every frame, also for an empty stage, and at the page with reduced motion: nobody sees that one by chance, so run its case `calm` after each change of `load()`.

So something heavy that's new belongs in step 5 or 6: a script as `<script type="text/plain" data-for="GROUP" data-src="...">`, a picture with `data-src`. Then run `node tools/slow.cjs` and `node tools/swap.cjs` in `website/`. Wanted with `fast3g` (1.6 Mbit/s): words within 1 s, the first film within 4 s. With `slow3g` (400 kbit/s): words within 2 s, the first film within 22 s, then more films than stills. `slow.cjs` prints the parts in the order in which they were seen. A film never stops, whatever the line. Look at the page with the lines of Chrome's developer tools, too: there `3G` is 400 kbit/s, and every file waits 2 seconds. `slow.cjs` has short waits, and they hid a fault once. `opening.test.cjs` plays the motion on lines and a clock of its own in two seconds, so begin there after a change of `opening.js`.

## The page on a slow line follows the page
There's no second page for slow lines. It's the same page with the same scenes, words, order and seconds, only with pictures where something doesn't move yet. (Owner, 2026-12-30 and 2026-12-31.) So a change of the page isn't done until its slow side shows the same:

| When this changes | Change this with it | What finds it |
|---|---|---|
| The picture of a scene, or of a step in **Customize** | Its `<figure class="still">` in `index.html`, then `bash tools/stills.sh` for the small copies | `test.cjs` |
| What the window shows in a scene, or when (`TIME`, `state()`) | `SLIDES` in `take.js`: one slide for each thing the visitor should see, the last one is the end of the scene | `test.cjs` for the end and the order. Look at the scene with `?style=simplify` for the rest. |
| A new scene, or another order | A still picture, its small copy, its slides, and the number `--i` | `test.cjs`, then `swap.cjs` |
| The size or place of the window or the words | `--s`, `--edge` and `--beside` in `take.css`, which the still pictures use | `swap.cjs`, cases `top` and `middle` |
| The motion behind the first words | For each part its three films and two still pictures (`tools/part.sh` makes them), and `data-at` and `data-back` in `index.html` | `test.cjs` compares the page with `parts.json`. Look at the stills yourself. |
| A picture below the first view | `loading="lazy"`, `width` and `height`. A large one that a script shows gets `data-src`. | `test.cjs` |
| Something heavy that adds to the page | A group with `data-for`, loaded with `part()` in `load()`, so that it waits for the opening | `test.cjs`, then `slow.cjs` |
| A new button with frost | Nothing, `CFFrost` finds out when it's seen | `swap.cjs`, case `frost` |
| What loads when | The steps above, and the first lines of `load()` | `swap.cjs`, all cases, then `slow.cjs` |

Then look at it as a visitor on a train does: the page with `?style=simplify` beside the page without it, at 1440 and 390 px. In Chrome's developer tools choose `3G` and `Slow 4G`, go into the tour, wait, and go back up. **Disable cache** makes the browser fetch some pictures twice, so with it the page is slower than for a visitor.

## Words
Plain, short, from the visitor's side. No counts that change with the next version: "and more in the tutorial", not "All 34". (Owner, 2026-12-28.) Names as they are in the app. A feature is a moment: "Fix it before you paste it." No dashes as punctuation, no arrows after links, no jokes about ice in every line. The rules for claims are in [the site guide](site.md).

## Where to change what
The files are in `website/page/`. Paths that start with `docs/`, `scripts/` or `PRIVACY.md` begin at the top of the repository. [website/README.md](../../website/README.md) lists the scenes with their ids and headlines, and says what a change means for the films.

**The tour and the opening:**

| To change | Edit |
|---|---|
| The words of a scene | `index.html`, `<section class="scene" id="...">`, inside `.say`. The words for Paste with the switch off are in `flip()` of `take.js`. |
| Order and names of the scenes | Three places in one order: the sections and the `.line` list in `index.html`, and `IDS` in `take.js`. The classes `l` and `r low` choose the side of the words. |
| The number of scenes | Also `12*var(--d)` (twice) and `repeat(12` in `take.css`, and `TIME`, `state`, `way` (wide and tall) and `wish` in `take.js` |
| How long a scene takes | `TIME` in `take.js`: seconds of play, seconds of rest. Only the first number matters for the films. `website/tools/test.cjs` repeats some of them. |
| What the window shows, and when | `state(id, c)` in `take.js`, where `c` is the second. The green eye is in `SAVED`, slowed scenes in `PACE`, key caps in `CAPS`. In **Transform**, `ASK` is the question before the item is replaced and `TIDY` the moment it is. |
| The last scene | `FINISH` (the press) and `OPEN` (the window stands) in `take.js`. `small()` is the place of the preview in the setup, where the window begins to grow. |
| The pointer | One for all scenes. When, where and the press are in `HANDS` of `take.js`, its places in `point()` and, for the setup, in `SPOTS`. |
| What lights up under the pointer, and how a press looks | `touch()` in `window.js`, and `.over` and `.down` in `window.css` and `menu.css`. `--press` at the top of `take.css` is the light on a pressed control. `node tools/press.cjs OUT` checks every press. |
| The clock in the menu bar | `face()` in `take.js`, `<time>` in `.tray` of `index.html` |
| Which scenes say Copy and which say Paste | `paste:` in `state()`. All scenes before Paste say Copy, because the option is still off there. |
| When the switch in **Paste** goes on | `FLIP`, `PICK` (Return) and `OWN` (⌘V with the switch off) in `take.js` |
| Place and size of the pressed keys | `desk.keys` and `cap` in `measure()`, the look in `.keys` of `take.css` |
| Place of the melting ice | `desk.block` in `measure()`, and `--low` of `#key` on a phone. It ends above the green eye (`sight`). |
| The steps in **Customize** | In `take.js`: `STEP_AT` (when each comes), `DONE_AT` (when something is chosen), `SETUP` and `AFTER` (the pictures) |
| An item in the drawn list | `ITEMS` in `window.js` and its place in `BASE` |
| A set of filters | `SETS` (its filters) and `MENUS.sets` (the names) in `window.js` |
| The result of a transform | `PRETTY` and `above()` in `window.js` |
| The menu | `menu.js`: `draw()` for the look, `act()` for clicks. What plays is in `SCRIPT` and `HANDS.menu` of `take.js`. |
| The camera | `way` in `measure()` of `take.js`, first wide, then tall: `P(x, y, size, turn)` |
| The speed of a change of scene | `GOING` and `GLIDE` in `take.js` |
| The bar on top | The links in `header.bar` of `index.html`, `help.template.html` and `404.template.html`, the look in `take.css` (`.moves .bar.on`, `--bar`). It's full at 320 px, so look at that width after a new link. **Support** leads past the tour to `#support` in **Tell us**. |
| Space and the arrow keys | `toggle()`, `arrow()` and the `keydown` listener in `take.js`. The hint is `.hint` in `index.html`. |
| Wheel and touch | `flow.js`. `LITTLE` is the push that counts, `QUIET` how long the page stands before it rests on a scene, and a scene that would pass in less than `RUSH` isn't shown. |
| A swipe to the side | `swipe.js`, for both places. `FAR` and `FLICK` are the px that count, `EDGE` the part that belongs to the browser. What it does is in `step` and `beside()` of `take.js`, and in `beside()` of `below.js`. |
| The page before its scripts | The script below the scenes in `index.html`, and the rules with `.early` in `take.css` |
| The slides, and when the tour begins to move | `SLIDES`, `dissolve()` and `run()` in `take.js`. A slide is [from this second on, the second that is seen], and the last one is the end of the scene. The still pictures of the motion are in `opening.js`. |
| The place after a reload | `stand()` and `remember()` in `take.js` |
| The place when a phone is turned or a window gets another width | `keep()` in `take.js`, and `stay()` in `flow.js` for the tour |
| The **Top** and **Down** buttons | `top.js` and `skip()` in `flow.js`. In the tour they're the words `.to-up` and `.to-down` at the end of the line, everywhere else **Top** is the button `.to-top`. All three share their rules in `take.css`: words on a wide screen, arrows on a phone. `.lined` says that the line is in the corner: then there are the words, otherwise the button. |
| The **Play** button, and the button of the opening | `.onward` and `.pause` in `index.html` and `take.css`. They share their rules. The frost is `rime.js`: `GROW` and `MELT` are its seconds, `thick` how much of it lies where. The warm light is `.onward::after`. |
| The scroll bar | `::-webkit-scrollbar` in `take.css`, and the `@supports not` line below it for Firefox |
| The motion behind the first words | `.loop` in `index.html`: a `<picture>` for each part with its films, in the order of the first round, `data-at` (the second its still shows) and `data-back` (when the camera stands one step back). `data-home` and `data-far` are the places of the window and the eye. The numbers come with new films, in `parts.json`. The words for screen readers are `#loop-text`. |
| Which part comes next, and what loads | `opening.js`: `CFOpening.next` and `CFOpening.wants` at its end, and the seconds at its top. `opening.test.cjs` says what has to stay true. |
| The place of the motion on upright and lying screens | `.loop` with `--loop`, `--words`, `--fade` and `--rise` in `take.css` |
| The near shots on a phone on its side | `SHOTS` in `take.js`: second, place in the window, how near |
| The line of the tour | `STYLES` in `events.js` names the ground, `trail.js` draws it. `ice-looks.js` draws the ice. `age` says how much of a block has melted, and with it come the water, the cracks and the layers. `stairs.js` gives each row its own. The snow and the steps of light are in `trail.js`. `?line=NAME` in the address shows any of them, here and on the time rows. |
| How long a season lasts, and where a visit begins | `SEASONS` and `EVENTS` in `events.js`. `?season=winter` shows one and stays there, `?date=12-25` begins as on that day, `?pace=10` lets each season last ten seconds. |
| The clock window | `seasons.js`: `SIGNS` has the sign and the sky of each season, `FAR` how large the disc is, `CREEP` and `STEPS` how far it turns while a season lasts, `REST` the wait until the page follows, `ARC` how far it turns with the pointer, `choose()` what a click and a hand do. Its look is in `take.css`. |
| How the page changes its season | `seasons.js` loads what the next one needs, puts it on with `CFEvents.wear()` and sends the event `season`. Each part listens to it: the line in `whelp()` of `take.js`, the rows in `dress()` and `fade()` of `stairs.js`, the small fox in `on()` of `pup.js`, the frost in `rime.js`, the snow and the water on the buttons at the end of `snow-caps.js` and `dew.js`. |
| The snow on the buttons | `snow-caps.js`: the list of the buttons, how it lies and how it falls. `corner` in `cover()` (`trail.js`) bends it around the round corners. Where the fox walks, on **Top** and on the first button, it's soft: `press()` is what her paws do to it, `FLOOR` how much stays under them, `FILL` the seconds until a step is full again, `lump()` what falls from the edge. `change()` takes it from one season into the next in `SETTLE` seconds: `reach()` says how high it lies at each px meanwhile. |
| Snow or water on the ice | `over` of a style in `events.js` names it, `dust.js` and `water.js` draw it. Both stand in `CFOver`, as `snow` and `water`, with the same methods, so `trail.js` and `stairs.js` don't know which one it is: `ice()` says how old the ice looks, `lay()` puts it on the blocks, `feel()` gets her paws in each picture, `below()` and `above()` draw under and over her steps, `likes()` and `wants()` say what she does there. Her own acts for it stand at the end of the file (`CFPup.more`). |
| Mist and water on the buttons | `dew.js`: the list of the buttons, `breath()` how the mist looks, `COMES`, `GOES` and `CLOSES` its seconds, `FADES` how long the frozen water is seen, `HEAVY` the size of a bead that runs, `AGAIN` how long a button stays dry. The water comes when no snow lies there any more (the class `lies`, from `snow-caps.js`). `press()` is what her paws do in the puddle on **Top** and on the first button. The waves, drops and the wet coat are `CFWater` in `water.js`. |
| The small fox | `pup.js` (how she moves), `pup-looks.js` (how she looks), `pup.css` (size, `--u`). `TRICKS` in `take.js` says what she does in which scene. |
| What she does when the pointer or a finger comes | `tease()` in `pup.js`. `hunt`, on snow: she sneaks up and dives after it. `chase`, on ice and light: she runs to it and sits down beside it. `?cursor=chase` in the address shows the second one on snow, too. The pointer counts only inside the line, so a click on **Play** doesn't disturb her. |
| The fox on a button | `perch.js`: `check()` says when she's there and on which one, `come()` and `leave()` how, `ROOM` how much she needs above the long one, `roof` how high she may jump there, `ALONE` and `WARM` what she does on the spot, `WAYS` how she gets around, `WIDE` from which width on she does that, `MANY` how much before she sleeps. The poses and acts themselves are in `pup.js`. `rime.js` tells her about the frost with the event `rime`. |
| The stairs | `stairs.js`: it covers each block with the same ground as the line, `guide()` her way from step to step, `plan` her first walk. `SIZE` is how large the prints are, `KEEP` how many of them stay, `STAMINA` the seconds until she's tired. The room over each block is `.scripts .ice>div` in `below.css`. |
| The frost on the buttons | `CFFrost` in `rime.js`: `FIRST`, `NEXT` and `AGAIN` are its waits. A button freezes when the visitor can see it, so the one of the first screen freezes again after the tour. The list of the buttons is in `take.js` and `below.js`. |
| The App Store buttons | `data-store-link` in `index.html`. They can be pressed and do nothing until the app has its page there. |
| The still pictures of the scenes | `<figure class="still">` in each scene, then `bash website/tools/stills.sh` for the small ones in `data-small`, and for those of **Customize** |
| The facts below the time rows | `.facts` in `index.html` and `below.css`. The rows open like the ones in **Before you try it**. |

**The part below the tour:**

| To change | Edit |
|---|---|
| A choice in **What else it does** | Its `<li>` in `.groups` of `index.html`: the words, `data-src` (the picture), `data-say` (the line below it, one line at 1280), `data-alt`. Add `data-new` as long as the picture isn't there: the page hides the choice until it comes. Remove `data-new` then, or every visitor loads that picture early. |
| A preview that plays | `data-live="video"` or `data-live="audio"` in the `<li>`, and `playing.js`: the clip, and what is drawn over the picture while it plays. `KIND` has the places in `video-dark` and `music-dark`. Measure them again when one of these pictures is taken anew. |
| A group of choices | A `<div class="group">` with an `h3`, a `<div class="choices">` with the `ul` and the link, and one `figure`, which people without scripts see. A group with one choice shows no buttons. `below.js` stays as it is. |
| A picture | A line in [site-pictures.csv](site-pictures.csv), then `scripts/site_pictures.py`. A dialog finds its own crop for the phone, other sizes need `data-cut="x y w"` in the `<li>` (left, top and width as parts of 1). |
| A link to the tutorial | The `a.quiet` in `.choices`, in the row of the buttons. Every group has one, to its own section. |
| A language | The `<li lang="..">` in the group of languages, its heading, the last answer in `#faq`, and section 13 of the tutorial. `data-least="2"` on the list hides the group while only one language has a picture. |
| The times of the ice bars | `<dl class="ice">` in `index.html`, `--least` of `.ice` (two sizes) and `--more` of `.ice>div:nth-child(n)` in `below.css`. A block is never narrower than its words. The same times stand in `PRIVACY.md`, the tutorial and `#faq`. |
| A privacy statement | The head of `#privacy` or a `<div><dt><dd>` in `.facts`. `PRIVACY.md` has to say the same. |
| A step of the first minute | An `<li>` in `.steps`. The number comes from the CSS. The picture of **Capture** in step 1 is `<figure class="cut">`, its crop `.cut div` and `.cut img` in `below.css`. |
| A question | A `<details>` in one of the two `.rows` in `#faq`, four in each. About 36 characters fit on one line at 1280. The long answer goes into `docs/release/docs/faq.md`. |
| A link in **Tell us**, the button, the icon | `<section class="part end" id="help">` inside `<footer>`. The button stands under the icon, in `.app`. A link is an `<li>` without `labels=` in the address. |
| The footer | `<footer>` in `index.html` and `<footer class="small">` in `help.template.html` |
| The help pages | The document, then `site.py pages`. Their list of contents comes from the `##` heads. |
| When the page goes to the picture | `look()` and `reveal()` in `below.js`. The two layouts are the last rules of `below.css`. |
| Distances | `--gap`, `--air`, `--name` and `--first` at the top of `below.css` |
| Grounds and colors | The class `deep` on a section. The colors are at the top of `take.css`. |

## Sizes
There are three layouts, and the shape of the window decides, not its width alone. The same numbers stand in `take.css` and in `UPRIGHT` and `LYING` of `take.js`:

| Layout | When | What it does |
|---|---|---|
| Upright | Narrower than 1079 to 1000 | The window above the words, the films with `-tall` |
| Lying | Wider than that, and at most 500 px high or 759 px wide | Words beside a small window, near shots, the films with `-small` |
| Wide | Everything else | Words beside the window |

`website/tools/fit.cjs` goes to every scene in a window of any size and names what is cut, covered or too wide. It runs in Chrome and in the engines of Safari and Firefox. Look at its pictures too.

| Group | Sizes to run after a change of the layout |
|---|---|
| Phones | `320x568t` `360x640t` `390x664t` `430x932t` `440x956t` |
| Phones on their side | `667x375t` `844x390t` |
| Tablets | `744x1133t` `820x1180t` `1180x820t` |
| Laptops | `1280x640` `1366x650` `1440x790` `1512x982` |
| Large | `1920x1080` `2560x1440` `3440x1440` `3840x2160` |

In **Find**, **Filter**, **Transform** and **Edit** a phone shows a part of the window for some seconds, because the text in it would be too small to read otherwise.

Turn the phone, too, on the first screen and in the tour, in both directions. A check that opens each size on a fresh page misses what the turn leaves behind.

## Traps
- The head is the tightest just above the width where it gets smaller, so look there too, not only at the sizes of real phones. With a window of 72 px the page was 535 px wide on a phone of 440.
- The veil of the first screen is a mask on the window when the screen is upright and on the frost when it isn't. Turning the phone changes which one it is, so `paint()` clears the other. Without that the tour ran without a window on a phone that had been turned.
- Two masks on one element add up unless `mask-composite` says `intersect`.
- On a slow line a browser knows the size of a picture long before the rest is here, so `naturalWidth` alone says nothing. Draw a picture into a canvas after `decode()`, or when `complete` and `naturalWidth` are both true. A picture that got lost is `complete`, too, and drawing it stops the tour.
- The controls of the line stand on the middle between its frost and the names, 14 px below the line. The button reaches 9 px above it, so the window ends higher than the line. `measure()` knows that by the 80 and the .885.
- On a very wide screen the column of words has a limit, `col` in `measure()`. Without it the paragraphs drift away from their head.
- The first `figure` of the showcase becomes its window. Without the `img` and the `figcaption` in it, the showcase stands still.
- `take.js` listens to `.switch` and `data-shot`. Don't use these names in the part below.
- `below.css` also styles the help pages. Look at `tutorial.html` after a change of a distance or the footer.
- The ice bars are styled by their place. A new or moved row gets the length of another one, and the melting block is always the first. `--wet` is the height of its melting edge.
- A class on `<html>` meets all rules of the page. The snow was called `caps` at first, like the keys in the tour, and 89 things below the tour changed their size. So look for the name in all CSS files first.
- The class `pale` on `<html>` brings back the blocks with ferns, for every line but `ice`. The ice without ferns is the plain CSS, because a visitor without scripts sees that one. Its colors are the ones in `ice-looks.js`, so nothing flashes when the script draws.
- The direction of the small fox (`dir` in `pup.js`) is 1 or -1, never 0 and never empty. She's drawn as wide as `turned`, which follows it, so with anything else she stays thin. An act that is cut off gives back the direction it began with (`quit()`), and an act may begin with a step to the back.
- An animation asks for its next picture in one place. Two calls of `requestAnimationFrame` in one step double it, and soon there are hundreds, all of them run in each picture. The case `clock` of `swap.cjs` counts them.
- Something with `position: fixed` that comes while a part of the page leaves the same place looks as if it followed the page. Let it come when the place is free, and look at it in steps of a few pixels, as the case `corner` does.
- The picture of the ferns (`--ferns`) has hard edges. On a block of ice it's never narrower than the block, or a cut fern stands in the middle of it.
- A `transform` or `translate` on the pictures in `.pane` is taken: `translate` is the crop on a phone, `transform` follows the finger.
- `site.py check` forbids `fetch(`, because the page sends and asks for nothing. The one exception is the line in `opening.js` that gets the films of the page. A missing picture is found by loading it.
- The text color of `<footer>` reaches into the last section, and `.end` sets it back.
- `.steps .hang` needs its row of `100%`. Without it the keys slide down.
- The heads of the tutorial are the targets of the links in **What else it does**. When one changes, its link breaks, and `site.py check` says so.
- `tutorial.html`, `faq.html` and `privacy.html` are written by `site.py pages`. Changes by hand are lost. A picture that is missing is left out of the page, and only the output of the command says so.
- `.scene.on` is the current scene, `.here` shows its words. The words wait for the window to leave their place. A fixed delay in the CSS brings text over the window back.
- A window with alpha 0 isn't drawn again. A change in `state()` shows only when `wish()` gives it alpha.
- `scrollbar-color` next to `::-webkit-scrollbar` wins, and the color under the pointer is lost.
- `take.css` and `below.css` share one page. Classes in the drawn window begin with `cf-`, so that a rule for the page can't reach them.
- A longer head can push the last line into the frost on a phone. Look at 375x667 and 390x844, then set `--low`.
- Any own movement of 4 px or more ends the play of the tour, and the scene it lands on stays. Test it with real wheel events: a flick with a long tail, a click during the tail, a push of a few pixels, each while playing and at rest, then wait 10 s.
- A scroll of a few pixels that leads nowhere doesn't stop the tour, or the tail of the first swipe would do it. `LITTLE` and `TAIL` in `flow.js` are the limits.
- The page is put on a scene only when nothing has moved for 160 ms and no finger is on the glass. Putting it there earlier fights with the tail of a flick, and that's what "I can't scroll fast" was.
- The stage is pinned only from the first to the last scene. Outside that part, a jump of the page is seen, so `flow.js` never makes one there.
- One notch of a mouse wheel can be 4 px on a Mac, less than any useful limit for a trackpad. Its deltas have a fraction, and `flow.js` tells the two apart by that.
- A ring around something that moves in the same moment is left behind. The ring on the switch in **Customize** ends with the press, because the card below it grows then.
- The pointer finds things by `offsetLeft`. Something moved with `translate` in the drawn window is missed, so center it with `margin: auto`.
- `Pane.above()` runs last in `draw()`, because a menu hangs on a button that has to be there first.
- The keys take their height from the words. A longer text in Paste, Screenshot or Edit moves them up in all scenes and makes the chart smaller.
- The drawn window has only the dark look. A light one would need its colors again.
- The row that changes is the selected one, and the preview beside it is its own.
- `night.js` and `ice-things.js` hold pictures as text, because WebGL can't read picture files when the page is opened from the disk. They count towards the limit of the code.
- On a busy Mac the clock of the tour runs slower than real time. A test waits for a scene, not for seconds, closes its browser in a `finally`, and has a time limit of its own.
