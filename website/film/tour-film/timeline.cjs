// SPDX-License-Identifier: GPL-3.0-or-later
// The times of the two films that are made from the tour of the page: `tour` (all scenes) and `short` (the App
// Store video). capture.mjs films the page by this table, and cues.cjs writes the cues of the music from it.
//
// The film is cut to music, not the other way round. Its unit is the beat: 120 a minute, four to a bar, and that never
// bends. So any song with this pace fits, and every action falls on a beat of it. A shot is one scene of the page:
// [scene, the beat it's entered at, the beat its first bar begins at, { second of the scene: beat after that bar line }].
// A scene is entered one beat early, so the window's glide arrives on the bar line. Between two moments the scene runs
// as fast as it has to, and the speed changes softly. After the last moment it goes on at the speed of the page.
// The page plays a scene once and then rests on its last picture, so a shot can stay longer than the scene.
//
//   node tour-film/timeline.cjs          prints both tables, with the speed between the moments
const FPS = 30, BPM = 120, BEAT = 60 / BPM, BAR = 4 * BEAT, frame = t => Math.round(t * FPS) / FPS;

// What happens when in the page, in seconds of each scene's own clock. They are read off take.js (TIME, PACE, HANDS,
// CAPS, STEP_AT, FINISH, OPEN) and off the opening loop (film/opening). Nothing here moves the page: when a
// time changes there, change it here too, or the cues no longer meet the picture.
const LOOP = { copy2: 0.62, copy3: 1.22, copy4: 1.82, frost: 2.3, window: 3.55, still: 4.03, type: 5.5 };
const PAGE = {
  glide: 0.45,                                   // a new scene: the window is on its way, fastest here
  kept: { formed: 1.1, lands: 2.3, json: 1.9, code: 2.9, text: 3.9 },
  find: { keys: 0.95, type: 1.3, typed: 2.1, back: 4.3 },
  filter: { images: 1.7, sets: 3.7, documents: 5.2, pdfs: 6.7 },
  paste: { keys: 1.5, open: 1.8, on: 3.3, pick: 4.9, placed: 5.25 },
  menu: { open: 1.4, paused: 3.55, lost: 4.6, again: 5.5, on: 6.45, last: 7.1 },
  screenshot: { keys: 1.8, drag: 3.0, taken: 4.4, file: 4.8, lands: 6.2, shown: 6.9, eyeOff: 8.4 },
  transform: { wand: 1.45, result: 2.96, ask: 4.95, tidy: 6.5 },
  edit: { pencil: 1.5, marked: 2.5, typed: 3.7, saved: 5.4 },
  views: { peek: 1.9, list: 3.7, strip: 5.6, wide: 6.0 },
  key: { copied: 0.9, frozen: 1.8, half: 3.5, melted: 5.2, pins: 5.5, dry: 6.1 },
  customize: { code: 1.9, steps: [0.3, 3, 4.2, 5.4, 6.6, 9, 10.2], on: 7.8 },
  enjoy: { press: 0.6, open: 1.75, grows: 1.2, picture: 2.7, end: 4.6 },
};

// A scene that only the films have: the window turns Light and Dark again. The page shows that below the tour.
// It's filmed in the scene Four ways, before the first change there, and film.js lays the Light window over it.
// `light` and `dark` are the seconds in which the line of light is in the middle of the window. page() says where
// the page's own clock stands: it comes in at full speed and then goes on slowly, so that the view doesn't change.
const LOOK = {
  scene: 'views', words: 0.4,
  // The beats in which that happens stand in FILMS. sweep: how long the line needs.
  sweep: { tour: 0.7, short: 0.5 },
  page: sec => sec < 0.8 ? sec : 0.8 + (sec - 0.8) * 0.15,
};

// The headlines, as two short lines. The page has them in one line, film.js breaks them here. `note` is a small
// second line where the picture alone would promise too much.
const WORDS = {
  top: 'You copied\nover it.', kept: 'It’s still\nhere.', find: 'Type a word.\nThere it is.', filter: 'Only what\nyou need.',
  paste: 'Pick it.\nIt’s pasted.', menu: 'Click\nthe fox.', screenshot: 'A screenshot\nsaves itself.', transform: 'Messy in.\nClean out.',
  edit: 'Fix it before\nyou paste it.', views: 'Four ways\nto look at it.', look: 'Light\nor Dark.', key: 'The key melts.\nThe pin stays.',
  customize: 'Customize it for\nthe way you work.', enjoy: 'Enjoy!',
};
const NOTES = { screenshot: 'With Watch folders for images on', key: 'After 10 minutes. Faster here.' };
const CARD = { name: 'CopyFrost', line: 'A clipboard history for your Mac', credit: 'Mac and macOS are trademarks of Apple Inc.', icon: 0.15, words: 0.55 };

// A word that is typed: each letter has its own sixteenth. from: second of the first letter, apart: seconds between two.
const typed = (from, apart, count, beat) => Object.fromEntries(Array.from({ length: count }, (_, i) => [(from + i * apart).toFixed(3), beat + i / 4]));
const G = PAGE.glide;
const FILMS = {
  tour: {
    beats: 192,                                    // 48 bars, 96 s
    card: 183,                                     // the icon stands on the first beat of bar 46
    loop: { [LOOP.copy2]: 1, [LOOP.copy3]: 2, [LOOP.copy4]: 3, [LOOP.frost]: 4, [LOOP.window]: 6, [LOOP.still]: 7 },
    look: { light: 128, dark: 136 },
    shots: [
      ['top', 0, 0, {}],
      ['kept', 7, 8, { [G]: 0, 1.9: 2, 2.9: 4, 3.9: 6 }],
      ['find', 15, 16, { [G]: 0, 0.95: 1, ...typed(1.3, 0.16, 6, 2) }],
      ['filter', 23, 24, { [G]: 0, 1.7: 2, 3.7: 5, 5.15: 8, 6.7: 10 }],
      ['paste', 35, 36, { [G]: 0, 1.5: 2, 3.3: 5, 4.9: 7, 5.25: 8 }],
      ['menu', 47, 48, { [G]: 0, 1.4: 2, 3.5: 6, 4.5: 8, 5.45: 10, 6.4: 12, 7.08: 13.5 }],
      ['screenshot', 63, 64, { [G]: 0, 1.8: 2, 3: 5, 4.4: 8, 4.8: 9, 5.75: 11, 6.2: 12, 6.95: 13.5 }],
      ['transform', 79, 80, { [G]: 0, 1.45: 2, 2.96: 4, 4.93: 8, 6.48: 12 }],
      ['edit', 95, 96, { [G]: 0, 1.5: 1.5, 2.5: 3, ...typed(3.2, 0.14, 8, 4), 5.4: 8 }],
      ['views', 107, 108, { [G]: 0, 1.9: 4, 3.7: 8, 5.6: 12 }],
      ['look', 126, 128, {}],
      ['key', 139, 140, { [G]: 0, 0.9: 1, 1.8: 4, 3.5: 8, 4.86: 11, 5.2: 12, 5.5: 13, 6.1: 14 }],
      ['customize', 155, 156, { [G]: 0, 1.9: 2, 3.15: 4, 4.35: 6, 5.55: 8, 6.75: 10, 7.8: 12, 9.15: 14, 10.35: 16 }],
      // Finish setup is pressed two beats before the bar line, and Enjoy! stands on it.
      ['enjoy', 173, 176, { 0.6: -2, 1.75: 0, 2.7: 2 }],
    ],
  },
  short: {
    beats: 60, frames: 899,                        // under 30 s, the limit of an app preview
    loop: { [LOOP.copy2]: 1, [LOOP.copy3]: 2, [LOOP.copy4]: 3, [LOOP.frost]: 4, [LOOP.window]: 6, [LOOP.still]: 7 },
    look: { light: 36, dark: 38.5 },
    shots: [
      ['top', 0, 0, {}],
      ['kept', 7, 8, { [G]: 0, 1.9: 2 }],
      ['find', 11, 12, { [G]: 0, 0.95: 1, ...typed(1.3, 0.16, 6, 2) }],
      ['paste', 17, 18, { [G]: 0, 1.5: 1.5, 3.3: 3.5, 4.9: 5.5, 5.25: 6 }],
      ['screenshot', 25, 26, { [G]: 0, 1.8: 1.5, 3: 2.75, 4.4: 4, 6.2: 6 }],
      ['look', 34.5, 36, {}],
      ['key', 39, 40, { [G]: 0, 0.9: 1, 1.8: 2, 3.5: 4, 4.86: 5.5, 5.2: 6, 5.5: 7, 6.1: 8 }],
      ['enjoy', 48.5, 52, { 0.6: -2, 1.75: 0, 2.7: 2 }],
    ],
  },
};

// A curve through the moments that never runs backwards and never jumps in speed (Fritsch and Carlson).
function curve(points, end) {
  const n = points.length, h = [], v = [], m = [];
  for (let i = 0; i < n - 1; i++) { h.push(points[i + 1][0] - points[i][0]); v.push((points[i + 1][1] - points[i][1]) / h[i]); }
  if (n === 1) return t => points[0][1] + (t - points[0][0]) * end;
  m[0] = v[0]; m[n - 1] = Math.min(end, 3 * v[n - 2]);
  for (let i = 1; i < n - 1; i++) { const a = 2 * h[i] + h[i - 1], b = h[i] + 2 * h[i - 1]; m[i] = (a + b) / (a / v[i - 1] + b / v[i]); }
  return t => {
    if (t >= points[n - 1][0]) return points[n - 1][1] + (t - points[n - 1][0]) * end;
    const i = Math.max(0, points.findLastIndex(([at]) => t >= at)), u = (t - points[i][0]) / h[i], w = 1 - u;
    return points[i][1] * (1 + 2 * u) * w * w + points[i + 1][1] * u * u * (3 - 2 * u) + h[i] * u * w * (m[i] * w - m[i + 1] * u);
  };
}
// A table [second of the film, second of the scene], four times a frame and at every moment itself
function table(points, from, to) {
  const at = curve(points, 1), times = points.map(([t]) => t).filter(t => t <= to + 1e-9);
  for (let i = Math.ceil(from * FPS * 4); i <= to * FPS * 4 + 1e-6; i++) times.push(i / FPS / 4);
  times.push(from, to);
  return [...new Set(times.map(t => +t.toFixed(6)))].sort((a, b) => a - b).map(t => [t, at(t)]);
}
const moments = (list, line) => Object.entries(list).map(([sec, beat]) => [(line + beat) * BEAT, +sec]).sort((a, b) => a[0] - b[0]);
function build(name) {
  const plan = FILMS[name], frames = plan.frames || Math.round(plan.beats * BEAT * FPS), total = frames / FPS, card = plan.card ? plan.card * BEAT : total;
  const shots = plan.shots.map(([id, enter, line, list], i) => {
    const next = plan.shots[i + 1], from = frame(enter * BEAT), to = frame(next ? next[1] * BEAT : card), points = [[from, 0], ...moments(list, line)];
    return { id, from, to, points, pace: table(points, from, to) };
  });
  const loop = [[0, 0], ...moments(plan.loop, 0)], look = plan.shots.find(([id]) => id === 'look');
  return { name, fps: FPS, bpm: BPM, frames, total, card, shots, loop: table(loop, 0, 8), look: { light: plan.look.light * BEAT - frame(look[1] * BEAT), dark: plan.look.dark * BEAT - frame(look[1] * BEAT), sweep: LOOK.sweep[name] } };
}
const along = (pace, t) => {
  const i = pace.findIndex(([at]) => at >= t);
  if (i < 0) { const [[a, x], [b, y]] = pace.slice(-2); return y + (t - b) * (y - x) / (b - a); }
  if (i === 0) return pace[0][1];
  const [a, x] = pace[i - 1], [b, y] = pace[i];
  return x + (y - x) * (t - a) / (b - a);
};
// Where the film is at second t: the scene and the second of its clock. After the last shot the page rests in it.
function where(film, t) {
  const i = Math.max(0, film.shots.findLastIndex(shot => t >= shot.from - 1e-9)), shot = film.shots[i];
  const last = shot.pace[shot.pace.length - 1];
  return { i, id: shot.id, sec: t <= shot.to ? along(shot.pace, t) : last[1] + (t - last[0]) };
}
// The opening loop has its own beats, and runs on while the first scene comes over it.
const loopAt = (film, t) => Math.min(along(film.loop, t), LOOP.type - 0.3);
// The second of the film in which a scene is at `sec`. id 'loop': a second of the opening loop. 'card': after the last shot.
function when(film, id, sec) {
  if (id === 'card') return film.card + sec;
  if (id === 'look' && typeof sec === 'string') sec = film.look[sec];
  const shot = id === 'loop' ? { pace: film.loop } : film.shots.find(one => one.id === id);
  if (!shot) return null;
  const i = shot.pace.findIndex(([, at]) => at >= sec - 1e-9);
  if (i < 0) return null;
  if (i === 0) return shot.pace[0][0];
  const [a, x] = shot.pace[i - 1], [b, y] = shot.pace[i];
  return a + (b - a) * (sec - x) / (y - x);
}

// The cues of the music: [name, role, scene, second of the scene, what the picture does]. The second is the one in
// which the change is strongest to the eye. A cue of a scene that a film doesn't have is left out of it.
const P = PAGE;
const CUES = [
  ['copy-2', 'loss', 'loop', LOOP.copy2, 'A new copy pushes the first one out, and it falls'],
  ['copy-3', 'loss', 'loop', LOOP.copy3, 'The second copy falls'],
  ['copy-4', 'loss', 'loop', LOOP.copy4, 'The third copy falls'],
  ['frost', 'breath', 'loop', LOOP.frost, 'Frost comes from the right, everything freezes'],
  ['window', 'landing', 'loop', LOOP.window, 'The frozen copies have become the History window, it stands'],
  ['camera', 'lift', 'kept', P.glide, 'The camera steps back, the window takes its place on the right'],
  ['find', 'groove', 'find', P.glide, 'The window glides to the left'],
  ['typed', 'lift', 'find', 1.7, 'The word review is typed, the list shrinks to five items'],
  ['filter', 'groove', 'filter', P.glide, 'The window glides to the right'],
  ['documents', 'step', 'filter', 5.15, 'The set Documents, other filters above the list'],
  ['paste', 'groove', 'paste', P.glide, 'The words change, a letter comes'],
  ['switch', 'step', 'paste', P.paste.on, 'Paste into active app is turned on, the headline says pasted'],
  ['pasted', 'landing', 'paste', P.paste.placed, 'Return: the window is gone and the text stands in the letter'],
  ['menu', 'groove', 'menu', P.glide, 'The words change, the desktop is free'],
  ['paused', 'step', 'menu', 3.5, 'Pause: the menu closes, the fox carries a pause sign'],
  ['screenshot', 'break', 'screenshot', P.glide, 'The window comes back, a chart stands beside it'],
  ['frame', 'lift', 'screenshot', P.screenshot.drag, 'The frame is dragged over the chart', 'tour'],
  ['saved', 'landing', 'screenshot', P.screenshot.lands, 'The file lands as a new row, the eye of the fox turns green'],
  ['transform', 'groove', 'transform', P.glide, 'The window glides to the right'],
  ['result', 'step', 'transform', P.transform.result, 'JSON pretty-print: the result unfolds over the window'],
  ['tidy', 'landing', 'transform', 6.48, 'Replace stored item: the row holds the tidy JSON'],
  ['edit', 'groove', 'edit', P.glide, 'The window glides to the left'],
  ['edited', 'step', 'edit', P.edit.saved, 'Command S: the row has the new word'],
  ['views', 'groove', 'views', P.glide, 'The window glides to the right'],
  ['strip', 'lift', 'views', P.views.strip, 'Quick strip: the window becomes a wide row of cards, the night clears'],
  ['look', 'groove', 'look', P.glide, 'The usual window is back'],
  ['light', 'peak', 'look', 'light', 'A line of light crosses the window, and it turns Light'],
  ['dark', 'step', 'look', 'dark', 'The line crosses again, the window is Dark'],
  ['key', 'shade', 'key', P.glide, 'The words change, a key is about to be copied'],
  ['melted', 'gone', 'key', P.key.melted, 'The ice is gone and the row with it'],
  ['customize', 'return', 'customize', P.glide, 'The setup comes in'],
  ['capture', 'step', 'customize', P.customize.on, 'Step 5 of the setup: Paste into active app is turned on'],
  ['finish', { tour: 'step', short: 'return' }, 'enjoy', P.enjoy.press, 'Finish setup is pressed'],
  ['enjoy', 'home', 'enjoy', P.enjoy.open, 'The small preview has grown into the real window, Enjoy!'],
  ['icon', 'step', 'card', 0.45, 'The icon, then the name: CopyFrost'],
];
// The small actions between the cues: [name, kind, scene, second, what is seen, and for a row of them how many and how
// far apart]. kind 'press' is a click or a key, 'sweep' something that crosses the window, 'letters' a word that is
// typed, 'tick' a step of the countdown, 'step' a change inside the window. The music plays them, a cut can't.
const ACTS = [
  ['fox', 'press', 'menu', P.menu.open, 'The fox in the menu bar is clicked, her menu opens'],
  ['keys-shot', 'press', 'screenshot', P.screenshot.keys, 'Shift Command 4 is pressed'],
  ['copied', 'step', 'key', P.key.copied, 'A key is copied: dots in the list, a block of ice beside it'],
  ['chosen-json', 'step', 'kept', P.kept.json, 'The selection moves to the JSON row'],
  ['chosen-code', 'step', 'kept', P.kept.code, 'The selection moves to the code row'],
  ['chosen-text', 'step', 'kept', P.kept.text, 'The selection moves to the first row'],
  ['keys-open', 'press', 'find', P.find.keys, 'Option Command V is pressed'],
  ['letters-review', 'letters', 'find', P.find.type, 'The word review is typed', 6, 0.16],
  ['images', 'press', 'filter', P.filter.images, 'The filter Images is clicked, the pictures stay'],
  ['sets', 'press', 'filter', P.filter.sets, 'The menu of filter sets opens'],
  ['pdfs', 'press', 'filter', P.filter.pdfs, 'The filter Documents is clicked, a PDF shows its page'],
  ['keys-paste', 'press', 'paste', P.paste.keys, 'Option Command V is pressed over the letter'],
  ['return', 'press', 'paste', P.paste.pick, 'Return is pressed'],
  ['copy-lost', 'press', 'menu', 4.5, 'Command C while paused: the copy falls away'],
  ['menu-again', 'press', 'menu', 5.45, 'The fox is clicked again, the menu opens'],
  ['resumed', 'press', 'menu', 6.4, 'Resume is clicked'],
  ['shutter', 'step', 'screenshot', P.screenshot.taken, 'The picture is taken'],
  ['file', 'step', 'screenshot', P.screenshot.file, 'The file stands on the desktop'],
  ['flies', 'sweep', 'screenshot', 5.75, 'The file flies to the list'],
  ['wand', 'press', 'transform', P.transform.wand, 'Transform is clicked, its menu opens'],
  ['ask', 'press', 'transform', 4.93, 'Replace item is clicked, the window asks'],
  ['pencil', 'press', 'edit', P.edit.pencil, 'The pencil is clicked'],
  ['marked', 'press', 'edit', P.edit.marked, 'A word is marked with two clicks'],
  ['letters-everyone', 'letters', 'edit', 3.2, 'The word everyone is typed', 8, 0.14],
  ['peek', 'sweep', 'views', P.views.peek, 'Space peek: frost sweeps over the window'],
  ['list', 'sweep', 'views', P.views.list, 'List only: frost sweeps over the window'],
  ['frozen', 'step', 'key', P.key.frozen, 'The key is a block of ice, the countdown begins'],
  ['tick-5', 'tick', 'key', P.key.half, '5 minutes left, the label turns orange'],
  ['tick-1', 'tick', 'key', 4.86, 'Less than a minute left, the label turns red'],
  ['pins', 'step', 'key', P.key.pins, 'The rows close up, the pins shine'],
  ['activity', 'press', 'customize', P.customize.code, 'The activity Code is clicked'],
  ...[1, 2, 3, 4, 5, 6].map(i => ['setup-' + (i + 1), 'sweep', 'customize', P.customize.steps[i] + 0.15, `Continue: step ${i + 1} of the setup slides in`]),
  ['grows', 'sweep', 'enjoy', P.enjoy.grows, 'The small preview grows into the window'],
  ['picture', 'step', 'enjoy', P.enjoy.picture, 'The picture of the sail is chosen'],
  ['name', 'step', 'card', 0.75, 'The name CopyFrost stands'],
];
function acts(film) {
  const round = t => Math.round(t * 1000) / 1000;
  return ACTS.map(([name, kind, id, sec, picture, count = 1, apart = 0]) => {
    const all = Array.from({ length: count }, (_, i) => when(film, id, sec + i * apart)).filter(t => t !== null && t < film.total);
    return all.length ? { name, t: round(all[0]), kind, ...(count > 1 ? { all: all.map(round) } : {}), picture } : null;
  }).filter(Boolean).sort((a, b) => a.t - b.t);
}
function cues(film) {
  return CUES.filter(([, , id, , , only]) => (!only || only === film.name) && (id === 'loop' || id === 'card' || film.shots.some(shot => shot.id === id)))
    .map(([name, role, id, sec, picture]) => ({ name, t: Math.round(when(film, id, sec) * 1000) / 1000, role: typeof role === 'string' ? role : role[film.name], picture }))
    .sort((a, b) => a.t - b.t);
}

const tour = build('tour'), short = build('short');
module.exports = { FPS, BPM, BEAT, BAR, LOOP, PAGE, LOOK, WORDS, NOTES, CARD, FILMS, tour, short, where, when, loopAt, cues, acts };

if (require.main === module) {
  const late = require('./follow.cjs').behind();
  if (late.length) console.log('Behind the page:\n  ' + late.join('\n  '));
  const beat = t => { const b = Math.round(t / BEAT * 100) / 100; return `bar ${String(Math.floor(b / 4 + 1e-6)).padStart(2)} beat ${(b % 4 + 1).toFixed(2).replace(/\.?0+$/, '')}`.padEnd(17); };
  for (const film of [tour, short]) {
    console.log(`\n${film.name}: ${film.total.toFixed(3)} s, ${film.frames} frames, ${film.bpm} beats a minute, last card from ${film.card.toFixed(3)} s`);
    for (const { id, from, to, points, pace } of film.shots) {
      const mean = points.slice(1).map(([t, sec], i) => ((sec - points[i][1]) / (t - points[i][0])).toFixed(2)), top = Math.max(...pace.slice(1).map(([t, sec], i) => (sec - pace[i][1]) / (t - pace[i][0])));
      console.log(`  ${from.toFixed(3).padStart(7)}  ${id.padEnd(11)} ${(to - from).toFixed(2)} s  to ${pace[pace.length - 1][1].toFixed(2).padStart(5)} s of the scene, fastest ${top.toFixed(2)}, speeds ${mean.join(' ') || '1'}`);
    }
    const all = [...cues(film).map(cue => ({ ...cue, big: 1 })), ...acts(film)].sort((a, b) => a.t - b.t);
    for (const { name, t, big, picture } of all) console.log(`  ${t.toFixed(3).padStart(7)}  ${beat(t)} ${big ? '*' : ' '} ${name.padEnd(17)} ${picture}`);
  }
}
