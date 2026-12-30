// SPDX-License-Identifier: GPL-3.0-or-later
// A small band that plays from a chord chart. Every accompaniment takes its notes from the chord of the moment, chords
// change on the beat for all players at once, and the pedal is lifted with the chord. So nothing rings into the next one.
//   chart: one string per bar, 'D', 'Asus4:2 A:2', 'D/F#'     tune: 'F#5:1.5 E5:.5 D5:1 r:1 | ...', one part per bar
import { Studio, T, ALL, FILM, SR } from './studio.mjs';
import { midi } from './samples.mjs';
import { kick, shaker, snap, sub } from './voices.mjs';
export { T, FILM };
const PC = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 }, pc = n => (PC[n[0]] + (n[1] === '#' ? 1 : n[1] === 'b' ? -1 : 0) + 12) % 12;
const KIND = { '': [0, 4, 7], m: [0, 3, 7], sus4: [0, 5, 7], m7: [0, 3, 7, 10], maj7: [0, 4, 7, 11], 7: [0, 4, 7, 10], add9: [0, 4, 7, 14] };
export function chord(name) {
  if (name[0] === '<') { const tones = name.slice(1, -1).split('.').map(Number); return { name, root: tones[0], tones, triad: tones, low: tones[0] }; }   // read off a recording: the tones that are loudest in it
  const m = /^([A-G][#b]?)(m7|maj7|sus4|add9|m|7)?(?:\/([A-G][#b]?))?$/.exec(name);
  if (!m) throw Error('Not a chord: ' + name);
  const root = pc(m[1]), tones = KIND[m[2] ?? ''].map(i => (root + i) % 12);
  return { name, root, tones, triad: tones.slice(0, 3), low: m[3] ? pc(m[3]) : root };
}
const near = (p, at) => { let n = Math.round((at - p) / 12) * 12 + p; return n; };        // the note of class p closest to `at`
const above = (p, floor) => { let n = p; while (n < floor) n += 12; return n; };           // the lowest one from `floor` up
// Small, repeatable differences from note to note, as a hand makes them. Never more than 5 ms.
const sway = (i, k = 1) => (Math.sin(i * 12.9898 * k) * 43758.5453) % 1;

export class Band {
  constructor(name, { chart, seed = 7, rt = 2 }) {
    this.desk = new Studio(name, { rt, seed, echoBeats: 1, echoBack: 0.2 });
    this.chords = [];
    chart.trim().split('|').forEach((bar, i) => { let at = i * 4; const parts = bar.trim().split(/\s+/); for (const part of parts) { const [n, len] = part.split(':'), beats = +(len ?? 4 / parts.length); this.chords.push({ ...chord(n), at, beats }); at += beats; } if (Math.abs(at - (i + 1) * 4) > 1e-6) throw Error(`bar ${i} of the chart has ${at - i * 4} beats`); });
    this.count = 0;
  }
  track(name, o) { return this.desk.track(name, o); }
  on(beat) { return this.chords.findLast(c => beat >= c.at - 1e-6) ?? this.chords[0]; }
  within(from, to) { return this.chords.filter(c => c.at < to * 4 && c.at + c.beats > from * 4).map(c => { const at = Math.max(c.at, from * 4), end = Math.min(c.at + c.beats, to * 4); return { ...c, at, beats: end - at }; }); }
  /** early: seconds before the beat, for bowed notes that need a moment to speak. */
  hit(track, inst, note, beat, beats, { gain = 1, vel = 0.4, late = 0, early = 0, ...o } = {}) { const s = sway(++this.count); track.play(inst, note, beat, beats, { gain: gain * (1 + 0.06 * s), vel: Math.min(1, Math.max(0.02, vel + 0.03 * s)), late: Math.max(0, late + 0.004 * Math.abs(sway(this.count, 2))) - early, ...o }); }
  /** A tune written by hand, from bar `from` on. up: semitones. */
  tune(track, inst, from, text, { up = 0, vel = 0.5, legato = 1, ...o } = {}) {
    text.trim().split('|').forEach((bar, i) => { let at = (from + i) * 4; for (const part of bar.trim().split(/\s+/)) { const [n, len] = part.split(':'), beats = +len; if (n !== 'r') this.hit(track, inst, midi(n) + up, at, beats * legato, { vel: vel + (at % 4 === 0 ? 0.05 : at % 1 ? -0.06 : 0), rel: 0.3, ...o }); at += beats; } if (Math.abs(at - (from + i + 1) * 4) > 1e-6) throw Error(`bar ${from + i} of the tune has ${at - (from + i) * 4} beats: ${bar}`); });
  }
  /** Broken chords. steps: which chord tone each step takes, counted upwards from the bass note (0 is the bass itself, r is a rest). */
  broken(track, inst, from, to, steps, { step = 0.5, floor = 38, open = 7, least = 0, vel = 0.3, pedal = true, accent = 0.05, ...o } = {}) {
    const list = steps.trim().split(/\s+/);
    for (const c of this.within(from, to)) {
      const bottom = above(c.low, floor), ladder = [bottom]; let n = Math.max(bottom + open, least);
      while (ladder.length < 12) { if (c.triad.includes(n % 12)) ladder.push(n); n++; }
      for (let b = 0; b < c.beats - 1e-6; b += step) { const what = list[Math.round((c.at + b - from * 4) / step) % list.length]; if (what === 'r') continue; this.hit(track, inst, ladder[+what], c.at + b, pedal ? c.beats - b : step * 0.9, { vel: vel + (Number.isInteger((c.at + b) / 2) ? accent : 0), rel: 0.22, ...o }); }
    }
  }
  /** Held chords for strings, each voice walks to the closest tone of the next chord. parts: [[instrument, start note, gain], ...] from low to high. */
  hold(track, from, to, parts, { vel = 0.35, soft = 0.1, rel = 0.24, early = 0.05, top = 74, ...o } = {}) {
    let last = parts.map(p => midi(p[1]));
    for (const c of this.within(from, to)) {
      // All ways to spread the triad over the voices that go up in order and have every tone. The one with the least movement wins.
      let best = [Infinity, null];
      const reach = i => c.triad.flatMap(p => [near(p, last[i]) - 12, near(p, last[i]), near(p, last[i]) + 12]).filter(n => Math.abs(n - last[i]) <= 7 && n <= top && (i || n >= 48));
      const walk = (i, got, cost) => { if (cost >= best[0]) return; if (i === parts.length) { const have = new Set(got.map(n => n % 12)); if (have.size < Math.min(3, parts.length)) return; best = [cost, got]; return; } for (const n of reach(i)) if (!i || n > got[i - 1] + 2) walk(i + 1, [...got, n], cost + (n - last[i]) ** 2 + 0.15 * (n - midi(parts[i][1])) ** 2); };
      walk(0, [], 0);
      if (!best[1]) throw Error('no voicing for ' + c.name);
      best[1].forEach((n, i) => this.hit(track, parts[i][0], n, c.at, c.beats, { gain: parts[i][2] ?? 1, vel, soft, rel, early, ...o }));
      last = best[1];
    }
  }
  /** Short chords, the plain triad in one hand. rhythm: [[beat in the bar, beats], ...]. The inversion that lies closest to `floor` is taken. */
  comp(track, inst, from, to, rhythm, { floor = 55, vel = 0.32, skip = () => false, ...o } = {}) {
    for (let bar = from; bar < to; bar++) for (const [b, len] of rhythm) { const at = bar * 4 + b, c = this.on(at); if (at >= to * 4 || skip(at)) continue; const n = []; for (let k = floor; n.length < 3; k++) if (c.triad.includes(k % 12)) n.push(k); n.forEach(k => this.hit(track, inst, k, at, Math.min(len, c.at + c.beats - at), { vel, rel: 0.18, ...o })); }
  }
  /** The bass: the lowest note of the chord. rhythm: [[beat in the bar, beats], ...]. fifth: every second note may be the fifth. */
  bass(track, from, to, rhythm, { inst = 'bass', floor = 33, vel = 0.45, ...o } = {}) {
    for (const c of this.within(from, to)) for (const [b, len] of rhythm) { const at = Math.floor(c.at / 4) * 4 + b; if (at < c.at - 1e-6 || at >= c.at + c.beats - 1e-6) continue; const n = above(c.low, floor), beats = Math.min(len, c.at + c.beats - at); if (inst === 'sub') { track.voice(sub, n, at, beats, { gain: o.gain ?? 1, a: 0.02, r: 0.12, drive: 1.3 }); } else this.hit(track, inst, n, at, beats, { vel, rel: 0.2, ...o }); }
  }
  /** A chord rolled upwards, slowly. */
  roll(track, inst, beat, beats, notes, { apart = 0.045, vel = 0.4, ...o } = {}) { notes.trim().split(/\s+/).forEach((n, i) => this.hit(track, inst, n, beat, beats, { late: i * apart, vel: vel + i * 0.01, rel: 1.2, ...o })); }
  /** A soft pulse. what: 'x...x...' with one sign for each eighth or sixteenth. */
  drum(track, from, to, what, { step = 0.5, gain = 1, kind = 'kick', skip = () => false } = {}) {
    const list = what.replace(/\s/g, ''), sound = { kick: () => kick({ low: 46, punch: 70, len: 0.3, click: 0.02, drive: 1.1 }), shaker: () => shaker({ len: 0.09, tone: 5200, seed: 7 }), snap: () => snap({ tone: 1900 }) }[kind](), soft = { x: 1, o: 0.55, '-': 0.3 };
    for (let b = from * 4, i = 0; b < to * 4 - 1e-6; b += step, i++) { const g = soft[list[i % list.length]]; if (g && !skip(b)) track.put(sound, b, { gain: gain * g * (1 + 0.08 * sway(i)), align: kind === 'shaker' ? 0.03 : 0 }); if (g && kind === 'kick' && !skip(b)) this.desk.pumpAt(b); }
  }
  /**
   * The actions of the picture as quiet notes of the music: each click, key and landing gets a tone of the chord that sounds
   * right then, on its own beat. low, high: the range. Letters climb the chord. Bigger moments get two or three tones at once.
   */
  touches(track, inst, { floor = 74, gain = 1, vel = 0.4, skip = [], beats = 1.5, most = 3 } = {}) {
    const d = this.desk, big = { saved: 3, pasted: 2, tidy: 2, edited: 2, result: 2, light: 3, dark: 3, frozen: 2, finish: 2, capture: 2, switch: 2 }, quiet = new Set(['camera', 'find', 'filter', 'paste', 'menu', 'screenshot', 'transform', 'edit', 'views', 'look', 'key', 'customize', 'typed', 'grows', 'enjoy', 'icon', 'name', 'frost', 'window', 'flies', 'frame', ...skip]);
    let n = 0;
    for (const [name, all] of Object.entries(ALL)) {
      if (quiet.has(name)) continue;
      all.forEach((t, i) => {
        const beat = Math.round(d.beatOf(t) * 4) / 4, c = this.on(beat), ladder = []; for (let k = floor; ladder.length < 9; k++) if (c.triad.includes(k % 12)) ladder.push(k);
        const at = all.length > 1 ? i % 6 : [2, 1, 3, 0, 2, 4][n++ % 6], count = Math.min(most, big[name] ?? 1);
        for (let k = 0; k < count; k++) this.hit(track, inst, ladder[at + k], beat, Math.min(beats, c.at + c.beats - beat), { gain: gain * (all.length > 1 ? 0.6 : 1) * (k ? 0.7 : 1), vel, rel: 0.5, late: k * 0.03 });
        d.move(name + (i ? '+' + i : ''), d.at(beat));
      });
    }
  }
  finish(o) { this.desk.chart = this.chords.map(c => ({ name: c.name, tones: c.tones, low: c.low, t: this.desk.at(c.at), end: this.desk.at(c.at + c.beats) })); this.desk.finish(o); }
}
