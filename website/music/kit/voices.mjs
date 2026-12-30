// SPDX-License-Identifier: GPL-3.0-or-later
// Electronic voices. Every one returns [left, right] or a mono buffer, peak about 1 before gain. Notes are 'C4' or 60, dur in seconds.
import { SR, TAU, noise, rng, svf, fadeIn, fadeOut, peakOf, hump } from './synth.mjs';
import { midi } from './samples.mjs';
export const hz = m => 440 * 2 ** ((midi(m) - 69) / 12);
const blep = (t, d) => t < d ? (t /= d, t + t - t * t - 1) : t > 1 - d ? (t = (t - 1) / d, t * t + t + t + 1) : 0;
export const norm = (x, p = 1) => { const all = Array.isArray(x) ? x : [x], g = p / Math.max(1e-9, ...all.map(peakOf)); for (const c of all) for (let i = 0; i < c.length; i++) c[i] *= g; return x; };
/** Attack, decay to s, release after dur. Seconds. Curved like an analogue envelope. */
export function shape(n, dur, { a = 0.005, d = 0.2, s = 0.6, r = 0.2 } = {}) {
  const e = new Float64Array(n); let v = 0;
  for (let i = 0; i < n; i++) { const t = i / SR; v = t < a ? 0.5 - 0.5 * Math.cos(Math.PI * t / a) : t < dur ? s + (1 - s) * Math.exp(-(t - a) / (d / 3)) : (e.off ??= v, e.off * Math.exp(-(t - dur) / (r / 4.6))); e[i] = v; }
  const f = Math.min(n, 480); for (let i = 0; i < f; i++) e[n - 1 - i] *= i / f; return e;
}
const times = (x, e) => (Array.isArray(x) ? x : [x]).map(c => { for (let i = 0; i < c.length; i++) c[i] *= e[i]; return c; });
/** Stack of saws, each a little out of tune, spread from left to right. mix 0 is saw, 1 is square. */
export function saws(note, sec, { voices = 5, detune = 12, width = 0.8, seed = 1, mix = 0 } = {}) {
  const n = Math.round(sec * SR), L = new Float64Array(n), R = new Float64Array(n), r = rng(seed * 131 + midi(note)), f = hz(note);
  for (let v = 0; v < voices; v++) {
    const u = voices > 1 ? v / (voices - 1) * 2 - 1 : 0, d = f * 2 ** (u * detune / 1200) / SR, pan = (u * width * (v % 2 ? -1 : 1) + 1) * Math.PI / 4, gl = Math.cos(pan) / Math.sqrt(voices), gr = Math.sin(pan) / Math.sqrt(voices); let p = r();
    for (let i = 0; i < n; i++) { let y = 2 * p - 1 - blep(p, d); if (mix) { const q = (p + 0.5) % 1; y = (1 - mix) * y + mix * (y - (2 * q - 1 - blep(q, d))); } L[i] += y * gl; R[i] += y * gr; p += d; if (p >= 1) p -= 1; }
  }
  return [L, R];
}
/** Wide, slow chord note. cut in Hz, or a function of seconds for a filter that opens. */
export const pad = (note, dur, { a = 0.6, r = 1.2, cut = 1400, voices = 6, detune = 14, seed = 1, q = 0.6 } = {}) => times(saws(note, dur + r, { voices, detune, width: 1, seed }).map(c => svf(svf(c, 'lp', cut, q), 'lp', cut, 0.6)), shape(Math.round((dur + r) * SR), dur, { a, d: 1, s: 0.9, r }));
/** Short synth note. The filter opens to `cut` and falls to `rest` in `d` seconds. mix 1 gives a hollow square. */
export function pluck(note, dur, { cut = 3200, rest = 350, d = 0.22, r = 0.18, a = 0.003, mix = 0.3, voices = 3, detune = 8, seed = 1, q = 0.9 } = {}) {
  const x = saws(note, dur + r, { voices, detune, width: 0.6, seed, mix }), fc = t => rest + (cut - rest) * Math.exp(-t / (d / 2.5));
  return times(x.map(c => svf(svf(c, 'lp', fc, q), 'lp', t => fc(t) * 1.6, 0.6)), shape(x[0].length, dur, { a, d: d * 1.8, s: 0.25, r }));
}
/** Cold, round glass: a sine with a short bright start. index 0.4 is nearly pure, 2 is icy. */
export function glass(note, dur, { index = 1.1, ratio = 3, a = 0.004, r = 0.9, d = 1.1, wide = 4 } = {}) {
  const n = Math.round((dur + r) * SR), f = hz(note), e = shape(n, dur, { a, d, s: 0.12, r });
  return [-1, 1].map(s => { const o = new Float64Array(n), g = f * 2 ** (s * wide / 1200); for (let i = 0; i < n; i++) { const t = i / SR; o[i] = (0.85 * Math.sin(TAU * g * t + index * Math.exp(-t / 0.07) * Math.sin(TAU * g * ratio * t)) + 0.15 * Math.sin(TAU * 2 * g * t) * Math.exp(-t / 0.3)) * e[i]; } return o; });
}
/** Electric piano, warm, with a slow sway from left to right. */
export function epiano(note, dur, { vel = 0.5, r = 0.4, sway = 0.18, rate = 4.2 } = {}) {
  const n = Math.round((dur + r) * SR), f = hz(note), e = shape(n, dur, { a: 0.004, d: 2.6, s: 0.15, r }), m = new Float64Array(n);
  for (let i = 0; i < n; i++) { const t = i / SR; m[i] = (Math.sin(TAU * f * t + (0.5 + 1.3 * vel) * Math.exp(-t / 0.5) * Math.sin(TAU * f * t)) + 0.12 * vel * Math.sin(TAU * f * 7 * t) * Math.exp(-t / 0.05)) * e[i]; }
  return [-1, 1].map(s => m.map((v, i) => v * (1 + s * sway * Math.sin(TAU * rate * i / SR))));
}
/** Deep sine bass, a little saturated so small speakers hear it. */
export function sub(note, dur, { a = 0.008, r = 0.09, drive = 1.6, s = 0.8 } = {}) {
  const n = Math.round((dur + r) * SR), f = hz(note), e = shape(n, dur, { a, d: 0.5, s, r }), o = new Float64Array(n);
  for (let i = 0; i < n; i++) o[i] = Math.tanh(drive * Math.sin(TAU * f * i / SR) * e[i]) / Math.tanh(drive);
  return o;
}
/** Synth bass: saw and its lower octave through a filter that closes. */
export function bass(note, dur, { cut = 900, rest = 160, d = 0.25, r = 0.08, a = 0.004, q = 1.1, under = 0.7, drive = 1.4 } = {}) {
  const sec = dur + r, x = saws(note, sec, { voices: 2, detune: 5, width: 0, mix: 0.25 })[0], fc = t => rest + (cut - rest) * Math.exp(-t / (d / 2)), e = shape(x.length, dur, { a, d: 0.5, s: 0.7, r }), y = svf(svf(x, 'lp', fc, q), 'lp', t => fc(t) * 2, 0.6), f = hz(note);
  return norm(y.map((v, i) => Math.tanh(drive * (v * 1.6 + under * Math.sin(TAU * f * i / SR)) * e[i])));
}

/* drums, mono */
/** low: where it settles in Hz. punch: how far the pitch falls. click: the beater, 0 is a soft heartbeat. */
export function kick({ low = 48, punch = 110, len = 0.38, click = 0.12, drive = 1.6, seed = 3 } = {}) {
  const n = Math.round(len * 1.6 * SR), o = new Float64Array(n), c = svf(noise(n, rng(seed)), 'lp', 3000); let p = 0;
  for (let i = 0; i < n; i++) { const t = i / SR; p += TAU * (low + punch * Math.exp(-t / 0.028)) / SR; o[i] = Math.tanh(drive * (Math.sin(p) * Math.exp(-t / (len * 0.42)) + click * c[i] * Math.exp(-t / 0.006))); }
  return norm(fadeOut(fadeIn(o, 0.0015), 0.05));
}
const burst = (len, dec, mode, f, q, seed) => { const n = Math.round(len * SR), x = svf(noise(n, rng(seed)), mode, f, q); for (let i = 0; i < n; i++) x[i] *= Math.exp(-i / SR / dec); return x; };
export const hat = ({ open = false, tone = 8000, seed = 5 } = {}) => norm(fadeOut(svf(burst(open ? 0.32 : 0.09, open ? 0.09 : 0.018, 'hp', tone, 0.7, seed), 'lp', 12500), 0.02));
export const shaker = ({ len = 0.11, tone = 6200, seed = 7 } = {}) => { const n = Math.round(len * SR), x = svf(noise(n, rng(seed)), 'bp', tone, 1.1); for (let i = 0; i < n; i++) x[i] *= hump(i / n, 0.35); return norm(x); };
export function clap({ tone = 1500, len = 0.24, seed = 11, soft = 1 } = {}) { const n = Math.round(len * SR), x = svf(svf(noise(n, rng(seed)), 'bp', tone, 0.9), 'lp', 7000); for (let i = 0; i < n; i++) { const t = i / SR; let e = 0; for (const s of [0, 0.011, 0.021]) if (t >= s) e = Math.max(e, 0.6 * Math.exp(-(t - s) / 0.006)); if (t >= 0.029) e = Math.max(e, Math.exp(-(t - 0.029) / (0.055 * soft))); x[i] *= e; } return norm(fadeIn(x, 0.001)); }
export const snap = ({ tone = 2300, seed = 13 } = {}) => norm(fadeIn(burst(0.16, 0.022, 'bp', tone, 2.4, seed), 0.001));
export function rim({ f = 1650, seed = 17 } = {}) { const n = Math.round(0.07 * SR), x = burst(0.07, 0.004, 'bp', 3000, 1, seed); for (let i = 0; i < n; i++) { const t = i / SR; x[i] = 0.35 * x[i] + Math.sin(TAU * f * t) * Math.exp(-t / 0.009) + 0.5 * Math.sin(TAU * f * 0.53 * t) * Math.exp(-t / 0.014); } return norm(fadeOut(fadeIn(x, 0.0008), 0.01)); }
export function tom(note, { len = 0.5, seed = 19 } = {}) { const n = Math.round(len * SR), f = hz(note), o = new Float64Array(n); let p = 0; for (let i = 0; i < n; i++) { const t = i / SR; p += TAU * f * (1 + 0.5 * Math.exp(-t / 0.03)) / SR; o[i] = Math.sin(p) * Math.exp(-t / (len * 0.3)); } return norm(fadeOut(fadeIn(o, 0.002), 0.05)); }

/* moves: sounds for the camera and the picture, stereo */
const across = (x, from, to) => { const L = new Float64Array(x.length), R = new Float64Array(x.length); for (let i = 0; i < x.length; i++) { const a = (from + (to - from) * i / x.length + 1) * Math.PI / 4; L[i] = x[i] * Math.cos(a); R[i] = x[i] * Math.sin(a); } return [L, R]; };
/** Air that passes by. `peak` (0 to 1) is where it is loudest: put it at the strongest frame. It can run from left to right. */
export function whoosh(sec, { low = 300, high = 2600, peak = 0.5, from = -0.6, to = 0.6, seed = 23, q = 0.9 } = {}) { const n = Math.round(sec * SR), x = svf(svf(noise(n, rng(seed)), 'bp', t => low + (high - low) * hump(t / sec, peak), q), 'lp', 7000); for (let i = 0; i < n; i++) x[i] *= hump(i / n, peak) ** 1.6; return norm(across(x, from, to)); }
/** Rises for `sec` and stops dead: put it so that it ends on the change. With `note` a tone rises along. */
export function riser(sec, { low = 350, high = 6000, note, seed = 29 } = {}) { const n = Math.round(sec * SR), k = [seed, seed + 1].map(s => { const x = svf(noise(n, rng(s)), 'bp', t => low * (high / low) ** (t / sec), 1.4); for (let i = 0; i < n; i++) x[i] *= (i / n) ** 2.2; return x; }); if (note) { const s = saws(note, sec, { voices: 5, detune: 18, width: 1 }).map(c => svf(c, 'lp', t => 200 + 3800 * (t / sec) ** 2, 0.8)); for (let c = 0; c < 2; c++) for (let i = 0; i < n; i++) k[c][i] = 0.6 * k[c][i] + 0.5 * s[c][i] * (i / n) ** 1.6; } return norm(k.map(c => fadeOut(c, 0.012))); }
/** Soft, wide thump with air: the window lands. hard 0 is a pillow, 1 is a film trailer. */
export function impact({ low = 42, len = 1.8, hard = 0.3, seed = 31 } = {}) { const n = Math.round(len * SR), air = [seed, seed + 1].map(s => svf(noise(n, rng(s)), 'lp', t => 300 + (1200 + 4000 * hard) * Math.exp(-t / 0.12), 0.6)); let p = 0; const b = new Float64Array(n); for (let i = 0; i < n; i++) { const t = i / SR; p += TAU * low * (1 + 0.9 * Math.exp(-t / 0.05)) / SR; b[i] = Math.sin(p) * Math.exp(-t / (len * 0.25)); } return norm(air.map(c => fadeOut(fadeIn(c.map((v, i) => 0.9 * b[i] + (0.15 + 0.5 * hard) * v * Math.exp(-i / SR / 0.22)), 0.003), 0.3))); }
/** Any buffer backwards, with a soft start. Its loudest place, the end, belongs on the change. */
export const reverse = x => (Array.isArray(x) ? x : [x]).map(c => fadeOut(fadeIn(Float64Array.from(c).reverse(), Math.min(0.4, c.length / SR / 3)), 0.006));
