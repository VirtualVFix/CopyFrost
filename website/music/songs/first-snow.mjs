// SPDX-License-Identifier: GPL-3.0-or-later
// First snow. D major, 120. Grand piano with a tune, broken chords under it, strings that hold the chords, a soft pulse.
import { Band, FILM } from '../kit/band.mjs';
const tour = FILM === 'tour';
const b = new Band('first-snow', { chart: tour ? `
  D | G | Bm | Asus4:2 A:2 |
  D | A/C# | Bm | G | D/F# | G | Em7 | Asus4:2 A:2 |
  G | D/F# | Em7 | A | Bm | F#m | G | A |
  D | A/C# | Bm | G | D/F# | G | Em7 | A | Bm | G | D/F# | Asus4:2 A:2 |
  D | A/C# | Bm | G | Em7 | G | D/F# | A | G | D/F# | Em7 | Asus4:2 A:2 |
  D | G:2 A:2 | D | D` : `
  D | G | D/F# | Em7 | A | Bm | G | D/F# | A | D | A/C# | Bm | G:2 A:2 | D | D` });
const tune = b.track('tune', { gain: 1, room: 0.16, width: 0.5, shine: 2 }), high = b.track('violins', { gain: 0.34, room: 0.3, pan: -0.2 }), hands = b.track('piano', { gain: 0.5, room: 0.12, width: 0.6 }), strings = b.track('strings', { gain: 0.3, room: 0.3, hp: 110 });
const harp = b.track('harp', { gain: 0.3, room: 0.3, pan: 0.25 }), bass = b.track('bass', { gain: 0.9, room: 0.03, lp: 1400 }), deep = b.track('deep', { gain: 0.13, room: 0 }), beat = b.track('beat', { gain: 0.32, room: 0.05 }), air = b.track('shaker', { gain: 0.13, room: 0.1, pan: 0.2 }), touch = b.track('touches', { stem: 'moves', gain: 0.3, room: 0.25, pan: 0.15 });
const HANDS = '0 1 2 3 4 3 2 1', CALM = '0 r 1 r 2 r 3 r', PADS = [['cellos', 'D3', 1], ['violas', 'A3', 0.9], ['violas', 'D4', 0.8], ['violins', 'F#4', 0.7]];
if (tour) {
  b.tune(tune, 'grand', 0, `r:1 A4:1 D5:1 F#5:1 | G5:3 D5:1 | F#5:2 D5:2 | E5:2 C#5:2`, { vel: 0.38 });
  b.broken(hands, 'grand', 0, 4, CALM, { floor: 35, vel: 0.22 });
  b.broken(harp, 'harp', 1, 4, 'r r 2 r 3 r 4 r', { floor: 47, vel: 0.35 });
  const theme = `F#5:1.5 E5:.5 D5:1 A4:1 | E5:1.5 D5:.5 C#5:1 A4:1 | D5:1.5 C#5:.5 B4:1 F#4:1 | B4:1.5 C#5:.5 D5:2`;
  b.tune(tune, 'grand', 4, `${theme} | A4:1 D5:1 F#5:2 | G5:1.5 F#5:.5 D5:1 B4:1 | E5:1.5 F#5:.5 G5:1 E5:1 | E5:1.5 D5:.5 C#5:2`, { vel: 0.46 });
  b.broken(hands, 'grand', 4, 12, HANDS, { floor: 35, vel: 0.26 });
  b.hold(strings, 8, 12, PADS, { vel: 0.3, gain: 0.8 });
  // The menu of the fox: lighter, and at the pause everything but the held chord stops.
  b.tune(tune, 'grand', 12, `D5:1 B4:1 G5:2 | F#5:1 D5:1 A4:2 | r:2 B4:1 E5:1 | C#5:1 E5:1 A5:2`, { vel: 0.42 });
  b.broken(hands, 'grand', 12, 13.5, HANDS, { floor: 35, vel: 0.24 }); b.broken(hands, 'grand', 15, 16, HANDS, { floor: 35, vel: 0.28 });
  b.hold(strings, 12, 16, PADS, { vel: 0.28, gain: 0.75 });
  // The screenshot: no pulse, the harp counts.
  b.tune(tune, 'grand', 16, `F#5:3 D5:1 | C#5:3 A4:1 | B4:2 D5:2 | C#5:1 E5:1 A5:2`, { vel: 0.4 });
  b.broken(hands, 'grand', 16, 20, CALM, { floor: 35, vel: 0.24 }); b.broken(harp, 'harp', 16, 20, 'r 1 2 3 4 3 2 1', { floor: 47, vel: 0.35 });
  b.hold(strings, 16, 20, PADS, { vel: 0.36 });
  b.tune(tune, 'grand', 20, `${theme} | A5:1.5 G5:.5 F#5:1 D5:1 | G5:1.5 F#5:.5 D5:1 B4:1 | E5:1 G5:1 B5:2 | A5:2 E5:1 C#5:1`, { vel: 0.5 });
  b.broken(hands, 'grand', 20, 32, HANDS, { floor: 35, vel: 0.3 }); b.hold(strings, 20, 32, PADS, { vel: 0.36 });
  b.broken(harp, 'harp', 24, 32, 'r r 3 r 4 r 3 r', { floor: 47, vel: 0.35 });
  b.tune(tune, 'grand', 28, `D5:1 F#5:1 B5:2 | B5:1.5 A5:.5 G5:2 | A5:1.5 G5:.5 F#5:2 | E5:2 A5:1 C#6:1`, { vel: 0.54 });
  // Light: the tune an octave higher, the violins with it.
  const peak = `D6:1.5 C#6:.5 A5:2 | C#6:1.5 B5:.5 A5:1 E5:1 | B5:1.5 A5:.5 F#5:2 | G5:1 B5:1 D6:2`;
  b.tune(tune, 'grand', 32, peak, { vel: 0.62 }); b.tune(high, 'violins', 32, peak, { vel: 0.45, soft: 0.06, rel: 0.22, early: 0.05 });
  b.broken(hands, 'grand', 32, 36, HANDS, { floor: 35, vel: 0.36 }); b.hold(strings, 32, 36, PADS, { vel: 0.46, gain: 1.15 }); b.broken(harp, 'harp', 32, 36, '3 4 5 4 3 4 5 4', { floor: 47, vel: 0.4 });
  // The key melts: the piano nearly alone.
  b.tune(tune, 'grand', 36, `G5:3 E5:1 | D5:4 | F#5:3 D5:1 | E5:2 C#5:2`, { vel: 0.36 });
  b.broken(hands, 'grand', 36, 40, CALM, { floor: 35, vel: 0.22 }); b.hold(strings, 36, 40, PADS.slice(0, 3), { vel: 0.26, gain: 0.7 });
  b.tune(tune, 'grand', 40, `B4:1 D5:1 G5:2 | D5:1 F#5:1 A5:2 | E5:1 G5:1 B5:2 | D6:2 C#6:2`, { vel: 0.52 });
  b.broken(hands, 'grand', 40, 44, HANDS, { floor: 35, vel: 0.32 }); b.hold(strings, 40, 44, PADS, { vel: 0.4 }); b.broken(harp, 'harp', 40, 44, 'r 2 3 4 5 4 3 2', { floor: 47, vel: 0.36 });
  b.tune(high, 'violins', 42, `E5:1 G5:1 B5:2 | D6:2 C#6:2`, { vel: 0.4, soft: 0.06, rel: 0.22, early: 0.05 });
  b.tune(tune, 'grand', 44, `D6:3 A5:1 | B5:2 C#6:2`, { vel: 0.6 }); b.tune(high, 'violins', 44, `D6:3 A5:1 | B5:2 C#6:2`, { vel: 0.42, soft: 0.06, rel: 0.22, early: 0.05 });
  b.broken(hands, 'grand', 44, 46, HANDS, { floor: 35, vel: 0.34 }); b.hold(strings, 44, 48, PADS, { vel: 0.42 }); b.broken(harp, 'harp', 44, 46, '3 4 5 4 3 4 5 4', { floor: 47, vel: 0.4 });
  b.roll(tune, 'grand', 184, 7.5, 'D2 A2 D3 F#3 A3 D4 F#4 A4 D5', { vel: 0.4, gain: 0.55 });
  b.roll(harp, 'harp', 186, 5, 'D5 F#5 A5 D6', { vel: 0.35, apart: 0.12 });
  const two = [[0, 2], [2, 2]];
  b.bass(bass, 4, 13.5, two); b.bass(bass, 15, 16, two); b.bass(bass, 16, 20, [[0, 4]], { vel: 0.35 }); b.bass(bass, 20, 32, two); b.bass(bass, 32, 36, [[0, 1.5], [1.5, .5], [2, 2]], { vel: 0.5 }); b.bass(bass, 40, 46, two, { vel: 0.5 }); b.bass(bass, 46, 47, [[0, 4]], { vel: 0.4 });
  for (const [from, to] of [[4, 13.5], [16, 36], [40, 47]]) b.bass(deep, from, to, [[0, 3.8]], { inst: 'sub', floor: 33 });
  const rest = x => x >= 54 && x < 60;
  b.drum(beat, 6, 16, 'x...x...', { gain: 0.8, skip: rest }); b.drum(beat, 20, 32, 'x...x...'); b.drum(beat, 32, 36, 'x...x.o.', { gain: 1.1 }); b.drum(beat, 40, 44, 'x...x...'); b.drum(beat, 44, 46, 'x...x.o.', { gain: 1.1 });
  b.drum(air, 8, 16, '-o-x-o-x', { kind: 'shaker', skip: rest }); b.drum(air, 20, 36, '-o-x-o-x', { kind: 'shaker' }); b.drum(air, 40, 46, '-o-x-o-x', { kind: 'shaker' });
} else {
  b.tune(tune, 'grand', 0, `r:1 A4:1 D5:1 F#5:1 | G5:3 D5:1 | F#5:1.5 E5:.5 D5:2 | E5:1.5 F#5:.5 G5:2 | E5:2 C#5:2 | D5:1.5 C#5:.5 B4:1 F#5:1 | D5:1 B4:1 G5:2 | F#5:1 A5:1 D5:2 | E5:1 A5:1 C#6:2`, { vel: 0.47 });
  b.broken(hands, 'grand', 0, 2, CALM, { floor: 35, vel: 0.22 }); b.broken(hands, 'grand', 2, 10, HANDS, { floor: 35, vel: 0.3 });
  b.broken(harp, 'harp', 1, 3, 'r r 2 r 3 r 4 r', { floor: 47, vel: 0.35 }); b.broken(harp, 'harp', 6, 10, 'r 2 3 4 5 4 3 2', { floor: 47, vel: 0.36 });
  b.hold(strings, 2, 10, PADS, { vel: 0.36 });
  b.tune(tune, 'grand', 9, `D6:1.5 C#6:.5 A5:1 F#5:1 | E5:4 | D5:2 F#5:2 | B5:2 C#6:2 | D6:3 A5:1`, { vel: 0.56 }); b.tune(high, 'violins', 9, `D6:1.5 C#6:.5 A5:1 F#5:1`, { vel: 0.42, soft: 0.06, rel: 0.22, early: 0.05 });
  b.broken(hands, 'grand', 10, 12, CALM, { floor: 35, vel: 0.24 }); b.hold(strings, 10, 12, PADS.slice(0, 3), { vel: 0.3, gain: 0.75 });
  b.broken(hands, 'grand', 12, 14, HANDS, { floor: 35, vel: 0.34 }); b.hold(strings, 12, 15, PADS, { vel: 0.42 }); b.tune(high, 'violins', 12, `B5:2 C#6:2 | D6:4`, { vel: 0.4, soft: 0.06, rel: 0.4, early: 0.05 }); b.broken(harp, 'harp', 12, 14, '3 4 5 4 3 4 5 4', { floor: 47, vel: 0.38 });
  b.roll(tune, 'grand', 56, 3.4, 'D2 A2 D3 F#3 A3 D4 F#4 A4 D5', { vel: 0.4, gain: 0.55 });
  const two = [[0, 2], [2, 2]];
  b.bass(bass, 1, 2, [[0, 4]], { vel: 0.35 }); b.bass(bass, 2, 10, two); b.bass(bass, 12, 14, two, { vel: 0.5 }); b.bass(bass, 14, 15, [[0, 3.5]], { vel: 0.4 });
  b.bass(deep, 1, 10, [[0, 3.8]], { inst: 'sub', floor: 33 }); b.bass(deep, 12, 15, [[0, 3.8]], { inst: 'sub', floor: 33 });
  b.drum(beat, 2, 10, 'x...x...'); b.drum(beat, 12, 14, 'x...x.o.', { gain: 1.1 }); b.drum(air, 3, 10, '-o-x-o-x', { kind: 'shaker' }); b.drum(air, 12, 14, '-o-x-o-x', { kind: 'shaker' });
}
b.touches(touch, 'harp', { floor: 74, vel: 0.45 });
b.finish({ target: -16, glue: 1.6, air: 6, fadeEnd: tour ? 2 : 0.9 });
