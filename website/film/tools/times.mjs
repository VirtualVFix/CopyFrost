// SPDX-License-Identifier: GPL-3.0-or-later
// Prints the timeline of the opening: each part with its length and its moments, with second and frame counted from the
// beginning of the part.
//   node tools/times.mjs [part] [fps=60]
// The scene has to set window.sceneTimes = { DUR, parts: { name: { from, seconds, at, times, moves } } }.
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const args = process.argv.slice(2), fps = Number(args.find(a => /^\d+$/.test(a)) || 60), only = args.find(a => /^[a-z]+$/.test(a) && a !== 'opening');
const browser = await chromium.launch({ executablePath: exe, args: ['--allow-file-access-from-files', '--ignore-gpu-blocklist', '--enable-webgl', '--use-angle=metal'] });
const page = await browser.newPage();
page.on('pageerror', e => console.error('[pageerror]', e.message));
await page.goto(pathToFileURL(path.resolve('opening/index.html')).href + (only ? '?part=' + only : ''));
await page.evaluate(() => window.sceneReady);
const { DUR, parts } = await page.evaluate(() => window.sceneTimes);
for (const [name, { seconds, at, times, moves }] of Object.entries(parts)) {
  console.log(`${name}: ${seconds} s, ${Math.round(seconds * fps)} frames, still picture at ${at} s, moves ${moves.map(m => m.map(sec => Math.round(sec * fps)).join('-')).join(' ') || 'nothing'}`);
  let last = 0;
  for (const [moment, sec] of times) { console.log(`${sec.toFixed(2).padStart(6)} s  frame ${String(Math.round(sec * fps)).padStart(4)}  +${(sec - last).toFixed(2)}  ${moment}`); last = sec; }
}
console.log(`together ${Math.round(DUR * 100) / 100} s, ${Math.round(DUR * fps)} frames at ${fps} fps`);
await browser.close();
