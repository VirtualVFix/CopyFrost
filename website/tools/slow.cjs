// SPDX-License-Identifier: GPL-3.0-or-later
// How the page behaves on a bad line. It opens the page as a new visitor would, on a line of the given speed, and says when the
// words, the first picture, the opening and the tour are there, and how often a picture came late.
//   node tools/slow.cjs [SIZES] [LINES] [OUT]      node tools/slow.cjs 390x664t slow3g out/slow
// LINES: slow3g (400 kbit/s, 400 ms), mid (750 kbit/s, 200 ms), fast3g (1.6 Mbit/s, 150 ms), lte (9 Mbit/s, 60 ms), full. OUT gets a picture every few seconds.
const { chromium } = require('playwright-core'), { exe, gpu, steady } = require('./browser.cjs'), { mkdirSync } = require('node:fs');
const [sizes = '1440x900,390x664t', lines = 'slow3g,fast3g', out = '', long = '40'] = process.argv.slice(2);
const LINES = { slow3g: [400, 400], mid: [750, 200], fast3g: [1600, 150], lte: [9000, 60], full: [0, 0] }, address = process.env.ADDRESS || 'http://127.0.0.1:8791/page/';
if (out) mkdirSync(out, { recursive: true });
const wait = ms => new Promise(done => setTimeout(done, ms));

async function run(browser, size, line) {
  const touch = size.endsWith('t'), [width, height] = size.replace('t', '').split('x').map(Number), [speed, latency] = LINES[line];
  const context = await steady(await browser.newContext({ viewport: { width, height }, hasTouch: touch, isMobile: touch, deviceScaleFactor: touch ? 2 : 1 })), page = await context.newPage(), said = [];
  const cdp = await context.newCDPSession(page), files = new Map(), start = { at: 0 };
  await cdp.send('Network.enable');
  if (speed) await cdp.send('Network.emulateNetworkConditions', { offline: false, latency, downloadThroughput: speed * 125, uploadThroughput: speed * 125 });
  cdp.on('Network.requestWillBeSent', e => { start.at ||= e.timestamp; if (e.request.url.startsWith('data:')) return; files.set(e.requestId, { name: e.request.url.split('/').pop().split('?')[0] || 'index.html', from: e.timestamp - start.at, size: 0 }); });
  cdp.on('Network.dataReceived', e => { const file = files.get(e.requestId); if (file) file.size += e.encodedDataLength || e.dataLength; });
  cdp.on('Network.loadingFinished', e => { const file = files.get(e.requestId); if (file) file.to = e.timestamp - start.at; });
  page.on('pageerror', error => said.push('ERROR ' + error.message));
  await page.addInitScript(() => {
    window.slow = { frames: [], tasks: [], marks: {} };
    new PerformanceObserver(list => { for (const e of list.getEntries()) slow.tasks.push([Math.round(e.startTime), Math.round(e.duration)]); }).observe({ type: 'longtask', buffered: true });
    new PerformanceObserver(list => { for (const e of list.getEntries()) slow.marks[e.name] = Math.round(e.startTime); }).observe({ type: 'paint', buffered: true });
    new PerformanceObserver(list => { for (const e of list.getEntries()) slow.marks.largest = Math.round(e.startTime); }).observe({ type: 'largest-contentful-paint', buffered: true });
    document.addEventListener('DOMContentLoaded', () => {
      slow.marks.scripts = Math.round(performance.now()); const box = document.querySelector('.loop'); if (!box) return;
      // What the visitor sees: the steps of later.js and opening.js write themselves into classes.
      const at = name => { (slow.marks[name] ||= []).push(Math.round(performance.now())); }; let was = 'freeze still'; slow.motion = ['0.0 ' + was];
      new MutationObserver(() => { const now = box.dataset.part + (box.classList.contains('rolls') ? '' : ' still'); if (now !== was) slow.motion.push((performance.now() / 1000).toFixed(1) + ' ' + (was = now)); }).observe(box, { attributeFilter: ['class', 'data-part'] });
      for (const name of ['posing', 'runs', 'frosted', 'loaded']) { const watch = new MutationObserver(() => { if (document.documentElement.classList.contains(name)) { at(name); watch.disconnect(); } }); watch.observe(document.documentElement, { attributeFilter: ['class'] }); }
      // A film that waits for its data freezes. That never happens, because it's shown when all of it is here.
      for (const film of box.querySelectorAll('video')) film.addEventListener('waiting', () => { if (film.classList.contains('on')) at('stops'); });
    });
  });
  page.goto(address, { waitUntil: 'commit' }).catch(() => {});
  const begin = Date.now();
  for (let i = 0; Date.now() - begin < long * 1000; i++) {
    await wait(Math.max(0, begin + (i + 1) * 4000 - Date.now()));
    if (out) await page.screenshot({ path: `${out}/${size}-${line}-${String((i + 1) * 4).padStart(3, '0')}.jpg`, type: 'jpeg', quality: 60, timeout: 8000 }).catch(() => {});
  }
  const { marks, tasks, motion } = await page.evaluate(() => slow);
  console.log(`\n${size} ${line}: ${JSON.stringify(marks)}\n  long tasks: ${tasks.filter(([, ms]) => ms > 80).map(([at, ms]) => `${ms}@${at}`).join(' ') || 'none'}\n  motion: ${motion.join(', ')}`);
  for (const { name, from, to, size: bytes } of files.values()) console.log(`  ${from.toFixed(1).padStart(5)} to ${to ? to.toFixed(1).padStart(5) : ' ... '} s ${String(Math.round(bytes / 1024)).padStart(5)} KB  ${name}`);
  for (const text of said) console.log('  ' + text);
  await context.close();
}
(async () => { const browser = await chromium.launch({ executablePath: exe, args: gpu }); await Promise.all(sizes.split(',').flatMap(size => lines.split(',').map(line => run(browser, size, line)))); await browser.close(); })();
