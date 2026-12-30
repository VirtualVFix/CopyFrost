// SPDX-License-Identifier: GPL-3.0-or-later
// Renders a scene page frame by frame with the headless Chromium of Playwright.
// The page gets its time from the frame number only: window.renderAt(seconds).
//
//   node tools/render.mjs <scene.html> <outDir> --fps 60 --from 0 --to 720 [--w 1920 --h 1200]
//   node tools/render.mjs <scene.html> <outDir> --times 0,1.5,3   (stills, named by time)
//   --query tall=1 opens the scene with ?tall=1
//   --offset 5 starts the output at second 5 of the scene, for a loop that opens on another beat
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const argv = process.argv.slice(2);
const scene = argv[0];
const out = argv[1];
const opt = { fps: 60, from: 0, to: 0, w: 1920, h: 1200, times: '', query: '', offset: 0 };
for (let i = 2; i < argv.length; i += 2) opt[argv[i].replace(/^--/, '')] = argv[i + 1];
for (const k of ['fps', 'from', 'to', 'w', 'h', 'offset']) opt[k] = Number(opt[k]);


mkdirSync(out, { recursive: true });
const browser = await chromium.launch({
  executablePath: exe,
  args: ['--allow-file-access-from-files', '--ignore-gpu-blocklist', '--enable-webgl',
    '--use-angle=metal', '--force-color-profile=srgb', '--disable-lcd-text', '--hide-scrollbars'],
});
const page = await browser.newPage({ viewport: { width: opt.w, height: opt.h }, deviceScaleFactor: 1 });
page.on('console', m => { if (m.type() === 'error' || m.type() === 'warning') console.error('[page]', m.text()); });
page.on('pageerror', e => console.error('[pageerror]', e.message));
await page.goto(pathToFileURL(path.resolve(scene)).href + (opt.query ? '?' + opt.query : ''));
await page.evaluate(() => window.sceneReady);
const cdp = await page.context().newCDPSession(page);

async function shot(t, file) {
  await page.evaluate(tt => window.renderAt(tt), t);
  const { data } = await cdp.send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true });
  writeFileSync(file, Buffer.from(data, 'base64'));
}

const t0 = Date.now();
if (opt.times) {
  for (const s of String(opt.times).split(',')) {
    await shot(Number(s), path.join(out, `t${Number(s).toFixed(2).padStart(5, '0')}.png`));
  }
} else {
  for (let f = opt.from; f < opt.to; f++) {
    await shot(f / opt.fps + opt.offset, path.join(out, `f${String(f).padStart(5, '0')}.png`));
  }
}
console.log(`done ${opt.times ? 'stills' : `${opt.from}..${opt.to}`} in ${((Date.now() - t0) / 1000).toFixed(1)}s`);
await browser.close();
