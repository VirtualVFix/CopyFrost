// SPDX-License-Identifier: GPL-3.0-or-later
// A small offline synthesizer: buffers of samples, a mixer with a music and a sound bus, a reverb from
// seeded noise, a limiter and a WAV writer. Nothing is sampled or loaded, and every random value has a seed,
// so a score renders to the same file each time.
import { readFileSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';

export const SR = 48000;
export const TAU = 2 * Math.PI;
export const db = d => 10 ** (d / 20);
export const toDb = a => 20 * Math.log10(Math.max(a, 1e-12));
export const cents = (f, c) => f * 2 ** (c / 1200);
const SEMI = { C: -9, D: -7, E: -5, F: -4, G: -2, A: 0, B: 2 };
/** 'A4' is 440 Hz. Accepts 'F#5' and 'Bb3'. */
export const note = s => {
  const m = /^([A-G])([#b]?)(-?\d)$/.exec(s);
  return 440 * 2 ** ((SEMI[m[1]] + (m[2] === '#' ? 1 : m[2] === 'b' ? -1 : 0)) / 12 + (Number(m[3]) - 4));
};
export function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6D2B79F5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
/** The timeline object of a scene page, so the sound takes its times from the same numbers as the picture. */
export function timeline(htmlPath) {
  const m = /const T = (\{[\s\S]*?\});/.exec(readFileSync(htmlPath, 'utf8'));
  return Function(`return ${m[1]}`)();
}

export const noise = (n, r) => { const o = new Float64Array(n); for (let i = 0; i < n; i++) o[i] = r() * 2 - 1; return o; };
/** State variable filter. `fc` is a number or a function of seconds. */
export function svf(x, mode, fc, q = 0.707) {
  const y = new Float64Array(x.length), k = 1 / q, moving = typeof fc === 'function';
  let ic1 = 0, ic2 = 0, a1, a2, a3;
  const set = f => { const g = Math.tan(Math.PI * Math.min(Math.max(f, 10), SR * 0.45) / SR); a1 = 1 / (1 + g * (g + k)); a2 = g * a1; a3 = g * a2; };
  if (!moving) set(fc);
  for (let i = 0; i < x.length; i++) {
    if (moving && (i & 15) === 0) set(fc(i / SR));
    const v3 = x[i] - ic2, v1 = a1 * ic1 + a2 * v3, v2 = ic2 + a2 * ic1 + a3 * v3;
    ic1 = 2 * v1 - ic1; ic2 = 2 * v2 - ic2;
    y[i] = mode === 'lp' ? v2 : mode === 'bp' ? v1 : x[i] - k * v1 - v2;
  }
  return y;
}
export function fadeOut(o, seconds) {
  const m = Math.min(o.length, Math.round(seconds * SR));
  for (let i = 0; i < m; i++) o[o.length - 1 - i] *= 0.5 - 0.5 * Math.cos(Math.PI * i / m);
  return o;
}
export function fadeIn(o, seconds) {
  const m = Math.min(o.length, Math.round(seconds * SR));
  for (let i = 0; i < m; i++) o[i] *= 0.5 - 0.5 * Math.cos(Math.PI * i / m);
  return o;
}
/** Rise to 1 at `peak` (0..1 of the length), then fall, both as half cosines. */
export const hump = (u, peak = 0.5) => u <= 0 || u >= 1 ? 0 : u < peak ? 0.5 - 0.5 * Math.cos(Math.PI * u / peak) : 0.5 + 0.5 * Math.cos(Math.PI * (u - peak) / (1 - peak));
export const peakOf = o => { let p = 0; for (let i = 0; i < o.length; i++) { const a = Math.abs(o[i]); if (a > p) p = a; } return p; };

/* ---- FFT and convolution ---- */
function fft(re, im, inverse) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) {
    let bit = n >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
    if (i < j) { let t = re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t; }
  }
  for (let len = 2; len <= n; len <<= 1) {
    const ang = (inverse ? -TAU : TAU) / len, wr = Math.cos(ang), wi = Math.sin(ang), half = len >> 1;
    for (let i = 0; i < n; i += len) {
      let cr = 1, ci = 0;
      for (let k = 0; k < half; k++) {
        const a = i + k, b = a + half, xr = re[b] * cr - im[b] * ci, xi = re[b] * ci + im[b] * cr;
        re[b] = re[a] - xr; im[b] = im[a] - xi; re[a] += xr; im[a] += xi;
        const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t;
      }
    }
  }
  if (inverse) for (let i = 0; i < n; i++) { re[i] /= n; im[i] /= n; }
}
export function convolve(x, h) {
  const len = x.length + h.length; let n = 1; while (n < len) n <<= 1;
  const xr = new Float64Array(n), xi = new Float64Array(n), hr = new Float64Array(n), hi = new Float64Array(n);
  xr.set(x); hr.set(h); fft(xr, xi, false); fft(hr, hi, false);
  for (let i = 0; i < n; i++) { const a = xr[i] * hr[i] - xi[i] * hi[i]; xi[i] = xr[i] * hi[i] + xi[i] * hr[i]; xr[i] = a; }
  fft(xr, xi, true);
  return xr.subarray(0, len);
}
/** Impulse response of a room: early taps, then noise that dies away, the highs sooner than the rest. */
export function room(seed, { rt = 1.9, len = 2.6, pre = 0.016 } = {}) {
  return [0, 1].map(ch => {
    const r = rng(seed + ch * 7919), n = Math.round(len * SR), p = Math.round(pre * SR);
    const low = svf(noise(n, r), 'lp', 5200), high = svf(noise(n, r), 'hp', 5200), o = new Float64Array(n + p);
    for (let i = 0; i < n; i++) {
      const t = i / SR, build = 1 - Math.exp(-t / 0.012);
      o[i + p] = build * (low[i] * Math.exp(-6.9 * t / rt) + 0.55 * high[i] * Math.exp(-6.9 * t / (rt * 0.42)));
    }
    for (let k = 0; k < 7; k++) o[Math.round((0.006 + 0.052 * r()) * SR)] += (r() < 0.5 ? -1 : 1) * 9 * (1 - k / 9);
    const y = fadeOut(svf(o, 'hp', 190), 0.3);
    let e = 0; for (let i = 0; i < y.length; i++) e += y[i] * y[i];
    const g = 1 / Math.sqrt(e); for (let i = 0; i < y.length; i++) y[i] *= g;
    return y;
  });
}

/* ---- mixer ---- */
export class Mix {
  /** `loop` folds every tail that runs past the end back onto the start, so the file runs round without a seam. */
  constructor(seconds, { loop = false, tail = 8 } = {}) {
    this.n = Math.round(seconds * SR); this.loop = loop; this.len = this.n + Math.round(tail * SR);
    this.bus = {}; this.ducks = []; this.events = [];
  }
  _bus(name) {
    return this.bus[name] || (this.bus[name] = { L: new Float64Array(this.len), R: new Float64Array(this.len), sL: new Float64Array(this.len), sR: new Float64Array(this.len) });
  }
  /**
   * Puts a buffer (mono, or [left, right]) at second `t`. `send` is the share that goes to the room.
   * `name` logs the sound for the timing check, with `hit: false` for a sound that swells in.
   * `duck` lowers the music under it by that many dB.
   */
  add(buf, t, { gain = 1, pan = 0, send = 0, bus = 'music', name, hit = true, duck = 0, hold } = {}) {
    if (this.loop) t = ((t % (this.n / SR)) + this.n / SR) % (this.n / SR);
    const b = this._bus(bus), i0 = Math.round(t * SR), stereo = Array.isArray(buf), l = stereo ? buf[0] : buf, r = stereo ? buf[1] : buf;
    const a = (pan + 1) * Math.PI / 4, gl = gain * (stereo ? 1 : Math.cos(a)), gr = gain * (stereo ? 1 : Math.sin(a));
    const m = Math.min(l.length, this.len - i0);
    if (this.loop && l.length > this.len - i0) throw new Error(`"${name}" is longer than the tail`);
    for (let i = 0; i < m; i++) {
      const x = l[i] * gl, y = r[i] * gr, j = i0 + i;
      b.L[j] += x; b.R[j] += y; b.sL[j] += x * send; b.sR[j] += y * send;
    }
    if (name) {
      const p = Math.max(peakOf(l), peakOf(r)); let on = 0;
      while (on < l.length && Math.abs(l[on]) < 0.2 * p && Math.abs(r[on]) < 0.2 * p) on++;
      const tm = new Float64Array(Math.min(l.length, Math.round((hit ? 0.1 : 0.6) * SR)));
      for (let i = 0; i < tm.length; i++) tm[i] = l[i] * gl + r[i] * gr;
      this.events.push({ name, t, hit, onset: (i0 + on) / SR, peak: p * gain, i0, tm });
    }
    if (duck) this.ducks.push({ t, hold: hold ?? Math.min(l.length / SR, 0.35), depth: duck });
  }
  _duck() {
    const g = new Float64Array(this.n), A = 0.025, R = 0.32;
    for (const d of this.ducks) {
      const from = Math.floor((d.t - A) * SR), to = Math.ceil((d.t + d.hold + R) * SR);
      for (let i = from; i < to; i++) {
        const t = i / SR - d.t, k = t < 0 ? 1 + t / A : t < d.hold ? 1 : 1 - (t - d.hold) / R;
        const v = d.depth * (0.5 - 0.5 * Math.cos(Math.PI * Math.min(Math.max(k, 0), 1)));
        let j = i; if (this.loop) j = ((i % this.n) + this.n) % this.n; else if (i < 0 || i >= this.n) continue;
        if (v > g[j]) g[j] = v;
      }
    }
    return g.map(v => db(-v));
  }
  /** Peak, overall RMS and loudest 0.4 s of each bus in dBFS, before the room and the master. For balancing by numbers. */
  stems() {
    const w = Math.round(0.4 * SR), o = {};
    for (const [name, b] of Object.entries(this.bus)) {
      let peak = 0, sum = 0, acc = 0, most = 0;
      for (let i = 0; i < this.len; i++) {
        const v = (b.L[i] * b.L[i] + b.R[i] * b.R[i]) / 2; sum += v; acc += v;
        if (i >= w) { const j = i - w; acc -= (b.L[j] * b.L[j] + b.R[j] * b.R[j]) / 2; }
        if (acc > most) most = acc;
        peak = Math.max(peak, Math.abs(b.L[i]), Math.abs(b.R[i]));
      }
      o[name] = { peak: +toDb(peak).toFixed(1), rms: +toDb(Math.sqrt(sum / this.n)).toFixed(1), loudest: +toDb(Math.sqrt(most / w)).toFixed(1) };
    }
    return o;
  }
  /** Returns [left, right] of the whole mix. Every bus but `sfx` is ducked under the sounds. */
  render({ ir, wet = 0.5 } = {}) {
    const duck = this._duck(), sumL = new Float64Array(this.len), sumR = new Float64Array(this.len), sL = new Float64Array(this.len), sR = new Float64Array(this.len);
    for (const [name, b] of Object.entries(this.bus)) {
      for (let i = 0; i < this.len; i++) {
        const g = name === 'sfx' ? 1 : duck[i % this.n];
        sumL[i] += b.L[i] * g; sumR[i] += b.R[i] * g; sL[i] += b.sL[i] * g; sR[i] += b.sR[i] * g;
      }
    }
    const wL = convolve(sL, ir[0]), wR = convolve(sR, ir[1]);
    const total = Math.max(wL.length, this.len), L = new Float64Array(this.n), R = new Float64Array(this.n);
    for (let i = 0; i < total; i++) {
      const j = this.loop ? i % this.n : i; if (j >= this.n) break;
      L[j] += (i < this.len ? sumL[i] : 0) + wet * wL[i]; R[j] += (i < this.len ? sumR[i] : 0) + wet * wR[i];
    }
    return [L, R];
  }
}

/* ---- level ---- */
/** Lookahead limiter on both channels together. Sample peaks stay under `ceil`. */
export function limit(L, R, ceil, loop) {
  const n = L.length, W = Math.round(0.004 * SR), rel = 1 - Math.exp(-1 / (0.14 * SR)), laps = loop ? 2 : 1;
  const want = new Float64Array(n);
  for (let i = 0; i < n; i++) { const p = Math.max(Math.abs(L[i]), Math.abs(R[i])); want[i] = p > ceil ? ceil / p : 1; }
  const at = i => want[loop ? ((i % n) + n) % n : Math.min(Math.max(i, 0), n - 1)];
  const held = new Float64Array(n * laps);
  let env = 1;
  for (let i = 0; i < n * laps; i++) {
    let m = 1; for (let k = 0; k <= W; k++) { const v = at(i + k); if (v < m) m = v; }
    env = m < env ? m : env + (1 - env) * rel; if (env > m) env = m;
    held[i] = env;
  }
  let acc = 0; const g = new Float64Array(n * laps);
  for (let i = 0; i < n * laps; i++) { acc += held[i]; if (i >= W) acc -= held[i - W]; g[i] = i >= W - 1 ? acc / W : held[i]; }
  let most = 1;
  for (let i = 0; i < n; i++) { const v = g[i + n * (laps - 1)]; L[i] *= v; R[i] *= v; if (v < most) most = v; }
  return toDb(most);
}
export function writeWav(path, L, R) {
  const n = L.length, b = Buffer.alloc(44 + n * 6);
  b.write('RIFF', 0); b.writeUInt32LE(36 + n * 6, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(2, 22);
  b.writeUInt32LE(SR, 24); b.writeUInt32LE(SR * 6, 28); b.writeUInt16LE(6, 32); b.writeUInt16LE(24, 34); b.write('data', 36); b.writeUInt32LE(n * 6, 40);
  for (let i = 0, o = 44; i < n; i++) for (const c of [L, R]) { b.writeIntLE(Math.max(-8388607, Math.min(8388607, Math.round(c[i] * 8388607))), o, 3); o += 3; }
  writeFileSync(path, b);
}
/** Integrated loudness, loudness range and true peak of a file, as ffmpeg's ebur128 measures them. */
export function measure(path, pre = '') {
  const r = spawnSync('ffmpeg', ['-hide_banner', '-nostats', '-i', path, '-map', '0:a:0', '-af', `${pre}ebur128=peak=true`, '-f', 'null', '-'], { encoding: 'utf8' });
  const s = r.stderr.slice(r.stderr.lastIndexOf('Summary:')), num = re => Number((re.exec(s) || [])[1]);
  return { I: num(/I:\s+(-?[\d.]+) LUFS/), LRA: num(/LRA:\s+(-?[\d.]+) LU/), TP: num(/Peak:\s+(-?[\d.]+) dBFS/) };
}
/** Brings the mix to the target loudness with the true peak under `tp`, and writes it. */
export function master(L, R, path, { target = -16, tp = -2, loop = false } = {}) {
  let reduced = 0;
  for (let pass = 0; pass < 5; pass++) {
    writeWav(path, L, R);
    const m = measure(path), g = db(target - m.I);
    if (Math.abs(target - m.I) < 0.05 && m.TP <= tp) return { ...m, limited: reduced };
    for (let i = 0; i < L.length; i++) { L[i] *= g; R[i] *= g; }
    reduced = Math.min(reduced, limit(L, R, db(tp - 0.8), loop));
  }
  writeWav(path, L, R);
  return { ...measure(path), limited: reduced };
}

export function decode(file) {
  const b = spawnSync('ffmpeg', ['-v', 'error', '-i', file, '-map', '0:a:0', '-f', 'f32le', '-ac', '2', '-ar', String(SR), '-'], { maxBuffer: 1 << 30 }).stdout;
  const f = new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)), n = f.length >> 1, x = new Float64Array(n);
  for (let i = 0; i < n; i++) x[i] = f[2 * i] + f[2 * i + 1];
  return x;
}
/**
 * Where each named sound of a mix sits in a finished file. The file is compared with the sound's own first
 * samples at every shift up to 40 ms either way, and the best match is its place. This finds a sound under
 * other sounds too, which looking for the steepest rise in the mix does not. `start` is the scene second the file begins at.
 */
export function locate(mix, file, { start = 0, fps }) {
  const x = decode(file), R = Math.round(0.04 * SR), n = mix.loop ? mix.n : x.length, out = [];
  for (const e of mix.events) {
    const at = e.i0 - Math.round(start * SR); let best = -Infinity, lag = 0;
    for (let k = -R; k <= R; k++) {
      let s = 0;
      for (let i = 0; i < e.tm.length; i += 2) { let j = at + i + k; if (mix.loop) j = ((j % n) + n) % n; else if (j < 0 || j >= n) continue; s += e.tm[i] * x[j]; }
      if (s > best) { best = s; lag = k; }
    }
    out.push({ name: e.name, hit: e.hit, ms: lag / SR * 1000 });
  }
  // A swell has no edge to be late with, so only hits are judged against the frame. Swells are listed apart.
  const frame = 1000 / fps, hits = out.filter(o => o.hit), off = hits.filter(o => Math.abs(o.ms) > frame), worst = hits.reduce((a, o) => Math.abs(o.ms) > Math.abs(a.ms) ? o : a, hits[0]);
  return { sounds: out.length, hits: hits.length, worst: `${worst.ms.toFixed(1)} ms (${worst.name})`, frameMs: +frame.toFixed(1), moreThanAFrameOff: off.map(o => `${o.name} ${o.ms.toFixed(1)} ms`),
    swells: out.filter(o => !o.hit).map(o => `${o.name} ${o.ms.toFixed(1)} ms`) };
}
