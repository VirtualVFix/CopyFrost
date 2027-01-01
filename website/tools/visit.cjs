// SPDX-License-Identifier: GPL-3.0-or-later
// Goes through every page as a visitor: scrolls, presses every tab and choice, opens the help pages, and lists what failed to load,
// errors of scripts, broken pictures, requests to other places and pages that are too wide.
//   node tools/visit.cjs [ENGINE] [SIZES] [ADDRESS]      node tools/visit.cjs chromium 1440x900,390x664t
// ENGINE is chromium, webkit or firefox. t after a size means a touch screen.
const pw = require('playwright-core'), { exe, gpu, steady } = require('./browser.cjs');
const [engine = 'chromium', sizes = '1440x900,390x664t', address = process.env.ADDRESS || 'http://127.0.0.1:8791/page/'] = process.argv.slice(2);
const wait = ms => new Promise(done => setTimeout(done, ms));

async function visit(browser, size) {
  const touch = size.endsWith('t'), [width, height] = size.replace('t', '').split('x').map(Number);
  const context = await steady(await browser.newContext({ viewport: { width, height }, hasTouch: touch, ...(engine === 'firefox' ? {} : { isMobile: touch }) })), page = await context.newPage();
  const bad = new Set(), asked = new Set(), origin = new URL(address).origin;
  page.on('response', reply => { asked.add(reply.url()); if (reply.status() >= 400) bad.add(`${reply.status()} ${reply.url()}`); });
  page.on('requestfailed', request => { const why = request.failure()?.errorText || ''; if (!/abort|cancel/i.test(why)) bad.add(`did not load: ${request.url()} ${why}`); });
  page.on('pageerror', error => bad.add('error: ' + error.message));
  page.on('console', message => { if (message.type() === 'error') bad.add('console: ' + message.text()); });
  await page.goto(address);
  // The motion begins as a still picture. The film of its first part takes its place when it's here.
  await page.waitForFunction(() => document.querySelector('.loop.rolls') && document.documentElement.classList.contains('loaded'), null, { timeout: 25000 }).catch(() => bad.add('not everything has loaded after 25 s')); await wait(400);
  const film = await page.evaluate(() => { const box = document.querySelector('.loop'), video = box.querySelector('video.on'); return video ? `${box.dataset.part} ${video.paused && !video.ended ? 'stands still' : 'plays'}` : 'none'; });
  if (!film.endsWith('plays')) bad.add('the opening: ' + film);
  const total = await page.evaluate(() => document.documentElement.scrollHeight), step = Math.max(height * .8, total / 45);
  for (let y = 0; y < total; y += step) { await page.evaluate(y => scrollTo({ top: y, behavior: 'instant' }), y); await wait(420); }
  const pressed = await page.evaluate(async () => {
    const all = [...document.querySelectorAll('[role=tab],[role=radio],summary,.way a')].filter(el => el.getClientRects().length);
    // In one column the list goes behind the picture, and the ground of the picture fades out in its last 16 px. The words stand above that.
    const view = document.querySelector('.view'), words = document.createRange(), thin = new Set();
    for (const el of all) {
      el.scrollIntoView({ block: 'center', behavior: 'instant' }); el.click(); await new Promise(done => setTimeout(done, 260));
      const box = view.getBoundingClientRect(); words.selectNodeContents(view.querySelector('figcaption'));
      if (el.matches('.show [role=tab]') && getComputedStyle(view).position === 'sticky' && el.getBoundingClientRect().left < box.right && words.getBoundingClientRect().bottom > box.bottom - 15) thin.add(el.textContent);
    }
    return { many: all.length, thin: [...thin] };
  });
  if (pressed.thin.length) bad.add('the list shows through the words under the picture: ' + pressed.thin.join(', '));
  const wide = await page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
  if (wide > 0) bad.add(`the page is ${wide} px too wide`);
  const broken = () => page.evaluate(() => [...document.images].filter(img => img.complete && !img.naturalWidth && img.getAttribute('src')).map(img => 'broken picture: ' + img.src));
  for (const line of await broken()) bad.add(line);
  for (const name of ['tutorial.html', 'faq.html', 'privacy.html']) {
    await page.goto(address + name); await wait(500);
    await page.evaluate(async () => { for (let y = 0; y < document.documentElement.scrollHeight; y += innerHeight) { scrollTo({ top: y, behavior: 'instant' }); await new Promise(done => setTimeout(done, 120)); } });
    await wait(300); for (const line of await broken()) bad.add(`${name}: ${line}`);
  }
  for (const url of asked) if (!url.startsWith(origin) && !/^(data|blob):/.test(url)) bad.add('asks another place: ' + url);
  await context.close();
  console.log(`${engine} ${size}: ${asked.size} files, ${pressed.many} controls pressed, opening ${film}: ${bad.size ? bad.size + ' faults' : 'no faults'}`);
  for (const line of bad) console.log('  ' + line);
  return bad.size;
}

(async () => {
  const browser = await pw[engine].launch(engine === 'chromium' ? { executablePath: exe, args: gpu } : {});
  const faults = await Promise.all(sizes.split(',').map(size => visit(browser, size)));
  await browser.close(); process.exitCode = faults.some(Boolean) ? 1 : 0;
})();
