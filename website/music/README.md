# Songs for the films
Each song is a short program. It plays recorded instruments from a chart of chords, on the beat of the film. The same code always gives the same file.

## Links
- [Salamander Grand Piano](https://github.com/sfzinstruments/SalamanderGrandPiano), [the author on its license](https://rytmenpinne.wordpress.com/2022/03/04/good-news-everyone/)
- [VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE)

**Internal**:

- [The film guide](../../docs/engineering/site-film.md), part Sound: what the owner wants to hear, and the numbers
- [film/README.md](../film/README.md): how the films are made
- [listen.html](listen.html): plays each song with the silent film

## Songs
| File | Name | What it is |
|------|------|------------|
| `songs/first-snow.mjs` | First snow | Grand piano with a tune, soft strings, a light pulse. The one we recommend. |
| `songs/skates.mjs` | Skates | Marimba, harp and plucked bass, brighter and quicker |
| `songs/long-light.mjs` | Long light | Slow piano, cellos and violins, no drums |

The owner hasn't chosen one yet (2026-12-30).

## Render a song
From this folder. The first command is needed once. It fetches 252 files (400 MB) from two fixed versions on GitHub and compares their checksums.

```sh
python3 -I samples.py
FILM=short node songs/first-snow.mjs
bash mix.sh short first-snow
```

`FILM=short` is the App Store film of 30 s and takes about 20 s to render. `FILM=tour` is the whole tour of 96 s and takes about a minute. Instruments of another worktree can be used with `SAMPLES=<its samples folder>`.

| File in `out/short/` | What it is |
|---|---|
| `first-snow.wav`, `.m4a` | The music |
| `first-snow-touches.wav`, `.m4a` | The quiet notes for clicks and keys, as long as the music |
| `first-snow-mix.wav` | Both together, for the film |
| `first-snow.json` | The notes and the chords, for the check |

## Listen
1. Put the silent films into `out/` as `tour-short.mp4` and `tour.mp4` ([film/README.md](../film/README.md) makes them).
2. Run `python3 -B scripts/site.py serve website` in the top folder.
3. Open `http://127.0.0.1:8791/music/listen.html` and click a song.

## Check
```sh
node kit/harmony.mjs out/short/first-snow.json out/short/first-snow.wav
node kit/sync.mjs out/short/first-snow.wav
bash kit/bright.sh out/short/first-snow.wav
```

| Check | Wanted |
|---|---|
| `harmony.mjs` on the `.json` | No note outside its chord on a beat, no two notes a semitone apart for longer than 0.3 s, no thirds below A2 |
| `harmony.mjs` on the `.wav` | 79% or more of the sound fits one plain chord |
| `sync.mjs` | The strongest rise is 30 to 50 ms after the beat |
| `bright.sh` | The range below 250 Hz is within 6 dB of 250 to 1000 Hz |
| `mix.sh` | -17 to -16 LUFS, true peak under -1.5 dBTP |

A program can't hear if a song is good. Say so, and let the owner listen before a film gets it.

## Change a song
- **First:** a song that the owner has heard stays as it is. Copy it to a file with a new name, and change the copy.
- **A note:** `b.tune(track, instrument, bar, 'A4:1 D5:1 F#5:2 | ...')` in the song. A note is its name and its length in beats, `r` is a rest, and `|` ends a bar. Each bar has 4 beats. Most songs have two versions, one after `if (tour)` for the long film and one after `else` for the short film, so look which one you change.
- **A chord:** the chart at the top, one entry for each bar. `Asus4:2 A:2` are two chords in one bar.
- **An instrument:** the names in `PICK` of [samples.py](samples.py), and `grand` for the piano.
- **The moments of the film** come straight from `../film/tour-film/timeline.cjs`. When the film changes, render the songs again.

A new song starts as a copy of one of these. Keep its chart in phrases of four bars, as the table "What the music needs to know" in [film/README.md](../film/README.md) shows. Then add it to `SONGS` in `listen.html` and to the list above.

## Files of the kit
| File | What it does |
|---|---|
| `kit/film.mjs` | Reads the length, the beat and the moments of the film |
| `kit/band.mjs` | The players: tune, broken chords, held chords, bass, drums, and the notes for clicks and keys |
| `kit/studio.mjs` | The mixing desk: tracks, room, level, files |
| `kit/samples.mjs` | Cuts and tunes the recordings. What it made is kept in `samples/.ready/`. |
| `kit/synth.mjs`, `kit/voices.mjs` | Drums, low tones and the mathematics of sound |

## Where the instruments come from
| Instrument | Made by | License |
|---|---|---|
| Grand piano: Salamander Grand Piano V3 | Alexander Holm | Public domain. The author changed the license on 4 March 2022. Older copies, also the one on GitHub, still say CC BY 3.0. |
| Upright piano, strings, harp, marimba, bass, clarinet, flute: VSCO 2 Community Edition | Versilian Studios | CC0 1.0 |

Neither asks for a credit any more. Name both anyway where a film is described. The recordings themselves aren't in this repository.

Only CC0 or public domain recordings may be added, with the license read at the source. No known tunes, and nothing from a model that makes music.
