// SPDX-License-Identifier: GPL-3.0-or-later
// Writes the caption track of a film from the words that capture.mjs read off the page while it filmed:
//   node tour-film/vtt.mjs <film>.words.json <out.vtt>
import { readFileSync, writeFileSync } from 'node:fs';
const [src, out] = process.argv.slice(2);
const { words } = JSON.parse(readFileSync(src, 'utf8'));
const stamp = s => {
  const ms = Math.round(s * 1000), p = (v, n = 2) => String(v).padStart(n, '0');
  return `${p(Math.floor(ms / 3600000))}:${p(Math.floor(ms / 60000) % 60)}:${p(Math.floor(ms / 1000) % 60)}.${p(ms % 1000, 3)}`;
};
writeFileSync(out, `WEBVTT\n\n${words.map(({ from, to, text }, i) => `${i + 1}\n${stamp(from)} --> ${stamp(to)}\n${text}`).join('\n\n')}\n`);
console.log(`${words.length} cues -> ${out}`);
