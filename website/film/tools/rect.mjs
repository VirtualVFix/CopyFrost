// SPDX-License-Identifier: GPL-3.0-or-later
// Prints where elements of a part of the opening lie on screen at given seconds: left, top, right, bottom in px of the frame.
//   node tools/rect.mjs PART "#win,#eyeg" 0,5.3 [wide|tall]
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import path from 'node:path'; import { pathToFileURL } from 'node:url';
const [part, elements, seconds, cut = 'wide'] = process.argv.slice(2), tall = cut === 'tall';
const b = await chromium.launch({ executablePath: exe, args: ['--allow-file-access-from-files', '--ignore-gpu-blocklist', '--enable-webgl', '--use-angle=metal'] });
const p = await b.newPage({ viewport: tall ? { width: 1280, height: 960 } : { width: 2560, height: 1600 } });
await p.goto(pathToFileURL(path.resolve('opening/index.html')).href + `?part=${part}${tall ? '&tall=1' : ''}`); await p.evaluate(() => window.sceneReady);
for (const t of seconds.split(',')) {
  await p.evaluate(tt => window.renderAt(tt), +t);
  console.log(t, await p.evaluate(sel => sel.split(',').map(s => { const e = document.querySelector(s); if (!e) return s + ' none'; const r = e.getBoundingClientRect(); return s + ' ' + [r.left, r.top, r.right, r.bottom].map(Math.round).join(','); }).join('  '), elements));
}
await b.close();
