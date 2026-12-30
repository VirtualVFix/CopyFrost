// SPDX-License-Identifier: GPL-3.0-or-later
// Prints the moments of both films from timeline.cjs:  node tour-film/cues.cjs [file.json]
// The songs don't need the file, they read timeline.cjs themselves (music/kit/film.mjs).
// `t` is the second in which the change is strongest to the eye. `shots` says when each scene of the page begins.
const { writeFileSync } = require('node:fs');
const T = require('./timeline.cjs');
const round = t => Math.round(t * 1000) / 1000;
const out = {};
for (const film of [T.tour, T.short]) {
  out[film.name] = {
    total: round(film.total), fps: film.fps, frames: film.frames, bpm: film.bpm,
    cues: T.cues(film), acts: T.acts(film),
    shots: [...film.shots.map(shot => ({ scene: shot.id, from: round(shot.from) })), { scene: 'card', from: round(film.card) }],
  };
}
const file = process.argv[2];
if (!file) { console.log(JSON.stringify(out, null, 1)); process.exit(0); }
writeFileSync(file, JSON.stringify(out, null, 1) + '\n');
for (const [name, film] of Object.entries(out)) console.log(`${name}: ${film.total} s, ${film.cues.length} cues`);
