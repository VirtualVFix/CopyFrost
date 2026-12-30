// SPDX-License-Identifier: GPL-3.0-or-later
// Prints the timeline of a scene: each moment with its second and its frame, and the length.
//   node tools/times.mjs opening [fps=60]
// The scene has to set window.sceneTimes = { T, DUR, STEPS }.
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const scene = process.argv[2], fps = Number(process.argv[3] || 60);
const browser = await chromium.launch({ executablePath: exe, args: ['--allow-file-access-from-files', '--ignore-gpu-blocklist', '--enable-webgl', '--use-angle=metal'] });
const page = await browser.newPage();
page.on('pageerror', e => console.error('[pageerror]', e.message));
await page.goto(pathToFileURL(path.resolve(scene, 'index.html')).href);
await page.evaluate(() => window.sceneReady);
const { T, DUR, STEPS } = await page.evaluate(() => window.sceneTimes);
for (const [name, gap] of STEPS) console.log(`${T[name].toFixed(2).padStart(6)} s  frame ${String(Math.round(T[name] * fps)).padStart(5)}  +${gap.toFixed(2)}  ${name}`);
console.log(`length ${DUR} s, ${Math.round(DUR * fps)} frames at ${fps} fps`);
await browser.close();
