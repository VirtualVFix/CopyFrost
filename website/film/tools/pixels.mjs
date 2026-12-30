// SPDX-License-Identifier: GPL-3.0-or-later
// Prints the colours of one column or one row of pixels of a picture or a rendered frame. That is how the
// places in a picture are measured (where a line is, which ground a row has), and how a frame is checked
// where a detector is not sure.
//   node tools/pixels.mjs <picture> "x,y0,y1"        the column x from y0 to y1, as y:r,g,b
//   node tools/pixels.mjs <picture> "y,x0,x1,h"      the row y from x0 to x1, as x:r,g,b
// More than one column or row can follow. A place outside the picture prints zeros.
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import { readFileSync } from 'node:fs';
const b = await chromium.launch({ executablePath: exe }); const p = await b.newPage();
const [f, ...cols] = process.argv.slice(2);
const url = 'data:image/' + (f.endsWith('.png') ? 'png' : 'webp') + ';base64,' + readFileSync(f).toString('base64');
const out = await p.evaluate(async ([src, cols]) => {
  const i = new Image(); i.src = src; await i.decode();
  const c = document.createElement('canvas'); c.width = i.naturalWidth; c.height = i.naturalHeight;
  const g = c.getContext('2d', { willReadFrequently: true }); g.drawImage(i, 0, 0);
  return cols.map(s => { const [x, y0, y1, dir] = s.split(','); const r = [];
    if (dir === 'h') { for (let xx = +y0; xx < +y1; xx++) { const d = g.getImageData(xx, +x, 1, 1).data; r.push(xx + ':' + d[0] + ',' + d[1] + ',' + d[2]); } }
    else for (let y = +y0; y < +y1; y++) { const d = g.getImageData(+x, y, 1, 1).data; r.push(y + ':' + d[0] + ',' + d[1] + ',' + d[2]); }
    return s + '  ' + r.join(' '); });
}, [url, cols]);
console.log(out.join('\n')); await b.close();
