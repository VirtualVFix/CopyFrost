// SPDX-License-Identifier: GPL-3.0-or-later
// Long light. F major, 120, felt at half that speed. Soft piano, cellos and violins, harp. No drums at all.
import { Band, FILM } from '../kit/band.mjs';
const tour = FILM === 'tour';
const b = new Band('long-light', { seed: 23, rt: 2.6, chart: tour ? `
  F | Bb | Dm | Csus4:2 C:2 |
  F | Am | Bb | F/A | Gm7 | F/A | Bb | Csus4:2 C:2 |
  Dm | Bb | Gm7 | C |
  Dm | Am | Bb | C |
  F | Am | Bb | F/A | Gm7 | F/A | Bb | C | Dm | Bb | F/A | Csus4:2 C:2 |
  F | C/E | Dm | Bb | Gm7 | Dm | Bb | C | Bb | F/A | Gm7 | Csus4:2 C:2 |
  F | Bb:2 C:2 | F | F` : `
  F | Bb | F/A | Gm7 | C | Dm | Bb | F/A | C | F | C/E | Dm | Bb:2 C:2 | F | F` });
const tune = b.track('tune', { gain: 1, room: 0.2, width: 0.5, shine: 2 }), hands = b.track('piano', { gain: 0.55, room: 0.16, width: 0.6 }), strings = b.track('strings', { gain: 0.36, room: 0.35, hp: 90 }), sing = b.track('violins', { gain: 0.42, room: 0.35, pan: -0.2 }), cello = b.track('cello', { gain: 0.4, room: 0.3, pan: 0.2 });
const harp = b.track('harp', { gain: 0.3, room: 0.35, pan: 0.25 }), low = b.track('low', { gain: 0.5, room: 0.2, lp: 900 }), deep = b.track('deep', { gain: 0.15, room: 0.05 }), touch = b.track('touches', { stem: 'moves', gain: 0.26, room: 0.3, pan: 0.15 });
const HANDS = '0 r 1 r 2 r 3 r', FLOW = '0 1 2 3 4 3 2 3', PADS = [['cellos', 'C3', 1], ['violas', 'A3', 0.9], ['violas', 'C4', 0.8], ['violins', 'F4', 0.7]], H = { floor: 33, least: 46 }, LONG = [[0, 4]], S = { soft: 0.08, rel: 0.26, early: 0.06 };
if (tour) {
  b.tune(tune, 'grand', 0, `r:1 C5:1 F5:1 A5:1 | F5:3 D5:1 | A5:2 F5:2 | F5:2 E5:2`, { vel: 0.34 }); b.broken(hands, 'grand', 0, 4, HANDS, { ...H, vel: 0.2 });
  const theme = `C5:2 A4:1 C5:1 | E5:3 C5:1 | D5:2 F5:2 | C5:3 A4:1 | Bb4:2 D5:2 | C5:1 F5:3`;
  b.tune(tune, 'grand', 4, `${theme} | D5:2 F5:1 D5:1 | F5:2 E5:2`, { vel: 0.42 }); b.broken(hands, 'grand', 4, 12, HANDS, { ...H, vel: 0.24 }); b.hold(strings, 6, 12, PADS, { vel: 0.3 });
  b.tune(tune, 'grand', 12, `A4:1 D5:1 F5:2 | F5:2 D5:2 | r:2 Bb4:1 D5:1 | E5:1 G5:1 C5:2`, { vel: 0.38 }); b.broken(hands, 'grand', 12, 13.5, HANDS, { ...H, vel: 0.24 }); b.broken(hands, 'grand', 15, 16, HANDS, { ...H, vel: 0.26 }); b.hold(strings, 12, 16, PADS, { vel: 0.28 });
  b.tune(cello, 'cellos', 16, `A3:3 F3:1 | E4:3 C4:1 | D4:2 F4:2 | E4:4`, { vel: 0.45, ...S }); b.tune(tune, 'grand', 16, `A5:3 F5:1 | E5:3 C5:1 | D5:2 F5:2 | G5:2 E5:2`, { vel: 0.36 }); b.broken(harp, 'harp', 16, 20, 'r 1 2 3 4 3 2 1', { floor: 45, vel: 0.33 }); b.hold(strings, 16, 20, PADS.slice(1), { vel: 0.3 });
  b.tune(tune, 'grand', 20, `${theme} | D5:1 F5:1 Bb5:2 | G5:2 E5:2`, { vel: 0.47 }); b.broken(hands, 'grand', 20, 32, FLOW, { ...H, vel: 0.26 }); b.hold(strings, 20, 32, PADS, { vel: 0.36 });
  b.tune(sing, 'violins', 24, `Bb4:2 D5:2 | C5:1 F5:3 | D5:1 F5:1 Bb5:2 | G5:2 E5:2`, { vel: 0.36, ...S });
  b.tune(tune, 'grand', 28, `F5:2 A5:2 | Bb5:2 F5:2 | A5:2 C6:2 | F5:2 G5:2`, { vel: 0.5 });
  const peak = `A5:3 C6:1 | G5:3 C6:1 | F5:2 A5:2 | D6:2 Bb5:2`;
  b.tune(tune, 'grand', 32, peak, { vel: 0.58 }); b.tune(sing, 'violins', 32, peak, { vel: 0.5, ...S }); b.broken(hands, 'grand', 32, 36, FLOW, { ...H, vel: 0.34 }); b.hold(strings, 32, 36, PADS, { vel: 0.46 }); b.broken(harp, 'harp', 32, 36, 'r 3 4 5 6 5 4 3', { floor: 45, vel: 0.38 });
  b.tune(tune, 'grand', 36, `Bb4:3 D5:1 | F5:3 D5:1 | D5:2 F5:2 | E5:4`, { vel: 0.32 }); b.broken(hands, 'grand', 36, 40, HANDS, { ...H, vel: 0.2 }); b.hold(strings, 36, 40, PADS.slice(0, 3), { vel: 0.25, gain: 0.8 });
  b.tune(tune, 'grand', 40, `D5:2 F5:2 | F5:2 A5:2 | G5:2 Bb5:2 | C6:2 G5:1 E5:1`, { vel: 0.5 }); b.broken(hands, 'grand', 40, 46, FLOW, { ...H, vel: 0.3 }); b.hold(strings, 40, 48, PADS, { vel: 0.42 }); b.tune(sing, 'violins', 42, `G5:2 Bb5:2 | C6:2 G5:1 E5:1 | F5:3 A5:1 | Bb5:2 G5:2 | A5:4`, { vel: 0.44, ...S }); b.broken(harp, 'harp', 40, 46, 'r 3 4 5 6 5 4 3', { floor: 45, vel: 0.35 });
  b.tune(tune, 'grand', 44, `F5:3 A5:1 | Bb5:2 G5:2`, { vel: 0.55 }); b.roll(tune, 'grand', 184, 7.5, 'F2 C3 F3 A3 C4 F4 A4 C5 F5', { vel: 0.38, gain: 0.55, apart: 0.06 }); b.roll(harp, 'harp', 186, 5, 'F5 A5 C6 F6', { vel: 0.33, apart: 0.12 });
  b.bass(deep, 4, 13.5, [[0, 3.9]], { inst: 'sub', floor: 33 }); b.bass(deep, 15, 47, [[0, 3.9]], { inst: 'sub', floor: 33 });
  b.bass(low, 4, 13.5, LONG, { inst: 'cellos', floor: 36, vel: 0.35, soft: 0.08, early: 0.05 }); b.bass(low, 16, 48, LONG, { inst: 'cellos', floor: 36, vel: 0.4, soft: 0.08, early: 0.05 });
} else {
  b.tune(tune, 'grand', 0, `r:1 C5:1 F5:1 A5:1 | F5:3 D5:1 | C5:2 F5:2 | D5:2 Bb4:2 | E5:3 G5:1 | F5:3 D5:1 | D5:1 F5:1 Bb5:2 | A5:3 F5:1 | E5:1 G5:1 C6:2 | A5:3 C6:1 | G5:3 E5:1 | F5:2 D5:2 | Bb5:2 G5:2 | F5:3 A5:1`, { vel: 0.47 });
  b.broken(hands, 'grand', 0, 5, HANDS, { ...H, vel: 0.23 }); b.broken(hands, 'grand', 5, 10, FLOW, { ...H, vel: 0.28 }); b.broken(hands, 'grand', 10, 12, HANDS, { ...H, vel: 0.24 }); b.broken(hands, 'grand', 12, 14, FLOW, { ...H, vel: 0.32 });
  b.hold(strings, 2, 10, PADS, { vel: 0.35 }); b.hold(strings, 10, 12, PADS.slice(0, 3), { vel: 0.28 }); b.hold(strings, 12, 15, PADS, { vel: 0.42 }); b.broken(harp, 'harp', 7, 10, 'r 3 4 5 6 5 4 3', { floor: 45, vel: 0.36 });
  b.tune(sing, 'violins', 8, `E5:1 G5:1 C6:2 | A5:3 C6:1`, { vel: 0.44, ...S }); b.tune(sing, 'violins', 12, `Bb5:2 G5:2 | F5:3 A5:1 | A5:4`, { vel: 0.44, ...S }); b.roll(tune, 'grand', 56, 3.4, 'F2 C3 F3 A3 C4 F4 A4 C5 F5', { vel: 0.38, gain: 0.5, apart: 0.05 });
  b.bass(deep, 1, 14, [[0, 3.9]], { inst: 'sub', floor: 33 });
  b.bass(low, 2, 15, LONG, { inst: 'cellos', floor: 36, vel: 0.38, soft: 0.08, early: 0.05 });
}
b.touches(touch, 'harp', { floor: 77, vel: 0.4 });
b.finish({ target: -16, glue: 1.5, air: 7, fadeEnd: tour ? 2 : 0.9 });
