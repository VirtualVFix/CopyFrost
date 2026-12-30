// SPDX-License-Identifier: GPL-3.0-or-later
// Skates. G major, 120. Marimba and harp in eighths, plucked bass, short piano chords, a tune for the right hand. Lighter and quicker on its feet.
import { Band, FILM } from '../kit/band.mjs';
const tour = FILM === 'tour';
const b = new Band('skates', { seed: 11, rt: 1.6, chart: tour ? `
  G | C | G/B | Am7:2 D:2 |
  C | D | Bm | Em | C | G/B | Am7 | D |
  Em | C | G/B | D |
  Em | Bm | C | D |
  C | D | Bm | Em | C | G/B | Am7 | D | Em | D/F# | G | C:2 D:2 |
  G | D/F# | Em | C | Am7 | Em | C | D | C | D | Em | C:2 D:2 |
  G | C:2 D:2 | G | G` : `
  G | C | G/B | Am7 | D | Em | C | G/B | D | G | Em | C | C:2 D:2 | G | G` });
const tune = b.track('tune', { gain: 1, room: 0.13, width: 0.5, shine: 2 }), wood = b.track('marimba', { gain: 0.42, room: 0.18, pan: -0.25 }), harp = b.track('harp', { gain: 0.3, room: 0.25, pan: 0.3 }), comp = b.track('chords', { gain: 0.2, room: 0.1, width: 0.6 }), strings = b.track('strings', { gain: 0.24, room: 0.3, hp: 130 });
const flute = b.track('flute', { gain: 0.3, room: 0.3, pan: 0.15 }), bass = b.track('bass', { gain: 0.85, room: 0.03, lp: 1800 }), deep = b.track('deep', { gain: 0.12, room: 0 }), beat = b.track('beat', { gain: 0.34, room: 0.04 }), air = b.track('shaker', { gain: 0.14, room: 0.08, pan: 0.25 }), clickr = b.track('snaps', { gain: 0.13, room: 0.2, pan: -0.1 }), touch = b.track('touches', { stem: 'moves', gain: 0.32, room: 0.2, pan: 0.15 });
const RUN = '1 3 2 4 3 2 4 3', SLOW = 'r 1 r 2 r 3 r 2', OFF = [[0.5, 0.4], [1.5, 0.4], [2.5, 0.4], [3.5, 0.4]], PADS = [['cellos', 'E3', 1], ['violas', 'G3', 0.9], ['violas', 'C4', 0.8], ['violins', 'E4', 0.7]];
const WALK = [[0, 1.3], [1.5, 0.5], [2, 1.5]], TWO = [[0, 1.5], [2, 1.5]], M = { floor: 48, open: 4, pedal: false };
if (tour) {
  b.tune(tune, 'grand', 0, `r:1 B4:1 D5:1 G5:1 | E5:3 G5:1 | D5:2 B4:2 | C5:2 A4:2`, { vel: 0.4 });
  b.broken(harp, 'harp', 0, 4, SLOW, { floor: 43, vel: 0.35 });
  const theme = `E5:1.5 D5:.5 E5:.5 G5:.5 E5:1 | F#5:1.5 E5:.5 F#5:.5 A5:.5 F#5:1 | F#5:1.5 E5:.5 D5:.5 F#5:.5 B4:1 | G5:1.5 F#5:.5 E5:2`, turn = `E5:1.5 D5:.5 E5:.5 G5:.5 C6:1 | B5:1.5 A5:.5 G5:1 D5:1 | C6:1 A5:1 G5:1 E5:1 | A5:1.5 G5:.5 F#5:2`;
  b.tune(tune, 'grand', 4, `${theme} | ${turn}`, { vel: 0.46 });
  b.broken(wood, 'marimba', 4, 13.5, RUN, M);
  b.comp(comp, 'grand', 8, 12, OFF);
  b.tune(tune, 'grand', 12, `B4:1 E5:1 G5:2 | G5:1 E5:1 C5:2 | r:2 B4:1 D5:1 | F#5:1 A5:1 D5:2`, { vel: 0.43 });
  b.hold(strings, 13, 16, PADS, { vel: 0.28 }); b.broken(wood, 'marimba', 15, 16, RUN, M);
  b.tune(tune, 'grand', 16, `G5:4 | F#5:3 D5:1 | E5:2 G5:2 | F#5:1 A5:1 D6:2`, { vel: 0.4 });
  b.broken(harp, 'harp', 16, 20, '1 2 3 4 5 4 3 2', { floor: 43, vel: 0.36 }); b.hold(strings, 16, 20, PADS, { vel: 0.36 });
  b.tune(tune, 'grand', 20, `${theme} | ${turn}`, { vel: 0.5 }); b.tune(wood, 'marimba', 20, theme, { vel: 0.4, gain: 0.8 });
  b.broken(wood, 'marimba', 24, 36, RUN, M); b.broken(harp, 'harp', 20, 32, 'r 3 r 4 r 5 r 4', { floor: 43, vel: 0.36 }); b.comp(comp, 'grand', 20, 32, OFF); b.hold(strings, 24, 32, PADS, { vel: 0.32 });
  b.tune(tune, 'grand', 28, `G5:1 B5:1 E6:2 | D6:1.5 B5:.5 A5:2 | B5:1.5 A5:.5 D6:2 | E6:2 D6:1 A5:1`, { vel: 0.54 });
  const peak = `B5:1.5 A5:.5 G5:.5 B5:.5 D6:1 | A5:1.5 G5:.5 F#5:.5 A5:.5 D6:1 | G5:1.5 F#5:.5 E5:.5 G5:.5 B5:1 | C6:1.5 B5:.5 G5:2`;
  b.tune(tune, 'grand', 32, peak, { vel: 0.62 }); b.tune(flute, 'flute', 32, peak, { vel: 0.5, soft: 0.03, rel: 0.15 });
  b.comp(comp, 'grand', 32, 35, OFF, { vel: 0.4 }); b.broken(harp, 'harp', 32, 36, '3 4 5 6 5 4 5 4', { floor: 43, vel: 0.4 }); b.hold(strings, 32, 36, PADS, { vel: 0.44 });
  b.tune(tune, 'grand', 36, `E5:3 G5:1 | G5:3 E5:1 | E5:3 C5:1 | D5:1 F#5:1 A5:2`, { vel: 0.38 });
  b.broken(harp, 'harp', 36, 39, SLOW, { floor: 43, vel: 0.33 }); b.hold(strings, 36, 40, PADS.slice(0, 3), { vel: 0.28 });
  b.broken(wood, 'marimba', 39, 46, RUN, M); b.comp(comp, 'grand', 40, 46, OFF, { vel: 0.36 }); b.broken(harp, 'harp', 40, 46, 'r 3 r 4 r 5 r 4', { floor: 43, vel: 0.38 });
  b.tune(tune, 'grand', 40, `G5:1 E5:1 G5:2 | A5:1 F#5:1 A5:2 | B5:1 G5:1 B5:2 | C6:2 A5:2`, { vel: 0.53 }); b.hold(strings, 40, 48, PADS, { vel: 0.4 });
  b.tune(tune, 'grand', 44, `B5:3 D6:1 | C6:1 E6:1 D6:1 A5:1`, { vel: 0.6 }); b.tune(flute, 'flute', 44, `B5:3 D6:1 | C6:1 E6:1 D6:1 A5:1 | G5:4`, { vel: 0.48, soft: 0.03, rel: 0.3 });
  b.roll(tune, 'grand', 184, 7.5, 'G2 D3 G3 B3 D4 G4 B4 D5 G5', { vel: 0.42, gain: 0.55 }); b.roll(wood, 'marimba', 185, 3, 'G4 B4 D5 G5', { apart: 0.125, vel: 0.35 });
  b.bass(bass, 4, 13.5, WALK); b.bass(bass, 15, 16, WALK); b.bass(bass, 16, 20, [[0, 4]], { vel: 0.35 }); b.bass(bass, 20, 36, WALK); b.bass(bass, 36, 39, [[0, 4]], { vel: 0.3 }); b.bass(bass, 40, 46, WALK, { vel: 0.5 }); b.bass(bass, 46, 47, [[0, 4]], { vel: 0.4 });
  for (const [from, to] of [[4, 13.5], [16, 36], [40, 47]]) b.bass(deep, from, to, [[0, 1.4], [1.5, .4], [2, 1.8]], { inst: 'sub', floor: 33 });
  const rest = x => x >= 54 && x < 60;
  b.drum(beat, 4, 16, 'x...x...', { skip: rest }); b.drum(beat, 20, 36, 'x..ox...'); b.drum(beat, 40, 46, 'x..ox...');
  b.drum(air, 4, 16, 'x-o-x-o-', { kind: 'shaker', skip: rest }); b.drum(air, 20, 36, 'x-o-x-o-', { kind: 'shaker' }); b.drum(air, 40, 46, 'x-o-x-o-', { kind: 'shaker' });
  b.drum(clickr, 8, 13, '..x...x.', { kind: 'snap' }); b.drum(clickr, 20, 36, '..x...x.', { kind: 'snap' }); b.drum(clickr, 40, 46, '..x...x.', { kind: 'snap' });
} else {
  b.tune(tune, 'grand', 0, `r:1 B4:1 D5:1 G5:1 | E5:3 G5:1 | D5:1.5 C5:.5 B4:2 | C5:1.5 D5:.5 E5:2 | F#5:1.5 E5:.5 D5:2 | G5:1.5 F#5:.5 E5:2 | E5:1.5 D5:.5 E5:.5 G5:.5 C6:1 | B5:1.5 A5:.5 G5:1 D5:1 | F#5:1 A5:1 D6:2`, { vel: 0.47 });
  b.broken(harp, 'harp', 0, 2, SLOW, { floor: 43, vel: 0.35 }); b.broken(wood, 'marimba', 2, 10, RUN, M); b.comp(comp, 'grand', 5, 10, OFF); b.broken(harp, 'harp', 5, 10, 'r 3 r 4 r 5 r 4', { floor: 43, vel: 0.36 }); b.hold(strings, 5, 10, PADS, { vel: 0.32 });
  b.tune(tune, 'grand', 9, `B5:1.5 A5:.5 G5:.5 B5:.5 D6:1 | G5:3 E5:1 | E5:3 G5:1 | C6:2 A5:2 | B5:3 D6:1`, { vel: 0.56 }); b.tune(flute, 'flute', 9, `B5:1.5 A5:.5 G5:.5 B5:.5 D6:1`, { vel: 0.48, soft: 0.03, rel: 0.15 });
  b.broken(harp, 'harp', 10, 12, SLOW, { floor: 43, vel: 0.34 }); b.hold(strings, 10, 15, PADS, { vel: 0.34 }); b.broken(wood, 'marimba', 12, 14, RUN, M); b.comp(comp, 'grand', 12, 14, OFF, { vel: 0.36 }); b.tune(flute, 'flute', 12, `C6:2 A5:2 | B5:4`, { vel: 0.46, soft: 0.03, rel: 0.4 });
  b.roll(tune, 'grand', 56, 3.4, 'G2 D3 G3 B3 D4 G4 B4 D5 G5', { vel: 0.42, gain: 0.55 });
  b.bass(bass, 1, 2, [[0, 4]], { vel: 0.35 }); b.bass(bass, 2, 10, WALK); b.bass(bass, 10, 12, [[0, 4]], { vel: 0.35 }); b.bass(bass, 12, 14, WALK, { vel: 0.5 }); b.bass(bass, 14, 15, [[0, 3.5]], { vel: 0.4 });
  b.bass(deep, 2, 10, [[0, 1.4], [1.5, .4], [2, 1.8]], { inst: 'sub', floor: 33 }); b.bass(deep, 12, 15, [[0, 3.8]], { inst: 'sub', floor: 33 });
  b.drum(beat, 2, 10, 'x..ox...'); b.drum(beat, 12, 14, 'x..ox...'); b.drum(air, 2, 10, 'x-o-x-o-', { kind: 'shaker' }); b.drum(air, 12, 14, 'x-o-x-o-', { kind: 'shaker' }); b.drum(clickr, 5, 10, '..x...x.', { kind: 'snap' }); b.drum(clickr, 12, 14, '..x...x.', { kind: 'snap' });
}
b.touches(touch, 'marimba', { floor: 74, vel: 0.4 });
b.finish({ target: -16, glue: 1.6, air: 6, fadeEnd: tour ? 2 : 0.9 });
