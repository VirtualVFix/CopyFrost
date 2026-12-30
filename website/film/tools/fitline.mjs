// SPDX-License-Identifier: GPL-3.0-or-later
// Finds the font size, the weight and the place at which a line of text, set anew, lies exactly over the same
// line in a real picture. A film that changes one word of a picture needs this: the line is first shown as
// text with the other word, and when the real word is back the real picture has to take over without a jump.
//
//   node tools/fitline.mjs <picture> <x,y,w,h of the line> "<its text>" [font family=system-ui] [weights=400,500,600]
//
// It prints the best fit and how far it is from the picture (mean difference per pixel, 0 to 255). Under 6
// the change from text to picture can't be seen. It also prints the ink (the brightest colour of the letters).
// Look at the result enlarged before you trust it: a heavier weight can win by its width alone. Then give the weight.
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import { readFileSync } from 'node:fs';

const [file, rect, text, family = 'system-ui', weights = '400,500,600'] = process.argv.slice(2);
const browser = await chromium.launch({ executablePath: exe });
const page = await browser.newPage();
const url = `data:image/${file.endsWith('.png') ? 'png' : 'webp'};base64,` + readFileSync(file).toString('base64');
const out = await page.evaluate(async ([src, [x, y, w, h], text, family, weights]) => {
  const i = new Image(); i.src = src; await i.decode();
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  const g = c.getContext('2d', { willReadFrequently: true });
  g.drawImage(i, x, y, w, h, 0, 0, w, h);
  const real = g.getImageData(0, 0, w, h).data;
  // ink: the brightest pixel. ground: the most frequent colour, roughly, as the mean of the darkest half.
  let ink = [0, 0, 0], best = -1; const lum = [];
  for (let k = 0; k < real.length; k += 4) { const l = real[k] + real[k + 1] + real[k + 2]; lum.push(l); if (l > best) { best = l; ink = [real[k], real[k + 1], real[k + 2]]; } }
  const sorted = [...lum].sort((a, b) => a - b), cutoff = sorted[Math.floor(sorted.length / 2)];
  const gr = [0, 0, 0]; let n = 0;
  for (let k = 0; k < real.length; k += 4) if (lum[k / 4] <= cutoff) { gr[0] += real[k]; gr[1] += real[k + 1]; gr[2] += real[k + 2]; n++; }
  const ground = gr.map(v => Math.round(v / n));
  const tryFit = (size, weight, tx, ty, spacing) => {
    g.fillStyle = `rgb(${ground})`; g.fillRect(0, 0, w, h);
    g.font = `${weight} ${size}px ${family}`; g.letterSpacing = spacing + 'px'; g.textBaseline = 'alphabetic'; g.fillStyle = `rgb(${ink})`;
    g.fillText(text, tx, ty);
    const d = g.getImageData(0, 0, w, h).data; let e = 0;
    for (let k = 0; k < d.length; k += 4) e += Math.abs(d[k] - real[k]) + Math.abs(d[k + 1] - real[k + 1]) + Math.abs(d[k + 2] - real[k + 2]);
    return e / (w * h * 3);
  };
  let fit = { e: 1e9 };
  const scan = (sizes, weights, xs, ys, sps) => { for (const size of sizes) for (const weight of weights) for (const tx of xs) for (const ty of ys) for (const sp of sps) {
    const e = tryFit(size, weight, tx, ty, sp); if (e < fit.e) fit = { e, size, weight, tx, ty, sp }; } };
  const range = (a, b, s) => { const r = []; for (let v = a; v <= b + 1e-9; v += s) r.push(Math.round(v * 100) / 100); return r; };
  scan(range(20, 34, 1), weights, range(0, 12, 2), range(h * 0.5, h * 0.95, 2), [0, 0.5, 1]);
  scan(range(fit.size - 1, fit.size + 1, 0.25), [fit.weight], range(fit.tx - 2, fit.tx + 2, 0.5), range(fit.ty - 2, fit.ty + 2, 0.5), range(fit.sp - 0.4, fit.sp + 0.4, 0.1));
  g.font = `${fit.weight} ${fit.size}px ${family}`; g.letterSpacing = fit.sp + 'px';
  return { ...fit, width: g.measureText(text).width, ink, ground, x: x + fit.tx, baseline: y + fit.ty };
}, [url, rect.split(',').map(Number), text, family, weights.split(',').map(Number)]);
console.log(`font ${out.weight} ${out.size}px ${family}, letter-spacing ${out.sp}px`);
console.log(`left ${out.x}, baseline ${out.baseline} (in the picture), width ${out.width.toFixed(1)}`);
console.log(`ink rgb(${out.ink}), ground rgb(${out.ground})`);
console.log(`difference ${out.e.toFixed(2)}`);
await browser.close();
