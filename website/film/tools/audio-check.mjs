// SPDX-License-Identifier: GPL-3.0-or-later
// Measures a score that nobody can listen to here: level, true peak, mono sum, low band and clicks at the ends
// or at the seam of a loop. Also draws a spectrogram and a waveform to look at.
//   node tools/audio-check.mjs <master.wav> <picturesDir> [--loop] [file.mp4 file.webm ...]
// For each finished file it decodes the audio again and repeats level, length and shift against the master.
// Where each sound sits against its frame is measured by the score itself, which knows the sounds.
import { spawnSync } from 'node:child_process';
import path from 'node:path';

const args = process.argv.slice(2), loop = args.includes('--loop');
const [wav, picDir, ...encoded] = args.filter(a => a !== '--loop');
const SR = 48000;
const ff = (a, o = {}) => spawnSync('ffmpeg', ['-hide_banner', '-nostats', ...a], { maxBuffer: 1 << 30, ...o });
const pcm = file => {
  const b = ff(['-v', 'error', '-i', file, '-map', '0:a:0', '-f', 'f32le', '-ac', '2', '-ar', String(SR), '-']).stdout;
  const f = new Float32Array(b.buffer, b.byteOffset, b.length >> 2), n = f.length >> 1, L = new Float64Array(n), R = new Float64Array(n);
  for (let i = 0; i < n; i++) { L[i] = f[2 * i]; R[i] = f[2 * i + 1]; }
  return { L, R, n };
};
const loud = (file, pre = '') => {
  const e = ff(['-i', file, '-map', '0:a:0', '-af', `${pre}ebur128=peak=true`, '-f', 'null', '-'], { encoding: 'utf8' }).stderr;
  const s = e.slice(e.lastIndexOf('Summary:')), num = re => Number((re.exec(s) || [])[1]);
  return { I: num(/I:\s+(-?[\d.]+) LUFS/), LRA: num(/LRA:\s+(-?[\d.]+) LU/), TP: num(/Peak:\s+(-?[\d.]+) dBFS/) };
};
const dB = a => +(20 * Math.log10(Math.max(a, 1e-9))).toFixed(1);

console.log(`master ${path.basename(wav)}`);
const m = pcm(wav), full = loud(wav);
console.log(`  length ${(m.n / SR).toFixed(4)} s, ${m.n} samples`);
console.log(`  loudness ${full.I} LUFS, range ${full.LRA} LU, true peak ${full.TP} dBTP`);
const mono = loud(wav, 'pan=stereo|c0=0.5*c0+0.5*c1|c1=0.5*c0+0.5*c1,'), high = loud(wav, 'highpass=f=120,highpass=f=120,'), small = loud(wav, 'highpass=f=250,highpass=f=250,');
let sLR = 0, sLL = 0, sRR = 0; for (let i = 0; i < m.n; i++) { sLR += m.L[i] * m.R[i]; sLL += m.L[i] ** 2; sRR += m.R[i] ** 2; }
console.log(`  mono sum ${mono.I} LUFS (${(mono.I - full.I).toFixed(1)} LU against stereo), left/right correlation ${(sLR / Math.sqrt(sLL * sRR)).toFixed(2)}`);
console.log(`  without everything under 120 Hz: ${high.I} LUFS (${(high.I - full.I).toFixed(1)} LU). Under 250 Hz cut, like a laptop: ${small.I} LUFS (${(small.I - full.I).toFixed(1)} LU)`);
const steps = []; for (let i = 1; i < m.n; i++) steps.push(Math.abs(m.L[i] - m.L[i - 1]), Math.abs(m.R[i] - m.R[i - 1]));
const sorted = Float64Array.from(steps).sort(), p999 = sorted[Math.floor(sorted.length * 0.999)], biggest = sorted[sorted.length - 1];
if (loop) {
  const seam = Math.max(Math.abs(m.L[0] - m.L[m.n - 1]), Math.abs(m.R[0] - m.R[m.n - 1]));
  console.log(`  seam: step from the last sample to the first ${dB(seam)} dBFS. Steps inside the file: 99.9% under ${dB(p999)}, largest ${dB(biggest)} dBFS. ${seam <= p999 ? 'No click at the seam.' : 'CHECK THE SEAM.'}`);
} else {
  const edge = (a, b) => { let p = 0; for (let i = a; i < b; i++) p = Math.max(p, Math.abs(m.L[i]), Math.abs(m.R[i])); return dB(p); };
  console.log(`  first 5 ms peak ${edge(0, 240)} dBFS, last 50 ms peak ${edge(m.n - 2400, m.n)} dBFS, first sample ${dB(Math.abs(m.L[0]))}, last sample ${dB(Math.abs(m.L[m.n - 1]))} dBFS`);
}
ff(['-v', 'error', '-y', '-i', wav, '-lavfi', 'showspectrumpic=s=1800x620:legend=1:scale=log:fscale=log:start=40:stop=20000:drange=80:color=magma', path.join(picDir, 'spectrogram.png')]);
ff(['-v', 'error', '-y', '-i', wav, '-lavfi', 'showwavespic=s=1800x300:colors=0x66bbff:scale=lin', path.join(picDir, 'waveform.png')]);

for (const file of encoded) {
  const info = spawnSync('ffprobe', ['-v', 'error', '-select_streams', 'a:0', '-show_entries', 'stream=codec_name,sample_rate,channels,bit_rate:format=duration', '-of', 'default=nw=1', file], { encoding: 'utf8' }).stdout.trim().split('\n').join(' ');
  const video = spawnSync('ffprobe', ['-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=codec_name,nb_frames,duration', '-of', 'default=nw=1', file], { encoding: 'utf8' }).stdout.trim().split('\n').join(' ');
  const d = pcm(file), l = loud(file);
  console.log(`${path.basename(file)}\n  audio: ${info}\n  video: ${video}`);
  console.log(`  decoded ${d.n} samples, ${(d.n / SR).toFixed(4)} s (${d.n - m.n} against the master)`);
  console.log(`  loudness ${l.I} LUFS, true peak ${l.TP} dBTP`);
  let best = -Infinity, lag = 0; const a0 = Math.round(Math.min(2, m.n / SR / 3) * SR), len = Math.min(SR * 4, m.n - a0 - 4000);
  for (let k = -3000; k <= 3000; k++) {
    let s = 0; for (let i = 0; i < len; i += 3) { const j = a0 + i, q = j + k; if (q >= 0 && q < d.n) s += (m.L[j] + m.R[j]) * (d.L[q] + d.R[q]); }
    if (s > best) { best = s; lag = k; }
  }
  console.log(`  shift against the master ${lag} samples (${(lag / SR * 1000).toFixed(2)} ms)`);
  if (loop) {
    const seam = Math.max(Math.abs(d.L[0] - d.L[d.n - 1]), Math.abs(d.R[0] - d.R[d.n - 1]));
    console.log(`  seam after decoding: step ${dB(seam)} dBFS`);
  }
}
