// SPDX-License-Identifier: GPL-3.0-or-later
// The page opens as a simple one, with a still picture beside each scene, and the tour takes its place when all of it is here.
// This tool holds the tour back, does something on the simple page, lets the tour come, and looks if the visitor stays where they were.
//   node tools/swap.cjs [ENGINE] [SIZES] [CASES] [OUT]      node tools/swap.cjs webkit 390x664t top,middle out/swap
// CASES: top (the first screen doesn't change), middle, below (nothing moves), play (Play the tour, pressed before the tour is here), later (the same after a scroll and a reload), early (before any
//        script is), up (Top leads to the first screen, not past the scenes), press (Top, pressed while the tour comes), swipe (one scroll with a wheel),
//        turn (a phone is turned in a section, in the tour and on the simple page), reload (in the tour and below it), broken (each script fails on its own),
//        calm (reduced motion: the simple page stays and gets its frost, fox and ice). OUT gets a picture before and after.
// In top, middle and press every frame of the change is looked at: no words of another scene, and no opening behind a later scene.
const playwright = require('playwright-core'), { exe, gpu } = require('./browser.cjs'), { mkdirSync } = require('node:fs');
const [engine = 'chromium', sizes = '1440x900,390x664t,844x390t', cases = 'top,middle,below,play,later,early,up,press,swipe,turn,reload,broken,calm', out = ''] = process.argv.slice(2);
const address = process.env.ADDRESS || 'http://127.0.0.1:8791/page/', wait = ms => new Promise(done => setTimeout(done, ms)), faults = [], left_out = [];
if (out) mkdirSync(out, { recursive: true });

// What stands in the first view, and where
const FIRST = ['.bar', '.brand', '.brand img', '.bar nav', '.bar nav a:last-child', 'h1', '.lead', '.store', '.tour', '.hint', '.hero .fine', '.pause', '.loop', '.loop .on img'];
const view = page => page.evaluate(names => ({
  moves: document.documentElement.classList.contains('moves'), y: scrollY, hash: location.hash, playing: document.querySelector('.onward')?.dataset.is === 'pause',
  scene: document.querySelector('.scene.on')?.id, words: [...document.querySelectorAll('.scene h2,.scene h1')].filter(head => { const box = head.getBoundingClientRect(); return box.top > -5 && box.top < innerHeight * .75 && head.checkVisibility({ opacityProperty: true, visibilityProperty: true }); }).map(head => head.closest('.scene').id),
  first: names.map(name => { const el = document.querySelector(name), box = el?.getBoundingClientRect(); return box?.width ? [box.left, box.top, box.width, box.height].map(Math.round).join(' ') : ''; }),
}), FIRST);

// Runs in the page: what each frame shows that belongs to another scene
const watch = () => {
  const strange = window.strange = {}, note = (what, much) => { const one = strange[what] ||= { frames: 0, much: 0 }; one.frames++; one.much = Math.max(one.much, much); };
  const look = () => {
    if (document.documentElement.classList.contains('moves')) {
      const now = document.querySelector('.scene.on')?.id;
      const others = [...document.querySelectorAll('.scene>.say')].filter(words => { const box = words.getBoundingClientRect(); return words.parentElement.id !== now && box.top < innerHeight && box.bottom > 0; }), most = Math.max(...others.map(words => +getComputedStyle(words).opacity));
      if (most > .04) note('the words of other scenes', most);
      const film = document.querySelector('.stage .loop'), much = +getComputedStyle(film).opacity; if (now !== 'top' && much > .04 && film.checkVisibility({ visibilityProperty: true })) note('the opening', much);
    }
    requestAnimationFrame(look);
  }; look();
};
async function run(browser, size, what) {
  const touch = size.endsWith('t'), [width, height] = size.replace('t', '').split('x').map(Number), phone = touch && engine !== 'firefox', name = `${engine} ${size} ${what}`;
  const context = await browser.newContext({ viewport: { width, height }, reducedMotion: what === 'calm' ? 'reduce' : 'no-preference', ...phone && { hasTouch: true, isMobile: true } }), page = (context.setDefaultTimeout(8000), await context.newPage()), errors = [], bad = text => faults.push(`${name}: ${text}`);
  const shot = async when => { if (out) await page.screenshot({ path: `${out}/${engine}-${size}-${what}-${when}.png` }); };
  page.on('pageerror', error => errors.push(error.message));
  // The skin of the fox is the last thing the tour waits for.
  let let_go, gate = new Promise(done => { let_go = done; }), hold = () => page.route(/folded-tail/, async route => { await gate; await route.continue().catch(() => {}); });
  const tour = () => page.waitForFunction(() => document.documentElement.classList.contains('moves'), null, { timeout: 9000 }).then(() => true, () => false);
  const open = async (hash = '') => { await page.goto(address + hash); await wait(900); };
  const come = async () => { let_go(); if (!await tour()) bad('the tour never comes'); await wait(700); };
  const clean = async () => { for (const [thing, { frames, much }] of Object.entries(await page.evaluate(() => strange))) bad(`${thing} can be seen for ${frames} frames of the change, up to ${Math.round(much * 100)} %`); };
  try {
    if (what === 'top') {
      await hold(); await open(); const before = await view(page); await page.evaluate(() => document.querySelector('.pause').click()); await wait(200); await shot('1');
      if (before.moves) bad('the tour is there at once');
      await page.evaluate(watch); await come(); await clean(); const after = await view(page); await shot('2');
      FIRST.forEach((item, i) => { if (before.first[i] !== after.first[i]) bad(`${item} moves from ${before.first[i] || 'nowhere'} to ${after.first[i] || 'nowhere'}`); });
      if (after.y) bad('the page has scrolled');
    }
    if (what === 'middle') {
      await hold(); await open(); await page.evaluate(() => { document.querySelector('#transform').scrollIntoView(); }); await wait(700); await page.evaluate(() => scrollBy(0, -60)); await wait(900); const before = await view(page); await shot('1');
      if (!before.words.includes('transform')) bad(`the simple page shows ${before.words}`);
      const [picture] = await page.evaluate(() => [...document.querySelectorAll('#transform .still img')].map(image => image.complete && image.naturalWidth > 100)); if (!picture) bad('its picture is missing');
      await page.evaluate(watch); await come(); await clean(); await wait(900); const after = await view(page); await shot('2');
      if (after.scene !== 'transform' || !after.words.includes('transform')) bad(`the tour stands at ${after.scene} and shows ${after.words}`);
      if (after.playing) bad('the tour goes on by itself');
    }
    if (what === 'below') {
      await hold(); await open(); const at = () => page.evaluate(() => document.querySelector('#support').getBoundingClientRect().top - innerHeight / 2);
      await page.evaluate(() => scrollTo({ top: document.querySelector('#support').getBoundingClientRect().top + scrollY - innerHeight / 2, behavior: 'instant' })); await wait(1200);
      const before = await at(); await shot('1'); await come(); const after = await at(); await shot('2');
      if (Math.abs(before - after) > 2) bad(`the page moves by ${Math.round(after - before)} px`);
    }
    if (what === 'play') {
      await hold(); await open(); await (phone ? page.tap('.tour') : page.click('.tour')); await wait(500); const before = await view(page); await shot('1');
      if (!before.words.includes('kept')) bad(`the press leads to ${before.words}`);
      await come(); const after = await view(page); await shot('2');
      if (after.scene !== 'kept' || !after.playing) bad(`after the press the tour stands at ${after.scene} and ${after.playing ? 'plays' : 'rests'}`);
    }
    if (what === 'later') {
      // Whoever has looked around first, or has reloaded the page, and then presses Play the tour.
      await hold(); await open(); await page.evaluate(() => scrollTo({ top: 1500, behavior: 'instant' })); await wait(700);
      for (const first of ['', 'after a reload, ']) {
        if (first) { await page.evaluate(() => scrollTo({ top: 1500, behavior: 'instant' })); await wait(700); await page.reload(); await wait(1000); }
        await page.evaluate(() => document.querySelector('.to-top').click()); await wait(700); await (phone ? page.tap('.tour') : page.click('.tour')); await wait(2300);
      }
      await come(); const after = await view(page); if (after.scene !== 'kept' || !after.playing) bad(`a press on Play after a scroll and a reload: the tour stands at ${after.scene} and ${after.playing ? 'plays' : 'rests'}`);
    }
    if (what === 'early') {
      // The press comes before any script is here.
      let run; const scripts = new Promise(done => { run = done; }); await page.route(/\.js$/, async route => { await scripts; await route.continue().catch(() => {}); });
      page.goto(address).catch(() => {}); await wait(900); await (phone ? page.tap('.tour') : page.click('.tour', { noWaitAfter: true })); await wait(400); const before = await view(page); await shot('1');
      if (!before.words.includes('kept')) bad(`the press leads to ${before.words}`);
      run(); await come(); const after = await view(page); await shot('2');
      if (after.scene !== 'kept' || !after.playing) bad(`after the press the tour stands at ${after.scene} and ${after.playing ? 'plays' : 'rests'}`);
    }
    if (what === 'up') for (const from of ['#edit', '#support']) {
      await hold(); await open(); await page.evaluate(name => document.querySelector(name).scrollIntoView({ behavior: 'instant' }), from); await wait(600); await shot(from.slice(1));
      const seen = await page.evaluate(() => new Promise(done => {
        const seen = new Set(), begun = performance.now(), start = scrollY; document.querySelector('.to-top').click();
        (function look() { if (scrollY !== start) for (const head of document.querySelectorAll('h1,h2')) { const box = head.getBoundingClientRect(); if (box.bottom > 0 && box.top < innerHeight) seen.add(head.closest('[id]').id); } if (performance.now() - begun < 1500) requestAnimationFrame(look); else done([...seen]); })();
      }));
      if (seen.join() !== 'top') bad(`Top from ${from} shows ${seen}`); if (await page.evaluate(() => scrollY)) bad(`Top from ${from} doesn't reach the first screen`);
    }
    if (what === 'press') for (const late of [0, 150, 350]) {
      await page.unrouteAll(); await page.goto('about:blank'); gate = new Promise(done => { let_go = done; });
      await hold(); await open(); await page.evaluate(() => document.querySelector('#edit').scrollIntoView({ behavior: 'instant' })); await wait(900); const { x, y, width: w, height: h } = await page.locator('.to-top').boundingBox();
      await page.evaluate(watch); let_go(); await tour(); await wait(late); await clean(); await (phone ? page.touchscreen.tap(x + w / 2, y + h / 2) : page.mouse.click(x + w / 2, y + h / 2)); await wait(1500);
      // Without a screen Firefox draws about 10 pictures a second, so the words take longer there.
      await page.waitForFunction(() => +getComputedStyle(document.querySelector('#top .say')).opacity > .9, null, { timeout: 7500 }).catch(() => {});
      const after = await view(page); if (after.y || !after.words.includes('top')) bad(`Top, pressed ${late} ms after the tour came, leads to ${after.scene} at ${after.y} px and shows ${after.words}`);
    }
    if (what === 'calm') {
      await open(); if (!await page.waitForFunction(() => document.documentElement.classList.contains('loaded'), null, { timeout: 9000 }).then(() => true, () => false)) bad('it never loads to the end');
      const { moves, words } = await view(page); if (moves || !words.includes('top')) bad('the tour comes');
      const there = await page.evaluate(async () => { document.querySelector('.ice').scrollIntoView({ block: 'center', behavior: 'instant' }); await new Promise(done => setTimeout(done, 1500)); return [...document.querySelectorAll('.ice canvas')].some(canvas => canvas.width > 100) && !!document.querySelector('.ice .pup'); });
      if (!there) bad('the ice has no snow or no fox'); await shot('1');
    }
    if (what === 'swipe') {
      // Whoever scrolls from the top starts the tour, on the simple page as well. Whoever goes on scrolling doesn't.
      if (phone) { left_out.push(`${size} ${what}`); return; }
      await hold(); await open(); await page.mouse.move(width / 2, height / 2); for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, height / 6); await wait(16); } await wait(400);
      await come(); const after = await view(page); if (!after.playing || after.scene !== 'kept') bad(`after one swipe the tour stands at ${after.scene} and ${after.playing ? 'plays' : 'rests'}`);
    }
    if (what === 'turn') {
      // What stands in the middle is still in the window when it has another width, and again when it's turned back.
      const top = name => page.evaluate(name => { const box = document.querySelector(name).getBoundingClientRect(); return Math.round((box.top + Math.min(box.height, 60) / 2) / innerHeight * 100); }, name);
      const turned = async name => { for (const [side, now] of [['', { width: height, height: width }], [' and back', { width, height }]]) { await page.setViewportSize(now); await wait(700); const place = await top(name); if (place < 0 || place > 100) bad(`${name} is at ${place} % of the window after it was turned${side}`); } };
      const go = name => page.evaluate(name => { const box = document.querySelector(name).getBoundingClientRect(); scrollTo({ top: scrollY + box.top - innerHeight * .45, behavior: 'instant' }); }, name);
      await hold(); await open(); await go('#transform h2'); await wait(700); await turned('#transform h2'); await come();
      await page.evaluate(() => document.querySelector('.line a[href="#edit"]').click()); await wait(1200); await turned('#edit h2'); const after = await view(page); if (after.scene !== 'edit') bad(`the turned tour stands at ${after.scene}`);
      for (const name of ['.view .pane', '.ice>div:nth-child(2)', '#support']) { await go(name); await wait(700); await turned(name); }
    }
    if (what === 'reload') {
      await hold(); await open(); await page.evaluate(() => document.querySelector('#edit').scrollIntoView({ behavior: 'instant' })); await wait(900);
      // It was a race once, so it's done some times.
      for (let i = 0; i < 6; i++) { await page.reload(); await wait(700); const simple = await view(page); if (simple.moves || !simple.words.includes('edit')) bad(`reload ${i + 1} in Edit on the simple page shows ${simple.words}`); }
      let_go(); await page.unrouteAll(); await page.goto('about:blank');
      await open(); await tour(); await page.evaluate(() => document.querySelector('.line a[href="#edit"]').click()); await wait(1200); await page.reload(); if (!await tour()) bad('the tour never comes'); await wait(1500);
      const again = await view(page); if (again.scene !== 'edit' || !again.words.includes('edit')) bad(`a reload in Edit leads to ${again.scene} and shows ${again.words}`);
      const at = () => page.evaluate(() => Math.round(document.querySelector('#more').getBoundingClientRect().top));
      await page.evaluate(() => document.querySelector('.bar a[href="#support"]').click()); await wait(2600); await page.evaluate(() => scrollBy({ top: -300, behavior: 'instant' })); await wait(900); const before = await at();
      await page.reload(); await tour(); await wait(1500); const after = await at(); /* The rows of ice grow by a few pixels when the fox comes. */ if (Math.abs(before - after) > 10) bad(`a reload below the tour moves the page by ${after - before} px`);
    }
    if (what === 'broken') for (const file of ['window.js', 'menu.js', 'flow.js', 'opening.js', 'later.js', 'take.js', 'top.js']) {
      await page.unrouteAll(); await page.route('**/' + file, route => route.fulfill({ status: 404, body: '' })); await page.goto('about:blank'); await open(); await wait(700);
      const start = await view(page); if (start.moves !== (file === 'top.js') || !start.words.includes('top')) bad(`without ${file} the first screen shows ${start.words}, the tour is ${start.moves ? 'on' : 'off'}`);
      if (file !== 'top.js') { await page.click('.tour'); await wait(900); const next = await view(page); if (!next.words.includes('kept')) bad(`without ${file} Play the tour leads to ${next.words}`); const seen = await page.evaluate(() => document.querySelector('#kept .still img').naturalWidth > 100); if (!seen) bad(`without ${file} the picture is missing`); }
      errors.length = 0;
    }
    if (errors.length) bad('error ' + errors[0]);
  } catch (error) { bad('stopped: ' + error.message.split('\n')[0]); } finally { let_go(); await context.close(); }
}
(async () => {
  const browser = await playwright[engine].launch(engine === 'chromium' ? { executablePath: exe, args: gpu } : {}), left = sizes.split(',').flatMap(size => cases.split(',').map(what => [size, what]));
  await Promise.all([0, 1, 2].map(async () => { while (left.length) await run(browser, ...left.shift()); })); await browser.close();
  console.log(faults.join('\n') || `${engine} ${sizes}, ${cases}: no faults`); if (left_out.length) console.log(`not done, because they need a mouse: ${left_out.join(', ')}`); process.exit(faults.length ? 1 : 0);
})();
