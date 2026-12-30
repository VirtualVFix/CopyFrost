// SPDX-License-Identifier: GPL-3.0-or-later
// A mixing desk for music with a pulse. Tracks with filters, pump and sends, a tempo echo, a room, a bus compressor and a limiter.
// It writes two files that belong together: the music, and the sounds of the picture (track option stem: 'moves').
import { mkdirSync, writeFileSync, rmSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';
import { SR, svf, room as makeRoom, convolve, writeWav, measure, db, toDb, fadeIn, fadeOut } from './synth.mjs';
import { tone, midi } from './samples.mjs';
// The tempo is one straight line: beat x is x beats of seconds in. The film is cut to it, so nothing bends here.
// A click is seen one or two frames after its beat, so the music waits for one frame. Sound that comes first feels wrong.
export const WAIT = 1 / 30;
const pace = bpm => ({ bpm, at: b => b * 60 / bpm + WAIT, beatOf: t => t * bpm / 60 });
import { T, TOTAL, ALL, ACTS, CUES, FILM, BPM, has } from './film.mjs';
export { T, TOTAL, ALL, ACTS, CUES, FILM, BPM, has, SR };
const OUT = fileURLToPath(new URL(`../out/${FILM}/`, import.meta.url));

class Track {
  constructor(desk, name, o) { Object.assign(this, { desk, name, gain: 1, pan: 0, pump: 0, echo: 0, room: 0.1, stem: 'music', hp: 0, lp: 0, drive: 0, shine: 0, width: 1, level: null, gaps: true }, o); this.b = [new Float64Array(desk.len), new Float64Array(desk.len)]; }
  /** Puts a buffer at a beat. gain, pan, and late: seconds after the beat (0.01 is laid back). */
  put(buf, beat, { late = 0, ...o } = {}) { return this.putAt(buf, this.desk.at(beat) + late, o); }
  /** The same at a second. align: the place in the buffer (seconds) that belongs on t, so a riser ends on its change. */
  putAt(buf, t, { gain = 1, pan = 0, align = 0 } = {}) {
    const st = Array.isArray(buf), l = st ? buf[0] : buf, r = st ? buf[1] : buf, a = (pan + 1) * Math.PI / 4, gl = gain * (st ? Math.min(1, Math.cos(a) * Math.SQRT2) : Math.cos(a)), gr = gain * (st ? Math.min(1, Math.sin(a) * Math.SQRT2) : Math.sin(a)), i0 = Math.round((t - align) * SR);
    for (let i = Math.max(0, -i0); i < l.length && i0 + i < this.desk.len; i++) { this.b[0][i0 + i] += l[i] * gl; this.b[1][i0 + i] += r[i] * gr; }
    return this;
  }
  /** A recorded note (samples.mjs): grand, upright, harp, marimba, violins, violas, cellos, bass, clarinet, flute. beats: how long it is held. */
  play(inst, note, beat, beats, { gain = 1, pan = 0, late = 0, ...how } = {}) { const d = this.desk, t = d.at(beat) + late; this.putAt(tone(inst, note, d.at(beat + beats) - d.at(beat), how), t, { gain: gain * 4, pan }); d.note(note, beat, beats, this.name); return this; }
  /** A voice from voices.mjs: put(voice(note, seconds, options)). */
  voice(fn, note, beat, beats, { gain = 1, pan = 0, late = 0, ...how } = {}) { const d = this.desk; this.putAt(fn(note, d.at(beat + beats) - d.at(beat), how), d.at(beat) + late, { gain, pan }); d.note(note, beat, beats, this.name); return this; }
}

export class Studio {
  constructor(name, { bpm = BPM, seconds = TOTAL, rt = 1.8, echoBeats = 0.75, echoBack = 0.42, seed = 7 } = {}) {
    Object.assign(this, { name, seconds, rt, echoBeats, echoBack, seed }, pace(bpm));
    this.n = Math.round(seconds * SR); this.len = this.n + 4 * SR; this.tracks = []; this.kicks = []; this.cuts = []; this.notes = []; this.moves = [];
  }
  /** gain; pump 0 to 1 (ducks under every kick); echo and room 0 to 1 (sends); hp, lp in Hz or a function of seconds; drive 0 to 1; shine in dB above 2.4 kHz (brings a dull recording to life, 3 to 9); width 0 (mono) to 1 (as recorded; the grand is very wide, use about 0.5); level: a function of seconds that multiplies; stem 'music' or 'moves'. */
  track(name, o = {}) { const t = new Track(this, name, o); this.tracks.push(t); return t; }
  /** The beat of a small action, on the nearest step of the grid (0.25 is a sixteenth). name: from film.mjs. i: which letter. */
  act(name, step = 0.25, i = 0) { const b = this.beatOf(ALL[name][i]); return Math.round(b / step) * step; }
  /** The same for every letter of a word that is typed. No two letters fall on the same step. */
  letters(name, step = 0.25) { let last = -1e9; return ALL[name].map((t, i) => last = Math.max(last + step, this.act(name, step, i))); }
  note(note, beat, beats, who) { this.notes.push({ m: midi(note), beat, beats, who }); }
  /** Tells the pump where the kick is, with or without an audible kick. */
  pumpAt(...beats) { this.kicks.push(...beats.map(b => this.at(b))); }
  /** Takes the music away for a moment (all tracks but those with gaps: false). The room and the echo ring on. down in dB. */
  gap(from, to, down = 60) { this.cuts.push([this.at(from), this.at(to), db(-down)]); }
  /** Rides the music like a hand on the fader: [[beat, dB], ...], straight lines between, the same beat twice is a jump. */
  ride(points) { this.hand = points.map(([b, d]) => [this.at(b), d]); }
  /** Names a sound of the picture, for the report. */
  move(name, t) { this.moves.push({ name, t: +t.toFixed(3) }); }
  _pump() { const g = new Float64Array(this.len), hold = 0.04, back = Math.min(0.42, 0.85 * 60 / this.bpm); for (const k of this.kicks) for (let i = Math.max(0, Math.round((k - 0.008) * SR)), e = Math.min(this.len, Math.round((k + hold + back) * SR)); i < e; i++) { const t = i / SR - k, v = t < 0 ? 1 + t / 0.008 : t < hold ? 1 : (0.5 + 0.5 * Math.cos(Math.PI * (t - hold) / back)); if (v > g[i]) g[i] = v; } return g; }
  _cut() { const g = new Float64Array(this.len).fill(1), f = 0.012; for (const [a, b, d] of this.cuts) for (let i = Math.max(0, Math.round((a - f) * SR)); i < Math.min(this.len, (b + f) * SR); i++) { const t = i / SR, u = t < a ? (a - t) / f : t > b ? (t - b) / f : 0; g[i] = Math.min(g[i], d + (1 - d) * Math.min(1, u)); } return g; }
  /** target in LUFS. width: only the sum decides about the level, both files get the same gain, so they can be added on the page. */
  finish({ target = -16, glue = 2, fadeEnd = 1.2, air = 0 } = {}) {
    mkdirSync(OUT, { recursive: true });
    const pump = this._pump(), cut = this._cut(), ir = makeRoom(this.seed, { rt: this.rt, len: Math.min(5, this.rt * 1.4), pre: 0.018 }).map(c => svf(c, 'lp', 6500, 0.6)), zero = () => [new Float64Array(this.len), new Float64Array(this.len)], stems = {}, levels = {};
    for (const stem of ['music', 'moves']) {
      const dry = zero(), er = zero(), rr = zero(); let any = false;
      for (const t of this.tracks.filter(x => x.stem === stem)) {
        any = true;
        if (t.width !== 1) for (let i = 0; i < this.len; i++) { const mid = (t.b[0][i] + t.b[1][i]) / 2, side = (t.b[0][i] - t.b[1][i]) / 2 * t.width; t.b[0][i] = mid + side; t.b[1][i] = mid - side; }
        for (let c = 0; c < 2; c++) {
          let x = t.b[c]; if (t.hp) x = svf(x, 'hp', t.hp); if (t.lp) x = svf(x, 'lp', t.lp, 0.75);
          if (t.shine) { const h = svf(x, 'hp', 2400), k = db(t.shine) - 1; for (let i = 0; i < this.len; i++) x[i] += h[i] * k; }
          if (t.drive) { const k = 1 + 4 * t.drive; x = x.map(v => Math.tanh(k * v) / Math.tanh(k)); }
          const a = (t.pan + 1) * Math.PI / 4, side = Math.min(1, (c ? Math.sin(a) : Math.cos(a)) * Math.SQRT2);
          for (let i = 0; i < this.len; i++) { const v = x[i] * t.gain * side * (1 - t.pump * pump[i]) * (t.gaps ? cut[i] : 1) * (t.level && (i & 63) === 0 ? (t.now = t.level(i / SR)) : t.level ? t.now : 1); dry[c][i] += v; er[c][i] += v * t.echo; rr[c][i] += v * t.room; x[i] = v; }
          t.out ??= []; t.out[c] = x;
        }
        let e = 0; for (const v of t.out[0]) e += v * v; for (const v of t.out[1]) e += v * v; levels[t.name] = +toDb(Math.sqrt(e / 2 / this.n)).toFixed(1); delete t.b; delete t.out;
      }
      if (any) {
        // The echo goes from side to side and gets darker each time.
        const D = Math.round(this.echoBeats * 60 / this.bpm * SR), x = er.map(c => svf(svf(c, 'hp', 320), 'lp', 3600, 0.6)), eL = new Float64Array(this.len), eR = new Float64Array(this.len); let zl = 0, zr = 0;
        for (let i = D; i < this.len; i++) { zl += 0.42 * (eR[i - D] * this.echoBack + (x[0][i - D] + x[1][i - D]) * 0.5 - zl); zr += 0.42 * (eL[i - D] * (this.echoBack + 0.2) - zr); eL[i] = zl; eR[i] = zr; }
        for (const [c, e] of [eL, eR].entries()) for (let i = 0; i < this.len; i++) { dry[c][i] += e[i]; rr[c][i] += e[i] * 0.25; }
        for (let c = 0; c < 2; c++) { const w = convolve(rr[c], ir[c]); for (let i = 0; i < this.len; i++) dry[c][i] += w[i]; }
      }
      stems[stem] = dry.map(c => c.subarray(0, this.n));
    }
    const [m, s] = [stems.music, stems.moves], both = [...m, ...s];
    if (this.hand) { const h = this.hand; let k = 0, v = 1; for (let i = 0; i < this.n; i++) { if ((i & 31) === 0) { const t = i / SR; while (k < h.length - 1 && t >= h[k + 1][0]) k++; const [a, x] = h[k], [b, y] = h[k + 1] ?? [a + 1, x]; const want = db(t <= a ? x : x + (y - x) * Math.min(1, (t - a) / Math.max(1e-6, b - a))); v += (want - v) * 0.12; } m[0][i] *= v; m[1][i] *= v; } }
    for (const st of [m, s]) { // Below 110 Hz both sides are the same, and nothing below 28 Hz.
      const mid = st[0].map((v, i) => (v + st[1][i]) / 2), side = svf(st[0].map((v, i) => (v - st[1][i]) / 2), 'hp', 110), mm = svf(mid, 'hp', 28); for (let i = 0; i < this.n; i++) { st[0][i] = mm[i] + side[i]; st[1][i] = mm[i] - side[i]; } }
    if (air) for (const c of both) { const h = svf(c, 'hp', 6500); for (let i = 0; i < c.length; i++) c[i] += h[i] * (db(air) - 1); }
    // Level first, then glue, then the limiter. Each takes one gain curve from the sum and gives it to both files.
    const temp = `${OUT}${this.name}-mix.wav`, sum = () => [0, 1].map(c => m[c].map((v, i) => v + s[c][i])), scale = g => { for (const c of both) for (let i = 0; i < c.length; i++) c[i] *= g; };
    const loud = () => (writeWav(temp, ...sum().map(c => c.map(v => v * 0.25))), measure(temp)); let l = loud(); scale(db(target - (l.I + 12.04)));
    const g = new Float64Array(this.n); let env = 0, held = 0, most = 0; const at = 1 - Math.exp(-1 / (0.012 * SR)), re = 1 - Math.exp(-1 / (0.16 * SR)); { const [L, R] = sum(), th = target + 5; for (let i = 0; i < this.n; i++) { const p = (L[i] ** 2 + R[i] ** 2) / 2; env += (p > env ? at : re) * (p - env); const over = Math.max(0, 10 * Math.log10(env + 1e-12) - th); g[i] = db(-over * (1 - 1 / glue)); most = Math.max(most, over * (1 - 1 / glue)); } } for (const c of both) for (let i = 0; i < this.n; i++) c[i] *= g[i];
    let level, down = 0;
    for (let pass = 0; pass < 5; pass++) {
      level = loud(); level.I = +(level.I + 12.04).toFixed(1); level.TP = +(level.TP + 12.04).toFixed(1); if (pass && Math.abs(level.I - target) < 0.15 && level.TP <= -1.2) break; scale(db(target - level.I));
      const [L, R] = sum(), ceil = db(-1.9), W = Math.round(0.004 * SR), want = new Float64Array(this.n + W).fill(1); for (let i = 0; i < this.n; i++) { const p = Math.max(Math.abs(L[i]), Math.abs(R[i])); if (p > ceil) want[i] = ceil / p; }
      const low = new Float64Array(this.n), q = []; for (let i = this.n + W - 1; i >= 0; i--) { while (q.length && want[q.at(-1)] >= want[i]) q.pop(); q.push(i); if (q[0] > i + W) q.shift(); if (i < this.n) low[i] = want[q[0]]; }
      const rel = 1 - Math.exp(-1 / (0.09 * SR)); let e = 1, acc = 0; const h = new Float64Array(this.n); for (let i = 0; i < this.n; i++) { e = low[i] < e ? low[i] : e + (low[i] - e) * rel; h[i] = e; }
      for (let i = 0; i < this.n; i++) { acc += h[i]; if (i >= W) acc -= h[i - W]; const v = i >= W ? acc / W : h[i]; down = Math.min(down, toDb(v)); for (const c of both) c[i] *= v; }
    }
    for (const c of both) { fadeIn(c, 0.004); fadeOut(c, fadeEnd); } rmSync(temp, { force: true });
    const file = OUT + this.name; writeWav(file + '.wav', ...m); writeWav(file + '-touches.wav', ...s);
    for (const f of [file, file + '-touches']) spawnSync('ffmpeg', ['-v', 'error', '-y', '-i', f + '.wav', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', f + '.m4a']);
    writeFileSync(file + '.json', JSON.stringify({ name: this.name, bpm: this.bpm, level, tracks: levels, chart: this.chart, touches: this.moves, notes: this.notes.map(k => ({ midi: k.m, t: +this.at(k.beat).toFixed(3), dur: +(this.at(k.beat + k.beats) - this.at(k.beat)).toFixed(3), who: k.who })) }));
    console.log(this.name, level, 'glue', most.toFixed(1), 'limiter', down.toFixed(1), 'dB\n  tracks, dB:', Object.entries(levels).map(([k, v]) => `${k} ${v}`).join(', '));
  }
}
