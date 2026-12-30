---
name: copyfrost-site-music
description: Write, change, render or check the songs and small sounds for the films of the CopyFrost website, let the owner listen to them, and put a chosen song under a film. Use for "music", "song", "sound", "melody", "harmony", "audio", "instruments" and "put the song under the video".
---

Read AGENTS.md, CLAUDE.md, the part Sound of docs/engineering/site-film.md, then website/music/README.md, which has every command. The brief is in docs/prompts/site.md. Decide if the task is a change of a song, a new song, or a song for a finished film.

1. In a new clone or worktree, run "Set up a new clone" of website/README.md, then `python3 -I website/music/samples.py`.
2. Look at the film first: `node website/film/tour-film/timeline.cjs` prints every action with its bar and beat, and website/film/README.md has a table of what the music does in each part.
3. The film is cut to 120 beats a minute, and that never bends. Write one chord for each bar, a tune by small steps that stands on tones of the chord, and quiet notes of the same chord for clicks and keys. When picture and music disagree, ask for the action to move to a beat.
4. Never overwrite a song the owner has heard. A new idea is a new file in website/music/songs, listed in website/music/README.md and listen.html.
5. Render the short film first (`FILM=short`), then the long one. Run harmony.mjs, sync.mjs, bright.sh and mix.sh, and compare with the numbers in the README.
6. Let the owner choose on website/music/listen.html: it plays each song with the silent film from the start. Don't render a video for each song. Make several that differ in instruments, key and pulse, so one second is enough to tell them apart.
7. Say plainly that nobody has listened yet, and name the place you trust least.
8. After the owner's choice, put the mix under the film with website/film/tools/add-sound.sh and measure the file with audio-check.mjs.
9. Recorded instruments and finished tracks only when they are CC0 or in the public domain, with the license read at its source and noted in website/music/README.md. No known tunes, nothing from a model that makes music. Recordings and rendered files stay out of git.
