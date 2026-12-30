// SPDX-License-Identifier: GPL-3.0-or-later
// Does a swipe to the side do what it should, in the tour and in "What else it does"? And does everything else stay as it was?
//   node tools/swipe.cjs [ENGINE] [SIZES] [CASES] [OUT]      node tools/swipe.cjs webkit 390x664t tour out/swipe
// CASES: tour, simple (before the tour is here), more, pick (after each choice the picture is in view: beside the list if the
//        window is wider than high, else in the middle). In chromium the finger is a real one, the other two get the events of one.
const playwright = require('playwright-core'), { exe, gpu } = require('./browser.cjs'), { mkdirSync } = require('node:fs');
const [engine = 'chromium', sizes = '390x664t,844x390t,820x1180t,1180x820t', cases = 'tour,simple,more,pick', out = ''] = process.argv.slice(2);
const address = process.env.ADDRESS || 'http://127.0.0.1:8791/page/', wait = ms => new Promise(done => setTimeout(done, ms)), faults = [];
if (out) mkdirSync(out, { recursive: true });

async function run(browser, size, what) {
  const [width, height] = size.replace('t', '').split('x').map(Number), bad = text => faults.push(`${engine} ${size} ${what}: ${text}`);
  const context = await browser.newContext({ viewport: { width, height }, ...engine !== 'firefox' && { hasTouch: true, isMobile: true } }), page = (context.setDefaultTimeout(9000), await context.newPage()), session = engine === 'chromium' && await context.newCDPSession(page);
  page.on('pageerror', error => bad('error ' + error.message));
  const send = (type, x, y) => session ? session.send('Input.dispatchTouchEvent', { type: { down: 'touchStart', move: 'touchMove', up: 'touchEnd' }[type], touchPoints: type === 'up' ? [] : [{ x, y }] })
    : page.evaluate(([type, x, y]) => { const at = type === 'down' ? window.under = document.elementFromPoint(x, y) : window.under; at.dispatchEvent(new PointerEvent('pointer' + type, { bubbles: true, isPrimary: true, pointerId: 7, pointerType: 'touch', clientX: x, clientY: y })); }, [type, x, y]);
  // ms: how long the way takes
  const drag = async ([x, y], [dx, dy], { ms = 160, parts = 8, during } = {}) => {
    await send('down', x, y); for (let i = 1; i <= parts; i++) { await wait(ms / parts); await send('move', x + dx * i / parts, y + dy * i / parts); }
    const seen = during && await page.evaluate(during); if (during && out) await page.screenshot({ path: `${out}/${engine}-${size}-${what}-held.png` });
    await send('up', x + dx, y + dy); return seen;
  };
  const near = Math.min(150, width * .4), left = [-near, 6], right = [near, -5];
  try {
    if (what === 'pick') {
      await page.goto(address); await page.waitForFunction(() => document.documentElement.classList.contains('moves')); await wait(400);
      const press = async spot => { await spot.scrollIntoViewIfNeeded(); /* Above the button Top */ await spot.evaluate(el => scrollBy({ top: Math.max(0, el.getBoundingClientRect().bottom - innerHeight + 64), behavior: 'instant' })); await wait(60); await (engine === 'firefox' ? spot.click() : spot.tap()); await wait(750); };
      const heads = page.locator('.group h3 button'), count = await heads.count();
      for (let i = 0; i < count; i++) {
        // The first group is open already, and its name is no button then.
        if (i) await press(heads.nth(i)); const tabs = page.locator('.choices:not([hidden]) [role=tab]'), many = await tabs.count(), listed = many > 1, name = await heads.nth(i).textContent();
        if (listed) { const box = await tabs.first().boundingBox(), covered = await page.evaluate(([x, y]) => !document.elementFromPoint(x, y)?.closest('[role=tab]'), [box.x + 12, box.y + box.height / 2]); if (i && (covered || box.y < 0 || box.y + box.height > height)) bad(`${name}: its first choice is out of view at ${Math.round(box.y)}`); }
        for (const at of listed ? [many - 1, 0] : [null]) {
          if (at !== null) await press(tabs.nth(at));
          const now = await page.evaluate(() => { const pane = document.querySelector('.pane').getBoundingClientRect(), all = document.querySelector('.view').getBoundingClientRect(), list = document.querySelector('.groups').getBoundingClientRect(); return { seen: (Math.min(all.bottom, innerHeight) - Math.max(all.top, 0)) / all.height, beside: pane.left >= list.right, off: Math.abs((pane.left + pane.right) / 2 - document.documentElement.clientWidth / 2), wide: Math.round(pane.width) }; });
          if (now.seen < .96) bad(`${name}, choice ${at}: ${Math.round(now.seen * 100)} % of the picture and its line are in view`);
          if (now.beside !== (width / height >= 1.08)) bad(`${name}: the picture is ${now.beside ? 'beside' : 'above'} the list`);
          if (!now.beside && now.off > 1) bad(`${name}: the picture is ${Math.round(now.off)} px off the middle`);
          if (out && i === 3 && at) await page.screenshot({ path: `${out}/${engine}-${size}-${what}.png` });
        }
      }
      return;
    }
    if (what === 'more') {
      await page.goto(address); await page.waitForFunction(() => document.documentElement.classList.contains('moves')); await wait(500);
      const at = () => page.evaluate(() => {
        const box = el => { const { top, bottom, left, right } = el.getBoundingClientRect(); return { top, bottom, left, right }; }, view = document.querySelector('.view'), head = document.querySelector('.group h3 [aria-expanded=true]'), tab = [...document.querySelectorAll('.choices:not([hidden]) [aria-selected=true]')][0];
        return { group: head.textContent, tab: tab.textContent, picture: [...view.querySelectorAll('.pane img')].at(-1).getAttribute('src').split('/').pop(), say: view.querySelector('figcaption').textContent, view: box(view), head: box(head), choice: tab.checkVisibility() ? box(tab) : box(head), sticky: getComputedStyle(view).position === 'sticky', y: scrollY, x: scrollX, off: document.querySelector('.pane').style.getPropertyValue('--off'), high: innerHeight };
      });
      await page.evaluate(() => { const box = document.querySelector('.view .pane').getBoundingClientRect(); scrollTo({ top: scrollY + box.top - 14, behavior: 'instant' }); }); await wait(600);
      const middle = async () => { const { view } = await at(); return [(view.left + view.right) / 2, Math.max(60, Math.min(height - 60, (view.top + view.bottom) / 2))]; };
      const all = await page.evaluate(() => [...document.querySelectorAll('.group')].flatMap(group => [...group.querySelectorAll('[role=tab]')].map(tab => group.querySelector('h3').textContent + ' / ' + tab.textContent))), name = ({ group, tab }) => group + ' / ' + tab;
      await drag(await middle(), right); await wait(700); let now = await at(); if (name(now) !== all[0]) bad(`a swipe back from the first picture leads to ${name(now)}`);
      const held = await drag(await middle(), left, { during: () => document.querySelector('.pane').style.getPropertyValue('--off') }); if (!(parseFloat(held) < -20)) bad(`the picture doesn't follow the finger (${held})`);
      await wait(900); now = await at(); if (name(now) !== all[1]) bad(`the first swipe leads to ${name(now)}`); if (parseFloat(now.off)) bad(`the picture stays at ${now.off}`);
      if (out) await page.screenshot({ path: `${out}/${engine}-${size}-${what}-second.png` });
      for (let i = 2; i < all.length; i++) {
        await drag(await middle(), left, { ms: 90 }); await wait(620); now = await at();
        if (name(now) !== all[i]) { bad(`swipe ${i} leads to ${name(now)}, wanted ${all[i]}`); break; }
        if (now.x) bad('the page moves sideways');
        if (now.sticky) { const roof = now.view.left < now.head.right ? now.view.bottom : 0; if (now.choice.top < roof - 9 || /* a button has 9 px of air above its words */ now.choice.bottom > now.high + 2) bad(`${all[i]}: its button is out of view (${Math.round(now.choice.top)} to ${Math.round(now.choice.bottom)}, from ${Math.round(roof)} to ${now.high})`); }
        if (now.view.top < -now.high * .5 || now.view.bottom > now.high * 1.6) bad(`${all[i]}: the picture is out of view`);
      }
      if (out) await page.screenshot({ path: `${out}/${engine}-${size}-${what}-last.png` });
      await drag(await middle(), left); await wait(600); now = await at(); if (name(now) !== all.at(-1)) bad(`a swipe on from the last picture leads to ${name(now)}`);
      await drag(await middle(), right); await wait(700); now = await at(); if (name(now) !== all.at(-2)) bad(`a swipe back leads to ${name(now)}, wanted ${all.at(-2)}`);
      if (session) { const before = await at(); await drag([width / 2, height * .6], [8, -140]); await wait(700); now = await at(); if (name(now) !== name(before)) bad('a finger that scrolls changes the picture'); if (Math.abs(now.y - before.y) < 40) bad('a finger no longer scrolls the page'); }
      return;
    }
    // The skin of the fox is the last thing the tour waits for.
    let let_go; const gate = new Promise(done => { let_go = done; }); if (what === 'simple') await page.route(/folded-tail/, async route => { await gate; await route.continue().catch(() => {}); });
    await page.goto(address); if (what === 'tour') await page.waitForFunction(() => document.documentElement.classList.contains('moves')); await wait(900);
    const state = () => page.evaluate(() => { const y = innerHeight / 2, heads = [...document.querySelectorAll('.scene')].filter(scene => scene.getBoundingClientRect().top < y); return { scene: document.documentElement.classList.contains('moves') ? document.querySelector('.scene.on').id : heads.at(-1).id, plays: document.querySelector('.onward').dataset.is === 'pause', pull: parseFloat(document.querySelector('.take').style.getPropertyValue('--pull') || 0), x: scrollX }; });
    const expect = async (name, scene, plays) => { const now = await state(); if (now.scene !== scene) bad(`${name}: at ${now.scene}, wanted ${scene}`); if (plays !== undefined && now.plays !== plays) bad(`${name}: the tour ${now.plays ? 'plays' : 'rests'}`); if (now.pull) bad(`${name}: the words stay ${now.pull} px away`); if (now.x) bad(`${name}: the page moves sideways`); };
    const spot = [width * .55, height * .45];
    await drag(spot, right); await wait(500); await expect('back from the first screen', 'top');
    await drag(spot, left); await wait(1100); await expect('a swipe from the top', 'kept', what === 'tour' ? true : undefined);
    if (what === 'simple') {
      await drag(spot, left); await wait(1100); await expect('the second swipe', 'find'); await drag(spot, right); await wait(1100); await expect('back', 'kept');
      let_go(); await page.waitForFunction(() => document.documentElement.classList.contains('moves'), null, { timeout: 9000 }); await wait(900); await expect('the tour is here', 'kept', false); return;
    }
    const held = await drag(spot, left, { during: () => [parseFloat(getComputedStyle(document.querySelector('.live')).translate), parseFloat(getComputedStyle(document.querySelector('.scene.here>.say')).translate)] });
    if (!(held[0] < -20 && held[1] < -20)) bad(`the window and the words don't follow the finger (${held})`);
    await wait(900); await expect('the second swipe', 'find', false);
    await drag(spot, right); await wait(900); await expect('back', 'kept', false);
    await drag(spot, [-34, 2], { ms: 420 }); await wait(500); await expect('a short, slow one', 'kept');
    await drag(spot, [-34, 2], { ms: 40, parts: 3 }); await wait(900); await expect('a flick', 'find');
    await drag([8, height * .45], right); await wait(500); await expect('from the edge of the screen', 'find');
    const line = await page.evaluate(() => { const box = document.querySelector('.line .way').getBoundingClientRect(); return [box.left + box.width * .7, box.top + box.height / 2]; });
    await drag(line, left); await wait(500); await expect('along the line of scenes', 'find');
    if (session) { await drag(spot, [12, -height * .3]); await wait(1500); await expect('a finger that scrolls', 'filter'); await page.touchscreen.tap(...spot); await wait(300); await expect('a tap', 'filter'); }
    await page.evaluate(() => document.querySelector('.line a[href="#customize"]').click()); await wait(900); await drag(spot, left); await wait(900); await expect('to the last scene', 'enjoy'); await drag(spot, left); await wait(700); await expect('on from the last scene', 'enjoy');
    const names = await page.evaluate(() => [...document.querySelectorAll('.scene')].map(scene => scene.id)).then(all => all.filter(id => id !== 'enjoy').reverse());
    for (const id of names) { await drag(spot, right, { ms: 80 }); await wait(420); const now = await state(); if (now.scene !== id) { bad(`back to ${id}: at ${now.scene}`); break; } }
  } catch (error) { bad('stopped: ' + error.message.split('\n').filter((line, i) => !i || line.includes('intercept')).slice(0, 2).join(' ')); } finally { await context.close(); }
}
(async () => {
  const browser = await playwright[engine].launch(engine === 'chromium' ? { executablePath: exe, args: gpu } : {}), left = sizes.split(',').flatMap(size => cases.split(',').map(what => [size, what]));
  await Promise.all([0, 1, 2].map(async () => { while (left.length) await run(browser, ...left.shift()); })); await browser.close();
  console.log(faults.join('\n') || `${engine} ${sizes}, ${cases}: no faults`); process.exit(faults.length ? 1 : 0);
})();
