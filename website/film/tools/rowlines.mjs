// SPDX-License-Identifier: GPL-3.0-or-later
// Prints where the thin lines between the rows of a History picture are, and which row is selected.
// A scene cuts rows out of the real pictures by these numbers, so run it again when a picture is taken anew.
//
//   node tools/rowlines.mjs ../shared/app/history-dark.webp [more pictures]
//   node tools/rowlines.mjs frame.png --at 1129,430,0.95     (a rendered frame: left, top and scale of the window)
//
// Output per picture: the y of each line in the list (x 0 to 648, y 202 to 1050), the height of each row,
// and the row whose ground is blue. A line that is missing in a frame shows up as a row twice as high.
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import path from 'node:path';
import { readFileSync } from 'node:fs';

const argv = process.argv.slice(2);
const files = [], at = [0, 0, 1];
for (let i = 0; i < argv.length; i++) {
  if (argv[i] === '--at') argv[++i].split(',').forEach((v, k) => { at[k] = Number(v); });
  else files.push(argv[i]);
}
const browser = await chromium.launch({ executablePath: exe });
const page = await browser.newPage();
for (const f of files) {
  const mime = f.endsWith('.png') ? 'image/png' : 'image/webp';
  const url = `data:${mime};base64,` + readFileSync(f).toString('base64');
  const out = await page.evaluate(async ([src, [ox, oy, s]]) => {
    const i = new Image(); i.src = src; await i.decode();
    const c = document.createElement('canvas'); c.width = i.naturalWidth; c.height = i.naturalHeight;
    const g = c.getContext('2d', { willReadFrequently: true }); g.drawImage(i, 0, 0);
    const X0 = Math.round(ox + 150 * s), X1 = Math.round(ox + 600 * s), Y0 = Math.round(oy + 196 * s), Y1 = Math.round(oy + 1056 * s);
    const d = g.getImageData(X0, Y0, X1 - X0, Y1 - Y0).data, w = X1 - X0, h = Y1 - Y0;
    // the darkest quarter of each line of pixels: the ground of the row without its letters
    const ground = [], blue = [];
    for (let y = 0; y < h; y++) {
      const v = [], b = [];
      for (let x = 0; x < w; x += 3) { const k = (y * w + x) * 4; v.push(d[k] + d[k + 1] + d[k + 2]); b.push(d[k + 2] - d[k]); }
      v.sort((a, e) => a - e); b.sort((a, e) => a - e);
      ground.push(v[Math.floor(v.length / 4)] / 3); blue.push(b[Math.floor(b.length / 2)]);
    }
    const lines = [];
    for (let y = 3; y < h - 3; y++) {
      const side = Math.max(ground[y - 3], ground[y + 3]);
      if (ground[y] - side > 3 && ground[y] >= ground[y - 1] && ground[y] > ground[y + 1]) lines.push(y);
    }
    const toPic = y => Math.round(((y + Y0 - oy) / s) * 10) / 10;
    let sel = null; { let a = -1; for (let y = 0; y <= h; y++) { const on = y < h && blue[y] > 28; if (on && a < 0) a = y; if (!on && a >= 0) { if (y - a > 60 * s) sel = [toPic(a), toPic(y)]; a = -1; } } }
    return { size: [c.width, c.height], lines: lines.map(toPic), selected: sel };
  }, [url, at]);
  const hs = out.lines.slice(1).map((y, k) => Math.round((y - out.lines[k]) * 10) / 10);
  console.log(`${path.basename(f)} ${out.size.join('x')}\n  lines ${out.lines.join(' ')}\n  rows  ${hs.join(' ')}\n  selected ${out.selected ? out.selected.join(' to ') : 'none'}`);
}
await browser.close();
