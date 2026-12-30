// SPDX-License-Identifier: GPL-3.0-or-later
// Do the attacks of a song stand on the beat of the film?  node kit/sync.mjs FILE.wav ...
// All beats are laid over each other, and the place where the sound rises most is read off, for the whole song and for each quarter of it.
import { spawnSync } from 'node:child_process';
const SR = 24000, H = 24;   // 1 ms a step
for (const file of process.argv.slice(2)) {
  const b = spawnSync('ffmpeg', ['-v', 'error', '-i', file, '-f', 'f32le', '-ac', '1', '-ar', String(SR), '-'], { maxBuffer: 1 << 30 }).stdout, x = new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)), e = [];
  for (let i = 0; i + 120 < x.length; i += H) { let s = 0; for (let k = 0; k < 120; k++) s += x[i + k] ** 2; e.push(Math.sqrt(s / 120)); }
  const rise = e.map((v, i) => i > 8 ? Math.max(0, v - e[i - 8]) : 0), place = (from, to) => { const fold = new Float64Array(500); for (let i = from; i < to; i++) fold[i % 500] += rise[i]; let best = 0, at = 0, sum = 0; for (let k = 0; k < 500; k++) { let s = 0; for (let j = -4; j <= 4; j++) s += fold[(k + j + 500) % 500]; sum += s; if (s > best) { best = s; at = k; } } return [at > 250 ? at - 500 : at, best / (sum / 500)]; };
  const n = Math.min(rise.length, 90000), all = place(0, n), q = [0, 1, 2, 3].map(k => place(Math.round(n * k / 4), Math.round(n * (k + 1) / 4))[0]);
  const bars = []; for (let t = 0; t < x.length / SR; t += 2) { let s = 0, c = 0; for (let i = Math.round(t * SR); i < Math.min(x.length, (t + 2) * SR); i++) { s += x[i] ** 2; c++; } bars.push(Math.round(10 * Math.log10(s / c + 1e-9))); }
  console.log(`${file.split('/').slice(-2).join('/').padEnd(26)} strongest rise ${all[0]} ms after the beat, 33 are wanted (${all[1].toFixed(1)} times the mean), by quarters ${q.join(', ')} ms\n   level by bar: ${bars.join(' ')}`);
}
