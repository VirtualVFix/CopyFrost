// SPDX-License-Identifier: GPL-3.0-or-later
// Prints where elements of a scene lie on screen at given seconds: left, top, right, bottom in px of the frame.
// The page needs these numbers for data-window and data-eye.
//   node tools/rect.mjs opening/index.html 2560 1600 "#win,#eyeg" 4 20 39.5
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import path from 'node:path'; import { pathToFileURL } from 'node:url';
const b = await chromium.launch({ executablePath: exe, args: ['--allow-file-access-from-files', '--ignore-gpu-blocklist', '--enable-webgl', '--use-angle=metal'] });
const p = await b.newPage({ viewport: { width: +process.argv[3], height: +process.argv[4] } });
await p.goto(pathToFileURL(path.resolve(process.argv[2])).href); await p.evaluate(() => window.sceneReady);
for (const t of process.argv.slice(6)) {
  await p.evaluate(tt => window.renderAt(tt), +t);
  console.log(t, JSON.stringify(await p.evaluate(sel => sel.split(',').map(s => { const e = document.querySelector(s); if (!e) return [s, null]; const r = e.getBoundingClientRect(); return [s, Math.round(r.left), Math.round(r.top), Math.round(r.right), Math.round(r.bottom)]; }), process.argv[5])));
}
await b.close();
