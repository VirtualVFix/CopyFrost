// SPDX-License-Identifier: GPL-3.0-or-later
// Recorded instruments, fetched by samples.py. Each file is decoded once, cut to its attack and tuned, then kept in
// samples/.ready. SAMPLES=<folder> uses the instruments of another worktree.
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { SR, svf } from './synth.mjs';

const folder = (process.env.SAMPLES || fileURLToPath(new URL('../samples', import.meta.url))) + '/', cache = folder + '.ready/';
const CLASS = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
/** 'C4' is 60. A number stays as it is. */
export const midi = n => {
  if (typeof n === 'number') return n;
  const m = /^([A-G])([#b]?)(-?\d)$/.exec(n);
  if (!m) throw Error('Not a note: ' + n);
  return CLASS[m[1]] + (m[2] === '#' ? 1 : m[2] === 'b' ? -1 : 0) + 12 * (Number(m[3]) + 1);
};
const hz = m => 440 * 2 ** ((m - 69) / 12);

function decode(path) {
  const b = spawnSync('ffmpeg', ['-v', 'error', '-i', path, '-f', 'f32le', '-ac', '2', '-ar', String(SR), '-'], { maxBuffer: 1 << 30 }).stdout;
  return new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length));
}
// The names in VSCO are an octave low, but for its harp and its upright piano.
const OCTAVE = { grand: 0, upright: 0, harp: 0 };
// How far a recording is off its note, in cents. Four periods are compared, so 2 cents can be told apart.
function cents(x, from, m) {
  const n = 9600, a = from + Math.round(0.25 * SR);
  let best = [Infinity, 0];
  if (x.length / 2 < a + n + 8 * SR / hz(m)) return 0;
  for (let c = -40; c <= 40; c += 2) {
    const lag = 4 * SR / hz(m + c / 100), i0 = Math.floor(lag), f = lag - i0;
    let d = 0;
    for (let i = 0; i < n; i += 2) {
      const j = 2 * (a + i), k = 2 * (a + i + i0), u = x[j] + x[j + 1];
      d += (u - (1 - f) * (x[k] + x[k + 1]) - f * (x[k + 2] + x[k + 3])) ** 2;
    }
    if (d < best[0]) best = [d, c];
  }
  return Math.abs(best[1]) === 40 ? 0 : best[1];
}
const loaded = {};
export function instrument(name) {
  if (loaded[name]) return loaded[name];
  if (!existsSync(folder + name)) throw Error('No recordings of ' + name + ' in ' + folder + '. Fetch them with: python3 -I samples.py');
  mkdirSync(cache + name, { recursive: true });
  const index = cache + name + '/index.json', known = existsSync(index) ? JSON.parse(readFileSync(index)) : {};
  const list = [];
  for (const file of readdirSync(folder + name).filter(f => /\.(wav|flac)$/i.test(f)).sort()) {
    const raw = cache + name + '/' + file + '.f32';
    if (!known[file] || !existsSync(raw)) {
      const x = decode(folder + name + '/' + file), frames = x.length / 2;
      let peak = 0; for (const v of x) peak = Math.max(peak, Math.abs(v));
      let on = 0; while (on < frames && Math.abs(x[2 * on]) < 0.06 * peak && Math.abs(x[2 * on + 1]) < 0.06 * peak) on++;
      const from = Math.max(0, on - Math.round(0.004 * SR)), m = /_?([A-G])(#?)(-?\d)/.exec(file.replace(/^(KSHarp|UR1|Marimba_hit_Outrigger|VlnEns_susVib|ViolaEns_susvib|susvib|BKCtbss_Pizz|DCClar_susLong|LDFlute_susNV)/, ''));
      const m0 = midi(m[1] + m[2] + m[3]) + (OCTAVE[name] ?? 12), t = { midi: m0, cents: name === 'grand' ? 0 : cents(x, from, m0) };
      let e = 0, k = Math.min(frames - from, Math.round(1.2 * SR));
      for (let i = 0; i < k; i++) e += (x[2 * (from + i)] ** 2 + x[2 * (from + i) + 1] ** 2) / 2;
      known[file] = { ...t, rms: Math.sqrt(e / k), layer: Number((/v(\d+)\.flac$/.exec(file) || [])[1] || (/_mf_/.test(file) ? 2 : 1)), frames: frames - from };
      writeFileSync(raw, Buffer.from(x.buffer, from * 8));
      writeFileSync(index, JSON.stringify(known, null, 1));
    }
    // Four recordings are off by more than the ear forgives. Measured by hand, in cents.
    const one = { ...known[file] };
    one.cents += ({ violins: { 57: 29 }, bass: { 31: 21, 42: 12, 44: -27 } })[name]?.[one.midi] ?? 0;
    list.push({ file, raw, ...one });
  }
  return loaded[name] = list;
}
const pcm = {};
const data = s => pcm[s.raw] ??= (b => new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)))(readFileSync(s.raw));

/**
 * One note as [left, right].
 * dur: seconds until the finger or the bow leaves. rel: seconds of the release after it.
 * vel: 0 to 1, how hard it is played (grand: 4 layers, the soft ones are recorded soft, not turned down).
 * soft: seconds of fade in, takes the hammer or the pluck away. tone: low pass in Hz, takes the shine away.
 */
export function tone(name, note, dur, { vel = 0.4, rel = 0.6, soft = 0, tone: cut = 0, layer } = {}) {
  const m = midi(note), all = instrument(name), layers = [...new Set(all.map(s => s.layer))].sort((a, b) => a - b);
  const want = layer ?? layers[Math.min(layers.length - 1, Math.floor(vel * layers.length))];
  const s = all.filter(x => x.layer === want).reduce((a, b) => Math.abs(b.midi + b.cents / 100 - m) < Math.abs(a.midi + a.cents / 100 - m) ? b : a);
  if (Math.abs(s.midi - m) > 9) throw Error(`${name} has no recording near ${note}`);
  const x = data(s), step = 2 ** ((m - s.midi - s.cents / 100) / 12), n = Math.round((dur + rel) * SR), last = s.frames - 4;
  // Even level from note to note. What the ear should hear as louder comes from vel.
  const g = 0.09 / s.rms * (0.35 + 0.65 * vel);
  const held = ['violins', 'violas', 'cellos', 'clarinet', 'flute'].includes(name), A = Math.round(last * 0.3), B = Math.round(last * 0.72), X = Math.round(0.35 * SR);
  const out = [new Float64Array(n), new Float64Array(n)];
  const read = (p, c) => { const i = Math.floor(p), f = p - i, a = x[2 * Math.max(i - 1, 0) + c], b = x[2 * i + c], d = x[2 * i + 2 + c], e = x[2 * i + 4 + c]; return b + 0.5 * f * (d - a + f * (2 * a - 5 * b + 4 * d - e + f * (3 * (b - d) + e - a))); };
  const off = Math.round(dur * SR), R = Math.max(1, rel * SR), S = soft * SR;
  let p = 0, back = null;
  for (let i = 0; i < n; i++, p += step) {
    let mix = 0;
    if (held) {
      // A held note longer than its recording goes round in the middle, faded over so no seam is heard.
      if (back === null && p >= B - X) back = A;
      if (back !== null) { mix = Math.min(1, (p - (B - X)) / X); if (p >= B) { p = back; back = null; mix = 0; } }
    } else if (p >= last) break;
    let env = i < S ? 0.5 - 0.5 * Math.cos(Math.PI * i / S) : 1;
    if (i > off) { const u = (i - off) / R; env *= Math.exp(-4.6 * u) * (1 - u); }
    for (let c = 0; c < 2; c++) {
      let v = read(p, c);
      if (mix > 0) v = v * Math.cos(mix * Math.PI / 2) + read(back, c) * Math.sin(mix * Math.PI / 2);
      out[c][i] = v * env * g;
    }
    if (back !== null) back += step;
  }
  return cut ? out.map(c => svf(c, 'lp', cut, 0.6)) : out;
}
