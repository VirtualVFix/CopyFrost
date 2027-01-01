// SPDX-License-Identifier: GPL-3.0-or-later
// The page opens as a simple version of itself. early: no script is here, a scene is a small still picture. posing: the tour is
// there and shows slides. runs: it moves. This tool holds the next step back, does something, lets the step come, and looks if the
// visitor stays where they were.
//   node tools/swap.cjs [ENGINE] [SIZES] [CASES] [OUT]      node tools/swap.cjs webkit 390x664t top,middle out/swap
// CASES: top (the first screen doesn't change), middle (a scene), below (nothing moves), play (Play the tour, pressed while it shows slides), later (the same after a scroll and a reload),
//        early (Play and Pause, pressed before any script is here), moved (a name, the address, Play or the keys before the scripts, and then another place), soon (a reload and a turn of the phone before the scripts), steps (Customize, whose pictures come slowly), up (Top leads to the first screen, not past the scenes), press (Top, pressed while the tour begins to move),
//        swipe (one scroll with a wheel), turn (a phone is turned in a section and in the tour), reload (in the tour and below it), broken (each script is missing once, and the pictures of the melting ice),
//        frost (the ferns on the buttons come in two halves, and the button of the first screen freezes when it can be seen),
//        motion (the parts of the motion follow each other, and no frame of it is empty), film (the motion is here for whoever comes back up),
//        line (nothing takes the line from it when they come back early),
//        stuck (a film that stops on the way doesn't hold back the rest of the page), away (whoever opens Privacy doesn't load the film),
//        calm (reduced motion: the scenes stay below each other, with frost, fox and ice), simple (what ?simple and ?style=simplify in the address do),
//        style (each style comes by the address, snow by the date, too, each loads its own scripts and changes nothing but them, the line is drawn on every ground, and
//        a line in the address takes what lies on the ice away),
//        caps (snow, water and frost leave a button under the pointer, the focus or a finger, come back after it, and never lie on a word or on the chosen one; water
//        that has run off stays away for a moment, and the chosen one's runs off; wet buttons mist over and never freeze; light snow follows the round corners),
//        heat (the frost and the mist go first where the pointer or the finger is, and from the middle for the keyboard),
//        ice (on each kind of ice, from the melted to the oldest, her steps are easy to see, the words are easy to read, and a young row looks unlike an old one; with
//        light snow or water on it, too; the words on the buttons are easy to read in each style; and the fox has one size on the line and on the rows),
//        clock (no script draws the same thing twice in one picture, or the page gets slower the longer it's open),
//        corner (Top leaves with the line of the tour, and the button comes to the corner when the line is gone),
//        tread (the snow on Top, also the light one, gives way under the fox, flies when she runs, comes back, and is gone while the button is warm),
//        over (the little snow of light-snow and the water of wet give way to the fox, fly and come to rest, and cost nothing while she sleeps out of view; the water
//        on the buttons still runs after minutes),
//        perch (the fox is on Top only where she is neither on the line nor on the rows, she never lies in the way of the button, and all that she does fits on it),
//        season (the clock window of the seasons: at the top right at every width, its name and what it tells, a change by itself that leaves the page and the tour
//        where they are and waits while the page is hidden or scrolled, clicks and keys, reduced motion, a change without a network, what the browser keeps, and no
//        window without its scripts; the window is small and shows one sign, an open page goes on through the ring over midnight, beside another tab and after the
//        clock is set back, the name goes away after a tap, the disc turns by hand,
//        the rows have no more watchers after three rounds, the page follows a click before everything is loaded, a press over the
//        end of a season turns on by one, a tab that is behind writes nothing over a newer season, and a screen reader hears only what is done here). OUT gets a picture before and after, but not from Firefox,
//        turns (twice around the ring by clicks, and once by itself: after each change the buttons, the line, the rows and the fox are as on a page that was
//        loaded in that style, nothing piles up, and each script is asked for once),
//        store (the small fox on the store button of the first screen: she climbs up, walks, covers no words, reacts to frost, snow, water and the season, and is the
//        only small fox in every picture),
//        round (in snow and light-snow, at rest and without her: the snow lies on the round corners of the buttons, with no air under it and little past their sides).
// In top, middle, play and press every frame of the change is looked at: no words of another scene, no opening behind a later scene, no empty stage.
const playwright = require('playwright-core'), { exe, gpu, steady } = require('./browser.cjs'), { mkdirSync } = require('node:fs'), http = require('node:http');
const ALL = 'top,middle,below,play,later,early,moved,soon,steps,up,press,swipe,turn,reload,broken,frost,motion,film,line,stuck,away,calm,simple,style,caps,heat,ice,clock,corner,tread,over,perch,season,turns,store,round';
const [engine = 'chromium', sizes = '1440x900,390x664t,844x390t', cases = ALL, out = ''] = process.argv.slice(2);
const FILM = /video\/opening\/[a-z-]+\.mp4/, address = process.env.ADDRESS || 'http://127.0.0.1:8791/page/', wait = ms => new Promise(done => setTimeout(done, ms)), faults = [], left_out = [];
if (out) mkdirSync(out, { recursive: true });

// What stands in the first view, and where
const FIRST = ['.bar', '.brand', '.brand img', '.bar nav', '.bar nav a:last-child', 'h1', '.lead', '.store', '.tour', '.hint', '.hero .fine', '.pause', '.loop', '.loop img'];
const view = page => page.evaluate(names => ({
  is: ['early', 'posing', 'runs'].find(name => document.documentElement.classList.contains(name)) || 'below each other', y: scrollY, playing: document.querySelector('.onward')?.dataset.is === 'pause',
  scene: document.querySelector('.scene.on')?.id, words: [...document.querySelectorAll('.scene h2,.scene h1')].filter(head => { const box = head.getBoundingClientRect(); return box.top > -5 && box.top < innerHeight * .75 && head.checkVisibility({ opacityProperty: true, visibilityProperty: true }); }).map(head => head.closest('.scene').id),
  first: names.map(name => { const el = document.querySelector(name), box = el?.getBoundingClientRect(); return box?.width ? [box.left, box.top, box.width, box.height].map(Math.round).join(' ') : ''; }),
  done: parseFloat(document.querySelector('.line').style.getPropertyValue('--done')) || 0,
}), FIRST);

// Runs in the page: what each frame shows that belongs to another scene, or doesn't show at all
const watch = () => {
  const strange = window.strange = {}, note = (what, much) => { const one = strange[what] ||= { frames: 0, much: 0 }; one.frames++; one.much = Math.max(one.much, much); };
  const clear = el => el && el.checkVisibility({ visibilityProperty: true }) ? +getComputedStyle(el).opacity : 0;
  const look = () => {
    if (document.documentElement.classList.contains('moves')) {
      const now = document.querySelector('.scene.on')?.id;
      const others = [...document.querySelectorAll('.scene>.say')].filter(words => { const box = words.getBoundingClientRect(); return words.parentElement.id !== now && box.top < innerHeight && box.bottom > 0; }), most = Math.max(...others.map(words => +getComputedStyle(words).opacity));
      if (most > .04) note('the words of other scenes', most);
      const much = clear(document.querySelector('.stage .loop')); if (now !== 'top' && much > .04) note('the opening', much);
      // One picture may fade into the next, but something is always there.
      const empty = [...document.querySelectorAll('.live:not(.gone),.gone,.here>.still,.still.last')].reduce((left, el) => left * (1 - clear(el)), 1);
      if (now !== 'top' && empty > .4) note('an empty stage', empty);
      // A step of the setup without its picture is a dark window.
      const sheet = [...document.querySelectorAll('.sheets>div')].filter(el => clear(el) > .5), still = 1 - clear(document.querySelector('.here>.still'));
      if (now === 'customize' && clear(document.querySelector('.sheets')) > .5 && still > .5 && !sheet.some(el => el.querySelector('img').naturalWidth)) note('an empty window', still);
    }
    requestAnimationFrame(look);
  }; look();
};
// The page as it is, but a picture stops half way until go() is called. Playwright itself can only hold back a whole file.
const halves = name => new Promise(done => {
  let go; const rest = new Promise(free => { go = free; }), from = new URL(address);
  const server = http.createServer((ask, answer) => http.get({ host: from.hostname, port: from.port, path: ask.url }, async file => {
    answer.writeHead(file.statusCode, file.headers);
    if (!ask.url.includes(name)) return file.pipe(answer);
    const all = []; for await (const part of file) all.push(part);
    const whole = Buffer.concat(all), half = whole.length >> 2; answer.write(whole.subarray(0, half)); await rest; answer.end(whole.subarray(half));
  }).on('error', () => answer.destroy()));
  server.listen(0, '127.0.0.1', () => done({ go, address: `http://127.0.0.1:${server.address().port}${from.pathname}`, close() { go(); server.closeAllConnections(); server.close(); } }));
});
// Runs in the page: how much frost lies on a button, from 0 to 1, and how much would lie on it on a fast line
const rime = spot => {
  const button = document.querySelector(spot), much = el => { const canvas = el.querySelector('canvas'); if (!canvas?.width) return 0; const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height); let sum = 0; for (let i = 3; i < data.length; i += 4) sum += data[i]; return sum / data.length * 4 / 255; };
  if (!window.twin) { twin = Object.assign(document.createElement('button'), { style: `position:fixed;left:-999px;top:0;padding:0;border:0;width:${button.offsetWidth}px;height:${button.offsetHeight}px` }); document.body.append(twin); CFRime(twin, '../shared/art/ice-bloom-dark.webp').set(true); }
  return [much(button), much(twin)];
};
// Runs in the page: the frost or the mist on a button goes. How much is left in its left, middle and right third when the first of them has lost
// half of it. Frost that only gets thinner counts, too.
const thirds = (spot, which) => new Promise(done => {
  const canvas = document.querySelector(spot).querySelector(which), ctx = canvas.getContext('2d'), end = performance.now() + 4000;
  const much = () => [0, 1, 2].map(part => { const wide = Math.floor(canvas.width / 3), { data } = ctx.getImageData(part * wide, 0, wide, canvas.height); let sum = 0; for (let i = 3; i < data.length; i += 4) sum += data[i]; return sum; }), cold = much();
  const look = () => { const now = much().map((n, i) => n / cold[i]); if (Math.min(...now) < .5 || performance.now() > end) done(now); else requestAnimationFrame(look); }; look();
});
// Runs in the page: waits until as much lies on a button as will, so nothing changes any more for a moment.
const settled = (spot, which) => new Promise(done => {
  const canvas = document.querySelector(spot).querySelector(which), end = performance.now() + 14000; let was = 0, same = 0;
  const look = () => { const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height); let sum = 0; for (let i = 3; i < data.length; i += 4) sum += data[i]; same = sum && Math.abs(sum - was) < sum * .01 ? same + 1 : 0; was = sum; if (same > 3 || performance.now() > end) done(); else setTimeout(look, 200); }; look();
});
// Runs in the page: something is drawn on the snow of a button that is in view.
const snowed = () => [...document.querySelectorAll('canvas.cap')].some(canvas => {
  const box = canvas.parentElement.getBoundingClientRect(); if (!canvas.width || !box.width || box.top < 0 || box.bottom > innerHeight) return false;
  return canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height).data.some((alpha, i) => i % 4 === 3 && alpha > 0);
});
// Runs in the page: what lies on a button. Of each its part of what lies there at rest, or would lie there. least: so much of the canvas is painted
// where snow lies or water stands. ink: the part that is, whatever it is.
const lies = (its, much = .06) => {
  // Also asked with both in one list, as page.evaluate hands them on.
  const [spot, least] = Array.isArray(its) ? its : [its, much];
  const button = document.querySelector(spot), ink = canvas => { if (!canvas?.width) return 0; const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height); let n = 0; for (let i = 3; i < data.length; i += 4) n += data[i] > 40; return n / data.length * 4; };
  // The fullest of them: where snow lay before, its empty canvas stays beside the water's.
  const on = Math.max(0, ...[...button.querySelectorAll('.cap')].map(ink));
  return { ink: on, snow: on > least, frost: !button.classList.contains('thaws') && ink(button.querySelector('canvas:not(.cap)')) > .06 };
};
// Runs in the page, for each button in view that has something lying on it: the part of its glass that is misted (mist), the part of the height that
// is clear in its clearest column (path), how much of its edge is misted (rim), if any frost is painted (frost), and how far its snow hangs in the air at the round corners (gap) and
// reaches past the button (past), in px.
const glass = () => [...document.querySelectorAll('canvas.cap')].flatMap(canvas => {
  const button = canvas.parentElement, box = button.getBoundingClientRect(), { offsetWidth: w, offsetHeight: h } = button; if (!canvas.width || !w || box.top < 0 || box.bottom > innerHeight || !button.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return [];
  // Where the canvas really is: the border of a button moves what stands in it.
  const real = canvas.getBoundingClientRect(), sharp = canvas.width / real.width, [left, up] = [box.left - real.left, box.top - real.top], { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height), at = (x, y) => data[(Math.round((y + up) * sharp) * canvas.width + Math.round((x + left) * sharp)) * 4 + 3] || 0;
  const R = parseFloat(getComputedStyle(button).borderTopLeftRadius); let rim = 1, mist = 0, n = 0, path = 0, gap = 0, past = 0;
  for (let x = R; x < w - R; x += .5) { let clear = 0, rows = 0; for (let y = 3; y < h - 3; y += .5) { rows++; n++; if (at(x, y) > 10) mist++; else clear++; } path = Math.max(path, clear / rows); }
  // rim: how much of its four edges is misted, in the weakest one
  for (const [dx, dy, x0, y0, long] of [[1, 0, R, .5, w - 2 * R], [1, 0, R, box.height - .75, w - 2 * R], [0, 1, .5, R, h - 2 * R], [0, 1, box.width - .75, R, h - 2 * R]]) { let on = 0, all = 0; for (let i = 0; i < long; i++) { all++; on += data[(Math.floor((y0 + dy * i + up) * sharp) * canvas.width + Math.floor((x0 + dx * i + left) * sharp)) * 4 + 3] > 10; } if (all) rim = Math.min(rim, on / all); }
  // Column by column, each in its middle. A spot between two columns reads the one or the other, and at a corner that is 1 px.
  for (let c = 0; c < canvas.width; c++) for (const from of [0, w]) {
    const x = (c + .5) / sharp - left, far = from ? w - x : x; if (far < -up / 2 || far >= R) continue;
    let low = -99; for (let r = Math.max(0, Math.round(sharp)); r < canvas.height && r < (up + R + 6) * sharp; r++) if (data[(r * canvas.width + c) * 4 + 3] > 150) low = (r + 1) / sharp - up; if (low === -99) continue;
    if (far < 0) past = Math.max(past, -far); else gap = Math.max(gap, R - Math.sqrt(R * R - (R - far) ** 2) - low);
  }
  const frost = button.querySelector('canvas:not(.cap)'), white = frost?.width && frost.getContext('2d').getImageData(0, 0, frost.width, frost.height).data.some((v, i) => i % 4 === 3 && v);
  return [{ words: button.textContent.trim(), chosen: button.getAttribute('aria-selected') === 'true', mist: mist / n, rim, path, gap, past, frost: !!white }];
});
// Runs in the page: the words that have snow lying in front of them, on all buttons in view. What flies past doesn't count: a point has to be
// covered in each of three looks, 0.3 s apart.
const buried = async () => {
  const covered = new Map();
  for (let look = 0; look < 3; look++) {
    if (look) await new Promise(done => setTimeout(done, 300));
    for (const canvas of document.querySelectorAll('canvas.cap')) {
      const button = canvas.parentElement, box = button.getBoundingClientRect(), at = canvas.getBoundingClientRect(), one = canvas.width / at.width; if (!canvas.width || !box.width || box.top < 0 || box.bottom > innerHeight) continue;
      const texts = document.createTreeWalker(button, NodeFilter.SHOW_TEXT), range = document.createRange(), c = canvas.getContext('2d'), points = [];
      while (texts.nextNode()) if (texts.currentNode.textContent.trim()) { range.selectNodeContents(texts.currentNode); for (const line of range.getClientRects()) {
        // A line is higher than its letters.
        const y = line.top + line.height * .2; if (line.width < 2) continue;
        const { data } = c.getImageData((line.left - at.left) * one, (y - at.top) * one, Math.max(1, line.width * one), Math.max(1, line.height * .6 * one)); for (let i = 3; i < data.length; i += 4) points.push(data[i] > 40);
      } }
      const was = covered.get(canvas); covered.set(canvas, was ? points.map((is, i) => is && was[i]) : points);
    }
  }
  return [...covered].filter(([, points]) => points.some(Boolean)).map(([canvas]) => canvas.parentElement.textContent.trim().slice(0, 24));
};
// Runs in the page: how the words look that stand on no button, on no ice and aren't the fox. Each has its place in the page as its key.
const looks = () => [...document.querySelectorAll('html,.bar :is(a,span),.hero :is(p,span,kbd,b),.scene>.say :is(p,span,kbd,b),#more :is(p,span,kbd,b),#privacy :is(p,span,b),footer :is(p,span,a)')]
  .filter(el => !el.closest('.store,.go,.to-top,.onward,.pause,.show [role=tab],.stairs')).map(el => {
    const { display, fontSize, color, marginLeft, marginRight } = getComputedStyle(el), place = []; for (let at = el; at.parentElement; at = at.parentElement) place.push([...at.parentElement.children].indexOf(at));
    const name = el === document.documentElement ? 'the page itself' : `${el.tagName.toLowerCase()} "${el.textContent.trim().slice(0, 24)}"`;
    return [place.join('.'), name, `${display} ${fontSize} ${color} ${marginLeft} ${marginRight}`];
  });
// The rows of "How long a copy stays on ice": the color of their words, the ice behind them, and the contrast where it's the weakest.
// mostly: the contrast without the 3 % of the points that are the most like the words, as the case ice measures, so a single drop or flake doesn't count.
async function rows(page) {
  const light = ([r, g, b]) => [.2126, .7152, .0722].reduce((sum, part, i) => { const c = [r, g, b][i] / 255; return sum + part * (c <= .04045 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4); }, 0), all = [];
  for (const words of await page.locator('.ice :is(dt,dd)').all()) {
    const ink = await words.evaluate(el => { el.scrollIntoView({ block: 'center', behavior: 'instant' }); const color = getComputedStyle(el).color; Object.assign(el.style, { color: 'transparent', textShadow: 'none' }); return color; });
    const picture = (await words.screenshot()).toString('base64');
    const behind = await page.evaluate(async picture => {
      const image = await createImageBitmap(new Blob([Uint8Array.from(atob(picture), c => c.charCodeAt(0))], { type: 'image/png' })), canvas = Object.assign(document.createElement('canvas'), { width: image.width, height: image.height }), c = canvas.getContext('2d');
      c.drawImage(image, 0, 0); const { data } = c.getImageData(0, 0, canvas.width, canvas.height); return Array.from({ length: data.length / 4 }, (_, i) => [data[4 * i], data[4 * i + 1], data[4 * i + 2]]);
    }, picture);
    await words.evaluate(el => el.removeAttribute('style'));
    const text = light(ink.match(/[\d.]+/g).map(Number)), under = behind.map(light).sort((a, b) => a - b), against = ice => (Math.max(text, ice) + .05) / (Math.min(text, ice) + .05);
    all.push({ words: await words.textContent(), text, ice: under[under.length >> 1], contrast: Math.min(...under.map(against)), mostly: against(under[Math.floor((under.length - 1) * (text < .2 ? .03 : .97))]) });
  }
  return all;
}
// The words of the buttons in view, each line of them: its contrast against what lies behind it, as the case ice measures, without the lightest 3 %
// of the points, or the darkest ones behind dark words. .hush takes the words out of the picture.
async function buttons(page) {
  const all = [], list = await page.evaluate(() => [...document.querySelectorAll('.store,.go,.to-top,.onward,.pause,.show [role=tab]')].map((button, i) => {
    button.dataset.n = i; const box = button.getBoundingClientRect(); return box.width && box.top >= 0 && box.bottom <= innerHeight && button.checkVisibility({ opacityProperty: true, visibilityProperty: true }) && button.contains(document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2)) ? i : -1;
  }).filter(i => i >= 0));
  for (const n of list) {
    const lines = await page.evaluate(n => {
      const button = document.querySelector(`[data-n="${n}"]`), texts = document.createTreeWalker(button, NodeFilter.SHOW_TEXT), range = document.createRange(), lines = [];
      while (texts.nextNode()) { const text = texts.currentNode, words = text.textContent.trim(); if (!words) continue; range.selectNodeContents(text); for (const box of range.getClientRects()) if (box.width > 4 && button.contains(document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2))) lines.push({ words, color: getComputedStyle(text.parentElement).color, clip: { x: box.x, y: box.y + box.height * .2, width: box.width, height: box.height * .6 } }); }
      button.classList.add('hush'); return lines;
    }, n);
    for (const { words, color, clip } of lines) {
      const behind = await page.evaluate(async picture => {
        const image = await createImageBitmap(new Blob([Uint8Array.from(atob(picture), c => c.charCodeAt(0))], { type: 'image/png' })), c = new OffscreenCanvas(image.width, image.height).getContext('2d'); c.drawImage(image, 0, 0);
        const { data } = c.getImageData(0, 0, image.width, image.height), part = v => (v /= 255) <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; return Array.from({ length: data.length / 4 }, (_, i) => .2126 * part(data[4 * i]) + .7152 * part(data[4 * i + 1]) + .0722 * part(data[4 * i + 2])).sort((a, b) => a - b);
      }, (await page.screenshot({ clip })).toString('base64'));
      const [r, g, b] = color.match(/[\d.]+/g).map(v => (v /= 255) <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4), text = .2126 * r + .7152 * g + .0722 * b, ground = behind[Math.floor((behind.length - 1) * (text < .2 ? .03 : .97))];
      all.push({ words, contrast: (Math.max(text, ground) + .05) / (Math.min(text, ground) + .05) });
    }
    await page.evaluate(n => document.querySelector(`[data-n="${n}"]`).classList.remove('hush'), n);
  }
  return all;
}
// The clock window of the seasons (seasons.js, events.js).
const RING = [['frost', 'Frost', 'ice'], ['first-snow', 'First snow', 'light-snow'], ['winter', 'Winter', 'snow'], ['last-snow', 'Last snow', 'light-snow'], ['thaw', 'Thaw', 'wet'], ['spring', 'Spring', 'wet'], ['summer', 'Summer', 'ice'], ['autumn', 'Autumn', 'ice']];
const DRESS = { ice: 'ice ', 'light-snow': 'ice snow', snow: 'snow ', wet: 'ice water' }, KEY = 'copyfrost-seasons';
const nextOf = id => RING[(RING.findIndex(([one]) => one === id) + 1) % RING.length][0], nameOf = id => RING.find(([one]) => one === id)?.[1], styleOf = id => RING.find(([one]) => one === id)?.[2];
const labelOf = id => `Season: ${nameOf(id)}. Turn to ${nameOf(nextOf(id))}`;
// Runs in the page before its scripts: which seasons it has worn, if the event season came with each, and a page that can be put out of sight.
const witness = () => {
  window.turned = []; window.events = [];
  new MutationObserver(all => { if (all.some(one => one.target === document.documentElement)) turned.push(document.documentElement.dataset.season); }).observe(document, { subtree: true, attributeFilter: ['data-season'] });
  document.addEventListener('season', () => events.push(document.documentElement.dataset.season));
  Object.defineProperty(document, 'hidden', { configurable: true, get: () => !!window.away });
  Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => window.away ? 'hidden' : 'visible' });
  // What is written into the browser, also what is taken out again, and where.
  window.written = [];
  for (const name of ['setItem', 'removeItem', 'clear']) { const real = Storage.prototype[name]; Storage.prototype[name] = function (...its) { let local; try { local = this === window.localStorage; } catch { local = false; } written.push(`${local ? 'local' : 'session'} ${name} ${its[0] ?? ''}`); return real.apply(this, its); }; }
  const cookie = Object.getOwnPropertyDescriptor(Document.prototype, 'cookie'); if (cookie) Object.defineProperty(document, 'cookie', { configurable: true, get: () => cookie.get.call(document), set(value) { written.push('cookie ' + value); cookie.set.call(document, value); } });
};
// CFOver holds a factory for the snow and one for the water. This runs before the page does and gives each factory, as it comes, to wrap.
const watched = wrap => `(wrap => {
  const box = given => { if (given.boxed) return given; for (const kind of ['snow', 'water']) { const first = given[kind]; let made;
    Object.defineProperty(given, kind, { configurable: true, enumerable: true, get: () => made, set(factory) { made = factory && (factory.watched ? factory : Object.assign(wrap(factory), { watched: true })); } }); given[kind] = first; }
    return Object.defineProperty(given, 'boxed', { value: true }); };
  let all = box({}); Object.defineProperty(window, 'CFOver', { configurable: true, get: () => all, set(given) { all = box(given); } });
})(${wrap})`;
// Runs in the page: what's wrong with where the button stands, and with the links beside it.
const misplaced = () => {
  const wrong = [], button = document.querySelector('.season-button'), wide = document.documentElement.clientWidth;
  if (!button?.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return ['there is no button'];
  const box = el => el.getBoundingClientRect(), seen = el => { const at = box(el); return el.contains(document.elementFromPoint(at.left + at.width / 2, at.top + at.height / 2)); };
  const meet = (a, b) => a.left < b.right - .5 && b.left < a.right - .5 && a.top < b.bottom - .5 && b.top < a.bottom - .5, own = box(button);
  const dial = button.querySelector('.dial').getBoundingClientRect();
  if (own.width < dial.width - .5 || own.height < dial.height - .5) wrong.push(`the button is ${Math.round(own.width)} x ${Math.round(own.height)} px, less than its window`);
  // For a finger it's what answers to it, also beyond what is seen.
  if (matchMedia('(pointer:coarse)').matches) { const x = (own.left + own.right) / 2, y = (own.top + own.bottom) / 2, its = (x, y) => button.contains(document.elementFromPoint(x, y)); let across = 0, down = 0; for (let i = -40; i <= 40; i++) { across += its(x + i, y); down += its(x, y + i); } if (across < 44 || down < 44) wrong.push(`a finger has ${across} x ${down} px for the button`); }
  if (own.left < 0 || own.right > wide || own.top < 0 || own.bottom > 110 || own.right < wide * .85) wrong.push(`the button isn't at the top right, it's at ${Math.round(own.left)} to ${Math.round(own.right)} of ${wide}, ${Math.round(own.top)} down`);
  if (!seen(button)) wrong.push('something lies on the button');
  const links = [...document.querySelectorAll('.bar a')].filter(link => link.checkVisibility());
  for (const [i, link] of links.entries()) {
    const words = link.textContent.trim(), at = box(link);
    if (meet(at, own)) wrong.push(`the button lies on the link ${words}`);
    if ([[.05, .5], [.5, .5], [.95, .5], [.5, .15], [.5, .85]].some(([u, v]) => button.contains(document.elementFromPoint(at.left + at.width * u, at.top + at.height * v)))) wrong.push(`the button covers a part of the link ${words}`);
    if (at.left < 0 || at.right > wide || !seen(link)) wrong.push(`the link ${words} can't be pressed`);
    for (const other of links.slice(i + 1)) if (meet(at, box(other))) wrong.push(`the links ${words} and ${other.textContent.trim()} lie on each other`);
  }
  if (Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > wide) wrong.push('the page goes sideways');
  return wrong;
};
async function season(browser, size, bad) {
  const touch = size.endsWith('t'), [width, height] = size.replace('t', '').split('x').map(Number), phone = touch && engine !== 'firefox';
  const shot = async (page, when) => { if (out && engine !== 'firefox') await page.screenshot({ path: `${out}/${engine}-${size}-season-${when}.png` }); };
  const desk = { viewport: { width: 1440, height: 900 } }, own = { viewport: { width, height }, ...phone && { hasTouch: true, isMobile: true } };
  // Without steady: this case is about the times and the history. One that stops doesn't take the others along.
  const part = async (what, options, does) => {
    // PARTS=<regular expression> runs only those.
    if (!new RegExp(process.env.PARTS || '').test(what)) return;
    let context;
    try {
      context = await browser.newContext(options); context.setDefaultTimeout(9000); await context.addInitScript(witness);
      const page = await context.newPage(), errors = []; page.on('pageerror', error => errors.push(error.message));
      await does(page, context);
      if (errors.length) bad(`${what}: error ${errors[0]}`);
    } catch (error) { bad(`${what}: stopped: ${error.message.split('\n')[0]}`); } finally { await context?.close(); }
  };
  const button = page => page.locator('.season-button');
  const ready = page => button(page).waitFor({ state: 'visible', timeout: 9000 }).catch(() => { throw new Error('the window never comes'); });
  const loaded = page => page.waitForFunction(() => document.documentElement.classList.contains('loaded'), null, { timeout: 20000 }).catch(() => { throw new Error('the page never is loaded'); });
  const visit = async (page, query) => { await page.goto('about:blank'); await page.goto(address + query); await ready(page); await loaded(page); await wait(300); };
  const press = (page, locator = button(page)) => page.evaluate(() => 'ontouchstart' in window).then(fingers => fingers ? locator.tap() : locator.click());
  const is = page => page.evaluate(() => { const { season, style, line, over } = document.documentElement.dataset; return {
    season, dress: `${line} ${over || ''}`, style, label: document.querySelector('.season-button')?.getAttribute('aria-label') || '', y: Math.round(scrollY), scene: document.querySelector('.scene.on')?.id,
    playing: document.querySelector('.onward')?.dataset.is === 'pause', done: parseFloat(document.querySelector('.line').style.getPropertyValue('--done')) || 0, turns: turned.length }; });
  // Waits until the page wears that season, and says after how many ms. -1: it never does.
  const comesTo = async (page, id, ms = 4000) => { const from = Date.now(); return await page.waitForFunction(id => document.documentElement.dataset.season === id, id, { timeout: ms, polling: 50 }).then(() => Date.now() - from, () => -1); };
  const wears = async (page, id, when) => {
    const now = await is(page);
    if (now.season !== id) bad(`${when}: the season is ${now.season}, not ${id}`);
    if (now.style !== styleOf(id) || now.dress !== DRESS[styleOf(id)]) bad(`${when}: the page wears ${now.style} (${now.dress}), not ${styleOf(id)}`);
    if (now.label !== labelOf(id)) bad(`${when}: the button is called "${now.label}", not "${labelOf(id)}"`);
  };
  // The next change, whatever it is. Says if it came in time.
  const changes = (page, ms) => page.evaluate(() => turned.length).then(many => page.waitForFunction(many => turned.length > many, many, { timeout: ms, polling: 50 }).then(() => true, () => false));
  const still = async (page, ms, when) => { const from = await is(page); await wait(ms); const now = await is(page); if (now.turns !== from.turns || now.season !== from.season) bad(`${when}: ${from.season} turns to ${now.season}`); };
  const past = page => page.evaluate(key => JSON.parse(localStorage.getItem(key) || '[]'), KEY);
  const kept = async (page, context, when) => {
    const other = [...(await page.evaluate(() => written)).filter(one => !one.startsWith(`local setItem ${'copyfrost-seasons'}`)), ...await page.evaluate(() => [...Object.keys(sessionStorage), ...document.cookie ? [document.cookie] : [], ...Object.keys(localStorage).filter(key => key !== 'copyfrost-seasons')]), ...(await context.cookies()).map(cookie => 'cookie ' + cookie.name)];
    if (other.length) bad(`${when}: something else is kept in the browser: ${other.slice(0, 3).join(', ')}`);
  };

  // Point 12: where it stands, at every width from 320 on. Its list is in view there, too.
  await part('the place of the button', own, async page => {
    await visit(page, '?date=07-01');
    for (const [wide, high] of [[width, height], [320, 568], [351, 700], [360, 640], [375, 700], [390, 664], [393, 760], [430, 800], [431, 800], [440, 820], [460, 800], [480, 800], [520, 800], [535, 800], [640, 800], [641, 700], [844, 390], [1024, 768], [1440, 900], [1920, 1080]]) {
      await page.setViewportSize({ width: wide, height: high }); await wait(600);
      // A scroll bar takes its room from the page (desktop WebKit).
      if (await page.evaluate(() => document.documentElement.clientWidth) < 320) continue;
      const wrong = await page.evaluate(misplaced); if (wrong.length) bad(`at ${wide}x${high}: ${wrong.slice(0, 3).join(', ')}`);
      // The window ends where the text begins on the other side.
      const margin = await page.evaluate(() => ({ window: document.documentElement.clientWidth - document.querySelector('.season-button .dial').getBoundingClientRect().right, text: document.querySelector('.hero .lead').getBoundingClientRect().left }));
      if (Math.abs(margin.window - margin.text) > 1.5) bad(`at ${wide}x${high}: the window is ${margin.window.toFixed(0)} px from the edge of the screen, and the text ${margin.text.toFixed(0)} px`);
    }
  });
  // Rules 4 and 4b of round L: it's small, like the date on a watch, and behind it the signs go round as on a clock face. Runs in the page.
  // Of each sign: its painted points in the window, and all its painted points. lean: how far the sign of the season leans, in degrees.
  const dial = () => {
    const dial = document.querySelector('.season-button .dial'), disc = dial.querySelector('.disc'), box = dial.getBoundingClientRect(), now = document.documentElement.dataset.season;
    const style = document.head.appendChild(Object.assign(document.createElement('style'), { textContent: '.disc,.disc *{pointer-events:visiblePainted!important}' })), signs = {};
    const hits = (x, y) => new Set(document.elementsFromPoint(x, y).map(el => el.closest('.disc [data-season]')?.dataset.season).filter(Boolean));
    for (let x = box.left + .5; x < box.right; x++) for (let y = box.top + .5; y < box.bottom; y++) for (const id of hits(x, y)) { const one = signs[id] ||= { seen: 0, x: 0, y: 0, all: 0 }; one.seen++; one.x += x - box.left - box.width / 2; one.y += y - box.top - box.height / 2; }
    // The same without the edges of the window.
    style.textContent += '.dial,.disc,.disc svg{overflow:visible!important}.dial::after{display:none}';
    for (let x = box.left - 20.5; x < box.right + 20; x++) for (let y = box.top - 14.5; y < box.bottom + 20; y++) for (const id of hits(x, y)) if (signs[id]) signs[id].all++;
    style.remove();
    const sign = disc.querySelector(`[data-season="${now}"]`), by = sign.getCTM(), size = 24 * Math.hypot(by.a, by.b) * (parseFloat(getComputedStyle(disc).scale) || 1);
    const angle = (parseFloat(getComputedStyle(disc).rotate) || 0) + Math.atan2(by.b, by.a) * 180 / Math.PI, its = sign.getBoundingClientRect();
    return { now, wide: box.width, high: box.height, size, signs, lean: ((angle % 360) + 540) % 360 - 180, out: Math.max(box.left - its.left, its.right - box.right, box.top - its.top, its.bottom - box.bottom) };
  };
  // lean: how far the sign has to lean. middle: then no other sign is in the window.
  const small = async (page, when, lean) => {
    await wait(1400); const is = await page.evaluate(dial), own = is.signs[is.now];
    if (is.wide > 36.5 || is.high > 26.5) bad(`${when}: the window is ${is.wide.toFixed(0)} x ${is.high.toFixed(0)} px, and 36 x 26 is the most`);
    if (!(is.size >= 12.75 && is.size <= 16.25)) bad(`${when}: the sign is ${is.size.toFixed(1)} px, not 13 to 16`);
    if (!own || own.seen < own.all * .97 || is.out > 1) bad(`${when}: the sign of ${is.now} isn't whole in the window (${own?.seen || 0} of ${own?.all || 0} points, ${is.out.toFixed(1)} px out)`);
    if (lean !== undefined && !(Math.abs(is.lean - lean) <= .8)) bad(`${when}: the sign leans ${is.lean.toFixed(1)} degrees, not ${lean}`);
    for (const [id, one] of Object.entries(is.signs)) if (id !== is.now && one.seen >= 3) {
      if (Math.abs(lean) < 2) bad(`${when}: ${id} is in the window, too`);
      else { // At a lower corner: the middle of what looks in is below the middle of the window, and well to one side.
        const corner = one.y > 0 && Math.abs(one.x / one.seen) > is.wide * .25;
        if (one.seen > one.all * .55 || !corner) bad(`${when}: of ${id} ${Math.round(100 * one.seen / one.all)} % look in${corner ? '' : `, not at a lower corner but around ${(one.x / one.seen).toFixed(0)}, ${(one.y / one.seen).toFixed(0)} px from the middle`}`);
      }
    }
  };
  await part('the small window', own, async page => {
    for (const [wide, high] of [[width, height], [320, 568], [390, 664], [844, 390], [1440, 900]]) {
      await page.setViewportSize({ width: wide, height: high }); await visit(page, '?date=07-01'); await small(page, `at ${wide}x${high}`, -12);
      await page.waitForFunction(() => document.documentElement.classList.contains('runs'), null, { timeout: 9000 }); await page.evaluate(() => document.querySelector('.line a[href="#filter"]').click()); await wait(1500);
      if (await button(page).isVisible()) await small(page, `in the tour at ${wide}x${high}`, -12);
    }
    await page.setViewportSize({ width, height });
    for (const [id] of RING) { await visit(page, '?season=' + id); await small(page, `?season=${id}`, 0); }
    // After a click its name shows below.
    await visit(page, '?date=07-01'); await press(page); await wait(900);
    const name = await page.evaluate(() => { const name = document.querySelector('.season-name'), at = name.getBoundingClientRect(), dial = document.querySelector('.season-button .dial').getBoundingClientRect(); return { words: name.textContent, seen: +getComputedStyle(name).opacity, below: at.top - dial.bottom, out: at.right > document.documentElement.clientWidth || at.left < 0 }; });
    if (!(name.seen > .9) || name.words !== 'First snow' || name.below < 0 || name.out) bad(`after a click the name "${name.words}" doesn't show below the window (${name.seen} seen, ${name.below.toFixed(0)} px below)`);
  });
  // Over one season the sign comes from the left, stands upright in the middle and goes off to the right. Every season, at its beginning, its
  // middle and its end.
  for (const [share, lean] of [[0, -12], [.25, -6], [.5, 0], [.99, 11.5]]) await part(`the window at ${share * 100} % of a season`, own, async page => {
    const noon = new Date(2027, 6, 1, 12); await page.clock.setFixedTime(noon);
    await page.addInitScript(() => { try { const [id, from, until] = JSON.parse(sessionStorage.getItem('put')); localStorage.setItem('copyfrost-seasons', JSON.stringify([[id, from, until]])); } catch { /* not asked for yet, or about:blank */ } });
    await page.goto(address + '?season=frost');
    for (const [id] of share === .25 ? RING.slice(0, 1) : RING) {
      await page.evaluate(entry => sessionStorage.setItem('put', JSON.stringify(entry)), [id, +noon - share * 1e5, +noon + (1 - share) * 1e5]);
      await visit(page, ''); await wears(page, id, `${share * 100} % into ${id}`); await small(page, `${share * 100} % into ${id}`, lean);
    }
  });
  // With a click the disc goes on by one place, always forward, in about a second.
  await part('the turn of the disc', own, async page => {
    await visit(page, '?date=07-01');
    const angle = () => page.evaluate(() => parseFloat(getComputedStyle(document.querySelector('.disc')).rotate) || 0);
    for (let i = 0; i < 9; i++) {
      await wait(200); const from = await angle(); await press(page); const way = [];
      for (const ms of [250, 1000]) { await wait(ms); way.push(await angle()); }
      await wait(500); const end = await angle(), by = end - from;
      if (!(by > 30 && by < 60)) { bad(`click ${i + 1}: the disc turns by ${by.toFixed(1)} degrees`); break; }
      if (!(way[0] > from + 2 && way[0] < end - 2)) bad(`click ${i + 1}: 0.25 s after it the disc has gone ${(way[0] - from).toFixed(0)} of ${by.toFixed(0)} degrees`);
      if (Math.abs(way[1] - end) > 3) bad(`click ${i + 1}: 1.25 s after it the disc is still ${(end - way[1]).toFixed(1)} degrees short`);
    }
  });
  // Round L, points 10 and 11: an open page goes on through the ring, whatever the day, another tab or the clock says.
  const turnsTo = async (page, wanted, ms, when) => {
    if (!await changes(page, ms)) return bad(`${when}: no next season`);
    const now = await page.evaluate(() => turned.at(-1)); if (now !== wanted) bad(`${when}: ${now}, not ${wanted}`);
  };
  const running = (page, id, now, from, to) => page.addInitScript(([key, entry]) => { try { if (!sessionStorage.getItem('put')) { sessionStorage.setItem('put', '1'); localStorage.setItem(key, JSON.stringify([entry])); } } catch { /* about:blank has no storage */ } }, [KEY, [id, +now + from, +now + to]]);
  await part('over midnight into Christmas', own, async page => {
    const eve = new Date(2027, 11, 24, 23, 59, 55); await page.clock.install({ time: eve }); await running(page, 'autumn', eve, -6e4, 12e3);
    await visit(page, ''); await wears(page, 'autumn', 'on the evening of 24 December'); await turnsTo(page, 'frost', 25000, 'over midnight the page turns from autumn to');
  });
  await part('two tabs', own, async (page, context) => {
    await running(page, 'frost', Date.now(), -1e3, 14e3); await visit(page, ''); await wears(page, 'frost', 'the first tab');
    const other = await context.newPage(); await visit(other, ''); await press(other); await wait(600); await press(other); await wait(600); await wears(other, 'winter', 'the second tab after two clicks'); await other.close();
    await turnsTo(page, 'first-snow', 25000, 'after another tab went on, the first one turns from frost to');
  });
  await part('a clock that is set back', own, async page => {
    await page.clock.install({ time: new Date(2027, 6, 1, 12) }); await visit(page, '?pace=8'); await changes(page, 20000);
    await page.clock.setSystemTime(new Date(2027, 6, 1, 11)); const was = await page.evaluate(() => turned.at(-1));
    await turnsTo(page, nextOf(was), 20000, 'one hour back: ' + was + ' turns to');
  });
  // Point 13: on a touch screen the name goes away again, with a mouse it stays while the pointer is there.
  const named = page => page.evaluate(() => +getComputedStyle(document.querySelector('.season-name')).opacity);
  await part('the name after a tap', { viewport: { width: 390, height: 664 }, hasTouch: true, ...engine !== 'firefox' && { isMobile: true } }, async page => {
    await visit(page, '?date=07-01'); await button(page).tap(); await wait(600); if (!(await named(page) > .9)) bad('after a tap the name does not show');
    await wait(3000); const left = await named(page); if (left > .1) bad(`3.6 s after a tap the name is still there (${left})`);
  });
  await part('the name under a mouse', desk, async page => {
    await visit(page, '?date=07-01'); await button(page).click(); await wait(3600); if (!(await named(page) > .9)) bad('the name goes away while the pointer is on the button');
    await page.mouse.move(10, 600); await wait(3000); if (await named(page) > .1) bad('the name stays after the pointer has left');
  });
  // Point 14: a change of season leaves nothing that still watches the rows of the season before.
  await part('what watches the rows', desk, async page => {
    await page.addInitScript(() => {
      const all = window.watching = new Set(), Real = window.IntersectionObserver;
      window.IntersectionObserver = class extends Real {
        observe(el) { (this.its ||= new Set()).add(el); all.add(this); super.observe(el); }
        unobserve(el) { this.its?.delete(el); if (!this.its?.size) all.delete(this); super.unobserve(el); }
        disconnect() { this.its?.clear(); all.delete(this); super.disconnect(); }
      };
    });
    await visit(page, '?date=07-01'); await page.evaluate(() => document.querySelector('.ice').scrollIntoView({ block: 'center', behavior: 'instant' })); await wait(1500);
    const round = async () => { for (let i = 0; i < 8; i++) { await page.evaluate(() => document.querySelector('.season-button').click()); await wait(1400); } await wait(1500);
      return page.evaluate(() => [...watching].filter(one => [...one.its].some(el => !el.isConnected || el.closest('.ice,.stairs,.was'))).length); };
    const first = await round(); await round(); const third = await round(); if (process.env.SAY) console.log('watchers of the rows', first, third);
    if (!first) bad('nothing watches the rows'); if (third > first) bad(`after one round ${first} observers watch the rows, after three ${third}`);
  });
  // Rule 4c of round L: the disc can be turned by hand. Under a finger in Chromium, else with the mouse (WebKit can't drag a pretend finger).
  const finger = phone && engine === 'chromium', SIGN = .54 * 45; // px of the pointer for one sign
  const hand = async (page, context) => {
    const session = finger && await context.newCDPSession(page), at = { x: 0, y: 0 };
    const touch = (type, x, y) => session.send('Input.dispatchTouchEvent', { type, touchPoints: x === undefined ? [] : [{ x, y }] });
    const disc = () => page.evaluate(() => parseFloat(getComputedStyle(document.querySelector('.disc')).rotate) || 0);
    const down = async () => { const b = await button(page).boundingBox(); at.x = b.x + b.width / 2; at.y = b.y + b.height / 2; if (finger) await touch('touchStart', at.x, at.y); else { await page.mouse.move(at.x, at.y); await page.mouse.down(); } };
    // far: px from where the pointer went down, to the right
    const move = async far => { if (finger) await touch('touchMove', at.x + far, at.y); else await page.mouse.move(at.x + far, at.y, { steps: 2 }); await wait(60); };
    const up = async () => { if (finger) await touch('touchEnd'); else await page.mouse.up(); };
    const cancel = async () => { if (finger) await touch('touchCancel'); else { await button(page).evaluate(button => button.dispatchEvent(new PointerEvent('pointercancel', { bubbles: true, pointerId: window.pointer, isPrimary: true }))); await page.mouse.up(); } };
    // The page knows which pointer holds the disc.
    await page.evaluate(() => addEventListener('pointerdown', event => { window.pointer = event.pointerId; }, true));
    const drag = async far => { await down(); await move(far / 2); await move(far); await up(); };
    return { session, disc, down, move, up, cancel, drag, at };
  };
  const state = page => page.evaluate(key => ({ season: document.documentElement.dataset.season, label: document.querySelector('.season-button').getAttribute('aria-label'), kept: localStorage.getItem(key), name: document.querySelector('.season-name').textContent,
    live: document.querySelector('.season-name').getAttribute('aria-live'), seen: +getComputedStyle(document.querySelector('.season-name')).opacity, held: document.querySelector('.season').classList.contains('held') }), KEY);
  const unchanged = (was, is, when) => { for (const key of ['season', 'label', 'kept']) if (was[key] !== is[key]) bad(`${when}: the ${key === 'kept' ? 'history' : key} changes, ${was[key]?.slice(0, 60)} to ${is[key]?.slice(0, 60)}`); };
  // A first visit of 1 July, which belongs in the history: frost.
  const byHand = (what, does) => part(`by hand: ${what}`, own, async (page, context) => { await page.clock.setFixedTime(new Date(2027, 6, 1, 12)); await visit(page, ''); await wait(1300); await does(page, await hand(page, context), context); });
  // Let go on another sign: that's the season now.
  const became = async (page, id, when) => {
    await wait(1500); const is = await state(page), all = await past(page), last = all.at(-1), before = all.at(-2);
    if (is.season !== id) bad(`${when}: the page is in ${is.season}, not ${id}`);
    if (is.label !== labelOf(id)) bad(`${when}: the button is called "${is.label}"`);
    if (is.live !== 'polite') bad(`${when}: a screen reader is not told (aria-live ${is.live})`);
    if (is.held) bad(`${when}: .season still has the class held`);
    if (last?.[0] !== id || !(last[2] > last[1]) || before?.[2] !== last[1]) bad(`${when}: the history ends with ${JSON.stringify(all.slice(-2))}`);
    const off = await page.evaluate(() => parseFloat(getComputedStyle(document.querySelector('.disc')).rotate)), place = RING.findIndex(([one]) => one === id) * 45;
    if (Math.abs((((off - place + 12) % 360) + 540) % 360 - 180) > 2) bad(`${when}: the disc stands at ${off.toFixed(0)} degrees, not at the sign of ${id}`);
  };
  await byHand('the disc follows', async (page, { disc, down, move, up }) => {
    const from = await disc(), was = await state(page); await down();
    for (const far of [20, -20, 45]) { await move(far); const by = await disc() - from; if (Math.abs(by - far / .54) > 5) bad(`${far} px of the pointer turn the disc by ${by.toFixed(0)} degrees, not ${(far / .54).toFixed(0)}`); }
    await wait(400); const is = await state(page); if (!is.held) bad('.season has no class held while it is turned'); if (!(is.seen > .9) || is.name !== nameOf(RING[Math.round((from + 45 / .54) / 45) % 8][0])) bad(`while it is turned the name "${is.name}" shows ${is.seen}`);
    unchanged(was, is, 'while it is turned'); await up();
  });
  await byHand('several signs, both ways, past the ends', async (page, { down, move, up }) => {
    const was = await state(page); await down(); await move(SIGN); await move(SIGN * 3);
    const held = await state(page); if (held.name !== 'Last snow') bad(`three signs to the right the name is "${held.name}", not Last snow`); unchanged(was, held, 'before it is let go');
    await up(); await became(page, 'last-snow', 'three signs to the right');
    await down(); await move(-SIGN * 2); await move(-SIGN * 5); await up(); await became(page, 'summer', 'five signs to the left, past frost');
    await down(); await move(SIGN); await move(SIGN * 3); await up(); await became(page, 'first-snow', 'three signs to the right, past autumn');
  });
  await byHand('back to its own sign', async (page, { disc, down, move, up }) => {
    const was = await state(page), from = await disc(); await down(); await move(SIGN * 1.4); await move(6); await up(); await wait(1500);
    unchanged(was, await state(page), 'let go on its own sign'); if (Math.abs(await disc() - from) > 1) bad(`let go on its own sign the disc stands ${(await disc() - from).toFixed(0)} degrees off`);
  });
  await byHand('under 4 px it is a click', async (page, { drag }) => {
    await drag(3); await became(page, 'first-snow', 'after 3 px'); await wait(800); if ((await state(page)).season !== 'first-snow') bad('one press of 3 px turns more than one season');
  });
  await byHand('a turn is no click', async (page, { drag }) => { await drag(SIGN); await became(page, 'first-snow', 'one sign to the right'); });
  await byHand('a cancelled turn', async (page, { disc, down, move, cancel }) => {
    const was = await state(page), from = await disc(); await down(); await move(SIGN); await move(SIGN * 2); await cancel(); await wait(1500);
    const is = await state(page); unchanged(was, is, 'after pointercancel'); if (is.held) bad('after pointercancel .season still has the class held');
    if (Math.abs(await disc() - from) > 1) bad(`after pointercancel the disc stands ${(await disc() - from).toFixed(0)} degrees off`);
  });
  await byHand('the name goes away', async (page, { drag }) => {
    await drag(SIGN * 2); await wait(900); if (!((await state(page)).seen > .9)) bad('just after the turn the name does not show');
    if (!finger) await page.mouse.move(10, 500); await wait(2300); const left = (await state(page)).seen; if (left > .1) bad(`3 s after the turn the name is still there (${left})`);
  });
  await part('by hand: the time waits while it is held', own, async (page, context) => {
    await visit(page, '?pace=4'); const { down, move, up } = await hand(page, context); if (!await changes(page, 12000)) return bad('with ?pace=4 it never turns');
    // The disc turns a moment before the page does. So it's taken when the page has followed, and what counts is how things are a moment later:
    // a turn that came just before the finger is still on its way to the page.
    const followed = () => page.waitForFunction(labels => document.querySelector('.season-button').getAttribute('aria-label') === labels[document.documentElement.dataset.season], Object.fromEntries(RING.map(([id]) => [id, labelOf(id)])), { timeout: 9000, polling: 20 }).then(() => true, () => false);
    if (!await followed()) return bad('with ?pace=4 the page never follows the disc'); await down(); await move(8); await wait(1500); const was = await state(page); await wait(6000); const held = await state(page);
    if (was.label !== labelOf(was.season)) bad(`while it is held the page is in ${was.season}, and the button is called "${was.label}"`);
    if (held.season !== was.season || held.label !== was.label) bad(`while it is held ${was.season} turns to ${held.season} ("${held.label}")`); await up();
    if (!await changes(page, 12000)) bad('let go on its own sign, the time does not go on');
  });
  await byHand('the keys', async page => {
    await button(page).focus(); await page.keyboard.press('Enter'); await became(page, 'first-snow', 'Enter'); await page.keyboard.press('Space'); await became(page, 'winter', 'Space');
  });
  if (finger) await byHand('a swipe up scrolls the page', async (page, { session }) => {
    await page.waitForFunction(() => document.documentElement.classList.contains('runs'), null, { timeout: 9000 });
    const was = await state(page), b = await button(page).boundingBox(), y = await page.evaluate(() => scrollY);
    await session.send('Input.synthesizeScrollGesture', { x: b.x + b.width / 2, y: b.y + b.height / 2, yDistance: -250, gestureSourceType: 'touch', speed: 800 }); await wait(1200);
    const far = await page.evaluate(() => scrollY) - y; if (far < 100) bad(`a swipe up from the window scrolls the page by ${far.toFixed(0)} px`);
    unchanged(was, await state(page), 'after a swipe up from the window');
  });
  // While the tour is on at 640 px or less the head has no room for it.
  await part('the head of the tour on a phone', { viewport: { width: 390, height: 664 } }, async page => {
    await visit(page, '?date=07-01'); await page.waitForFunction(() => document.documentElement.classList.contains('runs'), null, { timeout: 9000 });
    await page.evaluate(() => document.querySelector('.line a[href="#filter"]').click()); await wait(1500);
    if (await button(page).isVisible()) bad('the button is in the head of the tour at 390 px');
    await page.evaluate(() => scrollTo({ top: 0, behavior: 'instant' })); await wait(1500); if (!await button(page).isVisible()) bad('back at the top the button is gone');
  });

  // In the bar of the tour the sign is small, and a finger needs more room than that. The pretend phone of WebKit cuts some pixels off the top of the page.
  if (phone) await part('the button in the tour under a finger', { ...own, viewport: { width: 820, height: 1180 } }, async page => {
    await visit(page, '?date=07-01'); await page.waitForFunction(() => document.documentElement.classList.contains('runs'), null, { timeout: 9000 });
    await page.evaluate(() => document.querySelector('.line a[href="#filter"]').click()); await wait(1500);
    const small = await button(page).evaluate(button => { const { left, right, top, bottom } = button.getBoundingClientRect(), x = (left + right) / 2, y = (top + bottom) / 2, own = (x, y) => button.contains(document.elementFromPoint(x, y)); let wide = 0, high = visualViewport.offsetTop; for (let i = -40; i <= 40; i++) { wide += own(x + i, y); high += own(x, y + i); } return wide < 44 || high < 44 ? `${wide} x ${high} px` : ''; });
    if (small) bad(`in the tour a finger has only ${small} for the button`);
  });

  // Point 12: the window, its eight signs, and the name of the button for each season.
  await part('the window and its name', own, async page => {
    for (const [id] of RING) {
      await visit(page, '?season=' + id); await wears(page, id, `?season=${id}`);
      const made = await page.evaluate(() => ({ signs: [...document.querySelectorAll('.season > button.season-button > .dial > .disc [data-season]')].map(sign => sign.dataset.season), told: document.querySelector('.season-name')?.getAttribute('role') }));
      if (made.signs.join() !== RING.map(([one]) => one).join()) bad(`?season=${id}: the disc has the signs ${made.signs.join(', ') || 'none'}`);
      if (made.told !== 'status') bad(`?season=${id}: .season-name has the role ${made.told}`);
      if (id === 'frost' || id === 'thaw') await shot(page, id);
    }
  });

  // Point 6 and 12: it changes by itself, without a reload, and tells nothing.
  // What a screen reader is told: new words of the status, unless it is switched off at that moment.
  const listen = page => page.evaluate(() => { window.told = []; const name = document.querySelector('.season-name'); new MutationObserver(() => { const words = name.textContent.trim(); if (words && name.getAttribute('aria-live') !== 'off') told.push(words); }).observe(name, { childList: true, characterData: true, subtree: true }); });
  await part('a change by itself', own, async page => {
    await visit(page, '?date=07-01&pace=4'); await page.evaluate(() => { window.marker = 1; }); await listen(page);
    let from = (await is(page)).season, dressed = 0; await page.evaluate(() => { events.length = 0; });
    for (let i = 0; i < 2; i++) {
      if (styleOf(from) !== styleOf(nextOf(from))) dressed++;
      const began = Date.now(); if (!await changes(page, 9000)) throw new Error(`with ?pace=4 it stays ${from}`);
      await wait(1200); await wears(page, nextOf(from), `the season after ${from}, by itself`); if (i && Date.now() - began < 2500) bad(`with ?pace=4 a season lasts only ${Date.now() - began + ' ms'}`); from = nextOf(from);
    }
    if (!await page.evaluate(() => window.marker === 1)) bad('a change loads the page again');
    const sent = await page.evaluate(() => events); if (sent.length < dressed) bad(`${dressed} changes of the look send the event "season" ${sent.length} times`);
    const told = await page.evaluate(() => told); if (told.length) bad(`a change by itself tells "${told[0]}"`);
  });

  // Point 7 and 12: one press, one step, told once. Enter and Space, too.
  await part('a press', own, async page => {
    await visit(page, '?season=frost'); await listen(page);
    await press(page); const ms = await comesTo(page, 'first-snow'); if (ms < 0) throw new Error('a click turns nothing on'); if (ms > 2000) bad(`the look follows ${ms} ms after a click`);
    await wait(1500); await wears(page, 'first-snow', 'one click');
    const told = await page.evaluate(() => told.splice(0)); if (told.length !== 1 || !told[0].includes('First snow')) bad(`after a click the status tells ${JSON.stringify(told)}`);
    await shot(page, 'pressed');
    for (const [key, id] of [['Enter', 'winter'], ['Space', 'last-snow']]) {
      await button(page).focus(); await page.keyboard.press(key); if (await comesTo(page, id) < 0) throw new Error(`${key} on the button does not turn to ${id}`);
      await wait(1500); await wears(page, id, `${key} on the button`);
      const now = await is(page); if (now.playing || now.y > 2) bad(`${key} on the button ${now.playing ? 'plays the tour' : `moves the page by ${now.y} px`}`);
      const told2 = await page.evaluate(() => window.told.splice(0)); if (told2.length !== 1 || !told2[0].includes(nameOf(id))) bad(`after ${key} the status tells ${JSON.stringify(told2)}`);
    }
  });
  await part('the key that reaches the button', desk, async page => {
    await visit(page, '?season=frost'); let at = false;
    for (let i = 0; i < 14 && !at; i++) { await page.keyboard.press(engine === 'webkit' ? 'Alt+Tab' : 'Tab'); at = await page.evaluate(() => document.activeElement.matches('.season-button')); }
    if (!at) bad('Tab never reaches the button');
  });
  await part('ten quick clicks', own, async page => {
    await visit(page, '?season=frost');
    for (let i = 0; i < 10; i++) await press(page);
    if (await comesTo(page, 'winter', 2500) < 0) bad(`ten quick clicks from frost end at ${(await is(page)).season}, not at winter`);
    await wait(2500); await wears(page, 'winter', 'after ten quick clicks');
  });

  // Point 7: a click begins a whole new time.
  await part('a new time after a click', own, async page => {
    await visit(page, '?date=07-01&pace=6'); if (!await changes(page, 12000)) throw new Error('with ?pace=6 it never changes');
    await wait(3500); const from = (await is(page)).season; await press(page); if (await comesTo(page, nextOf(from)) < 0) throw new Error('a click turns nothing on');
    await still(page, 3500, 'the old time goes on after a click, and'); if (!await changes(page, 7000)) bad('after a click the season never ends');
    await page.goto('about:blank'); await page.goto(address); await ready(page); await loaded(page); await press(page); await wait(1500);
    const left = await page.evaluate(() => CFEvents.now.until - Date.now()); if (!(left > 115000 && left <= 600000)) bad(`after a click the new season has ${Math.round(left / 1000)} s`);
  });

  // Point 6 and 7: the tour, at rest and while it plays.
  const runs = page => page.waitForFunction(() => document.documentElement.classList.contains('runs'), null, { timeout: 12000 });
  const rest = async page => { let was = -1; for (let i = 0; i < 20; i++) { const { done } = await is(page); if (done === was) return; was = done; await wait(700); } throw new Error('the scene never rests'); };
  const same = (was, now, when) => { for (const key of ['scene', 'y', 'done', 'playing']) if (key === 'y' ? Math.abs(was.y - now.y) > 3 : was[key] !== now[key]) bad(`${when}: ${key} was ${was[key]} and is ${now[key]}`); };
  await part('a change in the tour at rest', desk, async page => {
    await visit(page, '?date=07-01&pace=9#views'); await runs(page); await rest(page);
    const was = await is(page); if (!await changes(page, 14000)) throw new Error('it never changes in the tour'); await wait(2000); same(was, await is(page), 'a change by itself in the tour');
    await rest(page); const before = await is(page); await press(page); if (await comesTo(page, nextOf(before.season)) < 0) throw new Error('a click in the tour turns nothing on'); await wait(2000); same(before, await is(page), 'a click in the tour');
  });
  // What the tour does, ten times a second. Its line only goes forward.
  const track = page => page.evaluate(() => { window.track = []; setInterval(() => track.push([document.querySelector('.onward')?.dataset.is === 'pause', parseFloat(document.querySelector('.line').style.getPropertyValue('--done')) || 0, turned.length]), 100); });
  const onward = async (page, when) => {
    const all = await page.evaluate(() => track), stopped = all.findIndex(([playing]) => !playing), back = all.findIndex(([, done], i) => i && done < all[i - 1][1] - .001), after = all.slice(-25);
    if (stopped >= 0) bad(`${when}: the tour stops`); if (back >= 0) bad(`${when}: the line of the tour goes back from ${all[back - 1][1]} to ${all[back][1]}`);
    if (!(after.at(-1)[1] > after[0][1])) bad(`${when}: the tour stands still after it, at ${after.at(-1)[1]}`);
  };
  await part('the tour plays on', desk, async page => {
    await visit(page, '?date=07-01&pace=8'); await runs(page); await page.click('.tour'); await wait(1200); await track(page);
    if (!await changes(page, 14000)) throw new Error('it never changes while the tour plays'); await wait(3000); await onward(page, 'a change by itself');
  });
  await part('a click while the tour plays', desk, async page => {
    await visit(page, '?season=frost'); await runs(page); await page.click('.tour'); await wait(1500); await track(page); await press(page);
    if (await comesTo(page, 'first-snow') < 0) throw new Error('a click turns nothing on while the tour plays'); await wait(3000); await onward(page, 'a click on the button');
  });

  // Point 6: the place stays, and it waits.
  await part('the place on the page', own, async page => {
    await visit(page, '?date=07-01&pace=7'); await page.evaluate(() => document.querySelector('.ice').scrollIntoView({ block: 'center', behavior: 'instant' })); await wait(1500);
    const was = await is(page); if (!await changes(page, 12000)) throw new Error('below the tour it never changes'); await wait(2500); const now = await is(page);
    if (Math.abs(now.y - was.y) > 3) bad(`a change moves the page from ${was.y} to ${now.y} px`);
  });
  await part('a hidden page', own, async page => {
    await visit(page, '?date=07-01&pace=3'); if (!await changes(page, 9000)) throw new Error('with ?pace=3 it never changes');
    const look = away => page.evaluate(away => { window.away = away; document.dispatchEvent(new Event('visibilitychange')); }, away);
    await look(true); await wait(200); await still(page, 7000, 'while the page is hidden'); const from = (await is(page)).turns; await look(false);
    if (!await page.waitForFunction(from => turned.length > from, from, { timeout: 5000 }).then(() => true, () => false)) bad('a page that is seen again never changes'); await wait(700); const many = (await is(page)).turns - from; if (many > 1) bad(`a page that is seen again changes ${many} times at once`);
  });
  await part('while the visitor scrolls', own, async page => {
    await visit(page, '?date=07-01&pace=4'); await page.evaluate(() => document.querySelector('.ice').scrollIntoView({ block: 'center', behavior: 'instant' })); if (!await changes(page, 9000)) throw new Error('with ?pace=4 it never changes');
    await page.evaluate(() => { let way = 6; window.scrolls = setInterval(() => { scrollBy({ top: way, behavior: 'instant' }); way = -way; }, 80); }); await wait(300);
    await still(page, 8000, 'while the visitor scrolls'); await page.evaluate(() => clearInterval(scrolls)); if (!await changes(page, 6000)) bad('after a scroll it never changes');
  });

  // Point 11: reduced motion.
  await part('reduced motion', { ...own, reducedMotion: 'reduce' }, async page => {
    await page.addInitScript(() => { const clear = CanvasRenderingContext2D.prototype.clearRect; window.drawn = 0; CanvasRenderingContext2D.prototype.clearRect = function (...box) { if (this.canvas.isConnected) drawn++; return clear.apply(this, box); }; });
    await visit(page, '?date=07-01&pace=3'); const wrong = await page.evaluate(misplaced); if (wrong.length) bad(`with reduced motion ${wrong.slice(0, 3).join(', ')}`);
    await still(page, 7500, 'with reduced motion and ?pace=3');
    for (const id of ['first-snow', 'winter', 'last-snow', 'thaw']) {
      await press(page); const ms = await comesTo(page, id); if (ms < 0) throw new Error(`with reduced motion a click does not turn to ${id}`); if (ms > 800) bad(`with reduced motion the look follows ${ms} ms after a click`);
      // Reduced motion may leave transitions of 0.01 ms, which nobody sees.
      const moving = await page.evaluate(() => document.getAnimations().filter(one => one.playState === 'running' && one.effect?.getComputedTiming().duration > 1).map(one => `${one.effect?.target?.className?.baseVal ?? one.effect?.target?.className} ${one.animationName || one.transitionProperty || ''}`));
      if (moving.length) bad(`with reduced motion ${id} comes with movement: ${moving.slice(0, 3).join(', ')}`);
      await wait(2500); await wears(page, id, 'with reduced motion'); await page.evaluate(() => { drawn = 0; }); await wait(1200); const draws = await page.evaluate(() => drawn); if (draws) bad(`with reduced motion in ${id} something still moves: ${draws} drawings in 1.2 s`);
    }
    await still(page, 4000, 'with reduced motion after a click');
  });

  // Point 10: what the address asks for stays, and nothing is read or stored with it.
  await part('what the address asks for', own, async (page, context) => {
    await page.addInitScript(() => { const get = Storage.prototype.getItem; window.asked = []; Storage.prototype.getItem = function (key) { asked.push(key); return get.call(this, key); }; });
    for (const [query, id] of [['?season=winter&pace=3', 'winter'], ['?style=wet&pace=3', 'thaw'], ['?line=fire&pace=3', 'frost']]) {
      await visit(page, query); await still(page, 7000, query); await press(page); if (await comesTo(page, nextOf(id)) < 0) bad(`${query}: a click does not turn on`); await still(page, 5000, `${query} after a click`);
      const touched = await page.evaluate(() => [...asked, ...written]); if (touched.length) bad(`${query}: the browser storage is used: ${touched.slice(0, 3).join(', ')}`);
    }
    await visit(page, '?date=07-01&pace=3'); await wears(page, 'frost', '?date=07-01'); if (!await changes(page, 8000)) bad('?date= does not go on by itself'); await press(page); await wait(1500);
    const touched = await page.evaluate(() => [...asked, ...written]); if (touched.length) bad(`?date=: the browser storage is used: ${touched.slice(0, 3).join(', ')}`);
    await kept(page, context, 'with words in the address'); if ((await past(page)).length) bad('with words in the address a history is stored');
  });

  // Points 4 and 5: what the browser keeps. The clock of the page stands on a day of its own, so no midnight gets in the way.
  const NOON = new Date(2027, 6, 1, 12);
  const held = async (page, entries, when = NOON) => {
    await page.clock.setFixedTime(when); await page.goto(address + '?style=simplify'); await page.evaluate(([key, value]) => localStorage.setItem(key, value), [KEY, typeof entries === 'string' ? entries : JSON.stringify(entries)]); await visit(page, '');
  };
  const soon = (id, from, to, now = NOON) => [id, +now + from * 60000, +now + to * 60000];
  await part('what the browser keeps', own, async (page, context) => {
    await page.clock.setFixedTime(NOON); await visit(page, ''); await wears(page, 'frost', 'a first visit on 1 July');
    let all = await past(page), [id, from, until] = all.at(-1) || [];
    if (all.length !== 1 || id !== 'frost' || from !== +NOON || !(until - from >= 120000 && until - from <= 600000)) bad(`after the first visit the history is ${JSON.stringify(all)}`);
    await press(page); await comesTo(page, 'first-snow'); await wait(1500); all = await past(page);
    if (all.at(-1)?.[0] !== 'first-snow') bad(`after a click the history ends with ${all.at(-1)?.[0]}`);
    await page.reload(); await ready(page); await loaded(page); await wears(page, 'first-snow', 'a reload after a click');
    const again = await past(page); if (again.at(-1)?.[2] !== all.at(-1)?.[2]) bad(`a reload gives the season another end: ${again.at(-1)?.[2]} and not ${all.at(-1)?.[2]}`);
    for (let i = 0; i < 20; i++) await press(page); await wait(2500); all = await past(page); if (all.length > 16 || all.at(-1)?.[0] !== 'spring') bad(`after twenty more clicks the history has ${all.length} entries and ends with ${all.at(-1)?.[0]}`);
    await kept(page, context, 'after visits and clicks');
  });
  for (const [what, entries, id, when] of [
    ['a season that is running', [soon('spring', -2, 3)], 'spring'], ['a season that is over', [soon('spring', -20, -15)], 'summer'], ['the last one of the ring', [soon('autumn', -20, -15)], 'frost'],
    ['broken JSON', '{"', 'frost'], ['foreign entries', [null, 5, ['monsoon', 1, 2], soon('summer', -1, 4), ['x']], 'summer'], ['a clock that was set back', [soon('spring', 24 * 60, 24 * 60 + 4)], null],
    ['another day that is Christmas', [soon('spring', -24 * 60, -24 * 60 + 3, new Date(2027, 11, 25, 12))], 'winter', new Date(2027, 11, 25, 12)],
  ]) await part(what, own, async page => {
    await held(page, entries, when);
    if (id) await wears(page, id, what);
    else { const left = await page.evaluate(() => CFEvents.now.until - Date.now()); if (!(left > 0 && left <= 600000)) bad(`${what}: the season goes on for ${Math.round(left / 1000)} s`); }
  });
  for (const [what, script] of [
    ['storage that is blocked', () => Object.defineProperty(window, 'localStorage', { configurable: true, get() { throw new DOMException('blocked', 'SecurityError'); } })],
    ['storage that is full', () => { Storage.prototype.setItem = () => { throw new DOMException('full', 'QuotaExceededError'); }; }],
    ['storage that can not be read', () => { Storage.prototype.getItem = () => { throw new DOMException('no', 'SecurityError'); }; }],
  ]) await part(what, own, async page => {
    await page.addInitScript(script); await page.clock.setFixedTime(NOON); await visit(page, ''); await wears(page, 'frost', what);
    await press(page); if (await comesTo(page, 'first-snow') < 0) bad(`${what}: a click turns nothing on`); await page.reload(); await ready(page); await loaded(page); await wears(page, 'frost', `${what}, after a reload`);
  });

  // Point 9: a script that does not come costs the page nothing but the change.
  const water = async (page, what, cut, mend, alone) => {
    await visit(page, '?season=last-snow'); const was = await is(page); await cut();
    await press(page); await wait(3500); const now = await is(page);
    if (now.style !== was.style || now.dress !== was.dress) bad(`${what}: the page turns to ${now.style} (${now.dress}) without its script`);
    await mend();
    if (alone) {
      if (!await page.waitForFunction(() => document.documentElement.dataset.style === 'wet', null, { timeout: 22000 }).then(() => true, () => false)) return bad(`${what}: when the script can be had again the page does not turn wet by itself, it wears ${(await is(page)).style}`);
      await wait(1500); const odd = await page.evaluate(() => { const all = [...document.querySelectorAll('.store,.go,.to-top,.onward,.pause,.show [role=tab]')]; return { buttons: all.length, bad: all.filter(button => button.querySelectorAll('.cap.dew').length !== 1).length }; });
      if (!odd.buttons || odd.bad) bad(`${what}: by itself ${odd.bad} of ${odd.buttons} buttons have no water, or more than one`);
      return;
    }
    await press(page);
    if (!await page.waitForFunction(() => document.documentElement.dataset.style === 'wet' && !!window.CFOver?.water, null, { timeout: 7000 }).then(() => true, () => false)) return bad(`${what}: the next change does not get the water, the page wears ${(await is(page)).style}`);
    // The snow has run off the button of the first screen by then, and the water has come.
    await wait(6000); if (!(await page.evaluate(lies, ['.store', .012])).snow) bad(`${what}: at the next change no water comes on the buttons`);
  };
  await part('a change without a network', own, (page, context) => water(page, 'offline', () => context.setOffline(true), () => context.setOffline(false)));
  for (const file of ['water.js', 'dew.js']) for (const alone of [false, true]) await part(`a change without ${file}${alone ? ', left alone' : ''}`, own, page => water(page, `without ${file}${alone ? ', left alone' : ''}`, () => page.route('**/' + file, route => route.abort()), () => page.unroute('**/' + file), alone));

  // No window that does nothing. It stands in the page, hidden, until its script is here.
  const hidden = async (page, when) => {
    const state = await page.evaluate(() => { const box = document.querySelector('.bar .season'); return !box ? 'missing' : box.querySelector('.season-button')?.checkVisibility({ opacityProperty: true, visibilityProperty: true }) ? 'shown' : 'hidden'; });
    if (state !== 'hidden') bad(`${when} the button is ${state}`);
    if (!await page.locator('.bar nav a').first().isVisible()) bad(`${when} the links of the head are gone`);
  };
  await part('a slow line', own, async page => {
    let go; const held = new Promise(done => { go = done; }); await page.route(/\.js$/, async route => { await held; await route.continue().catch(() => {}); });
    try { await page.goto(address + '?date=07-01', { waitUntil: 'commit' }); await page.waitForSelector('.bar nav a'); await wait(1500); await hidden(page, 'before any script is here'); } finally { go(); }
    await ready(page);
  });
  await part('?style=simplify', own, async page => {
    const asked = []; page.on('request', ask => asked.push(ask.url().split('?')[0]));
    await page.goto(address + '?style=simplify&date=07-01&pace=2'); await wait(3000); await hidden(page, 'with ?style=simplify');
    if (asked.some(file => file.endsWith('/seasons.js'))) bad('with ?style=simplify the page asks for seasons.js');
  });
  for (const file of ['events.js', 'seasons.js']) await part('without ' + file, own, async page => {
    await page.route('**/' + file, route => route.abort()); await page.goto(address + '?date=07-01');
    if (!await page.waitForFunction(() => document.documentElement.classList.contains('loaded'), null, { timeout: 9000 }).then(() => true, () => false)) bad(`without ${file} the page never is loaded`);
    await wait(500); await hidden(page, `without ${file}`); if (await page.evaluate(() => document.documentElement.dataset.style) !== 'ice') bad(`without ${file} the page isn't ice`);
  });
  await part('no scripts', { ...own, javaScriptEnabled: false }, async page => {
    await page.goto(address); await wait(500);
    // No script runs in the page, so it's asked from outside.
    if (!await page.locator('.bar .season').count()) bad('without scripts the page has no .season at all'); else if (await page.locator('.season-button').isVisible()) bad('without scripts there is a button that does nothing');
  });
  // The review of the small window. A click is followed at once, also while the night and the ice are still on their way.
  await part('the page follows a click before it is loaded', own, async (page, context) => {
    let come; const held = new Promise(done => { come = done; });
    await context.route(/\/(night|sky|ice-things|ice)\.js(\?|$)/, async route => { await held; await route.continue(); });
    await page.goto(address + '?date=07-01'); await ready(page);
    const worn = page => page.evaluate(() => ({ ...document.documentElement.dataset })), snowy = () => page.evaluate(painted).then(all => Object.values(all).some(on => String(on).includes('snow or water'))), full = () => page.evaluate(() => document.documentElement.classList.contains('loaded'));
    await press(page); const from = Date.now(); let is, snow = false;
    for (; Date.now() - from < 3000; await wait(100)) { is = await worn(page); snow = is.season === 'first-snow' && is.style === 'light-snow' && await snowy(); if (snow) break; }
    if (await full()) bad('the page is loaded although night.js and ice.js are held, so this says nothing');
    if (!snow) bad(`3 s after a click on a page that isn't loaded yet it wears ${is.season} (${is.style})${is.season === 'first-snow' ? ', without snow on a button' : ''}`);
    come(); await loaded(page); await wait(1000); await wears(page, 'first-snow', 'after the held files have come');
    const other = await context.newPage(); await visit(other, '?style=light-snow'); await wait(700); const wanted = await other.evaluate(built); await other.close();
    let wrong = []; for (const end = Date.now() + 8000; ; await wait(400)) { wrong = differs(await page.evaluate(built), wanted); if (!wrong.length || Date.now() > end) break; }
    if (wrong.length) bad(`after the held files have come the page is dressed otherwise: ${wrong.slice(0, 4).join(', ')}`);
  });
  await part('a click while the scripts of the fox are on the way', own, async (page, context) => {
    let come; const held = new Promise(done => { come = done; });
    await context.route('**/pup.js', async route => { await held; await route.continue(); });
    await page.goto(address + '?date=07-01'); await ready(page); await press(page); await wait(3000);
    if (await page.evaluate(() => typeof CFPup === 'function')) bad('pup.js is not held, so this says nothing'); come();
    if (await comesTo(page, 'first-snow', 6000) < 0) bad('after pup.js has come the page does not follow the click');
    await loaded(page); await wait(1500); await wears(page, 'first-snow', 'after pup.js has come');
    if (!await page.evaluate(() => !!document.querySelector('.perch .pup, .way .pup'))) bad('after pup.js has come there is no fox');
  });
  // A season of the visitor's own, which ends a moment after the page has come. The press starts before that end and lasts beyond it.
  const pressOver = async (page, context, end) => {
    await running(page, 'winter', Date.now(), -1e3, 9e3); await visit(page, '?pace=6'); await wears(page, 'winter', 'before the press');
    const { down, up, cancel } = await hand(page, context), until = (await past(page)).at(-1)[2];
    if (until - Date.now() < 1500) { bad('the season is nearly over before the press, so this says nothing'); return false; }
    await wait(until - 700 - Date.now()); await down(); await wait(until + 500 - Date.now()); await wears(page, 'winter', 'while it is held over the end');
    // With a mouse the button would still get a click when it's let go, and a cancelled pointer gets none. So it stays down here.
    if (end === 'up') await up(); else if (finger) await cancel(); else await button(page).evaluate(button => button.dispatchEvent(new PointerEvent('pointercancel', { bubbles: true, pointerId: window.pointer, isPrimary: true })));
    return true;
  };
  await part('a press over the end of a season', own, async (page, context) => {
    if (!await pressOver(page, context, 'up')) return;
    await wait(3000); await wears(page, 'last-snow', 'after a press that lasted over the end');
    const all = await past(page), its = all.filter(([id]) => id === 'last-snow');
    if (all.at(-1)?.[0] !== 'last-snow' || its.length !== 1 || !(its[0]?.[2] - its[0]?.[1] > 1000)) bad(`after a press over the end the history is ${all.map(([id, from, until]) => `${id} ${((until - from) / 1000).toFixed(1)} s`).join(', ')}`);
  });
  await part('a cancelled press over the end of a season', own, async (page, context) => {
    if (!await pressOver(page, context, 'cancel')) return;
    if (await comesTo(page, 'last-snow', 3000) < 0) bad('after a cancelled press over the end the seasons do not go on by themselves');
  });
  // The first tab turns every 6 s. The second one is clicked two seasons further, into one that lasts much longer.
  await part('a tab that is behind', own, async (page, context) => {
    await running(page, 'frost', Date.now(), -1e3, 20e3); await visit(page, '?pace=6'); await wears(page, 'frost', 'the first tab');
    const other = await context.newPage(); await visit(other, '?pace=300'); await press(other); await wait(500); await press(other); await wait(600); await wears(other, 'winter', 'the second tab after two clicks');
    const [theirs, , until] = (await past(other)).at(-1), newest = async () => { const [id, , end] = (await past(other)).at(-1); return id === theirs && end === until; };
    if ((await is(page)).season !== 'frost') return bad('the first tab has turned before the second one was clicked, so this says nothing');
    // The nth turn of the first tab from here on, however late it's asked for.
    const start = await page.evaluate(() => turned.length), turn = async (n, wanted) => {
      if (!await page.waitForFunction(many => turned.length >= many, start + n, { timeout: 24000, polling: 50 }).then(() => true, () => false)) return bad(`turn ${n} of the first tab never comes`);
      const id = await page.evaluate(i => turned[i], start + n - 1); if (id !== wanted) bad(`turn ${n} of the first tab is to ${id}, not ${wanted}`);
    };
    await turn(1, 'first-snow'); await wait(300); if (!await newest()) bad(`the first tab turns, and writes ${(await past(other)).at(-1)[0]} over the newer ${theirs}`);
    const third = await context.newPage(); await visit(third, ''); await wears(third, theirs, 'a new page'); await third.close();
    await turn(2, 'winter'); await wait(300);
    if (Date.now() > until - 500) bad('the season of the second tab is over too soon, so this says nothing');
    else if (!await newest()) bad(`on its second turn the first tab writes ${(await past(other)).at(-1)[0]} over the newer ${theirs}, which lasts ${((until - Date.now()) / 1000).toFixed(0)} s more`);
    // The second tab is closed, and its season is over.
    await other.close(); await page.evaluate(([key, over]) => { const all = JSON.parse(localStorage.getItem(key)); all.at(-1)[2] = over; localStorage.setItem(key, JSON.stringify(all)); }, [KEY, Date.now()]);
    if (!await changes(page, 12000)) return bad('the first tab does not turn any more');
    await wait(500); const its = await page.evaluate(() => turned.at(-1)), last = (await past(page)).at(-1);
    if (last[0] !== its) bad(`after the newer season is over the first tab is in ${its}, and the history still ends with ${last[0]}`);
  });
  await byHand('what a screen reader hears', async (page, { down, move, up }) => {
    const live = () => page.evaluate(() => document.querySelector('.season-name').getAttribute('aria-live'));
    // Each name that is put in, with what aria-live was at that moment.
    await page.evaluate(() => { const name = document.querySelector('.season-name'); window.said = []; new MutationObserver(() => said.push(`${name.textContent}:${name.getAttribute('aria-live')}`)).observe(name, { childList: true }); });
    const quiet = async when => { const is = await live(); if (is !== 'off') bad(`${when} aria-live is ${is}, not off`); const loud = (await page.evaluate(() => said.splice(0))).filter(one => !one.endsWith(':off')); if (loud.length) bad(`${when} these names are read out: ${loud.slice(0, 4).join(', ')}`); };
    await quiet('before anything is done'); await down(); await quiet('as the disc is taken, the first time,'); await move(SIGN); await move(SIGN * 3); await move(SIGN * 2); await quiet('while the disc is turned, the first time,'); await up(); await wait(1000);
    if (await live() !== 'polite') bad(`after the disc is let go on another season aria-live is ${await live()}`); await page.evaluate(() => said.splice(0));
    await down(); await move(-SIGN); await move(-SIGN * 2); await quiet('while the disc is turned again'); await up(); await wait(1000); if (await live() !== 'polite') bad(`let go a second time, aria-live is ${await live()}`);
    await press(page); await wait(1000); if (await live() !== 'polite') bad(`after a click aria-live is ${await live()}`); await page.evaluate(() => said.splice(0));
    await down(); await move(SIGN); await move(SIGN * 2); await quiet('while the disc is turned after a click'); await up();
  });
  await part('a screen reader after the first click', own, async page => {
    await visit(page, '?date=07-01'); await press(page); await wait(500);
    const is = await page.evaluate(() => document.querySelector('.season-name').getAttribute('aria-live')); if (is !== 'polite') bad(`after the first click aria-live is ${is}`);
  });
}
// Point 8: a changed page is like a loaded one. What of a page can be compared: how it's dressed, what stands in it and how often, and what is painted.
const SPOTS = [['#top', 'start'], ['.show [role=tab]', 'center'], ['footer', 'end'], ['.ice', 'center']];
const built = () => {
  const { style, line, over, chase } = document.documentElement.dataset, many = name => document.querySelectorAll(name).length;
  return { style, line, over: over || '', chase: chase || '', pale: document.querySelector('.ice').classList.contains('pale'),
    'lines drawn': many('.way .trail'), 'foxes on the line': many('.way .pup'), 'foxes on the rows': many('.ice .pup'), 'foxes on Top': many('.perch .pup'), foxes: many('.pup'), rows: many('.ice .stairs'), 'beds of ice': many('.ice .bed'), perches: many('.perch'), 'copies left': many('.take .gone'),
    'something lies on Top': typeof CFCaps === 'object' && CFCaps.has(document.querySelector('.to-top')), };
};
// The buttons and rows in view: what is painted on each.
const painted = () => {
  const ink = canvas => { if (!canvas.width || !canvas.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return 0; const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height); let n = 0; for (let i = 3; i < data.length; i += 4) n += data[i] > 40; return n / data.length * 4; };
  const seen = el => { const box = el.getBoundingClientRect(); return box.width && box.top >= 0 && box.bottom <= innerHeight && el.checkVisibility({ opacityProperty: true, visibilityProperty: true }); };
  const all = {};
  for (const button of [...document.querySelectorAll('.store,.go,.to-top,.onward,.pause,.show [role=tab]')].filter(seen)) {
    const on = [...button.querySelectorAll('canvas')].map(canvas => canvas.className === 'cap' ? ink(canvas) > .012 && 'snow or water' : !button.classList.contains('thaws') && ink(canvas) > .06 && 'frost').filter(Boolean);
    all[`on "${button.textContent.trim().slice(0, 24) || button.className}"`] = on.sort().join(' and ') || 'nothing';
  }
  for (const [i, row] of [...document.querySelectorAll('.ice>div')].entries()) if (seen(row)) all[`on row ${i + 1}`] = [...row.querySelectorAll('canvas')].filter(canvas => ink(canvas) > .06).length;
  const bed = document.querySelector('.ice .bed'); if (bed && seen(document.querySelector('.ice>div'))) all['the bed of the rows'] = ink(bed) > 0;
  return all;
};
const differs = (is, wanted) => [...new Set([...Object.keys(is), ...Object.keys(wanted)])].filter(key => is[key] !== wanted[key]).map(key => `${key}: ${is[key]}, and ${wanted[key]} on a loaded page`);
const goTo = (page, [to, block]) => page.evaluate(([to, block]) => document.querySelector(to).scrollIntoView({ block, behavior: 'instant' }), [to, block]);
const atTop = page => page.evaluate(() => scrollTo({ top: 0, behavior: 'instant' }));
// The line is looked at in the tour.
const drawnLine = async page => {
  await page.evaluate(() => document.querySelector('.line a[href="#find"]').click()); await wait(1800);
  const points = await page.evaluate(() => [...document.querySelectorAll('.way .trail')].map(canvas => { const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height); let n = 0; for (let i = 3; i < data.length; i += 4) n += data[i] > 40; return n; }));
  await atTop(page); await wait(700); return points.length === 1 && points[0] > 100;
};
async function turns(browser, size, bad) {
  const touch = size.endsWith('t'), [width, height] = size.replace('t', '').split('x').map(Number), phone = touch && engine !== 'firefox', options = { viewport: { width, height }, ...phone && { hasTouch: true, isMobile: true } };
  const open = async () => {
    const context = await browser.newContext(options); context.setDefaultTimeout(9000); await context.addInitScript(witness);
    // A canvas that was taken out of the page and is still drawn on belongs to something that never was stopped.
    await context.addInitScript(() => {
      window.stale = {};
      for (const name of ['clearRect', 'drawImage', 'fill', 'stroke']) { const real = CanvasRenderingContext2D.prototype[name]; CanvasRenderingContext2D.prototype[name] = function (...its) { const canvas = this.canvas; if (canvas.isConnected) canvas.stood = true; else if (canvas.stood) stale[canvas.className] = (stale[canvas.className] || 0) + 1; return real.apply(this, its); }; }
    });
    const page = await context.newPage(), errors = []; page.on('pageerror', error => errors.push(error.message)); return { context, page, errors };
  };
  const load = async (page, query) => { await page.goto('about:blank'); await page.goto(address + query); await page.waitForFunction(() => document.documentElement.classList.contains('loaded'), null, { timeout: 20000 }); await wait(1000); };
  // Waits until the look of a spot is the wanted one, and says what still isn't. Without one: until it doesn't change for a while.
  const look = async (page, spot, wanted) => {
    await goTo(page, spot); let was, same = 0, is; const end = Date.now() + (wanted ? 14000 : 20000);
    for (await wait(wanted ? 700 : 3500); ; await wait(500)) {
      is = await page.evaluate(painted);
      if (wanted ? !differs(is, wanted).length : ((same = JSON.stringify(is) === was ? same + 1 : 0) >= 4)) return is;
      if (Date.now() > end) return is; was = JSON.stringify(is);
    }
  };
  // How each style looks on a page that was loaded in it
  const loaded = {};
  for (const style of ['ice', 'light-snow', 'snow', 'wet']) {
    const { context, page, errors } = await open();
    try {
      await load(page, '?style=' + style); const spots = []; for (const spot of SPOTS) spots.push(await look(page, spot)); await atTop(page);
      const line = await drawnLine(page); await wait(1500); loaded[style] = { built: await page.evaluate(built), spots, line };
      if (errors.length) bad(`a loaded page in ${style}: error ${errors[0]}`);
    } catch (error) { bad(`a loaded page in ${style}: stopped: ${error.message.split('\n')[0]}`); } finally { await context.close(); }
  }
  if (Object.keys(loaded).length < 4) return;
  if (process.env.SAY) console.log(JSON.stringify(loaded));
  const check = async (page, id, when, whole) => {
    const ref = loaded[styleOf(id)];
    // What is taken away may fade for a moment.
    let wrong = []; for (let end = Date.now() + 8000; ; await wait(400)) { wrong = differs(await page.evaluate(built), ref.built); if (!wrong.length || Date.now() > end) break; }
    if (wrong.length) bad(`${when} (${id}): ${wrong.slice(0, 4).join(', ')}`);
    if (!whole) return;
    for (const [i, spot] of SPOTS.entries()) { const off = differs(await look(page, spot, ref.spots[i]), ref.spots[i]); if (off.length) bad(`${when} (${id}), at ${spot[0]}: ${off.slice(0, 4).join(', ')}`); }
    await atTop(page); await wait(700); if (!await drawnLine(page) && ref.line) bad(`${when} (${id}): the line of the tour isn't drawn once`);
  };
  // Twice around by clicks
  {
    const { context, page, errors } = await open(), scripts = {};
    page.on('request', ask => { const file = ask.url().split('?')[0]; if (file.endsWith('.js')) scripts[file.split('/').pop()] = (scripts[file.split('/').pop()] || 0) + 1; });
    try {
      await load(page, '?season=frost'); let id = 'frost'; const many = {};
      const census = () => page.evaluate(() => [...document.querySelectorAll('body *')].reduce((all, el) => (el.closest('svg') && el.localName !== 'svg' || (all[el.localName] = (all[el.localName] || 0) + 1), all), {}));
      for (let step = 1; step <= 16; step++) {
        const button = page.locator('.season-button'); await (phone ? button.tap() : button.click()); id = nextOf(id);
        if (!await page.waitForFunction(id => document.documentElement.dataset.season === id, id, { timeout: 7000 }).then(() => true, () => false)) throw new Error(`click ${step} does not turn to ${id}`);
        await check(page, id, `click ${step}`, step <= 8);
        if (id === 'frost') { await wait(2500); await goTo(page, SPOTS[3]); await wait(2000); await atTop(page); await wait(2000); many[step] = await census(); await page.evaluate(() => { stale = {}; }); await goTo(page, SPOTS[3]); await wait(1500); const old = Object.entries(await page.evaluate(() => stale)); await atTop(page); if (old.length) bad(`after ${step} clicks a canvas that is gone is still drawn on: ${old.map(([name, times]) => `${name || 'one without a name'} ${times} times`).join(', ')}`); }
        if (errors.length) { bad(`click ${step} (${id}): error ${errors[0]}`); errors.length = 0; }
      }
      const more = differs(many[16] || {}, many[8] || {}).map(text => text.replace('on a loaded page', 'a round before')); if (more.length) bad(`the second round leaves more in the page: ${more.slice(0, 4).join(', ')}`);
      const twice = Object.entries(scripts).filter(([, times]) => times > 1); if (twice.length) bad(`asked for more than once: ${twice.map(([file, times]) => `${file} ${times} times`).join(', ')}`);
    } catch (error) { bad(`by clicks: stopped: ${error.message.split('\n')[0]}`); } finally { await context.close(); }
  }
  // Once around by itself
  {
    const { context, page, errors } = await open();
    try {
      await load(page, '?date=07-01&pace=5');
      for (let step = 1; step <= 8; step++) {
        const from = await page.evaluate(() => document.documentElement.dataset.season), id = nextOf(from);
        if (!await page.waitForFunction(from => document.documentElement.dataset.season !== from, from, { timeout: 12000 }).then(() => true, () => false)) throw new Error(`with ?pace=5 it stays ${from}`);
        const now = await page.evaluate(() => document.documentElement.dataset.season); if (now !== id) bad(`by itself ${from} turns to ${now}, not to ${id}`);
        await wait(3200); const wrong = differs(await page.evaluate(built), loaded[styleOf(now)].built); if (wrong.length && await page.evaluate(() => document.documentElement.dataset.season) === now) bad(`by itself, change ${step} (${now}): ${wrong.slice(0, 4).join(', ')}`);
        if (errors.length) { bad(`by itself, change ${step} (${now}): error ${errors[0]}`); errors.length = 0; }
      }
    } catch (error) { bad(`by itself: stopped: ${error.message.split('\n')[0]}`); } finally { await context.close(); }
  }
}
// The small fox on the store button of the first screen, and the snow over the round corners.
// Runs in the page before its scripts: in every picture, where she is and what can be seen of her.
const foxFilm = () => {
  window.film = [];
  const seen = el => el.checkVisibility({ opacityProperty: true, visibilityProperty: true }) && getComputedStyle(el).opacity > .1;
  const inView = b => b.width && b.bottom > 0 && b.top < innerHeight - 2 && b.right > 0 && b.left < innerWidth;
  const words = el => { const all = [], walk = document.createTreeWalker(el, NodeFilter.SHOW_TEXT), range = document.createRange(); while (walk.nextNode()) if (walk.currentNode.textContent.trim()) { range.selectNodeContents(walk.currentNode); all.push(...range.getClientRects()); } return all; };
  const look = () => {
    requestAnimationFrame(look);
    const store = document.querySelector('.hero .store'); if (!store) return;
    const perches = [...document.querySelectorAll('.perch')], perch = perches[0], pup = perch?.querySelector('.pup'), turn = pup?.querySelector('.turn');
    const foxes = [...document.querySelectorAll('.pup')].filter(el => seen(el) && inView(el.querySelector('.turn').getBoundingClientRect())).length;
    const before = perch?.previousElementSibling;
    // While she jumps off the store button, and until she climbs up again, she is free at the end of the page: the words fade, she doesn't.
    const after = !perch ? '' : perch.matches('.free') && perch === document.body.lastElementChild ? 'free' : before?.matches('.hero .store') ? 'store' : before?.matches('.to-top') ? 'top' : 'elsewhere';
    const frame = { t: performance.now(), perches: perches.length, after, foxes, on: false, line: [...document.querySelectorAll('.way .pup')].some(el => seen(el) && inView(el.querySelector('.turn').getBoundingClientRect())) };
    film.push(frame); if (film.length > 6000) film.shift();
    if (!turn || !seen(pup) || !inView(turn.getBoundingClientRect())) return;
    const her = turn.getBoundingClientRect(), button = (after === 'top' ? before : store).getBoundingClientRect(), lift = -parseFloat(getComputedStyle(perch).translate.split(' ')[1] || 0);
    const paws = Math.max(...[...pup.querySelectorAll(':is([data-j=fnp],[data-j=ffp],[data-j=hnp],[data-j=hfp])')].map(paw => paw.getBoundingClientRect().bottom)), open = getComputedStyle(perch).clipPath === 'none';
    const low = open ? her.bottom : Math.min(her.bottom, button.top + 4), meets = all => all.some(w => her.left < w.right - 1 && w.left < her.right - 1 && her.top < w.bottom - 1 && w.top < low - 1);
    const lead = document.querySelector('.hero .lead');
    // Her box is wider than what is drawn of her. So where it meets the lead, the drawing itself is asked, point by point. How many px up from the
    // lower end of a line of the lead she is painted.
    const deep = all => {
      const near = all.filter(w => her.left < w.right - 1 && w.left < her.right - 1 && her.top < w.bottom - 1 && w.top < low - 1); if (!near.length) return 0;
      const style = document.head.appendChild(Object.assign(document.createElement('style'), { textContent: '.perch,.perch .pup,.perch .pup svg *{pointer-events:visiblePainted!important}' })); let most = 0;
      for (const w of near) for (let y = Math.max(w.top, her.top) + .5; y < Math.min(w.bottom, low); y++) { if (w.bottom - y <= most) break; for (let x = Math.max(w.left, her.left) + .5; x < Math.min(w.right, her.right); x++) if (document.elementsFromPoint(x, y).some(el => el.closest('.perch .turn'))) { most = w.bottom - y; break; } }
      style.remove(); return most;
    };
    Object.assign(frame, { on: true, open, over: button.top - her.top, below: her.bottom - button.top, left: button.left - her.left, right: her.right - button.right, mid: (her.left + her.right) / 2 - button.left, wide: button.width, feet: paws - button.top + lift, lift,
      shut: [...pup.querySelectorAll('.lid,.nap')].some(lid => lid.getBoundingClientRect().width), onLead: !!lead && after === 'store' ? deep(words(lead)) : 0, onWords: after === 'store' && meets(words(store)), pose: pup.style.transform + turn.getAttribute('transform') + [...turn.querySelectorAll('[data-j]')].map(g => g.getAttribute('transform')).join('') });
  };
  requestAnimationFrame(look);
};
// Runs in the page: the water or snow that is painted above the upper edge of a button, in points.
const flying = spot => { let n = 0; for (const canvas of document.querySelectorAll(spot + ' .cap')) { if (!canvas.width) continue; const one = canvas.width / parseFloat(canvas.style.width), high = Math.round((-parseFloat(canvas.style.top) - 5) * one); if (high < 1) continue; const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, high); for (let i = 3; i < data.length; i += 4) n += data[i] > 60; } return n; };
// Runs in the page: how high the snow lies at each px of a button.
const snowOn = spot => { const button = document.querySelector(spot), canvas = button.querySelector('.cap'); if (!canvas?.width) return []; const box = canvas.getBoundingClientRect(), b = button.getBoundingClientRect(), one = canvas.width / box.width, { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height), edge = Math.round((b.top - box.top) * one), high = [];
  for (let x = b.left - box.left + 14; x < b.right - box.left - 14; x++) { const at = Math.round(x * one); let y = edge - 1; while (y > 0 && data[(y * canvas.width + at) * 4 + 3] > 150) y--; high.push((edge - 1 - y) / one); } return high; };
// Each part has a page of its own. PARTS=<regular expression> runs only those.
async function parts(browser, size, bad, list) {
  const touch = size.endsWith('t'), [width, height] = size.replace('t', '').split('x').map(Number), phone = touch && engine !== 'firefox', only = new RegExp(process.env.PARTS || '');
  const left = list.filter(([what]) => only.test(what)), lane = async () => {
    while (left.length) {
      const [what, does, options] = left.shift(); let context;
      try {
        context = await steady(await browser.newContext({ viewport: { width, height }, ...phone && { hasTouch: true, isMobile: true }, ...options })); context.setDefaultTimeout(9000); await context.addInitScript(foxFilm);
        const page = await context.newPage(), errors = []; page.on('pageerror', error => errors.push(error.message));
        await does(page, text => bad(`${what}: ${text}`), phone);
        // Without pup.js the scripts that draw her fail, as they always did.
        if (errors.length && what !== 'without pup.js') bad(`${what}: error ${errors[0]}`);
      } catch (error) { bad(`${what}: stopped: ${error.message.split('\n')[0]}`); } finally { await context?.close(); }
    }
  };
  await Promise.all([lane(), lane()]);
}
async function store(browser, size, bad) {
  const SPOT = '.hero .store';
  // The simplified page, and one without a script, never says that it's loaded.
  const open = async (page, query, loads = true) => { await page.goto(address + query); if (loads) await page.waitForFunction(() => document.documentElement.classList.contains('loaded'), null, { timeout: 20000 }); };
  const clear = page => page.evaluate(() => { film.length = 0; }), frames = page => page.evaluate(() => film.slice());
  const lasts = (all, test) => all.reduce((sum, one, i) => sum + (i && test(one) ? Math.min(100, one.t - all[i - 1].t) : 0), 0);
  const onStore = one => one?.on && one.after === 'store';
  // She has climbed up and stands or sits on the button.
  const there = async (page, say, when, ms = 9000) => {
    if (await page.waitForFunction(() => { const one = film.at(-1); return one?.on && one.after === 'store' && one.over >= 18 && Math.abs(one.feet) <= 4; }, null, { timeout: ms }).then(() => true, () => false)) return true;
    say(`${when}she is not on the store button`); return false;
  };
  const warm = (page, on) => page.evaluate(([spot, on]) => document.querySelector(spot).dispatchEvent(new PointerEvent(on ? 'pointerenter' : 'pointerleave')), [SPOT, on]);
  const play = async (page, name, ms) => { await clear(page); await page.evaluate(name => CFPerch.act(name), name); await wait(ms); return frames(page); };
  const list = [];
  const part = (what, does, options) => list.push([what, does, options]);

  // Rule 5
  part('she climbs up', async (page, say) => {
    await open(page, '?date=07-01'); if (!await there(page, say, 'after the page is loaded, ')) return;
    const all = await frames(page), peek = lasts(all, one => onStore(one) && one.over > 2 && one.over < 19);
    if (peek < 500) say(`she doesn't climb up from behind the edge: she peeks over it for ${peek.toFixed(0)} ms`);
    if (all.some(one => one.perches > 1)) say('there are two .perch elements');
    await wait(1500);
    const made = await page.evaluate(() => {
      const size = spot => { const svg = document.querySelector(spot + ' .pup svg'); return svg ? parseFloat(getComputedStyle(svg).width) : 0; }, pup = document.querySelector('.perch .pup'), her = pup.querySelector('.turn').getBoundingClientRect(), edge = document.querySelector('.hero .store').getBoundingClientRect().top;
      const caught = []; for (const u of [.2, .4, .5, .6, .8]) for (const v of [.3, .5, .7, .9]) { const x = her.left + her.width * u, y = her.top + (edge - her.top) * v; if (document.elementFromPoint(x, y)?.closest('.perch')) caught.push(`${u} ${v}`); }
      const b = document.querySelector('.hero .store').getBoundingClientRect(), covered = [[.1, .2], [.5, .2], [.9, .2], [.5, .6], [.1, .8], [.9, .8]].filter(([u, v]) => !document.elementFromPoint(b.left + b.width * u, b.top + b.height * v)?.closest('.hero .store'));
      return { here: size('.perch'), line: size('.way'), rows: size('.stairs'), caught, covered: covered.length };
    });
    if (!made.here || [made.line, made.rows].some(other => other && Math.abs(other - made.here) > .5)) say(`she is ${made.here} px wide here, ${made.line} on the line and ${made.rows} on the rows`);
    if (made.caught.length) say(`she catches the pointer at ${made.caught}`);
    if (made.covered) say('she lies in the way of the button');
  });
  for (const style of ['ice', 'light-snow', 'snow', 'wet']) part(`she walks and runs, ${style}`, async (page, say) => {
    await open(page, '?style=' + style); if (!await there(page, say, '')) return; await wait(1200);
    const acts = await page.evaluate(() => CFPerch.acts);
    for (const name of ['pace', 'romp']) {
      if (!acts.includes(name)) { say(`she doesn't know ${name}`); continue; }
      const all = (await play(page, name, name === 'pace' ? 4200 : 3400)).filter(onStore); if (all.length < 20) { say(`${name}: she is gone`); continue; }
      const far = Math.max(...all.map(one => one.mid)) - Math.min(...all.map(one => one.mid)), over = Math.max(...all.map(one => Math.max(one.left, one.right)));
      if (far < all[0].wide * .4) say(`${name}: she moves only ${far.toFixed(0)} px along a button of ${all[0].wide.toFixed(0)}`); if (over > 14) say(`${name}: she reaches ${over.toFixed(0)} px over an end of the button`);
      if (all.filter(one => Math.abs(one.feet) <= 5).length < all.length / 2) say(`${name}: her paws aren't on the edge`);
      if (lasts(all, one => Math.abs(one.feet) <= 3 && (one.onLead || one.onWords)) > 100) say(`${name}: she covers ${all.some(one => one.onLead) ? `the lead, ${Math.max(...all.map(one => one.onLead)).toFixed(0)} px into its line` : 'the words of the button'}`);
    }
  });
  // Rule 5: her small things, and the words she must not cover.
  part('her small things', async (page, say) => {
    await open(page, '?date=07-01'); if (!await there(page, say, '')) return; await wait(1000);
    const acts = await page.evaluate(() => CFPerch.acts); if (acts.length < 8) say(`she knows ${acts.length} things to do there`);
    for (const name of acts) {
      const all = (await play(page, name, 1700)).filter(onStore); if (!all.length) { say(`${name}: she is gone`); continue; }
      const over = Math.max(...all.map(one => Math.max(one.left, one.right))); if (over > 14) say(`${name}: she reaches ${over.toFixed(0)} px over an end of the button`);
      const stands = all.filter(one => Math.abs(one.feet) <= 3), lead = lasts(stands, one => one.onLead), words = lasts(stands, one => one.onWords);
      if (lead > 100) say(`${name}: she covers the lead for ${lead.toFixed(0)} ms, ${Math.max(...stands.map(one => one.onLead)).toFixed(0)} px into its line`); if (words > 100) say(`${name}: she covers the words of the button for ${words.toFixed(0)} ms`);
    }
  });
  // Rule 6
  part('one small fox', async (page, say) => {
    await open(page, '?date=07-01'); if (!await there(page, say, '')) return; await wait(1500);
    const one = async when => { const all = await frames(page), two = lasts(all, one => one.foxes > 1); if (two > 60) say(`${when}there are two foxes for ${two.toFixed(0)} ms`); if (all.some(one => one.perches > 1)) say(`${when}there are two .perch elements`); if (all.some(one => one.on && one.after === 'elsewhere')) say(`${when}she shows at neither the store button nor Top`); return all; };
    await clear(page); await page.evaluate(() => document.querySelector('.line a[href="#filter"]').click()); await wait(3000);
    const down = await one('when the tour begins, '), jumps = down.filter(one => (one.after === 'store' || one.after === 'free') && one.on && one.open && one.below > 14).length;
    if (jumps < 4) say(`when the tour begins she doesn't jump down from the button (${jumps} pictures of her in front of it)`);
    if (onStore(down.at(-1)) || !down.at(-1).line) say(`in the tour she is ${onStore(down.at(-1)) ? 'still on the button' : 'not on the line'}`);
    await clear(page); await page.evaluate(() => scrollTo({ top: 0, behavior: 'instant' }));
    if (!await there(page, say, 'back at the top, ', 12000)) return;
    const up = await one('back at the top, '); if (lasts(up, one => onStore(one) && one.over > 2 && one.over < 19) < 500) say('back at the top she doesn\'t climb up again');
    for (const to of ['.ice', '#more h2', 'footer', '#top']) { await page.evaluate(to => document.querySelector(to).scrollIntoView({ block: to === '#top' ? 'start' : 'center', behavior: 'instant' }), to); await wait(to === '#top' ? 5000 : 3500); const now = (await frames(page)).at(-1);
      if (to === '#more h2' && !(now.on && now.after === 'top') && !await page.waitForFunction(() => film.at(-1).on && film.at(-1).after === 'top', null, { timeout: 6000 }).then(() => true, () => false)) say('at What else it does she is not on Top'); if (to === 'footer' && await page.evaluate(() => !!document.querySelector('.app .store + .perch'))) say('she is on the store button at the end of the page'); }
    await one('down the page and back, '); await there(page, say, 'after the whole page, ', 4000);
  });
  part('a reload below, and a turned screen', async (page, say, phone) => {
    await open(page, '?date=07-01'); await page.evaluate(() => document.querySelector('.ice').scrollIntoView({ block: 'center', behavior: 'instant' })); await wait(800); await page.reload(); await wait(4000);
    if (await page.evaluate(() => scrollY < 200)) return;
    if ((await frames(page)).some(onStore)) say('after a reload below she shows on the store button'); await page.evaluate(() => scrollTo({ top: 0, behavior: 'instant' }));
    if (!await there(page, say, 'after a reload below and back up, ', 12000)) return;
    const { width, height } = page.viewportSize(); await page.setViewportSize({ width: height, height: width }); await wait(1500); await page.evaluate(() => scrollTo({ top: 0, behavior: 'instant' })); await wait(2500);
    const now = (await frames(page)).at(-1), button = await page.locator(SPOT).boundingBox(); if (button.y > 0 && button.y < width && !(onStore(now) && now.mid > -14 && now.mid < now.wide + 14)) say('after the screen is turned she is not on the button');
  });
  // Rule 7
  part('frost and warmth', async (page, say) => {
    await open(page, '?date=07-01'); if (!await there(page, say, '')) return; await wait(2500);
    await clear(page); await warm(page, true); await wait(8000); const hot = (await frames(page)).filter(onStore), bliss = lasts(hot, one => one.shut), flat = Math.min(...hot.map(one => one.over));
    if (bliss < 1500 || flat > 21) say(`she doesn't enjoy the warmth: her eyes are shut for ${bliss.toFixed(0)} ms, and at her lowest she is ${flat.toFixed(0)} px high`);
    await clear(page); await warm(page, false); await wait(5000); const up = (await frames(page)).filter(onStore).at(-1)?.over; if (!(up >= 22)) say(`when it gets cold she stays lying, ${up?.toFixed(0)} px high`);
  });
  for (const thin of [false, true]) part(`the snow under her paws, ${thin ? 'light-snow' : 'snow'}`, async (page, say) => {
    const query = thin ? '?style=light-snow' : '?style=snow', mean = list => list.reduce((sum, v) => sum + v, 0) / (list.length || 1), now = () => page.evaluate(snowOn, SPOT);
    await page.route('**/perch.js', route => route.abort()); await open(page, query); await wait(4000); const rest = await now(); await page.unroute('**/perch.js');
    if (!(mean(rest) > (thin ? .5 : 3))) say(`only ${mean(rest).toFixed(1)} px of snow lie on the button without her`);
    await page.goto('about:blank'); await open(page, query); if (!await there(page, say, '')) return; await wait(3500);
    if (!await page.evaluate(spot => typeof CFCaps === 'object' && !!CFCaps.get(document.querySelector(spot)), SPOT)) say('CFCaps has nothing of the store button');
    await play(page, 'pace', 3200); const walked = await now(), trench = walked.filter((v, i) => v < rest[i] * .62).length;
    if (trench < walked.length * (thin ? .2 : .25)) say(`her walk leaves a trench of only ${trench} px in ${walked.length} px of snow`);
    const runs = (await play(page, 'romp', 2000)).filter(onStore); if (!thin && runs.filter(one => one.lift > .5 && one.lift < 8).length < runs.length * .7) say('she doesn\'t stand on the snow');
    await warm(page, true); await wait(1500); const gone = mean(await now()); if (gone > (thin ? .05 : .3)) say(`on the warm button lie ${gone.toFixed(1)} px of snow`);
    await warm(page, false); await wait(6500); const back = Math.max(...await now()); if (!(back >= (thin ? 1 : 4))) say(`the snow doesn't come back, at most ${back.toFixed(1)} px`);
  });
  part('the water under her paws', async (page, say) => {
    await open(page, '?style=wet'); if (!await there(page, say, '')) return; await wait(3000);
    if (!await page.evaluate(spot => typeof CFCaps === 'object' && !!CFCaps.get(document.querySelector(spot)), SPOT)) return say('CFCaps has nothing of the store button');
    const own = await page.evaluate(() => CFPerch.acts), most = async name => { let most = 0; await page.evaluate(name => CFPerch.act(name), name); for (let i = 0; i < 30; i++) { most = Math.max(most, await page.evaluate(flying, SPOT)); await wait(40); } return most; };
    const calm = await page.evaluate(flying, SPOT), thrown = await most(own.includes('plop') ? 'plop' : 'romp'); if (!(thrown > calm + 3)) say(`no water flies over the button when she plays in it (${thrown} points, ${calm} before)`);
  });
  part('a change of season', async (page, say) => {
    await open(page, '?date=07-01'); if (!await there(page, say, '')) return;
    for (const [style, over] of [['light-snow', true], ['snow', true], ['light-snow', true], ['wet', true], ['wet', true], ['ice', false]]) {
      const was = await page.evaluate(() => document.documentElement.dataset.season); if (style === 'snow') await page.evaluate(() => CFPerch.act('romp'));
      await page.evaluate(() => document.querySelector('.season-button').click()); await page.waitForFunction(was => document.documentElement.dataset.season !== was, was); await wait(3500);
      // Over 2 s, because she may just be in one of her jumps.
      const season = await page.evaluate(() => document.documentElement.dataset.season), all = await frames(page), late = all.filter(one => one.t > all.at(-1).t - 2000);
      const off = late.filter(one => !onStore(one) || Math.abs(one.feet) > 6 || Math.max(one.left, one.right) > 14), gone = late.find(one => !onStore(one));
      if (gone || off.length > late.length / 2) { const { pose, ...frame } = gone || off.at(-1); say(`in ${season} she is not on the button in ${off.length} of ${late.length} frames, such as ${JSON.stringify(frame, (key, value) => typeof value === 'number' ? Math.round(value) : value)}`); }
      const has = await page.evaluate(spot => typeof CFCaps === 'object' && !!CFCaps.get(document.querySelector(spot)), SPOT); if (has !== over) say(`in ${season} CFCaps ${has ? 'still has' : 'has nothing of'} the store button`);
    }
    const two = lasts(await frames(page), one => one.foxes > 1); if (two > 60) say('there are two foxes');
  });
  // Rule 8
  part('reduced motion', async (page, say) => {
    await open(page, '?date=07-01'); if (!await there(page, say, '')) return; await wait(800); await clear(page); await wait(4000);
    const all = await frames(page); if (new Set(all.map(one => one.pose)).size !== 1 || !all.every(onStore)) say('she doesn\'t stand still on the button');
    if (all.some(one => one.foxes > 1)) say('there are two foxes');
  }, { reducedMotion: 'reduce' });
  part('the simplified page', async (page, say) => {
    await open(page, '?style=simplify&date=07-01', false); await wait(3000);
    const all = await frames(page); if (all.some(one => one.on)) say('there is a fox on the button'); if (!await page.locator(SPOT).isVisible()) say('the store button is missing');
  });
  for (const file of ['perch.js', 'pup.js']) part(`without ${file}`, async (page, say) => {
    await page.route('**/' + file, route => route.abort()); await open(page, '?date=07-01', false); await wait(4000);
    if ((await frames(page)).some(one => one.on)) say('there is a fox on the button');
    if (!await page.evaluate(() => { const button = document.querySelector('.hero .store'), b = button.getBoundingClientRect(); return button.contains(document.elementFromPoint(b.left + b.width / 2, b.top + b.height / 2)); })) say('the store button is missing or covered');
  });
  await parts(browser, size, bad, list);
}
// Runs in the page: how the snow lies on the two upper corners of a button. gap: the air between the round corner and the snow above it. bare: how much
// of the upper 60 degrees of the quarter has no snow at all. past: how far the snow reaches past the side. All in px.
const onCorners = spot => {
  const button = document.querySelector(spot), canvas = button?.querySelector('.cap:not(.dew)'); if (!canvas?.width || !button.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return null;
  const box = button.getBoundingClientRect(), real = canvas.getBoundingClientRect(), sharp = canvas.width / real.width, left = box.left - real.left, up = box.top - real.top, { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height);
  if (box.top < 0 || box.bottom > innerHeight) return null;
  const R = Math.min(parseFloat(getComputedStyle(button).borderTopLeftRadius), box.width / 2, box.height / 2), one = 1 / sharp;
  // Row r of column c of the canvas. A column is measured in its middle: a spot between two columns reads the one or the other.
  const snow = (c, r) => r >= 0 && r < canvas.height && data[(r * canvas.width + c) * 4 + 3] > 150;
  return { words: button.textContent.trim().slice(0, 24), R, sides: [1, -1].map(way => {
    let gap = 0, bare = 0, past = 0, lies = 0;
    for (let c = 0; c < canvas.width; c++) {
      const x = (c + .5) * one - left, far = way > 0 ? x : box.width - x;
      if (far < 0) { for (let r = 0; r < (up + box.height) * sharp; r++) if (snow(c, r)) { past = Math.max(past, one / 2 - far); break; } continue; }
      if (far >= R) continue;
      const curve = R - Math.sqrt(R * R - (R - far) ** 2); let r = Math.floor((curve + 1.5 + up) * sharp); while (r >= 0 && !snow(c, r)) r--;
      if (r < 0) { if (far >= R * (1 - Math.cos(Math.PI / 6))) bare += one; continue; }
      lies += one; gap = Math.max(gap, curve - ((r + 1) * one - up));
    }
    return { gap, bare, past, lies };
  }) };
};
// Rules 1 and 2: the snow at rest, without the fox, who treads it down.
async function round(browser, size, bad) {
  const SPOTS = [['.hero .store'], ['.onward', '.line a[href="#filter"]'], ['.pause:not([hidden])'], ['.show [role=tab][aria-selected=false]'], ['.go'], ['.app .store'], ['.to-top', '#more h2']];
  await parts(browser, size, bad, ['snow', 'light-snow'].map(style => [`the corners, ${style}`, async (page, say) => {
    const most = style === 'snow' ? 3 : 2; let measured = 0, corners = 0, covered = 0;
    await page.route('**/perch.js', route => route.abort()); await page.goto(address + '?style=' + style); await page.waitForFunction(() => document.documentElement.classList.contains('loaded'), null, { timeout: 20000 });
    for (const [spot, first] of SPOTS) {
      if (first) { await page.evaluate(first => { const el = document.querySelector(first); if (el.matches('a')) el.click(); else el.scrollIntoView({ block: 'center', behavior: 'instant' }); }, first); await wait(1500); }
      const shown = await page.evaluate(spot => { const el = [...document.querySelectorAll(spot)].find(el => el.checkVisibility({ opacityProperty: true, visibilityProperty: true })); if (!el) return false; const b = el.getBoundingClientRect(); if (b.top < 60 || b.bottom > innerHeight - 10) el.scrollIntoView({ block: 'center', behavior: 'instant' }); el.dataset.looked = '1'; return true; }, spot);
      if (!shown) { if (process.env.SAY) console.log(size, style, `${spot} isn't in view`); continue; }
      // The script of the snow may still be on its way.
      await page.waitForFunction(() => document.querySelector('[data-looked] .cap')?.style.width, null, { timeout: 12000 }).catch(() => {}); await wait(2800); const looks = []; for (let i = 0; i < 3; i++) { looks.push(await page.evaluate(onCorners, '[data-looked]')); await wait(250); }
      await page.evaluate(() => document.querySelectorAll('[data-looked]').forEach(el => delete el.dataset.looked));
      if (looks.some(one => !one)) { if (process.env.SAY) console.log(size, style, `${spot} has no snow to look at`); continue; }
      measured++;
      for (const [i, side] of ['left', 'right'].entries()) {
        // What flies past doesn't count.
        const [gap, bare, past] = ['gap', 'bare', 'past'].map(key => Math.min(...looks.map(one => one.sides[i][key]))), lies = Math.max(...looks.map(one => one.sides[i].lies)), name = `${side} corner of ${spot}`;
        if (process.env.SAY) console.log(size, style, name, `R ${looks[0].R}, gap ${gap.toFixed(1)}, bare ${bare}, past ${past.toFixed(1)}`);
        corners++; if (lies) covered++;
        if (gap > 1.25) say(`${name}: ${gap.toFixed(1)} px of air between the button and the snow`);
        if (style === 'snow' && bare > 1) say(`${name}: ${bare} px of the upper part of the curve have no snow`);
        if (past > most + .25) say(`${name}: the snow reaches ${past.toFixed(1)} px past the side`);
      }
    }
    if (measured < 5) say(`only ${measured} buttons could be looked at`); if (covered < corners / 2) say(`snow lies at only ${covered} of ${corners} corners`);
  }]));
}
async function run(browser, size, what) {
  const touch = size.endsWith('t'), [width, height] = size.replace('t', '').split('x').map(Number), phone = touch && engine !== 'firefox', name = `${engine} ${size} ${what}`;
  const context = await steady(await browser.newContext({ viewport: { width, height }, reducedMotion: what === 'calm' ? 'reduce' : 'no-preference', ...phone && { hasTouch: true, isMobile: true } })), page = (context.setDefaultTimeout(8000), await context.newPage()), errors = [], bad = text => faults.push(`${name}: ${text}`);
  const shot = async when => { if (out && engine !== 'firefox') await page.screenshot({ path: `${out}/${engine}-${size}-${what}-${when}.png` }); };
  page.on('pageerror', error => errors.push(error.message));
  // Without its scripts the page stays early. Without the picture of the big fox, which the tour waits for, it stays posing.
  const gates = {}, gate = async (step, files) => { const here = new Promise(done => { gates[step] = done; }); await page.route(files, async route => { await here; await route.continue().catch(() => {}); }); };
  const hold = async (...steps) => { if (steps.includes('posing')) await gate('posing', /\.js$/); if (steps.includes('runs')) await gate('runs', /folded-tail/); };
  const comes = step => page.waitForFunction(name => document.documentElement.classList.contains(name), step, { timeout: 9000 }).then(() => true, () => false);
  const come = async (step, ms = 700) => { gates[step]?.(); if (!await comes(step)) bad(`it never is ${step}`); await wait(ms); };
  const free = () => { for (const open of Object.values(gates)) open(); };
  // With something held back the page never says that it's ready.
  const commit = { waitUntil: 'commit' }, open = async (hash = '') => { await page.goto(address + hash, commit); await page.waitForFunction(() => document.querySelector('footer~script')); await wait(1100); };
  const clean = async (only = '') => { for (const [thing, { frames, much }] of Object.entries(await page.evaluate(() => strange))) if ((!only || thing === only) && !(thing === 'an empty window' && frames < 3)) bad(`${thing} can be seen for ${frames} frames, up to ${Math.round(much * 100)} %`); };
  const press = spot => phone ? page.tap(spot, { noWaitAfter: true }) : page.click(spot, { noWaitAfter: true }), click = spot => page.evaluate(spot => document.querySelector(spot).click(), spot);
  const at = (now, scene, playing, when) => { if (now.scene !== scene || now.words.join() !== scene || playing !== undefined && now.playing !== playing) bad(`${when}: the tour stands at ${now.scene}, shows ${now.words} and ${now.playing ? 'plays' : 'rests'}`); };
  try {
    if (what === 'season') await season(browser, size, bad);
    if (what === 'store') await store(browser, size, bad);
    if (what === 'round') await round(browser, size, bad);
    if (what === 'turns') await turns(browser, size, bad);
    if (what === 'top') {
      await hold('posing', 'runs'); await open(); await page.evaluate(watch); let before = await view(page); await shot('early'); if (before.is !== 'early') bad('the scripts are there at once');
      for (const step of ['posing', 'runs']) {
        await come(step); const after = await view(page); await shot(step);
        // Pause motion needs the script.
        FIRST.forEach((item, i) => { if (before.first[i] !== after.first[i] && !(item === '.pause' && !before.first[i])) bad(`${step}: ${item} moves from ${before.first[i] || 'nowhere'} to ${after.first[i] || 'nowhere'}`); });
        if (after.y) bad('the page has scrolled'); before = after;
      }
      await clean();
    }
    if (what === 'middle') {
      await hold('posing', 'runs'); await open(); await click('.line a[href="#transform"]'); await wait(900); at(await view(page), 'transform', false, 'early'); await shot('early');
      if (!await page.evaluate(() => { const image = document.querySelector('#transform .still img'), box = image.getBoundingClientRect(); return image.naturalWidth > 100 && !!image.dataset.here && box.top >= 0 && box.bottom <= innerHeight; })) bad('early: its picture is missing or out of view');
      await page.evaluate(watch); for (const step of ['posing', 'runs']) { await come(step, 1600); at(await view(page), 'transform', false, step); await shot(step); } await clean();
    }
    if (what === 'below') {
      await hold('runs'); await open(); const place = () => page.evaluate(() => document.querySelector('#support').getBoundingClientRect().top - innerHeight / 2);
      await page.evaluate(() => scrollTo({ top: document.querySelector('#support').getBoundingClientRect().top + scrollY - innerHeight / 2, behavior: 'instant' })); await wait(1200);
      const before = await place(); await shot('1'); await come('runs'); const after = await place(); await shot('2');
      if (Math.abs(before - after) > 2) bad(`the page moves by ${Math.round(after - before)} px`);
    }
    if (what === 'play') {
      await hold('runs'); await open(); await press('.tour'); await wait(2400); const before = await view(page); at(before, 'kept', true, 'with slides'); await shot('1'); if (!before.done) bad('the line of scenes stands still');
      await page.evaluate(watch); await come('runs', 500); const after = await view(page); at(after, 'kept', true, 'moving'); await shot('2'); await clean();
      if (after.done < before.done) bad(`the scene starts again: ${before.done} of the line, then ${after.done}`);
    }
    if (what === 'later') {
      // Whoever has looked around first, or has reloaded the page, and then presses Play the tour.
      await hold('runs'); await open(); await page.evaluate(() => scrollTo({ top: 1500, behavior: 'instant' })); await wait(700);
      for (const first of ['', 'after a reload, ']) {
        if (first) { await page.evaluate(() => scrollTo({ top: 1500, behavior: 'instant' })); await wait(700); await page.reload(commit); await wait(1100); }
        await click('.to-top'); await wait(900); await press('.tour'); await wait(1900); at(await view(page), 'kept', true, `${first}a press on Play after a scroll`);
      }
      await come('runs'); at(await view(page), 'kept', true, 'moving');
    }
    if (what === 'early') for (const pause of [false, true]) {
      // The press comes before any script is here.
      await page.unrouteAll(); await page.goto('about:blank'); await hold('posing', 'runs'); await open(); await press('.tour'); await wait(500); if (pause) { await press('.onward'); await wait(200); }
      at(await view(page), 'kept', !pause, 'early'); await shot('early'); for (const step of ['posing', 'runs']) { await come(step); at(await view(page), 'kept', !pause, step); await shot(step); }
      // The scene that was stopped shows its end and doesn't play.
      if (pause) { const { done } = await view(page); await wait(900); const now = (await view(page)).done; if (now !== done || done < .01) bad(`the stopped scene plays: ${done} of the line, then ${now}`); }
    }
    if (what === 'moved') {
      // A browser goes to the name in the address when the scripts are here. Whoever has moved on since stays where they are.
      const scroll = async by => { if (phone) await page.evaluate(by => { dispatchEvent(new Event('touchstart')); scrollBy({ top: by, behavior: 'instant' }); }, by); else { await page.mouse.move(width / 2, height / 3); await page.mouse.wheel(0, by); } await wait(500); };
      const long = () => page.evaluate(() => -parseFloat(getComputedStyle(document.querySelector('#kept')).scrollMarginTop)), where = () => page.evaluate(() => (window.title ||= [...document.querySelectorAll('main>section,main>section :is(h3,summary),footer,footer a')].find(title => title.getBoundingClientRect().top >= 0)).getBoundingClientRect().top);
      // A scrollbar and a search in the page scroll without any other sign, and Command with an arrow is no sign that something is wanted from the page.
      const bar = by => () => page.evaluate(by => scrollBy({ top: by, behavior: 'instant' }), by);
      const go = {
        'an address below the tour alone': ['#privacy', null, 0], 'the scrollbar': ['#privacy', bar(1500), 0], ...!phone && engine !== 'firefox' && { 'Command and an arrow': ['#privacy', () => page.keyboard.press('Meta+ArrowDown'), 0] },
        'Play, then a scroll': ['', () => press('.tour'), 3, 'paste'], 'a name, then a scroll': ['', () => click('.line a[href="#filter"]'), 2, 'menu'], 'an address, then a scroll': ['#edit', null, 1, 'views'],
        'an address below the tour, then a scroll': ['#privacy', null, .8], 'the beginning of a list that folds': ['#more', null, -.1], 'the middle of a list that folds': ['#more', null, .8], 'Support, then a scroll up': ['', () => click('.bar a[href="#support"]'), -1.4], 'an address alone': ['#edit', null, 0, 'edit'],
      };
      for (const [when, [hash, first, scenes, end]] of Object.entries(go)) {
        await page.unrouteAll(); await page.goto('about:blank'); await hold('posing', 'runs'); await open(hash); if (first) { await first(); await wait(400); } if (scenes) await scroll(scenes * await long());
        const before = end ? 0 : await where(); if (end) at(await view(page), end, false, `${when}, early`); await come('posing', 900); if (end) at(await view(page), end, false, when); else if (Math.abs(await where() - before) > 12) bad(`${when}: the page moves by ${Math.round(await where() - before)} px`);
      }
      // The keys, and the focus stays where it was.
      await page.unrouteAll(); await page.goto('about:blank'); await hold('posing', 'runs'); await open(); await page.keyboard.press('ArrowRight'); await wait(200); await page.keyboard.press('ArrowRight'); await wait(300); at(await view(page), 'find', false, 'two arrows, early');
      await page.keyboard.press('ArrowLeft'); await page.keyboard.press('ArrowLeft'); await wait(700); await page.keyboard.press(' '); await wait(300); at(await view(page), 'kept', true, 'Space, early'); await page.focus('.onward'); await come('posing', 900); at(await view(page), 'kept', true, 'Space');
      if (!await page.evaluate(() => document.activeElement.matches('.onward'))) bad('the focus is lost');
      // A screen reader moves the focus without a key.
      await page.unrouteAll(); await page.goto('about:blank'); await hold('posing', 'runs'); await open('#privacy'); await page.evaluate(() => document.querySelector('.facts summary').focus({ preventScroll: true })); await come('posing', 900);
      if (!await page.evaluate(() => document.activeElement.matches('.facts summary'))) bad('the focus of a screen reader is lost');
      // Fonts that come late change the height of what is above. The browser scrolls then, so that nothing moves. That's no visitor, but a small scroll is one.
      await page.unrouteAll(); await page.goto('about:blank'); await hold('posing', 'runs'); await open('#privacy'); const name = () => page.evaluate(() => location.hash), names = [];
      await page.evaluate(() => { document.querySelector('#more .head').style.paddingBottom = '70px'; }); await wait(600); names.push(await name()); for (let i = 0; i < 6; i++) { await bar(4)(); await wait(60); } await wait(400); names.push(await name());
      if (names.join() !== '#privacy,') bad(`the address after a change above and after a small scroll: ${names}`);
    }
    if (what === 'soon') {
      // The headings stick to the window, so a title that doesn't says where the page is.
      const title = () => page.evaluate(() => document.querySelector('.privacy h3').getBoundingClientRect().top), down = async by => { if (phone) await page.evaluate(by => { dispatchEvent(new Event('touchstart')); scrollBy({ top: by, behavior: 'instant' }); }, by); else { await page.mouse.move(width / 2, height / 2); await page.mouse.wheel(0, by); } await wait(700); };
      await hold('posing', 'runs'); await open('#privacy'); await down(300); const before = await title(); await page.reload(commit); await wait(1100);
      if (Math.abs(await title() - before) > 3) bad(`a reload moves the page by ${Math.round(await title() - before)} px`);
      await come('posing', 900); if (Math.abs(await title() - before) > 12) bad(`after a reload the scripts move the page by ${Math.round(await title() - before)} px`);
      // In a list that folds when the scripts come, and with another scroll after the reload.
      for (const [from, by, more] of [['#more', 500, 0], ['#privacy', 300, 700]]) {
        await page.unrouteAll(); await page.goto('about:blank'); await hold('posing', 'runs'); await open(from); await down(by); await page.reload(commit); await wait(1100); if (more) { await page.evaluate(by => scrollBy({ top: by, behavior: 'instant' }), more); await wait(500); }
        const first = () => page.evaluate(() => (window.title ||= [...document.querySelectorAll('main>section :is(h3,summary)')].find(title => title.getBoundingClientRect().top >= 0)).getBoundingClientRect().top), stood = await first(); await come('posing', 900);
        if (Math.abs(await first() - stood) > 12) bad(`${from}: after a reload${more ? ' and a scroll' : ''} the scripts move the page by ${Math.round(await first() - stood)} px`);
      }
      if (touch) for (const late of [400, 1500]) {
        await page.unrouteAll(); await page.goto('about:blank'); await page.setViewportSize({ width, height }); await hold('posing', 'runs'); await open(); await press('.tour'); await wait(late); await page.setViewportSize({ width: height, height: width }); await wait(700);
        at(await view(page), 'kept', true, `turned after ${late} ms, early`); await come('posing', 900); at(await view(page), 'kept', true, `turned after ${late} ms`);
      }
      if (touch) {
        await page.unrouteAll(); await page.goto('about:blank'); await page.setViewportSize({ width, height }); await hold('posing', 'runs'); await open('#privacy'); await down(60); const part = () => page.evaluate(() => (window.title ||= [...document.querySelectorAll('main>section :is(h3,summary)')].find(title => title.getBoundingClientRect().top >= 0)).getBoundingClientRect().top), place = await part();
        await page.setViewportSize({ width: height, height: width }); await wait(700); if (Math.abs(await part() - place) > 3) bad(`a turn below the tour moves the page by ${Math.round(await part() - place)} px`);
      }
    }
    if (what === 'steps') for (const way of ['read', 'paused', 'a press on its name']) {
      // Only the first of the seven pictures comes at once.
      await page.unrouteAll(); await page.goto('about:blank'); await hold('posing', 'runs'); await page.route(/still\/setup-(code|[1-9])/, async route => { await wait(2500); await route.continue().catch(() => {}); });
      await open(way === 'a press on its name' ? '' : '#customize'); if (way === 'paused') { await press('.onward'); await wait(200); await press('.onward'); }
      await wait(1000); await page.evaluate(watch); await come('posing', way === 'a press on its name' ? 300 : 3500); if (way === 'a press on its name') { await click('.line a[href="#customize"]'); await wait(3500); }
      at(await view(page), 'customize', false, way); await shot(way.split(' ').pop()); await clean(way === 'a press on its name' ? 'an empty window' : '');
      const { done } = await view(page); await wait(1500); const now = (await view(page)).done; if (way === 'paused' ? now !== done : now === done) bad(`${way}: the line stands at ${done}, then at ${now}`);
    }
    if (what === 'up') for (const from of ['#edit', '#support']) {
      await page.unrouteAll(); await page.goto('about:blank'); await hold('runs'); await open(); await click(from === '#edit' ? '.line a[href="#edit"]' : '.bar a[href="#support"]'); await wait(1900); await shot(from.slice(1));
      const seen = await page.evaluate(() => new Promise(done => {
        const seen = new Set(), begun = performance.now(); document.querySelector('.to-top').click();
        // The words of the last scene fade for a moment.
        (function look() { const time = performance.now() - begun; if (time > 450) for (const head of document.querySelectorAll('.scene h1,.scene h2')) { const box = head.getBoundingClientRect(); if (box.bottom > 0 && box.top < innerHeight && +getComputedStyle(head.closest('.say')).opacity > .04) seen.add(head.closest('.scene').id); } if (time < 2600) requestAnimationFrame(look); else done([...seen]); })();
      }));
      if (seen.join() !== 'top') bad(`Top from ${from} shows ${seen}`); if (await page.evaluate(() => scrollY)) bad(`Top from ${from} doesn't reach the first screen`);
    }
    if (what === 'up') {
      // The line of the tour and the button of the opening have the same place on the first screen, so only one of them is there. Play keeps the focus after a click.
      const both = () => page.evaluate(() => ['.line', '.pause'].filter(name => +getComputedStyle(document.querySelector(name)).opacity > .1).join());
      await page.unrouteAll(); await page.goto('about:blank'); await open(); await comes('runs'); await click('.line a[href="#kept"]'); await wait(1500); await press('.onward'); await wait(300);
      await page.evaluate(() => scrollTo({ top: 0, behavior: 'instant' })); await wait(1600); let there = await both(); await shot('click'); if (there !== '.pause') bad(`the first screen after a click on Play shows ${there || 'neither'}`);
      if (!touch && engine !== 'webkit') { await page.focus('.tour'); for (let i = 0; i < 6 && !await page.evaluate(() => !!document.activeElement.closest('.line')); i++) await page.keyboard.press('Tab'); await wait(500); there = await both(); await shot('tab'); if (there !== '.line') bad(`the first screen with the Tab key in the line shows ${there || 'neither'}`); }
    }
    if (what === 'press') for (const late of [0, 150, 350]) {
      await page.unrouteAll(); await page.goto('about:blank'); await hold('runs'); await open('#edit'); const { x, y, width: w, height: h } = await page.locator('.to-top:visible,.to-up:visible').first().boundingBox();
      await page.evaluate(watch); await come('runs', late); await clean(); await (phone ? page.touchscreen.tap(x + w / 2, y + h / 2) : page.mouse.click(x + w / 2, y + h / 2)); await wait(1500);
      // Without a screen Firefox draws about 10 pictures a second, so the words take longer there.
      await page.waitForFunction(() => +getComputedStyle(document.querySelector('#top .say')).opacity > .9, null, { timeout: 7500 }).catch(() => {});
      const after = await view(page); if (after.y || !after.words.includes('top')) bad(`Top, pressed ${late} ms after the tour began to move, leads to ${after.scene} at ${after.y} px and shows ${after.words}`);
    }
    if (what === 'calm') {
      // Each drawing on a canvas of the rows, the line or a button is counted. Each drawing begins with clearRect.
      await page.addInitScript(() => {
        const clear = CanvasRenderingContext2D.prototype.clearRect; window.drawn = {};
        CanvasRenderingContext2D.prototype.clearRect = function (...box) { const at = this.canvas.closest?.('.stairs,.way,.store,.go,.to-top,.onward,.pause,.show [role=tab]'); if (at) { const name = at.matches('.stairs,.way') ? at.className : `button ${at.textContent.trim().slice(0, 24)}`; drawn[name] = (drawn[name] || 0) + 1; } return clear.apply(this, box); };
      });
      const go = (to, block = 'center') => page.evaluate(([to, block]) => document.querySelector(to).scrollIntoView({ block, behavior: 'instant' }), [to, block]);
      for (const [query, lies] of [['?date=07-01'], ['?style=snow', .06], ['?style=light-snow', .015], ['?style=wet', .012]]) {
        await page.goto('about:blank'); await open(query); if (!await comes('loaded')) bad(`${query}: it never loads to the end`);
        const { is, words } = await view(page); if (is !== 'below each other' || !words.includes('top')) bad(`${query}: the tour comes`);
        const still = async (ms, when) => { await page.evaluate(() => { drawn = {}; }); await wait(ms); const now = Object.entries(await page.evaluate(() => drawn)); if (now.length) bad(`${query}: ${when} it still moves: in ${ms / 1000} s ${now.slice(0, 3).map(([name, times]) => `${name} is drawn ${times} times`).join(', ')}${now.length > 3 ? ` and ${now.length - 3} more` : ''}`); };
        await go('.ice'); await wait(2500); await still(1000, 'at the rows');
        if (!await page.evaluate(() => [...document.querySelectorAll('.ice canvas')].some(canvas => canvas.width > 100) && !!document.querySelector('.ice .pup'))) bad(`${query}: the ice has no canvas or no fox`); await shot(query.split('=').pop());
        // The snow or the water lies on the rows and on the buttons. On the usual ice nothing does.
        const there = await page.evaluate(() => { const painted = canvas => { if (!canvas?.width) return 0; const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height); let n = 0; for (let i = 3; i < data.length; i += 4) n += data[i] > 40; return n / data.length * 4; }; return { rows: painted(document.querySelector('.stairs canvas')), button: painted(document.querySelector('.store .cap')) }; });
        if (query !== '?date=07-01' && query !== '?style=snow' && !(there.rows > .02)) bad(`${query}: nothing lies on the rows (${(there.rows * 100).toFixed(1)} % of them)`);
        if (lies && !(there.button > lies)) bad(`${query}: nothing lies on the buttons (${(there.button * 100).toFixed(1)} % of the first one)`);
        // Its warmth takes the mist away at once here, too: the lighter button below it would make the words hard to read.
        if (query === '?style=wet') {
          await go('.store'); await wait(900); const ink = () => page.evaluate(() => { const canvas = document.querySelector('.store .cap'), { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height); let n = 0; for (let i = 3; i < data.length; i += 4) n += data[i] > 10; return n / data.length * 4; }), feel = type => page.evaluate(type => document.querySelector('.store').dispatchEvent(new PointerEvent(type)), type), cold = await ink();
          await feel('pointerenter'); await wait(200); const warm = await ink(); await feel('pointerleave'); await wait(700); const again = await ink(); if (!(cold > .3) || warm || Math.abs(again - cold) > .02) bad(`${query}: the mist covers ${(cold * 100).toFixed(0)} % of a cold button, ${(warm * 100).toFixed(0)} % of a warm one and ${(again * 100).toFixed(0)} % after it`);
        }
        // A button that comes into view a second time has its water or snow already. It stays as it is, also after the longest pause between two drops.
        await go('.show [role=tab]'); await wait(2500); await still(1000, 'at the choices'); await go('#top', 'start'); await wait(700); await go('.show [role=tab]'); await wait(1000); await still(5500, 'back at the choices');
      }
      if (!await page.evaluate(() => { const image = document.querySelector('#kept .still img'); image.scrollIntoView({ block: 'center', behavior: 'instant' }); return image.decode().then(() => image.naturalWidth > 1000); })) bad('a scene has no full picture');
    }
    if (what === 'swipe') for (const step of ['posing', 'runs']) {
      // Whoever scrolls from the top starts the tour, before the scripts are here and after that.
      if (phone) { if (step === 'runs') left_out.push(`${size} ${what}`); continue; }
      await page.unrouteAll(); await page.goto('about:blank'); await hold(...step === 'posing' ? ['posing', 'runs'] : ['runs']); await open(); await page.mouse.move(width / 2, height / 2); for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, height / 6); await wait(16); } await wait(400);
      if (step === 'posing') await come('posing'); await come('runs'); const after = await view(page); if (!after.playing || !/kept|find/.test(after.scene)) bad(`after one swipe before it's ${step} the tour stands at ${after.scene} and ${after.playing ? 'plays' : 'rests'}`);
    }
    if (what === 'turn') {
      // What stands in the middle is still in the window when it has another width, and again when it's turned back.
      const sides = [['turned', { width: height, height: width }], ['turned back', { width, height }]];
      const go = name => page.evaluate(name => { const box = document.querySelector(name).getBoundingClientRect(); scrollTo({ top: scrollY + box.top - innerHeight * .45, behavior: 'instant' }); }, name);
      const top = name => page.evaluate(name => { const box = document.querySelector(name).getBoundingClientRect(); return Math.round((box.top + Math.min(box.height, 60) / 2) / innerHeight * 100); }, name);
      await hold('posing', 'runs'); await open(); await click('.line a[href="#edit"]'); await wait(900);
      for (const step of ['early', 'posing', 'runs']) { if (step !== 'early') await come(step, 1000); for (const [side, now] of sides) { await page.setViewportSize(now); await wait(900); at(await view(page), 'edit', false, `${step}, ${side}`); if (step === 'early') await shot(side); } }
      for (const name of ['.view .pane', '.ice>div:nth-child(2)', '#support']) { await go(name); await wait(700); for (const [side, now] of sides) { await page.setViewportSize(now); await wait(700); const place = await top(name); if (place < 0 || place > 100) bad(`${name} is at ${place} % of the window after it was ${side}`); } }
    }
    if (what === 'reload') {
      await hold('runs'); await open(); await click('.line a[href="#edit"]'); await wait(900);
      // It was a race once, so it's done some times.
      for (let i = 0; i < 4; i++) { await page.reload(commit); await wait(900); at(await view(page), 'edit', false, `reload ${i + 1} in Edit with slides`); }
      free(); await page.unrouteAll(); await page.goto('about:blank');
      await open(); await comes('runs'); await click('.line a[href="#edit"]'); await wait(1200); await page.reload(); if (!await comes('runs')) bad('the tour never moves'); await wait(1500); at(await view(page), 'edit', false, 'a reload in Edit');
      const place = () => page.evaluate(() => Math.round(document.querySelector('#more').getBoundingClientRect().top));
      await click('.bar a[href="#support"]'); await wait(2600); await page.evaluate(() => scrollBy({ top: -300, behavior: 'instant' })); await wait(900); const before = await place();
      await page.reload(); await comes('runs'); await wait(1500); const after = await place(); /* The rows of ice grow by a few pixels when the fox comes. */ if (Math.abs(before - after) > 10) bad(`a reload below the tour moves the page by ${after - before} px`);
    }
    if (what === 'broken') for (const file of ['window.js', 'menu.js', 'flow.js', 'opening.js', 'later.js', 'take.js', 'top.js']) {
      await page.unrouteAll(); await page.route('**/' + file, route => route.fulfill({ status: 404, body: '' })); await page.goto('about:blank'); await open(); await wait(700);
      const start = await view(page); if ((start.is === 'below each other') === (file === 'top.js') || !start.words.includes('top')) bad(`without ${file} the first screen shows ${start.words}, the page is ${start.is}`);
      if (file !== 'top.js') { await page.click('.tour'); await wait(900); const next = await view(page); if (!next.words.includes('kept')) bad(`without ${file} See the app leads to ${next.words}`); const seen = await page.evaluate(() => { const image = document.querySelector('#kept .still img'); return image.decode().then(() => image.naturalWidth > 1000, () => false); }); if (!seen) bad(`without ${file} the full picture is missing`); }
      errors.length = 0;
    }
    if (what === 'broken') {
      await page.unrouteAll(); await page.route(/ice\.js|ice-secret/, route => route.abort()); await page.goto('about:blank'); await open(); await comes('loaded'); await click('.line a[href="#key"]');
      const far = () => page.evaluate(() => parseFloat(document.querySelector('.line').style.getPropertyValue('--done'))); await wait(4500); const before = await far(); await wait(1500); if (!(await far() > before)) bad('without the pictures of the ice the tour stops in Key and pin');
    }
    if (what === 'broken') for (const [file, query] of [...['events.js', 'trail.js', 'ice-looks.js', 'pup-looks.js', 'pup.js', 'stairs.js', 'perch.js'].map(file => [file, 'date=07-01']), ['pup.js', 'date=12-25'], ['snow-caps.js', 'date=12-25'], ['dust.js', 'style=light-snow'], ['snow-caps.js', 'style=light-snow'], ['water.js', 'style=wet'], ['dew.js', 'style=wet'], ['rime.js', 'style=wet']]) {
      await page.unrouteAll(); await page.route('**/' + file, route => route.abort()); await page.goto('about:blank'); await page.goto(address + `?${query}#privacy`);
      if (!await comes('loaded')) bad(`without ${file} on ${query} it never is loaded`); if (!await page.evaluate(() => document.documentElement.classList.contains('moves'))) bad(`without ${file} on ${query} there is no tour`); await page.evaluate(() => document.querySelector('.ice').scrollIntoView({ block: 'center', behavior: 'instant' })); await wait(700);
      // The words stay on a block, light on dark ice or dark on pale ice. The small fox may stand before them, so she's out of the picture.
      await page.addStyleTag({ content: '.ice .pup{visibility:hidden!important}' });
      // On the ice of the new styles lie single flakes and drops.
      for (const one of await rows(page)) { const contrast = query.startsWith('style=') ? one.mostly : one.contrast; if (contrast < 4.5) bad(`without ${file} on ${query} "${one.words}" has a contrast of ${contrast.toFixed(1)} to 1`); }
      const bare = await page.evaluate(() => { const bed = document.querySelector('.ice .bed'); return getComputedStyle(document.querySelector('.ice>div')).backgroundImage === 'none' && !bed?.getContext('2d').getImageData(0, 0, bed.width, bed.height).data.some(Boolean); }); if (bare) bad(`without ${file} on ${query} the rows lie on no ice`);
      // The line of scenes is there, drawn or plain, and leads to its scenes.
      await click('.line a[href="#find"]'); await wait(1200); const line = await page.evaluate(() => { const canvas = document.querySelector('.way .trail'), track = document.querySelector('.way .track'); return !!canvas?.width && canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height).data.some(Boolean) || !!track?.checkVisibility() && track.getBoundingClientRect().width > 100; });
      if (!line) bad(`without ${file} on ${query} there is no line`); if (!(await view(page)).words.includes('find')) bad(`without ${file} on ${query} the line doesn't lead to its scene`);
      // The frost makes a button a layer of its own. Without it the water has to stay behind the words all the same, and be seen on the button.
      if (file === 'rime.js') {
        const tab = '.show [role=tab][aria-selected=false]'; await page.evaluate(spot => document.querySelector(spot).scrollIntoView({ block: 'center', behavior: 'instant' }), tab); await wait(2500);
        const front = await page.evaluate(() => [...document.querySelectorAll('canvas.cap')].filter(canvas => canvas.offsetWidth && !(+getComputedStyle(canvas).zIndex < 0)).length); if (front) bad(`without ${file} on ${query} the water of ${front} buttons is in front of their words`);
        const picture = () => page.locator(tab).first().screenshot(), seen = await picture(); await page.addStyleTag({ content: 'canvas.cap{visibility:hidden!important}' }); if (seen.equals(await picture())) bad(`without ${file} on ${query} the water on a button can't be seen`);
      }
      if (process.env.SAY && errors.length) console.log(name, `without ${file} on ${query}: ${errors.join(', ')}`); errors.length = 0;
    }
    if (what === 'frost') {
      const line = await halves('ice-bloom-dark');
      try {
        await page.goto(line.address, commit); if (!await comes('runs')) bad('it never is runs'); await click('.line a[href="#find"]');
        await page.waitForFunction(() => document.querySelector('.store canvas'), null, { timeout: 20000 }); await wait(1600); line.go(); await wait(1200);
        // The first screen is behind the tour, so its button waits. It freezes in front of the visitor who comes back.
        await page.evaluate(rime, '.store'); await wait(3400); let [much] = await page.evaluate(rime, '.store'); if (much > .01) bad(`the button of the first screen freezes behind the tour: ${much.toFixed(2)}`);
        await click('.to-top'); await page.waitForFunction(() => document.querySelector('#top').classList.contains('here')); await wait(4200);
        let whole; [much, whole] = await page.evaluate(rime, '.store'); await shot('top'); if (!(whole > .1) || Math.abs(much - whole) > .02) bad(`the button of the first screen has ${much.toFixed(2)} of frost instead of ${whole.toFixed(2)}`);
        const at = await page.evaluate(() => scrollY); if (at > 2) bad(`Top leads to ${at} px`);
      } finally { line.close(); }
    }
    if (what === 'motion') {
      await page.addInitScript(() => {
        window.motion = { parts: [], faults: new Set() };
        const look = () => {
          const box = document.querySelector('.loop'), on = box ? [...box.querySelectorAll('video.on,picture.on')] : [];
          if (on.length) {
            const [one] = on, film = one.tagName === 'VIDEO', name = (box.dataset.part || 'freeze') + (film ? '' : ' still'); if (motion.parts.at(-1) !== name) motion.parts.push(name);
            if (on.length > 1) motion.faults.add('two parts at once'); if (film && one.readyState < 2) motion.faults.add(`${name} is empty`); if (!film && !one.querySelector('img').naturalWidth && performance.now() > 3000) motion.faults.add(`${name} has no picture`);
            // While one part comes, the one before still covers the night.
            const least = [...box.querySelectorAll('video,.slides img')].reduce((left, el) => left * (1 - getComputedStyle(el).opacity), 1); if (least > .02 && performance.now() > 3000) motion.faults.add(`${name} comes out of the night (${least.toFixed(2)})`);
          }
          requestAnimationFrame(look);
        }; look();
      });
      await open(); if (!await page.waitForSelector('.loop.rolls').then(() => true, () => false)) bad('the motion never begins'); await wait(21000);
      const { parts, faults: found } = await page.evaluate(() => ({ parts: motion.parts, faults: [...motion.faults] })); for (const fault of found) bad(fault);
      const names = await page.evaluate(() => [...document.querySelectorAll('.slides picture')].map(part => part.dataset.small.match(/(\w+)-small/)[1])), films = parts.filter(name => !name.endsWith('still')); if (films.length < 4 || films.join() !== names.slice(0, films.length).join()) bad(`the parts come as ${parts.join(', ')}`);
    }
    if (what === 'film' || what === 'line') {
      const asked = []; page.on('request', ask => asked.push(ask.url().split('?')[0])); const films = () => asked.filter(file => FILM.test(file)), rolls = ms => page.waitForSelector('.loop.rolls', { timeout: ms }).then(() => true, () => false);
      const up = async () => { await click('.to-top'); await page.waitForFunction(() => document.querySelector('#top').classList.contains('here')); };
      if (what === 'film') {
        // The visitor is in the tour before the film has come. Once the rest is here, the film loads although nobody sees it.
        await hold('runs'); await open(); if (!await comes('posing')) bad('it never is posing'); await click('.line a[href="#find"]'); await wait(600); const before = films().length; await come('runs'); if (!await comes('loaded')) bad('it never is loaded');
        await wait(3000); if (films().length === before) bad('nothing loads the motion while the visitor is in the tour'); await up(); if (!await rolls(1500)) bad('the motion is not here for the visitor who comes back'); if (new Set(films().slice(before)).size < films().length - before) bad('a film is loaded twice'); await shot('back');
      } else {
        // They come back while the rest is still on its way. The film gets the line, and the rest waits for it.
        await hold('runs'); await gate('fox', /pup\.js/); await gate('film', FILM); await open(); await comes('posing'); await click('.line a[href="#find"]'); await wait(600); await come('runs'); if (!await comes('frosted')) bad('it never is frosted');
        await page.waitForFunction(() => document.querySelector('script[src="pup.js"]')); await up(); await wait(500); asked.length = 0; gates.fox(); await wait(2500); if (asked.some(file => file.endsWith('night.js'))) bad('the night takes the line from the film'); gates.film(); if (!await rolls(4000)) bad('the film never comes'); if (!await comes('loaded')) bad('the rest never comes');
      }
    }
    if (what === 'stuck') {
      const line = await halves('.mp4'); try { await page.goto(line.address, commit); if (!await page.waitForFunction(() => document.documentElement.classList.contains('loaded'), null, { timeout: 20000 }).then(() => true, () => false)) bad('the rest of the page waits for a film that has stopped'); } finally { line.close(); }
    }
    if (what === 'away') {
      const asked = []; page.on('request', ask => { if (FILM.test(ask.url())) asked.push(ask.url()); });
      await open('#privacy'); if (!await comes('loaded')) bad('it never is loaded'); await wait(1500); if (asked.length) bad('the film loads for a visitor below the tour');
      await click('.to-top'); if (!await page.waitForSelector('.loop.rolls', { timeout: 8000 }).then(() => true, () => false)) bad('the film never comes for whoever goes up');
    }
    if (what === 'simple') {
      await open('?simple'); await wait(2500); const { is } = await view(page); if (is !== 'posing') bad(`with ?simple the page is ${is}`);
      const slides = new Set(); await click('.tour'); for (let i = 0; i < 11; i++) { await wait(450); slides.add(await page.evaluate(() => document.querySelector('.live:not(.gone) .face').innerHTML)); } if (slides.size < 3) bad(`the first scene has ${slides.size} slides in 5 seconds`); await shot('1');
      await page.goto(address + '?simple=2'); await wait(900); if ((await view(page)).is !== 'posing') bad('with ?simple=2 the tour moves at once'); if (!await comes('runs')) bad('with ?simple=2 the tour never moves');
      await page.goto(address + '?simple=abc'); if (!await comes('runs')) bad('nonsense in ?simple= holds the slides');
      // ?style=simplify stays with its slides for good, and asks for no film and for nothing that comes later. On a usual day and on one with snow.
      await page.goto('about:blank'); const asked = []; page.on('request', ask => asked.push(ask.url().split('?')[0]));
      const still = () => page.evaluate(() => [...document.querySelectorAll('.loop .slides picture')].findIndex(picture => picture.classList.contains('on')));
      const changes = async () => { const was = await still(); return page.waitForFunction(was => [...document.querySelectorAll('.loop .slides picture')].findIndex(picture => picture.classList.contains('on')) !== was, was, { timeout: 9000 }).then(() => true, () => false); };
      let plain; for (const date of ['07-01', '12-25']) {
        asked.length = 0; await page.goto(`${address}?style=simplify&date=${date}`); await wait(2500);
        const stays = async when => { const { is } = await view(page); if (is !== 'posing') bad(`with ?style=simplify on ${date} the page is ${is} ${when}`); };
        await stays('after it has loaded'); await press('.tour'); await wait(2500); await stays('after Play the tour');
        await page.evaluate(() => document.querySelector('.ice').scrollIntoView({ block: 'center', behavior: 'instant' })); await wait(1500); await stays('at the rows');
        if (date === '07-01') {
          plain = await rows(page); for (const { words, text, ice, contrast } of plain) if (text > .1 || ice < .35 || contrast < 4.5) bad(`"${words}" isn't dark on pale ice: words ${text.toFixed(2)}, ice ${ice.toFixed(2)}, contrast ${contrast.toFixed(1)} to 1`);
          if (await page.evaluate(() => document.querySelectorAll('.ice canvas').length)) bad('a script has drawn on the rows');
          if (await page.evaluate(() => [...document.querySelectorAll('.ice>div')].some(row => ['::before', '::after'].some(part => getComputedStyle(row, part).content !== 'none')))) bad('frost lies on the plain rows, and it belongs to the buttons');
        }
        await click('.to-top'); await page.waitForFunction(() => document.querySelector('#top').classList.contains('here')); await wait(900);
        await press('.pause'); await wait(1000); await press('.pause'); const label = await page.locator('.pause span').textContent(); if (label !== 'Pause motion') bad(`after two presses the button says ${label}`);
        if (!await changes() || !await changes()) bad('the pictures of the opening stand still after Pause motion and Play motion'); await stays('at the end');
        const later = await page.evaluate(() => [...document.querySelectorAll('script[data-for]')].map(script => script.dataset.src)); if (!later.length) bad('the page names no later script');
        const wrong = asked.filter(file => file.endsWith('.mp4') || later.some(name => file.endsWith('/' + name))); if (wrong.length) bad(`with ?style=simplify on ${date} the page asks for ${wrong.map(file => file.split('/').pop())}`);
        await shot('simplify-' + date);
      }
      // The rows are pale from the first moment on: no script has to run for it.
      await page.route(/\.js$/, route => route.abort()); await page.goto(address + '?style=simplify&date=07-01');
      for (const { words, text, ice } of await rows(page)) if (text > .1 || ice < .35) bad(`without scripts "${words}" isn't dark on pale ice`);
      // And they look like the ice that a script draws later, so nothing flashes.
      await page.unrouteAll(); await page.goto(address + '?style=ice'); if (!await comes('loaded')) bad('it never is loaded'); await page.evaluate(() => document.querySelector('.ice').scrollIntoView({ block: 'center', behavior: 'instant' })); await page.waitForSelector('.ice.bare'); await page.addStyleTag({ content: '.ice .pup{visibility:hidden!important}' });
      (await rows(page)).forEach(({ words, ice }, i) => { const was = plain[i].ice, much = (Math.max(ice, was) + .05) / (Math.min(ice, was) + .05); if (process.env.SAY) console.log(name, `"${words}": plain ${was.toFixed(2)}, drawn ${ice.toFixed(2)}`); if (much > 1.3) bad(`the ice behind "${words}" changes from ${was.toFixed(2)} to ${ice.toFixed(2)} when it's drawn`); });
    }
    if (what === 'style') {
      const asked = []; page.on('request', ask => asked.push(ask.url().split('?')[0]));
      // Each call that lays or moves something on the ice (dust.js, water.js) is counted. perch.js asks the layer only what she likes to do.
      await page.addInitScript(() => { window.layered = 0; });
      await page.addInitScript(watched(factory => () => { const over = factory(); for (const [part, does] of Object.entries(over || {})) if (typeof does === 'function' && part !== 'likes') over[part] = (...its) => { layered++; return does.apply(over, its); }; return over; }));
      const show = async (query, when) => { await page.goto('about:blank'); asked.length = 0; await page.goto(address + query); if (!await comes('loaded')) bad(`${when}: it never is loaded`); await wait(1000); };
      // Every choice, one group after the other, faster than snow or frost settle on the buttons. A fault in a script is an error.
      const walk = () => page.evaluate(async () => { const rest = ms => new Promise(done => setTimeout(done, ms)); for (const head of document.querySelectorAll('.group h3 button')) { head.scrollIntoView({ block: 'center', behavior: 'instant' }); head.click(); await rest(250); for (const tab of document.querySelectorAll('.choices:not([hidden]) [role=tab]')) { tab.click(); await rest(40); } } await rest(900); });
      // The scripts that not every style has, what lies on the ice, and if something lies on the buttons
      const STYLES = { ice: ['', 'ice-looks.js'], snow: ['', 'snow-caps.js'], 'light-snow': ['snow', 'ice-looks.js', 'dust.js', 'snow-caps.js'], wet: ['water', 'ice-looks.js', 'water.js', 'dew.js'] };
      const OWN = [...new Set(Object.values(STYLES).flatMap(([, ...files]) => files))], fetched = () => new Set(asked.filter(file => file.endsWith('.js')).map(file => file.split('/').pop()));
      const dressed = () => page.evaluate(() => ({ style: document.documentElement.dataset.style, over: document.documentElement.dataset.over, caps: document.querySelectorAll('canvas.cap').length, scripts: [...document.scripts].map(script => script.getAttribute('src')) }));
      const wanted = async (style, when) => {
        const is = await dressed(), [over, ...own] = STYLES[style], got = fetched(), lies = style !== 'ice';
        if (is.style !== style || is.over !== over) bad(`${when}: the style is ${is.style} with "${is.over}" on the ice, and not ${style} with "${over}"`);
        if (lies !== is.caps > 0) bad(`${when}: ${is.caps} buttons carry something`);
        for (const file of OWN) if (own.includes(file) !== got.has(file) || own.includes(file) !== is.scripts.includes(file)) bad(`${when}: ${file} is ${got.has(file) ? '' : 'not '}asked for`);
      };
      const failed = query => { if (errors.length) { bad(`${query}: error ${errors[0]}`); errors.length = 0; } };
      await show('?style=snow', '?style=snow'); await wanted('snow', '?style=snow');
      if (!await page.waitForFunction(snowed, null, { timeout: 9000 }).then(() => true, () => false)) bad('no snow lies on a button in view'); await shot('snow');
      const snow = await page.evaluate(looks); await walk(); failed('?style=snow');
      await show('?style=ice', '?style=ice'); await wanted('ice', '?style=ice'); await shot('ice');
      const ice = await page.evaluate(looks), usual = fetched(); await walk(); failed('?style=ice');
      const same = (dress, style) => {
        const other = new Map(dress.map(([place, , look]) => [place, look])), changed = ice.filter(([place, , look]) => other.get(place) !== look).map(([place, name, look]) => `${name} from ${look} to ${other.get(place) || 'nothing'}`);
        if (ice.length < 40 || ice.length !== dress.length) bad(`${ice.length} words with ice, ${dress.length} with ${style}`);
        if (changed.length) bad(`${style} changes more than the buttons and the ice, ${changed.length} places, such as ${changed.slice(0, 2).join(' and ')}`);
      };
      same(snow, 'snow');
      // Light snow and water are the usual ice with something on it: all that the usual page loads, and their own scripts.
      for (const style of ['light-snow', 'wet']) {
        const query = '?style=' + style; await show(query, query); await wanted(style, query); const got = fetched();
        const [, ...own] = STYLES[style], more = [...got].filter(file => !usual.has(file)).sort(), less = [...usual].filter(file => !got.has(file));
        if (more.join() !== own.filter(file => !usual.has(file)).sort().join() || less.length) bad(`${query} loads ${more.join() || 'nothing'} beside the scripts of the usual page, and not ${less.join() || 'nothing'} of them`);
        if (!await page.waitForFunction(snowed, null, { timeout: 9000 }).then(() => true, () => false)) bad(`${query}: nothing lies on a button in view`); await shot(style);
        same(await page.evaluate(looks), style); await walk(); failed(query); if (!await page.evaluate(() => layered)) bad(`${query}: nothing lies on the ice`);
      }
      // The line is drawn on every ground, also where the address takes the ice away from a style, and so are the rows. With a line in the address
      // nothing lies on their ice, even on the usual one, and the buttons keep what the style gives them.
      for (const query of ['?style=snow', '?line=fire', '?style=light-snow&line=fire', '?style=wet&line=snow', '?style=light-snow&line=ice', '?style=wet&line=ice']) {
        await show(query, query); if (query.endsWith('line=ice') && !await page.waitForFunction(snowed, null, { timeout: 9000 }).then(() => true, () => false)) bad(`${query}: nothing lies on a button in view`); const painted = spot => page.evaluate(spot => { const canvas = document.querySelector(spot); if (!canvas?.width) return 0; const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height); let n = 0; for (let i = 3; i < data.length; i += 4) n += data[i] > 40; return n; }, spot);
        if (query.includes('line=') && (await dressed()).over !== '') bad(`${query}: something lies on the line`);
        await click('.line a[href="#find"]'); await wait(1200); if (!(await painted('.way .trail') > 100)) bad(`${query}: the line isn't drawn`);
        await page.evaluate(() => document.querySelector('.ice').scrollIntoView({ block: 'center', behavior: 'instant' })); await wait(1500); if (!(await painted('.stairs canvas') > 100)) bad(`${query}: nothing is drawn on the rows`);
        const laid = await page.evaluate(() => layered); if (query.includes('line=') && laid) bad(`${query}: something is laid on the ice, ${laid} calls`);
        failed(query);
      }
      // The date of the visitor decides when the address says nothing.
      for (const [date, style, when] of [[new Date(2026, 11, 25, 12), 'snow', 'on 25 December'], [new Date(2027, 6, 1, 12), 'ice', 'on 1 July']]) { await page.clock.setFixedTime(date); await show('', when); await wanted(style, when); }
    }
    // The same chance in each run, so the same beads of water: ?seed= in the address chooses it, and the page doesn't know the word.
    if (what === 'ice') await page.addInitScript(() => { let seed = 1 + +(new URLSearchParams(location.search).get('seed') || 0); Math.random = () => (seed = seed * 16807 % 2147483647) / 2147483647; });
    if (what === 'ice') for (const style of ['ice', 'light-snow', 'wet']) {
      await page.goto(address + (style === 'ice' ? '?date=07-01' : `?style=${style}`)); if (!await comes('loaded')) bad(`${style}: it never is loaded`);
      const found = await page.evaluate(() => {
        const SHARP = 2, all = [], part = v => (v /= 255) <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4, vs = (a, b) => ((Math.max(a, b) + .05) / (Math.min(a, b) + .05)).toFixed(2);
        const read = (c, x, y, w, h) => { const { data } = c.getImageData(x * SHARP, y * SHARP, w * SHARP, h * SHARP), lights = []; for (let i = 0; i < data.length; i += 4) lights.push(.2126 * part(data[i]) + .7152 * part(data[i + 1]) + .0722 * part(data[i + 2])); return lights.sort((a, b) => a - b); };
        // How blue it is: 0 is gray. Young ice is thin, and the night makes it gray. Pale ice doesn't get lighter or darker with its age, only bluer.
        const tint = (c, x, y, w, h) => { const { data } = c.getImageData(x * SHARP, y * SHARP, w * SHARP, h * SHARP), sum = [0, 0]; for (let i = 0; i < data.length; i += 4) { sum[0] += data[i]; sum[1] += data[i + 2]; } return 1 - sum[0] / sum[1]; };
        // Draws a block and says how much of it is cracked: the length of all cracks times how clear they are, for 100 px. A crack is a blue line and a white one.
        const draw = (c, block) => {
          let cracked = 0, last = null, long = 0; const { stroke, moveTo, lineTo, beginPath } = c;
          Object.assign(c, { beginPath() { long = 0; beginPath.call(c); }, moveTo(x, y) { last = [x, y]; moveTo.call(c, x, y); }, lineTo(x, y) { long += Math.hypot(x - last[0], y - last[1]); last = [x, y]; lineTo.call(c, x, y); }, stroke() { if (/^#(1852a4|ffffff)$/.test(c.strokeStyle)) cracked += long * c.globalAlpha; stroke.call(c); } });
          Object.assign(block, CFLooks.draw(c, block)); return cracked / (block.x1 - block.x0) * 100;
        };
        const at = (lights, much) => lights[Math.floor((lights.length - 1) * much)], lamp = CFIce.lamps(1, SHARP), Y = 30;
        const faces = {}, blue = {}, bright = {}, broken = {}, [r, g, b] = getComputedStyle(document.querySelector('.ice>div')).color.match(/[\d.]+/g).map(part), ink = .2126 * r + .7152 * g + .0722 * b;
        for (const [name, wide, down, age] of [['the line', 900, 13.4], ['the line on a phone', 330, 9.4], ...[0, .25, .5, .75, 1].flatMap(age => [180, 600].map(wide => [`a row of ${wide} px and the age ${age}`, wide, 32, age]))]) {
          let c = CFSnow.sheet(wide + 20, 90, SHARP, c => { c.fillStyle = '#03123a'; c.fillRect(0, 0, wide + 20, 90); }).getContext('2d'); const words = age === undefined ? [] : [[23, 80], [wide - 76, wide - 6]];
          // What lies on the ice in this style: a little snow or water, as trail.js and stairs.js lay it (dust.js, water.js).
          const over = window.CFOver?.[document.documentElement.dataset.over]?.(), block = { x0: 10, x1: wide + 10, y: Y, down, age, words, ...over?.ice(age ?? .5) };
          const cracked = draw(c, block); if (age !== undefined) broken[age] = (broken[age] || 0) + cracked;
          over?.lay([block], wide + 20, 90, SHARP, 0, 0);
          const places = []; for (let x = 40; x < wide - 20; x += 26) places.push(x);
          // The words are read with all of it on them, the steps in the place where she has trodden it away.
          const dressed = steps => { const on = CFSnow.sheet(wide + 20, 90, SHARP, () => {}).getContext('2d'); on.drawImage(bare.canvas, 0, 0, wide + 20, 90); over.below(on, put => steps.forEach(x => put(x, Y + 1, 1)), [], 0, 0); return on; }, bare = c;
          if (over) { c = dressed([]); over.above(c); }
          if (age !== undefined) { const face = read(c, 84, Y + 10, wide - 164, 18); faces[age] = at(face, .5); blue[age] = tint(c, 84, Y + 10, wide - 164, 18); bright[age] = Math.max(bright[age] || 0, +(100 * face.filter(light => vs(light, at(face, .5)) > 2).length / face.length).toFixed(1)); for (const [a, b] of words) all.push({ name, what: 'the words', least: 4.5, is: vs(ink, at(read(c, a, Y + 10, b - a, 17), ink < .2 ? .03 : .97)) }); }
          // A paw against the ice around it, at the place where it's hardest to see. On pale ice it's dark, in snow and on a dark ground it may be light.
          if (over) c = dressed(places); else c = bare;
          for (const x of places) lamp(c, x, Y + 1, 9, 1, 1, Y + 6.5);
          over?.above(c);
          // In light snow a paw shines in the hollow it has trodden, with the white snow around that. So there the ring of the hollow counts, 3 px wide and as high as the paw.
          const [far, broad, up, tall, much] = document.documentElement.dataset.over === 'snow' ? [4, 3, 1, 5, .5] : [6, 4, 4, 9, .6];
          const steps = places.map(x => { const paw = read(c, x - 5, Y - 4, 10, 9), ground = at([...read(c, x - far - broad, Y - up, broad, tall), ...read(c, x + far, Y - up, broad, tall)].sort((a, b) => a - b), much); return Math.max(vs(at(paw, .93), ground), vs(at(paw, .07), ground)); });
          all.push({ name, what: 'a step', least: 3.6, is: steps.sort((a, b) => a - b)[0] });
        }
        for (const age in faces) all.push({ name: `a row of the age ${age}`, what: 'how light the ice is', least: .35, is: faces[age] });
        all.push({ name: 'the rows', what: 'how blue the oldest one is against the youngest', least: document.documentElement.dataset.style === 'wet' ? 1.25 : 1.15, is: (blue[1] / blue[0]).toFixed(2) });
        // Ice that melts breaks, and ice of a hundred years is whole.
        const ages = Object.keys(broken).sort((a, b) => a - b);
        ages.slice(1).forEach((age, i) => all.push({ name: `the rows of the age ${ages[i]} and ${age}`, what: 'the cracks of the younger one against the older one', least: 1.25, is: broken[ages[i]] / Math.max(broken[age], 1), more: `${broken[ages[i]].toFixed(0)} and ${broken[age].toFixed(0)}` }));
        // And on the page: the words cover most of the shortest row, and cracks are faint under words, but it still has to look the most broken.
        const list = document.querySelector('.ice'), screen = document.documentElement.clientWidth - list.getBoundingClientRect().left, real = [...list.querySelectorAll(':scope>div')];
        const torn = real.map((box, i) => { const x0 = box.offsetLeft, x1 = Math.min(x0 + box.offsetWidth, screen + 20); return draw(document.createElement('canvas').getContext('2d'), { x0, x1, y: box.offsetTop + box.clientTop, down: box.offsetHeight - box.clientTop - (i ? 0 : 16), age: i / (real.length - 1), words: [...box.children].map(word => [word.offsetLeft, word.offsetLeft + word.offsetWidth]) }); });
        all.push({ name: `"${real[0].children[0].textContent}" on the page`, what: 'its cracks against those of the next rows', least: 1.5, is: torn[0] / Math.max(...torn.slice(1)), more: torn.map(one => one.toFixed(0)).join(', ') });
        // The frost belongs to the buttons. It covers 11 to 22 % of a row with bright places. The cracks and the layers of an old block are faint.
        for (const [age, light] of Object.entries(bright)) if (age >= .5) all.push({ name: `a row of the age ${age}`, what: 'the bright places in it', most: 5, is: light });
        return all;
      });
      const lacks = await page.evaluate(() => { const { over } = document.documentElement.dataset; return over && typeof window.CFOver?.[over] !== 'function' ? over : ''; }); if (lacks) bad(`${style}: there's no CFOver.${lacks}`);
      const wide = await page.evaluate(() => ['.way', '.stairs'].map(place => parseFloat(getComputedStyle(document.querySelector(`${place} .pup svg`)).width))); if (!wide[0] || wide[0] !== wide[1]) bad(`the fox is ${wide[0]} px wide on the line and ${wide[1]} px on the rows`);
      // How old a block looks is for the usual ice. The others have to be read and to show her steps. Wet ice has melted in all rows, but each keeps the color of its age.
      const held = style === 'ice' ? found : found.filter(({ what }) => what === 'the words' || what === 'a step' || style === 'wet' && what.startsWith('how blue'));
      if (process.env.SAY) {
        for (const what of new Set(held.map(one => one.what))) { const [worst] = held.filter(one => one.what === what).sort((a, b) => a.most ? b.is - a.is : a.is - b.is); console.log(`${style}: ${what} ${(+worst.is).toFixed(2)} ${worst.most ? '%' : worst.least < 1 ? '' : 'to 1'} on ${worst.name}`); }
        for (const one of held) if (one.more) console.log(`the cracks on ${one.name}: ${one.more}`);
      }
      for (const { name, what, most, is } of held) if (most && !(is <= most)) bad(`${style}: ${what} on ${name} cover ${is} % of it, and ${most} % is the most`);
      for (const { name, what, least, is } of held) if (least && !(is >= least)) bad(`${style}: ${what} on ${name} is only ${(+is).toFixed(2)} to 1, and needs ${least}`);
      // And on the page itself: the words of its buttons as they are seen, with the frost and with what the style puts on them or runs behind them,
      // and the words of its rows. With reduced motion all of it stands still. The water is tried with three chances.
      await page.goto('about:blank'); await page.emulateMedia({ reducedMotion: 'reduce' });
      for (const seed of style === 'wet' ? [0, 1, 2] : [0]) {
        await page.goto('about:blank'); await page.goto(`${address}?${style === 'ice' ? 'date=07-01' : `style=${style}`}&seed=${seed}`); if (!await comes('loaded')) bad(`${style}: it never is loaded`);
        const go = (to, block = 'center') => page.evaluate(([to, block]) => document.querySelector(to).scrollIntoView({ block, behavior: 'instant' }), [to, block]);
        await page.addStyleTag({ content: '.hush,.hush *{color:transparent!important;text-shadow:none!important;transition:none!important}.ice .pup{visibility:hidden!important}' });
        if (!seed) {
          // Single flakes and drops lie on the ice of the new styles. On the usual ice each point counts.
          await go('.ice'); await wait(1500); const by = style === 'ice' ? 'contrast' : 'mostly', found = await rows(page), [worst] = found.sort((a, b) => a[by] - b[by]);
          if (process.env.SAY) console.log(name, `${style}: the words on the rows of the page ${worst[by].toFixed(2)} to 1 on "${worst.words}", at the weakest point ${Math.min(...found.map(one => one.contrast)).toFixed(2)}`);
          for (const one of found) if (!(one[by] >= 4.5)) bad(`${style}: "${one.words}" on the rows of the page is only ${one[by].toFixed(2)} to 1, and needs 4.5`);
        }
        const found = []; for (const [spot, block] of [['#top', 'start'], ['.show [role=tab]'], ['footer']]) { await go(spot, block); await wait(1200); found.push(...await buttons(page)); }
        if (process.env.SAY) console.log(name, `${style}, chance ${seed}: words on buttons: ${found.filter(one => one.contrast < 4.5).map(one => `${one.words} ${one.contrast.toFixed(2)}`).join(', ') || 'all 4.5 or more'}, the weakest ${Math.min(...found.map(one => one.contrast)).toFixed(2)} of ${found.length}`);
        if (found.length < 8) bad(`${style}: only ${found.length} lines of words on buttons are in view`);
        for (const { words, contrast } of found) if (!(contrast >= 4.5)) bad(`${style}, chance ${seed}: "${words}" on a button is only ${contrast.toFixed(2)} to 1, and needs 4.5`);
      }
      await page.goto('about:blank'); await page.emulateMedia({ reducedMotion: 'no-preference' });
    }
    if (what === 'clock') {
      // The pictures are counted here, because on a busy Mac two of them can come with the same time. This one asked first, so it's first in each.
      await page.addInitScript(() => {
        const ask = window.requestAnimationFrame.bind(window), last = new WeakMap(); let picture = 0; window.twice = {}; (function next() { picture++; ask(next); })();
        window.requestAnimationFrame = call => { const where = new Error().stack.match(/[\w-]+\.js/g)?.[0]; return ask(time => { if (last.get(call) === picture) twice[`${where} ${call.name}`] = (twice[`${where} ${call.name}`] || 0) + 1; last.set(call, picture); call(time); }); };
      });
      await open('?style=snow'); if (!await comes('loaded')) bad('it never is loaded');
      const go = to => page.evaluate(to => document.querySelector(to).scrollIntoView({ block: 'center', behavior: 'instant' }), to), move = async (many, ms) => { for (let i = 0; i < many; i++) { await page.mouse.move(width * (.2 + i % 6 * .1), height * (.4 + i % 4 * .1)); await wait(ms); } };
      await click('.line a[href="#find"]'); await wait(900); await click('.onward'); await wait(7500); await go('#more h2'); await wait(5000); await go('.ice'); await wait(1500); await move(10, 400); await go('footer'); await wait(1500);
      const twice = await page.evaluate(() => twice); for (const [who, times] of Object.entries(twice)) bad(`${who} runs more than once in a picture, ${times} times`);
    }
    if (what === 'corner') {
      await open('?date=07-01'); if (!await comes('loaded')) bad('it never is loaded');
      await page.evaluate(() => document.querySelector('.line a[href="#enjoy"]').click()); await wait(2500);
      // From the end of the tour to the next section and back, some points at a time. All that says Top is looked at in each frame.
      const ways = await page.evaluate(async () => {
        const all = [], begin = scrollY, frame = () => new Promise(requestAnimationFrame), seen = el => el?.checkVisibility({ opacityProperty: true, visibilityProperty: true }) && el.getBoundingClientRect(), one = name => document.querySelector(name), mid = b => b && Math.round(b.top + b.height / 2);
        const look = way => all.push({ way, far: Math.round(scrollY - begin), free: Math.round(innerHeight - one('.line').getBoundingClientRect().bottom), word: mid(seen(one('.to-up'))), down: mid(seen(one('.to-down'))), button: mid(seen(one('.to-top'))), fox: !!seen(one('.perch:not(.free) .pup')), tops: ['.to-up', '.to-top'].filter(name => seen(one(name)) && getComputedStyle(one(name)).opacity > .5).length });
        for (const way of ['down', 'up']) { for (let i = 0; i < 90; i++) { scrollBy({ top: way === 'down' ? 9 : -9, behavior: 'instant' }); await frame(); await frame(); look(way); } await new Promise(done => setTimeout(done, 700)); look(way + ', at rest'); }
        return all;
      });
      // Slowly back into the tour: its pointer stays in the tour, so it's seen only when the stage is in its place.
      const strays = await page.evaluate(async () => {
        const stage = document.querySelector('.stage'), pointer = document.querySelector('.pointer'), all = []; scrollBy({ top: 720, behavior: 'instant' }); await new Promise(done => setTimeout(done, 1500));
        for (let i = 0; i < 160; i++) { scrollBy({ top: -5, behavior: 'instant' }); await new Promise(requestAnimationFrame); if (getComputedStyle(pointer).visibility === 'visible' && getComputedStyle(pointer).opacity > .1 && stage.getBoundingClientRect().top < -3) all.push(Math.round(stage.getBoundingClientRect().top)); }
        return all;
      }); if (strays.length > 1) bad(`back into the tour its pointer is over the next section for ${strays.length} frames`);
      const say = (one, what) => { if (one) bad(`${one.way}, ${one.far} px from the tour: ${what}`); }, corner = ways.find(one => one.way === 'down, at rest')?.button;
      say(ways.find(one => one.down && Math.abs(one.word - one.down) > 3), "the word Top isn't beside Down"); say(ways.find(one => one.button && one.free < 34), 'the button Top lies on the line'); say(ways.find(one => one.tops > 1), 'Top stands there twice'); say(ways.find(one => one.button && Math.abs(one.button - corner) > 2), "the button Top isn't in its corner");
      // It needs a moment to come, and by then the line is far up.
      say(ways.find(one => one.way === 'down' && one.free > 250 && !one.button), "the corner is free, but there's no Top"); say(ways.find(one => one.fox && !one.button), 'the fox stands there without the button');
      if (!ways.find(one => one.way === 'up, at rest').word) bad('back in the tour there is no Top');
    }
    if (what === 'over') for (const style of ['light-snow', 'wet']) {
      // The layer on the ice (dust.js, water.js) is watched: what it lies on, her steps that it's given, where her paws come down on it, and if
      // something of it flies. Without the icicles nothing moves in the water but what she does.
      await page.addInitScript(() => {
        window.layers = [];
        // Her clock runs three times as fast, so she soon goes to sleep.
        const ask = requestAnimationFrame.bind(window); window.requestAnimationFrame = call => ask(time => call(time * 3));
      });
      await page.addInitScript(watched(factory => () => {
          const over = factory(), seen = { blocks: [], steps: 0, paws: 0, landings: 0, puddle: 0, astray: 0, slid: 0, ticks: 0, flew: false }, { lay, below, feel, tick } = over;
          over.below = (c, steps, ...more) => { let n = 0; below(c, put => steps((...step) => { n++; put(...step); }), ...more); seen.steps = Math.max(seen.steps, n); };
          over.lay = (blocks, ...size) => { seen.blocks = blocks.map(block => ({ ...block, tips: [] })); if (!layers.includes(seen)) layers.push(seen); lay(seen.blocks, ...size); };
          over.feel = (row, touches, dt, how, x) => {
            const block = seen.blocks[row];
            // What she does is told in the same places as where her paws are.
            seen.astray += [...how.fresh, ...how.slides || []].filter(([at]) => !touches.some(([x]) => x === at)).length;
            seen.slid += how.slides?.length || 0;
            if (block && dt) for (const [at] of how.fresh) if (at > block.x0 && at < block.e) { seen.paws++; seen.landings += how.lands; seen.puddle += !!block.pools?.some(([x, wide]) => Math.abs(at - x) < wide * 1.4); }
            feel(row, touches, dt, how, x);
          };
          over.tick = dt => { seen.ticks++; const busy = tick(dt); seen.flew ||= busy; return busy; };
          return over;
        }));
      await page.goto('about:blank'); await page.goto(address + `?style=${style}`); if (!await comes('loaded')) bad(`${style}: it never is loaded`);
      const water = style === 'wet', say = text => bad(`${style}: ${text}`);
      // First on a block of its own, with a chance that always falls the same way.
      const found = await page.evaluate(water => {
        const random = Math.random; let seed = 5; Math.random = () => (seed = seed * 16807 % 2147483647) / 2147483647;
        const SHARP = 2, W = 420, H = 120, Y = 60, sheet = () => CFSnow.sheet(W, H, SHARP, () => {}).getContext('2d');
        const laid = () => { const over = CFOver[water ? 'water' : 'snow'](), block = { x0: 10, x1: W - 10, y: Y, down: 32, age: .5, words: [], ...over.ice(.5) }; Object.assign(block, CFLooks.draw(sheet(), block), { tips: [] }); over.lay([block], W, H, SHARP, 0, 0); return [over, block]; };
        const look = (over, steps = []) => { const c = sheet(); over.below(c, put => steps.forEach(([x, y]) => put(x, y, 1)), [], 0, 0); over.above(c); return c.getImageData(0, 0, W * SHARP, H * SHARP).data; };
        const count = (data, left, top, wide, high, test) => { let n = 0; for (let y = top * SHARP | 0; y < (top + high) * SHARP; y++) for (let x = left * SHARP | 0; x < (left + wide) * SHARP; x++) { const i = (y * W * SHARP + x) * 4; n += test(data, i); } return n; };
        // Drops fly higher than a puddle reaches. Of the snow only what flies is drawn above her.
        const flies = data => count(data, 0, 0, W, Y - 7, (d, i) => d[i + 3] > 60), flakes = over => { const c = sheet(); over.above(c); return count(c.getImageData(0, 0, W * SHARP, H * SHARP).data, 0, 0, W, H, (d, i) => d[i + 3] > 60); }, how = more => ({ fresh: [], slides: [], speed: 0, shake: 0, tongue: 0, wag: 0, dir: 1, lands: false, ...more });
        const run = (over, seconds) => { for (let i = 0; i < seconds * 60; i++) over.tick(1 / 60); }, rests = over => { let i = 0; while (over.tick(1 / 60) && i < 1500) i++; return i < 1500; };
        const step = (over, x, more) => over.feel(0, [[x, 9, 'fnp']], 1 / 60, how({ fresh: [[x, 9, 'fnp']], ...more }), x);
        // She slides from one place to the other and stops there. paws: whether it's told that her paws move along the ground.
        const glide = (over, from, to, paws) => { for (let x = from; x <= to; x += 4) over.feel(0, [[x, 9, 'fnp']], 1 / 60, how({ speed: 240, slides: paws ? [[x, 4]] : [] }), x); };
        const all = {};
        let [over, block] = laid();
        if (!water) {
          const white = data => count(data, 100, Y - 10, 200, 14, (d, i) => d[i + 3] > 200 && d[i] > 200), walk = []; for (let x = 100; x < 300; x += 8.8) walk.push([x, Y + (walk.length % 2 ? 3.2 : -1.2)]);
          all.before = white(look(over)); all.after = white(look(over, walk)); all.still = flakes(over);
          step(over, 200, { speed: 150, lands: true }); run(over, .1); all.thrown = flakes(over); all.rests = rests(over); all.left = flakes(over);
          // She lies in it, stands up, and has it in her fur until she shakes herself.
          for (let i = 0; i < 180; i++) over.feel(0, [[200, 60, 'all']], 1 / 60, how(), 200);
          all.wants = over.wants(1); for (let i = 0; i < 180; i++) over.feel(0, [], 1 / 60, how({ shake: 1 }), 200); all.then = over.wants(1);
          // What she pushes along lies in front of her when she stops.
          all.heaps = [true, false].map(paws => { [over] = laid(); const rest = look(over); glide(over, 150, 260, paws); over.feel(0, [[260, 9, 'fnp']], 1 / 60, how(), 260); run(over, 1.5); return count(look(over), 262, Y - 4, 36, 10, (d, i) => Math.abs(d[i] - rest[i]) + Math.abs(d[i + 3] - rest[i + 3]) > 30); });
        } else {
          const [px, wide] = block.pools[block.pools.length >> 1], half = wide * 1.55, changed = (a, b) => count(a, px - half, Y - 6, 2 * half, 14, (d, i) => Math.abs(d[i] - b[i]) + Math.abs(d[i + 3] - b[i + 3]) > 30);
          const splash = more => { [over] = laid(); const rest = look(over); step(over, px, more); run(over, .1); const now = look(over); return { rest, drops: flies(now), moved: changed(now, rest) }; };
          const walked = splash({ speed: 60 }), landed = splash({ speed: 60, lands: true });
          all.pool = changed(landed.rest, sheet().getImageData(0, 0, W * SHARP, H * SHARP).data); all.walked = walked.moved; all.landed = landed.drops; all.still = flies(landed.rest); all.moved = landed.moved;
          all.rests = rests(over); const now = look(over); all.left = flies(now); all.ripples = changed(now, landed.rest);
          all.waves = [true, false].map(paws => { [over] = laid(); const rest = look(over), hang = flakes(over); glide(over, px - half * .6, px + half * .6, paws); run(over, .1); const now = look(over); return [changed(now, rest), Math.abs(flakes(over) - hang)]; });
          // What she likes to do, at a place in a puddle, beside one and far from all of them
          const holds = x => block.pools.some(([at, wide]) => Math.abs(x - at) < wide * 1.55); let dry = 20; while (holds(dry) || holds(dry + 21)) dry++;
          let beside = px - half - 2; while (holds(beside)) beside--;
          [over] = laid(); over.feel(0, [], 1 / 60, how(), 0);
          all.likes = { puddle: over.likes(px), beside: over.likes(beside), dry: over.likes(dry), any: over.likes() };
          all.before = over.wants(1); for (let i = 0; i < 20; i++) step(over, px, { speed: 200, lands: true });
          all.wants = over.wants(1); for (let i = 0; i < 180; i++) over.feel(0, [], 1 / 60, how({ shake: 1 }), px); all.then = over.wants(1);
        }
        Math.random = random; return all;
      }, water);
      if (process.env.SAY) console.log(name, style, JSON.stringify(found));
      if (found.still || found.left) say(`something is in the air while she doesn't move: ${found.still} and ${found.left} points`);
      if (!found.rests) say('what she has thrown up never comes to rest');
      if (!water) {
        if (!(found.before > 1000)) say(`only ${found.before} points of snow lie on 200 px of a block`); if (!(found.after < found.before * .5)) say(`after her walk ${found.after} of ${found.before} points of snow are left`);
        if (!(found.thrown > 5)) say('no snow flies when she lands'); if (found.wants !== 'dust' || found.then !== '') say(`after lying in the snow she wants "${found.wants}", and after shaking "${found.then}"`);
        const [pushed, none] = found.heaps; if (!(pushed > 40) || none > 4) say(`where her slide ends ${pushed} points of the snow are new, and ${none} when none of her paws slides`);
      } else {
        const { puddle, beside, dry, any } = found.likes, has = (list, ...names) => names.every(one => list.includes(one)), none = (list, ...names) => !names.some(one => list.includes(one));
        if (!(found.pool > 100)) say('there is no puddle'); if (!(found.landed > found.still + 10)) say(`after she has landed in a puddle there are no drops (${found.landed} points)`);
        if (!(found.walked > 40 && found.moved > 40)) say(`the surface of the puddle doesn't move after a step (${found.walked} points) or after a landing (${found.moved})`); if (found.ripples > 4) say(`the puddle never is flat again (${found.ripples} points)`);
        const [[wave, spray], [calm, clear]] = found.waves; if (!(wave > 40 && spray > 5) || calm > 4 || clear > 5) say(`when she slides through a puddle ${wave} points of it move and ${spray} fly, and ${calm} and ${clear} when none of her paws slides`);
        if (!has(puddle, 'paddle', 'plop') || !has(beside, 'drink') || !none(beside, 'paddle', 'plop') || !none(dry, 'paddle', 'plop', 'drink') || !has(any, 'paddle', 'plop', 'fuss', 'drink')) say(`she plays and drinks at the wrong places: in a puddle ${puddle}, beside one ${beside}, on the ice ${dry}, anywhere ${any}`);
        if (found.before !== '' || found.wants !== 'dry' || found.then !== '') say(`a dry fox wants "${found.before}", a wet one "${found.wants}", and one that has shaken "${found.then}"`);
      }
      // Then on the page: the line and the rows tell it what she does.
      const go = (to, block = 'center') => page.evaluate(([to, block]) => document.querySelector(to).scrollIntoView({ block, behavior: 'instant' }), [to, block]);
      const told = many => page.evaluate(many => layers.find(layer => layer.blocks.length === many), many);
      const check = (seen, where, landed) => {
        if (!seen) return say(`nothing lies on the ${where}`); if (process.env.SAY) console.log(name, style, where, `steps ${seen.steps}, paws ${seen.paws}, in puddles ${seen.puddle}, landings ${seen.landings}, slid ${seen.slid}, flew ${seen.flew}`);
        // Only the snow is given her steps: it isn't there where they are.
        if (!water && seen.steps < 4 || seen.paws < 4 || landed && !seen.landings) say(`on the ${where} it isn't told of her: ${seen.steps} steps, ${seen.paws} paws and ${seen.landings} landings`);
        if (!seen.slid) say(`on the ${where} it isn't told that she slides`);
        if (seen.astray) say(`on the ${where} ${seen.astray} times it's told of a paw where none of hers is`);
        if (!seen.flew) say(`on the ${where} nothing of it moves when she walks`); if (water && !seen.puddle) say(`on the ${where} no paw comes down in a puddle`);
      };
      await click('.line a[href="#find"]'); await wait(900); await click('.onward'); await wait(2500); await click('.line a[href="#edit"]'); await wait(2500); check(await told(1), 'line');
      if (water) {
        // How often the water of the line (1 block), of the rows (5) or of both moves on in this time
        const frames = async (ms, many) => { await page.evaluate(() => layers.forEach(layer => { layer.ticks = 0; })); await wait(ms); return page.evaluate(many => layers.filter(layer => !many || layer.blocks.length === many).reduce((sum, layer) => sum + layer.ticks, 0), many); };
        const sleeps = where => page.waitForSelector(`${where} .pup.asleep`, { state: 'attached', timeout: 30000 }).then(() => true, () => { say(`she never goes to sleep on ${where}`); return false; });
        if (await sleeps('.way')) { await wait(700); if (!await frames(700, 1)) say('the water on the line stands still when she sleeps'); }
        await go('.ice'); await wait(2500); check(await told(5), 'rows', true);
        if (await sleeps('.stairs')) { await wait(700); if (!await frames(700, 5)) say('the water on the rows stands still when she sleeps'); }
        await go('footer'); await wait(1200); const unseen = await frames(1500); if (unseen) say(`she sleeps and neither line is in view, but the water moves on ${unseen} times in 1.5 s`);
        // On the button Top she walks through the puddle: water flies over its upper edge, and it comes to rest.
        const over = () => page.evaluate(() => { const canvas = document.querySelector('.to-top .cap'), one = canvas.width / parseFloat(canvas.style.width), { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, Math.round((-parseFloat(canvas.style.top) - 5) * one)); let n = 0; for (let i = 3; i < data.length; i += 4) n += data[i] > 60; return n; });
        await page.waitForFunction(() => document.querySelector('.perch .pup')?.checkVisibility(), null, { timeout: 8000 }).catch(() => say('she is not on the button Top')); await wait(1500);
        let most = 0; await page.evaluate(() => CFPerch.act('plop')); for (let i = 0; i < 30; i++) { most = Math.max(most, await over()); await wait(40); }
        if (process.env.SAY) console.log(name, style, `points of water over the button Top: ${most}`);
        if (!most) say('no water flies when she jumps into the puddle on the button Top');
      } else { await go('.ice'); await wait(4000); check(await told(5), 'rows', true); }
      if (errors.length) { say('error ' + errors[0]); errors.length = 0; }
    }
    if (what === 'over') {
      // The water on the buttons keeps running, also after minutes: under each button in view drops still fall. The clock is the test's own, so
      // the minutes pass in seconds. A drop that falls is wider than it's high (water.js), and only water that has run down falls below a button.
      const other = await steady(await browser.newContext({ viewport: { width, height }, ...phone && { hasTouch: true, isMobile: true } })), later = await other.newPage();
      try {
        await later.addInitScript(() => {
          let seed = 1; Math.random = () => (seed = seed * 16807 % 2147483647) / 2147483647;
          window.fallen = {}; const ellipse = CanvasRenderingContext2D.prototype.ellipse;
          CanvasRenderingContext2D.prototype.ellipse = function (x, y, wide, high, ...more) { const button = this.canvas.matches?.('.cap') && this.canvas.parentElement; if (button && !button.matches('.to-top') && y > button.offsetHeight + 4 && wide > high) fallen[button.textContent.trim().slice(0, 24)] = true; return ellipse.call(this, x, y, wide, high, ...more); };
        });
        await later.clock.install(); await later.goto(address + '?style=wet'); await later.waitForFunction(() => document.documentElement.classList.contains('damp'), null, { timeout: 9000 });
        // That a button is in view the browser says in its own time, not in that of the clock.
        await later.evaluate(() => new Promise(done => new IntersectionObserver(done).observe(document.body)));
        const fell = async seconds => { await later.evaluate(() => { fallen = {}; }); await later.clock.runFor(seconds * 1000); return later.evaluate(() => Object.keys(fallen)); };
        const first = await fell(20); await later.clock.runFor(100000); const still = await fell(40), dried = first.filter(one => !still.includes(one));
        if (process.env.SAY) console.log(name, `drops fall below ${first} at first, and after two minutes below ${still}`);
        if (!first.length) bad('wet: no drop falls below a button'); if (dried.length) bad(`wet: after two minutes no drop falls below ${dried} any more`);
      } finally { await other.close(); }
    }
    // thin: the light snow. There's too little of it to carry her or to measure a trench in, so it's only looked at if it gives way, flies and comes back.
    if (what === 'tread') for (const thin of [false, true]) {
      await page.goto('about:blank'); await page.goto(address + (thin ? '?style=light-snow' : '?style=snow')); if (!await comes('loaded')) bad('it never is loaded');
      const go = to => page.evaluate(to => { document.querySelector(to).scrollIntoView({ block: 'center', behavior: 'instant' }); }, to);
      // The snow as it is painted: how high it lies at each px of the button, and how much flies over it. And her: how far she reaches over the ends, and how high she stands.
      const look = () => page.evaluate(() => {
        const button = document.querySelector('.to-top'), canvas = button.querySelector('.cap'), box = canvas.getBoundingClientRect(), b = button.getBoundingClientRect(), one = canvas.width / box.width, { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height), edge = Math.round((b.top - box.top) * one), high = []; let flies = 0;
        for (let x = b.left - box.left + 3; x < b.right - box.left - 3; x++) { const at = Math.round(x * one), there = y => data[(y * canvas.width + at) * 4 + 3] > 150; let y = edge - 1; while (y > 0 && there(y)) y--; high.push((edge - 1 - y) / one); for (y -= 2; y > 0; y--) flies += there(y); }
        const pup = document.querySelector('.perch .pup'), her = pup.querySelector('.turn').getBoundingClientRect();
        return { high, flies, over: pup.checkVisibility() ? Math.max(b.left - her.left, her.right - b.right) : 0, lift: -parseFloat(getComputedStyle(pup.parentNode).translate.split(' ')[1] || 0) };
      });
      const film = async (act, ms) => { const all = []; if (act) await page.evaluate(act => CFPerch.act(act), act); for (const end = Date.now() + ms; Date.now() < end; await wait(40)) all.push(await look()); return all; }, mean = list => list.reduce((sum, v) => sum + v, 0) / list.length, trench = ({ high }) => high.filter(v => v < Math.max(...high) * .62).length;
      await go('#more h2'); await wait(5200); const rest = await look(); await film('pace', 2600); const walked = await look(), run = await film('romp', 2000), ran = await look();
      const touch = async type => { const spot = await page.locator('.to-top').boundingBox(); await page.evaluate(([type, x, y]) => document.querySelector('.to-top').dispatchEvent(new PointerEvent(type, { clientX: x, clientY: y })), [type, spot.x + 20, spot.y + 20]); };
      if (thin) {
        if (process.env.SAY) console.log(name, `light snow: ${mean(rest.high).toFixed(2)} px at rest, ${mean(walked.high).toFixed(2)} after her walk`);
        // Beside her the snow stays whole. A notch: it's much lower in one place than on both sides of it.
        if (!phone) { const notch = await page.evaluate(() => { const button = document.querySelector('.to-top'), canvas = button.querySelector('.cap'), box = canvas.getBoundingClientRect(), b = button.getBoundingClientRect(), one = canvas.width / box.width, R = Math.ceil(parseFloat(getComputedStyle(button).borderTopLeftRadius)) + 2, { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height), thick = x => { let n = 0; for (let y = 0; y < (b.top - box.top + R) * one; y++) n += data[(y * canvas.width + x) * 4 + 3] > 150; return n / one; }, from = Math.round((b.left - box.left) * one), to = Math.round((b.right - box.left) * one), found = []; for (const [a, z] of [[from, from + R * one], [to - R * one, to]]) { const all = []; for (let x = Math.round(a); x < z; x++) all.push(thick(x)); all.forEach((v, i) => { if (v < .5 * Math.min(Math.max(0, ...all.slice(0, i)), Math.max(0, ...all.slice(i + 1)))) found.push(all.map(v => v.toFixed(1)).join(' ')); }); } return found[0]; }); if (notch) bad(`light-snow: there's a notch in the snow at a corner of Top, its px: ${notch}`); }
        if (!(mean(rest.high) > .5)) bad(`light-snow: only ${mean(rest.high).toFixed(2)} px of snow lie on Top`);
        // On the small button of a phone she stands in the middle of it from the start, so there her place counts.
        if (phone ? trench(walked) < walked.high.length * .3 : !(mean(walked.high) < mean(rest.high) * .6)) bad(`light-snow: her walk leaves ${mean(walked.high).toFixed(2)} of ${mean(rest.high).toFixed(2)} px of snow`);
        if (run.filter(one => one.flies > 3).length < 6) bad('light-snow: no snow flies when she runs');
        await touch('pointerenter'); await wait(1300); const warm = await look(); if (mean(warm.high) > .05) bad(`light-snow: on the warm button lie ${mean(warm.high).toFixed(2)} px of snow`);
        await touch('pointerleave'); await wait(5000); if (!(Math.max(...(await look()).high) >= 1)) bad('light-snow: the snow never comes back');
        continue;
      }
      if (process.env.SAY) console.log(name, `trench ${trench(walked)} and ${trench(ran)} of ${ran.high.length} px, flies ${Math.max(...run.map(one => one.flies))}, over the ends ${Math.max(...run.map(one => one.over)).toFixed(1)}, lift ${run.map(one => one.lift.toFixed(1)).slice(0, 5)}`);
      if (trench(walked) < walked.high.length * .3) bad(`her walk leaves a trench of ${trench(walked)} px in ${walked.high.length} px of snow`); if (Math.max(...ran.high) < 4) bad('nothing is left of the snow beside it');
      if (run.filter(one => one.flies > 3).length < 6) bad('no snow flies when she runs'); if (Math.max(...run.map(one => one.over)) > 14) bad(`she runs ${Math.max(...run.map(one => one.over)).toFixed(0)} px over the end of the button`);
      if (run.some(one => !(one.lift > .5 && one.lift < 8))) bad(`she doesn't stand on the snow: ${run.map(one => one.lift.toFixed(1))} px over the edge`);
      // Warm: all of it slides off, she stays. Cold again: it comes back, and gives way again.
      await touch('pointerenter'); await wait(1300); const warm = await look(); if (mean(warm.high) > .3) bad(`on the warm button lie ${mean(warm.high).toFixed(1)} px of snow`); if (warm.lift > .6) bad(`on the warm button she stands ${warm.lift.toFixed(1)} px over its edge`);
      await touch('pointerleave'); await wait(5000); const cold = await look(); if (Math.max(...cold.high) < 4) bad('the snow never comes back'); if (!trench(cold)) bad('the new snow lies under her paws as if she had no weight');
      // Without her it fills her prints.
      await film('romp', 1800); await go('.ice'); await wait(900); const left = await look(); await wait(7000); const later = await look(); if (mean(later.high) < mean(left.high) * 1.08) bad(`her prints never fill: ${mean(left.high).toFixed(2)} px of snow, and ${mean(later.high).toFixed(2)} px after 7 s`);
    }
    if (what === 'perch') {
      await open('?date=07-01'); if (!await comes('loaded')) bad('it never is loaded');
      const go = to => page.evaluate(to => { document.querySelector(to).scrollIntoView({ block: 'center', behavior: 'instant' }); }, to), there = () => page.evaluate(() => !!document.querySelector('.perch .pup')?.checkVisibility({ opacityProperty: true, visibilityProperty: true }));
      const wanted = async (on, when) => { if (!await page.waitForFunction(on => !!document.querySelector('.perch .pup')?.checkVisibility({ opacityProperty: true, visibilityProperty: true }) === on, on, { timeout: 5000 }).then(() => true, () => false)) bad(`${when} she is ${on ? 'not ' : ''}on the button`); };
      await wait(1200); if (await page.evaluate(() => !!document.querySelector('.to-top + .perch'))) bad('on the first screen she is on Top');
      await page.evaluate(() => document.querySelector('.line a[href="#edit"]').click()); await wait(2500); if (await there()) bad('in the tour she is on the button');
      // What is seen of her, frame by frame: how far she stands over the upper edge of the button, and how far she is beside it and below it.
      const film = (act, ms) => page.evaluate(async ([act, ms]) => {
        const all = [], button = document.querySelector('.to-top'), from = performance.now(), { bottom } = button.getBoundingClientRect(); let { left, top } = button.getBoundingClientRect();
        if (act === 'warm' || act === 'cold') button.dispatchEvent(new PointerEvent(act === 'warm' ? 'pointerenter' : 'pointerleave')); else document.querySelector(act).scrollIntoView({ block: act === '#top' ? 'start' : 'center', behavior: 'instant' });
        while (performance.now() - from < ms) {
          await new Promise(requestAnimationFrame); const pup = document.querySelector('.perch .pup'), her = pup?.querySelector('.turn').getBoundingClientRect(), on = !!pup && pup.checkVisibility({ opacityProperty: true, visibilityProperty: true });
          if (button.matches('.on') && !left) ({ left, top } = button.getBoundingClientRect());
          all.push({ t: performance.now() - from, on, over: on ? top - her.top : 0, beside: on ? left - her.left : 0, below: on ? her.bottom - bottom : 0, open: on && getComputedStyle(pup.parentNode).clipPath === 'none', shut: on && [...pup.querySelectorAll('.lid,.nap')].some(lid => lid.getBoundingClientRect().width), high: on ? her.height : 0, foxes: [...document.querySelectorAll('.pup')].filter(el => { const b = el.querySelector('.turn').getBoundingClientRect(); return el.checkVisibility({ opacityProperty: true, visibilityProperty: true }) && getComputedStyle(el).opacity > .1 && b.width && b.bottom > 0 && b.top < innerHeight - 2 && b.right > 0 && b.left < innerWidth; }).length });
        }
        return all;
      }, [act, ms]), lasts = (frames, test) => frames.reduce((sum, one, i) => sum + (i && test(one) ? one.t - frames[i - 1].t : 0), 0);
      // She climbs up: first her paws and her ears are over the edge, for a while only her head, and then all of her.
      const climb = await film('#more h2', 3600), peek = lasts(climb, one => one.on && one.over > 2 && one.over < 19), whole = climb.at(-1).over;
      if (peek < 500 || !climb.at(-1).on || whole < 22) bad(`she doesn't climb: she peeks over the edge for ${peek.toFixed(0)} ms, and stands ${whole.toFixed(0)} px over it at the end`);
      await wanted(true, 'at What else it does'); await wait(1500);
      // The page goes on to a place where she has no business: she jumps off, beside the button, and is gone below the screen.
      const jumps = async (to, when) => { const frames = await film(to, 2000), free = frames.filter(one => one.open), far = Math.max(0, ...free.map(one => one.beside)), deep = Math.max(0, ...free.map(one => one.below)), both = lasts(frames, one => one.foxes > 1); if (both > 60) bad(`${when} there are two foxes for ${both.toFixed(0)} ms`); if (process.env.SAY) console.log(name, 'jump', when, `${free.length} frames, ${far.toFixed(0)} px beside, ${deep.toFixed(0)} px below`); if (free.length < 12 || far < 14 || deep < 14 || frames.at(-1).on) bad(`${when} she doesn't jump off the button: ${free.length} frames, ${far.toFixed(0)} px beside it and ${deep.toFixed(0)} px below it${frames.at(-1).on ? ', and she stays' : ''}`); };
      await jumps('#edit', 'on the way up to the tour'); await go('#more h2'); await wait(3600); await jumps('.ice', 'on the way to the rows'); await go('#more h2'); await wait(3600);
      // Warmth: she lies down with her eyes shut, and enjoys it for as long as it lasts. When it gets cold she gets up.
      await wait(1500); const warm = await film('warm', 9000), bliss = lasts(warm, one => one.shut), flat = Math.min(...warm.map(one => one.over)), cold = await film('cold', 5200), up = cold.at(-1).over;
      if (process.env.SAY) console.log(name, `warm: eyes shut for ${bliss.toFixed(0)} ms, lying ${flat.toFixed(0)} px high; cold again: ${up.toFixed(0)} px high`);
      if (bliss < 3000 || flat > 21) bad(`she doesn't enjoy the warmth: her eyes are shut for ${bliss.toFixed(0)} of 9000 ms, and at her lowest she's ${flat.toFixed(0)} px high`); if (up < 22) bad(`she stays lying on the frost, ${up.toFixed(0)} px high`);
      // What she does there, one after the other: how far it reaches over the button, and where her paws are when she stands. On the light
      // snow she stands higher than the edge.
      const fits = acts => page.evaluate(async acts => {
        if (typeof CFPerch === 'undefined') return [];
        const lift = () => -parseFloat(getComputedStyle(document.querySelector('.perch')).translate.split(' ')[1] || 0), all = [], rest = ms => new Promise(done => setTimeout(done, ms)), her = document.querySelector('.perch .turn'), button = document.querySelector('.to-top'), tongue = [...document.querySelectorAll('.perch .tongue')], paws = [...document.querySelectorAll('.perch :is([data-j=fnp],[data-j=ffp],[data-j=hnp],[data-j=hfp])')];
        for (const name of acts || CFPerch.acts) {
          CFPerch.act(name); const one = { name, left: 0, right: 0, up: 0, feet: 99, licks: 0 }, from = performance.now();
          while (performance.now() - from < 2600) { const a = her.getBoundingClientRect(), b = button.getBoundingClientRect(); one.left = Math.max(one.left, b.left - a.left); one.right = Math.max(one.right, a.right - b.right); one.up = Math.max(one.up, b.top - a.top); one.feet = Math.min(one.feet, Math.abs(Math.max(...paws.map(paw => paw.getBoundingClientRect().bottom)) - b.top + lift())); if (tongue.some(el => el.getBoundingClientRect().width)) one.licks++; await rest(30); }
          all.push(one);
        }
        return all;
      }, acts), judge = (all, when) => { for (const { name, left, right, up, feet } of all) if (Math.max(left, right) > 14 || up > 52 || feet > 4) bad(`${when}${name}: she reaches ${left.toFixed(0)} px over its left end, ${right.toFixed(0)} over its right end and ${up.toFixed(0)} above it, and her paws are ${feet.toFixed(0)} px off its edge`); };
      const reach = await fits();
      if (reach.length < 8) bad(`she knows ${reach.length} things to do on the button`);
      if (process.env.SAY) for (const one of reach) console.log(name, one.name, ...['left', 'right', 'up', 'feet'].map(way => `${way} ${one[way].toFixed(1)}`), 'licks', one.licks);
      judge(reach, '');
      if (!reach.find(one => one.name === 'lick')?.licks) bad('she never licks the ice');
      const free = await page.evaluate(() => { const button = document.querySelector('.to-top'), b = button.getBoundingClientRect(), covered = []; for (const [u, v] of [[.1, .3], [.5, .3], [.9, .3], [.5, .6], [.1, .9], [.9, .9]]) if (document.elementFromPoint(b.left + b.width * u, b.top + b.height * v)?.closest('.to-top') !== button) covered.push(`${u} ${v}`); return covered; }); if (free.length) bad(`she lies in the way of the button at ${free}`);
      await go('.ice'); await wanted(false, 'at the rows'); if (!await page.waitForFunction(() => document.querySelector('.stairs .pup')?.checkVisibility(), null, { timeout: 5000 }).then(() => true, () => false)) bad('she is not on the rows');
      await go('footer'); await wanted(true, 'at the end of the page'); await wait(1200);
      // Something to click lies behind her: it gets the click.
      const spot = await page.evaluate(() => { const b = document.querySelector('.perch .turn').getBoundingClientRect(), edge = document.querySelector('.to-top').getBoundingClientRect().top, control = Object.assign(document.createElement('button'), { id: 'behind', onclick() { this.dataset.got = 1; } }); control.style.cssText = `position:fixed;z-index:5;left:${b.left - 9}px;top:${b.top - 9}px;width:${b.width + 18}px;height:${edge - b.top + 9}px;opacity:0`; document.body.append(control);
        // At the end of the page Safari on a phone moves what is fixed by some points.
        control.style.marginTop = `${b.top - 9 - control.getBoundingClientRect().top}px`; return [b.left + b.width / 2, edge - 8]; });
      await page.mouse.click(...spot); if (!await page.evaluate(() => { const control = document.querySelector('#behind'); control.remove(); return control.dataset.got; })) bad('she takes the click from what lies behind her');
      await wait(600); const was = await page.evaluate(() => document.querySelector('.perch .pup').style.transform); await page.mouse.click(...spot); if (!await page.waitForFunction(was => document.querySelector('.perch .pup').style.transform !== was, was, { timeout: 2000 }).then(() => true, () => false)) bad('a click on her does nothing');
      await click('.to-top'); await page.waitForFunction(() => document.querySelector('#top').classList.contains('here')); if (!await page.waitForSelector('.hero .store + .perch', { state: 'attached', timeout: 9000 }).then(() => true, () => false)) bad('back on the first screen she is not at the store button');
      await page.goto('about:blank'); await page.goto(address + '?style=simplify&date=07-01'); await wait(2500); await go('footer'); await wait(1500); if (await there()) bad('on the simplified page there is a fox');
      // What she does only in the light snow and in the water fits there, too.
      for (const style of ['light-snow', 'wet']) {
        await page.goto('about:blank'); await page.goto(address + '?style=' + style); if (!await comes('loaded')) bad(`${style}: it never is loaded`); await go('footer'); await wanted(true, `${style}: at the end of the page`); await wait(2500);
        const own = await page.evaluate(() => Object.keys(CFPup.more?.[document.documentElement.dataset.over]?.({}) || {})), all = await fits(own);
        if (process.env.SAY) for (const one of all) console.log(name, style, one.name, ...['left', 'right', 'up', 'feet'].map(way => `${way} ${one[way].toFixed(1)}`));
        if (own.length < 4 || all.length !== own.length) bad(`${style}: she has ${own.length} things of her own to do there`);
        judge(all, `${style}, `);
      }
    }
    // Warmth comes from where the visitor touches a button, and spreads from there.
    if (what === 'heat') for (const style of ['ice', 'wet']) {
      await page.goto('about:blank'); await page.goto(address + '?style=' + style); if (!await comes('loaded')) bad(`${style}: it never is loaded`);
      const water = style === 'wet', away = () => page.mouse.move(width / 2, 4), next = engine === 'webkit' ? 'Alt+Tab' : 'Tab', box = spot => page.locator(spot).first().boundingBox();
      // part: the third of the button that gets clear first. The one furthest from it is clear last.
      const goes = async (spot, part, how, act) => {
        const which = water ? '.cap' : 'canvas:not(.cap)', run = code => page.evaluate(([code, spot, which]) => eval(`(${code})`)(spot, which), [String(code), spot, which]); await wait(1200); await run(settled); const left = run(thirds); await act(await box(spot)); const now = await left, [glow, spills] = await page.evaluate(spot => { const button = document.querySelector(spot), look = getComputedStyle(button, '::after'), at = parseFloat(look.backgroundImage.match(/ at ([\d.]+px)/)?.[1]); return [Math.round(at / button.offsetWidth * 2), look.translate !== 'none' || look.scale !== 'none' || parseFloat(look.width) > button.offsetWidth]; }, spot), far = part === 1 ? Math.min(now[0], now[2]) : now[2 - part];
        if (process.env.SAY) console.log(name, style, spot, how, now.map(much => much.toFixed(2)).join(' ')); if (!(now[part] < .5 && far > now[part] + .25)) bad(`${style}, ${spot}, ${how}: of the ${water ? 'mist' : 'frost'} in its left, middle and right part there are left ${now.map(much => Math.round(much * 100) + ' %').join(', ')}`);
        if (glow !== part) bad(`${style}, ${spot}, ${how}: the glow comes from ${['the left', 'the middle', 'the right'][glow] || 'nowhere'}`); if (spills) bad(`${style}, ${spot}, ${how}: the glow reaches past the button`);
      };
      const ends = [[0, 'its left end', 14], [2, 'its right end', -14]], at = (b, x) => [b.x + (x < 0 ? b.width : 0) + Math.sign(x) * Math.min(Math.abs(x), b.width / 5), b.y + b.height / 2];
      for (const [part, end, x] of ends) { if (phone) await goes('.store', part, `a finger on ${end}`, b => page.touchscreen.tap(...at(b, x))); else { await goes('.store', part, `the pointer on ${end}`, b => page.mouse.move(...at(b, x))); await away(); } }
      // Pause motion freezes while the motion rests. It isn't warmed by the pointer, only by a press.
      const press = (b, x) => phone ? page.touchscreen.tap(...at(b, x)) : page.mouse.click(...at(b, x));
      if (!water) for (const [part, end, x] of ends) { await press(await box('.pause'), 30); await goes('.pause', part, `pressed on ${end}`, b => press(b, x)); }
      if (phone) continue;
      // The focus comes from what stands before the button.
      await away(); await page.focus('.bar a'); for (let i = 0; i < 20 && !await page.evaluate(() => document.activeElement.matches('.store')); i++) await page.keyboard.press(next);
      await page.keyboard.press('Shift+' + next); await goes('.store', 1, 'the focus of the keyboard', () => page.keyboard.press(next));
    }
    // snow: what lies on the buttons is called so here, also the water of wet. Each style has its own measure of how much of it is there.
    if (what === 'caps') for (const [style, least] of [['snow', .06], ['light-snow', .015], ['wet', .012]]) {
      await page.goto('about:blank'); await page.goto(address + '?style=' + style); if (!await comes('loaded')) bad(`${style}: it never is loaded`);
      // The light snow is the script of the snow, so the keyboard and the zoom are tried with one of the two.
      const water = style === 'wet', again = style !== 'light-snow', thing = name => name === 'snow' && water ? 'water' : name, say = text => bad(`${style}: ${text}`);
      const both = water ? ['snow'] : ['snow', 'frost'], spot = '.store', next = engine === 'webkit' ? 'Alt+Tab' : 'Tab', away = () => page.mouse.move(width / 2, 4);
      const wanted = async (there, when, spot = '.store', things = both) => { for (const one of things) if (!await page.waitForFunction(([lies, spot, one, there, least]) => eval(`(${lies})`)(spot, least)[one] === there, [String(lies), spot, one, there, least], { timeout: 9000 }).then(() => true, () => false)) say(`${when}: ${there ? 'no ' + thing(one) + ' on' : thing(one) + ' on'} ${spot}`); };
      // A warm button isn't only less wet, it gets dry: no bead and no puddle is left on it.
      const dry = async (when, spot = '.store') => { if (water && !await page.waitForFunction(([lies, spot]) => eval(`(${lies})`)(spot).ink === 0, [String(lies), spot], { timeout: 9000 }).then(() => true, () => false)) say(`${when}: ${spot} doesn't get dry`); };
      // Waits until the button is dry, and says for how many ms it stays so, up to 5000. The last splash of a drop below it doesn't count. -1: it never is dry.
      const dries = spot => page.evaluate(([lies, spot]) => new Promise(done => {
        const ink = () => eval(`(${lies})`)(spot).ink, end = performance.now() + 12000; let from = 0;
        const look = () => { const now = performance.now(); const on = ink(); if (!on) from ||= now; else if (from && on > .01) return done(now - from); if (from && now - from > 5000 || now > end) return done(from ? now - from : -1); requestAnimationFrame(look); }; look();
      }), [String(lies), spot]);
      const rested = (ms, which = spot) => { if (!(ms >= 1500 && ms <= 3000)) say(ms < 0 ? `${which} never gets dry` : `${which} is wet again ${(ms / 1000).toFixed(1)} s after it got dry`); };
      const visit = async (spot, grows) => { const rests = dries(spot); await page.hover(spot); await wait(300); await away(); if (grows) await page.evaluate(spot => { const button = document.querySelector(spot); button.style.width = button.offsetWidth + 12 + 'px'; }, spot); rested(await rests, spot + (grows || '')); if (grows) await page.evaluate(spot => { document.querySelector(spot).style.width = ''; }, spot); };
      // Adds up how much water is on the button in each picture, until there's none. step: the largest part of it that is gone from one to the next.
      const runsOff = spot => page.evaluate(spot => new Promise(done => {
        const canvas = document.querySelector(spot + ' .cap'), much = () => { const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height); let sum = 0; for (let i = 3; i < data.length; i += 4) sum += data[i]; return sum; };
        const all = much(), from = performance.now(); let last = all, step = 0;
        const look = () => { const now = much(), ms = performance.now() - from; step = Math.max(step, (last - now) / all); last = now; if (!now || ms > 9000) return done({ all, step, ms, left: now / all }); requestAnimationFrame(look); }; requestAnimationFrame(look);
      }), spot);
      // Longer than both need to come back.
      const stays = async when => { await wait(5500); const now = await page.evaluate(([lies, spot, least]) => eval(`(${lies})`)(spot, least), [String(lies), spot, least]); for (const one of both) if (now[one]) say(`${when}: ${thing(one)} comes back on ${spot}`); };
      // For a tap: it's started before it, because all is back soon after. Each thing has to be gone once. Gives those that never were. Every
      // 60 ms, because reading the canvas in every picture slows down what slides off a long button.
      const cleared = spot => page.evaluate(([lies, spot, things, least]) => new Promise(done => {
        const gone = new Set(), end = performance.now() + 9000, look = () => { const now = eval(`(${lies})`)(spot, least); for (const one of things) if (!now[one]) gone.add(one); if (gone.size === things.length || performance.now() > end) return done(things.filter(one => !gone.has(one))); setTimeout(look, 60); }; look();
      }), [String(lies), spot, both, least]);
      // Snow lies on a button, and never on a word. Water runs down behind the words.
      const free = async when => {
        if (!water) { const words = await page.evaluate(buried); if (words.length) say(`${when}: snow lies on the words ${words}`); }
        else { const front = await page.evaluate(() => [...document.querySelectorAll('canvas.cap')].filter(canvas => canvas.offsetWidth && !(+getComputedStyle(canvas).zIndex < 0)).length); if (front) say(`${when}: the water of ${front} buttons is in front of their words`); }
        // Its canvas reaches past the button, and never takes a click from what is there.
        const caught = await page.evaluate(() => [...document.querySelectorAll('canvas.cap')].filter(canvas => { const box = canvas.getBoundingClientRect(); return box.width && [[.02, .5], [.02, .9], [.5, .95], [.98, .9], [.98, .5], [.5, .5]].some(([u, v]) => document.elementFromPoint(box.left + box.width * u, box.top + box.height * v) === canvas); }).map(canvas => canvas.parentElement.textContent.trim().slice(0, 24)));
        if (caught.length) say(`${when}: the canvas takes the click beside ${caught}`);
      };
      await wanted(true, 'at rest'); await wait(2500); await free('on the first screen');
      // In the wet style nothing freezes. A cold button mists over, and a bead that runs down leaves a clear path in it for a while.
      const misted = async when => {
        const all = (await page.evaluate(glass)).filter(one => !one.chosen); if (process.env.SAY) console.log(name, style, when, all.map(one => `${one.words}: mist ${one.mist.toFixed(2)}, path ${one.path.toFixed(2)}`).join('; '));
        if (!all.length) say(`${when}: no button is in view`); for (const one of all) { if (one.frost) say(`${when}: frost lies on ${one.words}`); if (!(one.mist > .7)) say(`${when}: only ${Math.round(one.mist * 100)} % of ${one.words} is misted`); if (!(one.rim > .6)) say(`${when}: the mist reaches only ${Math.round(one.rim * 100)} % of one edge of ${one.words}`); }
      };
      if (water) { await wait(2500); await misted('at rest'); if (!await page.waitForFunction(glass => eval(`(${glass})`)().some(one => one.path > .75), String(glass), { timeout: 20000, polling: 60 }).then(() => true, () => false)) say('no bead that runs down leaves a clear path in the mist'); }
      // Little snow follows the round corners. Deep snow lies over them.
      // What flies past doesn't count, so each button is looked at six times.
      const corners = async when => { const looks = []; for (let i = 0; i < 6; i++) { if (i) await wait(300); looks.push(await page.evaluate(glass)); } for (const one of looks[0].filter(one => !one.chosen)) { for (const look of looks) { const same = look.find(({ words }) => words === one.words) || one; one.gap = Math.min(one.gap, same.gap); one.past = Math.min(one.past, same.past); } if (process.env.SAY) console.log(name, style, when, `${one.words}: gap ${one.gap.toFixed(1)}, past ${one.past.toFixed(1)}`); if (one.gap > 1 || one.past > .5) say(`${when}: the snow at the corners of ${one.words} hangs ${one.gap.toFixed(1)} px above it and ${one.past.toFixed(1)} px beside it`); } };
      if (style === 'light-snow') await corners('at rest');
      // A pretend finger leaves a mouse behind in WebKit, and that would warm the button it comes to rest on when the page scrolls.
      const lift = async () => { if (!phone || engine === 'webkit') await away(); };
      // A tap is short. The frost is looked at first: it's gone at once and soon back.
      // And water that has run off stays away for a moment.
      if (phone) { const rests = water && dries(spot), gone = cleared(spot); await page.tap(spot); for (const one of await gone) say(`under a finger: ${thing(one)} on ${spot}`); await dry('under a finger'); if (water) rested(await rests); await wanted(true, 'after the finger'); await lift(); }
      else {
        await page.hover(spot); await wanted(false, 'under the pointer'); await dry('under the pointer'); if (again) await stays('under the resting pointer'); const rests = water && dries(spot); await away(); if (water) rested(await rests); await wanted(true, 'after the pointer');
        // Short visits, while clear paths are still in the mist. After the last one the button gets another size.
        if (water) { for (let i = 0; i < 4; i++) { await wait(3500); await visit(spot, i === 3 && ' (new size)'); } await wait(3500); }
        // With the keyboard: the focus keeps the button clear, also when the pointer comes by, and the pointer does so when the focus goes.
        if (again) {
          for (let i = 0; i < 20 && !await page.evaluate(spot => document.activeElement.matches(spot), spot); i++) await page.keyboard.press(next);
          await wanted(false, 'with the focus'); await page.hover(spot); await wait(300); await away(); await stays('with the focus, after the pointer came by');
          await page.hover(spot); await page.keyboard.press(next); await stays('under the pointer, after the focus went'); await away(); await wanted(true, 'after both');
        }
      }
      const tab = '.show [role=tab]', chosen = tab + '[aria-selected=true]'; await page.evaluate(spot => document.querySelector(spot).scrollIntoView({ block: 'center', behavior: 'instant' }), chosen); await wait(5000); await free('at the choices'); if (water) await misted('at the choices'); if (style === 'light-snow') await corners('at the choices');
      // Her wet coat drips on Top. That doesn't keep the button dry.
      if (water && !phone) for (let i = 0; i < 2; i++) { await page.evaluate(() => CFCaps.get(document.querySelector('.to-top'))([[30, 0, 'all']], 5, 0, 0, { fresh: [], slides: [] })); await visit('.to-top'); await wait(3500); }
      const [first, second] = await page.evaluate(tab => { const all = [...document.querySelectorAll(tab)].filter(el => el.offsetWidth), at = all.findIndex(el => el.getAttribute('aria-selected') === 'true'); all[at].id ||= 'was-chosen'; all[at + 1].id ||= 'is-next'; return ['#' + all[at].id, '#' + all[at + 1].id]; }, tab);
      await wanted(false, 'chosen', first); await dry('chosen', first); await wanted(true, 'not chosen', second);
      // Out of view while it dries, and then half in view again: it doesn't stay half dry.
      if (water && !phone) {
        const by = far => page.evaluate(far => scrollBy({ top: far, behavior: 'instant' }), far), { y, height: tall } = await page.locator(second).boundingBox(); await page.hover(second); await wait(300); await away(); await by(y + tall + 60); await wait(300); await by(-60 - tall / 2); await dry('half in view', second); await by(-y - tall / 2); await wanted(true, 'in view again', second);
      }
      // Chosen with a real click or tap. Its water runs off, and isn't cut off in one picture.
      if (water) {
        await wait(700); const runs = runsOff(second); await press(second); const off = await runs; if (process.env.SAY) console.log(name, style, `the water of the chosen one: ${(off.ms / 1000).toFixed(1)} s, at most ${(off.step * 100).toFixed(0)} % at once`);
        if (!(off.step < .5)) say(`${Math.round(off.step * 100)} % of the water on the chosen one is gone from one picture to the next`); if (off.left || off.ms > 6000) say(`the water on the chosen one needs ${(off.ms / 1000).toFixed(1)} s to run off${off.left ? `, and ${Math.round(off.left * 100)} % stays` : ''}`);
      } else await click(second);
      await wanted(false, 'now chosen', second); await dry('now chosen', second);
      await lift(); await page.evaluate(spot => document.querySelector(spot).scrollIntoView({ block: 'center', behavior: 'instant' }), first); await wanted(true, 'no longer chosen', first);
      // What nobody can see isn't drawn: buttons that have scrolled away, and those of a scene that isn't shown.
      if (water) {
        await page.evaluate(() => { const clear = CanvasRenderingContext2D.prototype.clearRect; window.unseen = {}; CanvasRenderingContext2D.prototype.clearRect = function (...box) { const button = this.canvas.matches('.cap') && this.canvas.parentElement, at = button && button.getBoundingClientRect(); if (button && (at.bottom < 0 || at.top > innerHeight || !button.checkVisibility({ opacityProperty: true, visibilityProperty: true }))) { const name = button.textContent.trim().slice(0, 24); unseen[name] = (unseen[name] || 0) + 1; } return clear.apply(this, box); }; });
        await page.evaluate(() => document.querySelector('footer').scrollIntoView({ block: 'end', behavior: 'instant' })); await wait(300); await page.evaluate(() => { unseen = {}; }); await wait(4000); const drawn = Object.entries(await page.evaluate(() => unseen)).filter(([, times]) => times > 6); if (drawn.length) say(`out of view, in 4 s: ${drawn.map(([name, times]) => `${name} is drawn ${times} times`).join(', ')}`);
      }
      // A browser that zooms gets narrower and has more points for each one of the page.
      if (engine === 'chromium' && !phone && again) {
        const zoom = await context.newCDPSession(page); await zoom.send('Emulation.setDeviceMetricsOverride', { width: Math.round(width / 1.2), height: Math.round(height / 1.2), deviceScaleFactor: 1.2, mobile: false }); await wait(900);
        const blurred = await page.evaluate(() => [...document.querySelectorAll('canvas.cap')].filter(canvas => canvas.style.width && canvas.offsetWidth && canvas.width / canvas.offsetWidth < 1.18).map(canvas => `${canvas.parentElement.textContent.trim()} (${canvas.width} for ${canvas.offsetWidth})`)); if (blurred.length) say(`after a zoom what lies on the buttons is blurred on ${blurred}`); await zoom.send('Emulation.clearDeviceMetricsOverride'); await zoom.detach();
      }
    }
    if (errors.length) bad('error ' + errors[0]);
  } catch (error) { bad('stopped: ' + error.message.split('\n')[0]); } finally { free(); await context.close(); }
}
(async () => {
  const browser = await playwright[engine].launch(engine === 'chromium' ? { executablePath: exe, args: gpu } : {}), left = sizes.split(',').flatMap(size => cases.split(',').map(what => [size, what]));
  // Without a screen Firefox is slow, so it gets one page at a time.
  await Promise.all((engine === 'firefox' ? [0] : [0, 1, 2]).map(async () => { while (left.length) await run(browser, ...left.shift()); })); await browser.close();
  console.log(faults.join('\n') || `${engine} ${sizes}, ${cases}: no faults`); if (left_out.length) console.log(`not done, because they need a mouse: ${left_out.join(', ')}`); process.exit(faults.length ? 1 : 0);
})();
