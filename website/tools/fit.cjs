// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Does the tour fit? Goes to every scene at these window sizes, says what is cut, covered or too wide, and saves a picture of each.
//   node tools/fit.cjs OUT chrome 1440x790,1280x640          t after a size: a touch screen, as in 390x664t
//   node tools/fit.cjs OUT webkit 390x664                    webkit and firefox need PLAYWRIGHT_SKIP_BROWSER_GC=1
//                                                          npx playwright-core install webkit firefox (without that it deletes other versions)
// Needs the page at ADDRESS, http://127.0.0.1:8791/page/ if it isn't set. On a phone the scene Edit moves the window
// past the edge on purpose. Without a screen Firefox draws 7 pictures a second, so it waits longer.
const pw = require('playwright-core'), { steady } = require('./browser.cjs');
const [,, out, engine = 'chrome', list = '1440x790,390x664t'] = process.argv, SLOW = engine === 'firefox' ? 2.6 : 1;
const ADDRESS = process.env.ADDRESS || 'http://127.0.0.1:8791/page/';
require('fs').mkdirSync(out, { recursive: true });

function look(id) {
  const said = [], say = document.querySelector(`#${id}>.say`), W = innerWidth, line = document.querySelector('.line').getBoundingClientRect(), bar = document.querySelector('.bar').getBoundingClientRect();
  const seen = el => { const s = getComputedStyle(el), r = el.getBoundingClientRect(); return r.width > 1 && r.height > 1 && s.visibility !== 'hidden' && s.display !== 'none' && +s.opacity > .02; };
  const words = [...say.children].filter(el => !el.matches('.cm,.cub,.unseen,.pause') && seen(el)), at = words.map(el => el.getBoundingClientRect());
  const last = Math.max(...at.map(r => r.bottom)), first = Math.min(...at.map(r => r.top)), floor = id === 'top' ? innerHeight : line.top;
  if (last > floor + 1) said.push(`words end ${Math.round(last - floor)} px too low`);
  if (id !== 'top' && first < bar.bottom - 2) said.push(`words begin ${Math.round(bar.bottom - first)} px under the bar`);
  if (at.some(r => r.right > W + 1 || r.left < -1)) said.push('words leave the screen');
  const win = document.querySelector('.win'), box = id === 'customize' ? document.querySelector('.sheets') : id === 'menu' ? document.querySelector('.cm') : win;
  if (!['top', 'paste'].includes(id) && seen(box)) {
    const a = box.getBoundingClientRect();
    const hit = words.find(el => { const r = document.createRange(); r.selectNodeContents(el); return [...r.getClientRects()].some(q => q.width > 2 && a.right - 3 > q.left && a.left + 3 < q.right && a.bottom - 3 > q.top && a.top + 3 < q.bottom); });
    if (hit) said.push(`the window covers "${hit.textContent.trim().slice(0, 24)}"`);
    if (id !== 'views' && (a.right > W + 2 || a.left < -2)) said.push(`the window leaves the screen by ${Math.round(Math.max(a.right - W, -a.left))} px`);
  }
  if (id === 'kept') {
    const row = ['.way', '.onward', '.line .hint>:last-child', '.to-up', '.to-down'].map(q => [q, document.querySelector(q)]).filter(([, el]) => el && el.offsetWidth).map(([q, el]) => [q, el.getBoundingClientRect()]);
    for (let i = 1; i < row.length; i++) if (row[i][1].left < row[i - 1][1].right - 1) said.push(`${row[i][0]} lies on ${row[i - 1][0]}`);
    const names = [...document.querySelectorAll('.line li a')].filter(a => parseFloat(getComputedStyle(a).fontSize) > 5).map(a => { const r = document.createRange(); r.selectNodeContents(a); return r.getBoundingClientRect(); });
    if (names.some((r, i) => i && r.left - names[i - 1].right < 7)) said.push('names in the line are too close');
  }
  if (document.documentElement.scrollWidth > W + 1) said.push(`the page is ${document.documentElement.scrollWidth - W} px too wide`);
  return said.map(text => id + ': ' + text);
}

(async () => {
  const browser = await (engine === 'chrome' ? pw.chromium.launch({ channel: 'chrome', headless: true }) : pw[engine].launch({ headless: true }));
  try {
    for (const size of list.split(',')) {
      const touch = size.endsWith('t'), [width, height] = size.replace('t', '').split('x').map(Number), said = [];
      const context = await steady(await browser.newContext({ viewport: { width, height }, hasTouch: touch, isMobile: touch && engine === 'chrome' })), page = await context.newPage();
      page.on('pageerror', error => said.push('ERROR ' + error.message));
      await page.goto(ADDRESS, { waitUntil: 'load' }); await page.waitForTimeout(700);
      const ids = await page.evaluate(() => [...document.querySelectorAll('.scene')].map(scene => scene.id));
      for (const [i, id] of ids.entries()) {
        if (i) await page.evaluate(id => document.querySelector(`.line a[href="#${id}"]`).click(), id);
        await page.waitForTimeout((i === ids.length - 1 ? 3300 : i ? 1500 : 200) * SLOW);
        await page.screenshot({ path: `${out}/${engine}-${size}-${String(i).padStart(2, '0')}-${id}.jpg`, type: 'jpeg', quality: 80 });
        said.push(...await page.evaluate(look, id));
      }
      await page.evaluate(() => document.querySelector('.to-down').click()); await page.waitForTimeout(1600 * SLOW);
      const left = await page.evaluate(() => Math.round(document.querySelector('#more').getBoundingClientRect().top));
      if (Math.abs(left) > 90) said.push(`Down stops ${left} px from the next part`);
      console.log(`${engine} ${size}: ${said.length ? said.join(' | ') : 'fits'}`);
      await context.close();
    }
  } finally { await browser.close(); }
})().catch(error => { console.error(error.message); process.exitCode = 1; });
