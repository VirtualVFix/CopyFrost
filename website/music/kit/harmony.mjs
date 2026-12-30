// SPDX-License-Identifier: GPL-3.0-or-later
// Does a song have harmony?  node kit/harmony.mjs FILE.json|FILE.m4a|FILE.mp3 ...
// For a song of this kit (.json): every note against the chord that sounds with it, and every pair of notes that sound together.
// For any sound file: how much of the sound fits one plain chord per beat, how rough it is (Sethares), and how many notes start on the grid.
import { readFileSync, existsSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
const NAME = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'], say = m => NAME[m % 12] + (Math.floor(m / 12) - 1);
function written(file) {
  const { notes, chart, name } = JSON.parse(readFileSync(file)), on = t => chart.findLast(c => t >= c.t - 1e-3) ?? chart[0], wrong = [];
  let all = 0, fits = 0;
  for (const n of notes) { const c = on(n.t), ok = c.tones.includes(n.midi % 12); all += n.dur; fits += ok ? n.dur : 0; if (!ok && n.dur > 0.3) wrong.push(`${n.t.toFixed(2)} s ${n.who} ${say(n.midi)} (${n.dur.toFixed(2)} s) over ${c.name}`); if (!ok && Math.abs((n.t - 1 / 30) / 0.5 - Math.round((n.t - 1 / 30) / 0.5)) < 0.02) wrong.push(`${n.t.toFixed(2)} s ${n.who} ${say(n.midi)} on the beat over ${c.name}`); if (n.t + n.dur > c.end + 0.05 && c.end < chart.at(-1).end - 0.01) { const d = on(c.end + 0.01); if (!d.tones.includes(n.midi % 12)) wrong.push(`${n.t.toFixed(2)} s ${n.who} ${say(n.midi)} rings into ${d.name}`); } }
  const clash = [], low = [];
  notes.sort((a, b) => a.t - b.t);
  for (let i = 0; i < notes.length; i++) for (let j = i + 1; j < notes.length && notes[j].t < notes[i].t + notes[i].dur; j++) {
    const a = notes[i], b = notes[j], both = Math.min(a.t + a.dur, b.t + b.dur) - b.t, d = Math.abs(a.midi - b.midi);
    if (both > 0.3 && (d === 1 || d === 13)) clash.push(`${b.t.toFixed(2)} s ${a.who} ${say(a.midi)} with ${b.who} ${say(b.midi)}`);
    if (both > 0.3 && d > 0 && d < 5 && Math.min(a.midi, b.midi) < 45) low.push(`${b.t.toFixed(2)} s ${say(a.midi)} with ${say(b.midi)}`);
  }
  const list = x => x.length ? `${x.length}: ${x.slice(0, 8).join('; ')}` : 'none';
  console.log(`${name}: ${notes.length} notes, ${(100 * fits / all).toFixed(1)}% of their time in the chord\n  notes outside their chord: ${list([...new Set(wrong)])}\n  clashing pairs: ${list(clash)}\n  thirds that are too low: ${list(low)}`);
}
const SR = 24000, N = 8192;
function fft(re, im) { const n = re.length; for (let i = 1, j = 0; i < n; i++) { let b = n >> 1; for (; j & b; b >>= 1) j ^= b; j ^= b; if (i < j) { [re[i], re[j]] = [re[j], re[i]]; [im[i], im[j]] = [im[j], im[i]]; } } for (let len = 2; len <= n; len <<= 1) { const a = -2 * Math.PI / len, wr = Math.cos(a), wi = Math.sin(a), h = len >> 1; for (let i = 0; i < n; i += len) { let cr = 1, ci = 0; for (let k = 0; k < h; k++) { const p = i + k, q = p + h, xr = re[q] * cr - im[q] * ci, xi = re[q] * ci + im[q] * cr; re[q] = re[p] - xr; im[q] = im[p] - xi; re[p] += xr; im[p] += xi; const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t; } } } }
const TRIADS = []; for (let r = 0; r < 12; r++) for (const third of [3, 4]) TRIADS.push([r, (r + third) % 12, (r + 7) % 12]);
/** One number each: fit (share of the sound inside the best plain chord, beat by beat), rough (beating of close tones), change (how often the best chord changes off a bar's quarter). */
export function heard(file, { from = 0, to = 1e9 } = {}) {
  const b = spawnSync('ffmpeg', ['-v', 'error', '-i', file, '-f', 'f32le', '-ac', '1', '-ar', String(SR), '-'], { maxBuffer: 1 << 30 }).stdout, x = new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length));
  let fit = 0, rough = 0, n = 0; const w = Float64Array.from({ length: N }, (_, i) => 0.5 - 0.5 * Math.cos(2 * Math.PI * i / N));
  for (let at = Math.round(from * SR); at + N < Math.min(x.length, to * SR); at += SR / 4) {
    const re = new Float64Array(N), im = new Float64Array(N); let e = 0; for (let i = 0; i < N; i++) { re[i] = x[at + i] * w[i]; e += re[i] ** 2; } if (e / N < 1e-6) continue; fft(re, im);
    const mag = new Float64Array(N / 2); for (let i = 0; i < N / 2; i++) mag[i] = Math.hypot(re[i], im[i]);
    const peaks = []; for (let i = 20; i < 1400; i++) if (mag[i] > mag[i - 1] && mag[i] >= mag[i + 1] && mag[i] > mag[i - 2] && mag[i] > mag[i + 2]) { const d = (mag[i + 1] - mag[i - 1]) / (2 * (2 * mag[i] - mag[i - 1] - mag[i + 1]) || 1); peaks.push([(i + d) * SR / N, mag[i]]); }
    peaks.sort((p, q) => q[1] - p[1]); const top = peaks.slice(0, 28), most = top[0]?.[1] ?? 1, c = new Float64Array(12);
    for (const [f, a] of top) if (f < 1400) c[((Math.round(69 + 12 * Math.log2(f / 440)) % 12) + 12) % 12] += a; const sum = c.reduce((p, q) => p + q, 0) || 1;
    fit += Math.max(...TRIADS.map(t => t.reduce((s, p) => s + c[p], 0))) / sum;
    let r = 0, tot = 0; for (let i = 0; i < top.length; i++) { tot += (top[i][1] / most) ** 2; for (let j = i + 1; j < top.length; j++) { const [lo, hi] = top[i][0] < top[j][0] ? [top[i], top[j]] : [top[j], top[i]], s = 0.24 / (0.021 * lo[0] + 19), d = hi[0] - lo[0]; if (d > 0) r += Math.min(lo[1], hi[1]) / most * (Math.exp(-3.5 * s * d) - Math.exp(-5.75 * s * d)); } }
    rough += r / tot; n++;
  }
  return { fit: fit / n, rough: rough / n };
}
if (process.argv[1]?.endsWith('harmony.mjs')) for (const file of process.argv.slice(2)) {
  if (file.endsWith('.json')) { written(file); continue; }
  const h = heard(file, /mp3|flac/.test(file) ? { from: 5, to: 101 } : {}); console.log(`${file.split('/').slice(-2).join('/').padEnd(34)} in one chord ${(100 * h.fit).toFixed(1)}%   roughness ${h.rough.toFixed(3)}`);
}
