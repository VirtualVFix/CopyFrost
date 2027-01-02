// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The small fox on a button. In the tour she's on the line, and at "How long a copy stays on ice" on the rows. On the first screen she's on
// the button of the App Store, and everywhere else on the button Top. She climbs up from behind it, and when the page scrolls on, she
// jumps down in front of it. What she does there is left to chance, and to the size of the button: on a small one like Top she stays on the
// spot, licks the ice, jumps, taps it with a paw, or goes after her tail. On a long one she also walks, runs, hops along it and leaps. Snow
// gives way under her (snow-caps.js). She's cold when the button freezes, and while it's warm she lies on it and enjoys it. She looks up when others
// freeze or melt near her. After a while she sleeps, until the pointer comes or the page has moved on by nearly a screen.
const CFPerch = (() => {
  const root = document.documentElement, rows = document.querySelector('.ice'), store = document.querySelector('.hero .store'), hero = store?.closest('.hero'), top = document.querySelector('.to-top'), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const ALONE = ['lick', 'bounce', 'tap', 'spin', 'shake', 'howl', 'listen', 'yawn', 'hop', 'stretch', 'joy'], WARM = ['bask', 'knead', 'roll', 'toast'], LOW = 40, MANY = 9;
  // ROOM: so much she needs between the button and the words above it. END: so far from its ends she stops, so nothing of her hangs over. WIDE: from there on she has room to go.
  const ROOM = 25, END = 28, WIDE = 160, snow = () => window.CFCaps?.get(button), long = () => button === store, roams = () => button.offsetWidth > WIDE;
  const between = (least, most) => least + Math.random() * (most - least), shuffle = list => list.map(it => [Math.random(), it]).sort(([a], [b]) => a - b).map(([, it]) => it);
  // Places to go to one after the other, each so far from the one before. She turns around where the button ends. lift: she leaps there, so high.
  const places = (many, least, most, lift, turns) => { const last = button.offsetWidth - END, list = []; let at = pup.x, to = at > middle() ? -1 : 1; for (; many-- > 0; list.push([at, lift])) { const far = between(least, most); if (turns && Math.random() < .4 || at + to * far < END || at + to * far > last) to = -to; at = Math.min(last, Math.max(END, at + to * far)); } return list; };
  // Up to 70 px she walks, further than that she runs (pup.js).
  const WAYS = { stroll: () => places(between(2, 5), 26, 66, 0, true).flatMap(it => Math.random() < .3 ? [it, 'sniff'] : [it]), romp: () => places(between(2, 5), 90, 200), hops: () => places(between(2, 5), 24, 42, 11), vault: () => places(1, 76, 116, 22) };
  const way = Object.assign(document.createElement('i'), { className: 'perch' }); way.setAttribute('aria-hidden', 'true'); top.after(way);
  // left: so many things she does before she sleeps. pause: until the next one. told: when she last looked at another button.
  // came: how often she has climbed up. climbs: she's on her way up, and does next when she's there. path: where she still wants to go, and what she does on the way.
  // high: how high she stands on the snow. at: where she was in the last frame. button: the one she's on. shows: the long one is in view.
  let button = top, shows = false, here = false, going = false, busy = false, hot = false, climbs = false, next = '', left = 0, pause = 0, came = 0, bag = [], path = [], high = 0, at = 0, slept = 0, told = 0;
  // A little snow and water have things of their own to do (dust.js, water.js).
  const alone = () => snow() ? [...new Set([...CFIce.over()?.likes() || [], 'roll', ...ALONE])] : ALONE, ways = () => roams() ? Object.keys(WAYS) : [];
  const pup = CFPup(way, { guide(dt) {
    if (here && !climbs && path.length) { if (pup.moving) return; const it = path.shift(); if (typeof it === 'string') pup.act(it); else if (it[1]) pup.leap(it[0], 0, it[1]); else pup.go(it[0]); return; }
    if (!pup.moving) pup.hurry(false);
    if (!here || climbs || !left || (pause -= dt) > 0 || pup.moving) return;
    // Where there's room, she gets around with every second thing she does. Warmth is enjoyed without a pause.
    if (!bag.length) { const moves = shuffle(ways()); bag = hot ? shuffle(WARM) : shuffle(alone()).flatMap((it, i) => moves[0] ? [it, moves[i % moves.length]] : [it]); }
    pause = hot ? 0 : roams() ? between(.8, 2.4) : between(2.4, 5); if (!--left) slept = scrollY; act(snow()?.wants?.() || bag.pop());
  }, feel(touches, dt, how) {
    const to = here && snow()?.(touches, dt, dt && (pup.x - at) / dt, pup.hangs, how) || 0; at = pup.x;
    if (touches.length && Math.abs(high - to) > .02) way.style.translate = `0 ${-(high += (to - high) * (1 - Math.exp(-dt * 16))).toFixed(2)}px`;
    return high > .5 || root.dataset.style === 'wet';
    // Her ears stay below the letters above the long button, however she jumps.
  }, roof: () => long() ? Math.max(5, free() - 3 - high) : 99 });
  const middle = () => button.offsetWidth / 2, temper = () => pup.on({ temper: long() && root.dataset.chase ? 'chase' : 'hunt' });
  // On Top she feels the pointer as far around her as anywhere (pup.js).
  const lay = () => { const wide = button.offsetWidth; pup.zone(long() && [-8, wide - 8, -84, 46]); Object.assign(way.style, { width: wide + 'px', left: long() ? button.offsetLeft + 'px' : '', top: long() ? button.offsetTop + 'px' : '' }); };
  function come(to) {
    button = to; if (button.nextElementSibling !== way) button.after(way);
    here = true; way.classList.remove('free'); lay(); temper(); pup.show(true); left = MANY; bag = []; path = []; pause = long() ? .6 : 2.2; next = 'greet';
    if (calm.matches) return pup.place(middle(), 0);
    // She looks into the page.
    climbs = true; pup.face(-1); pup.climb(middle() + 2, LOW, came++ % 3 === 1, () => { climbs = false; act(next); });
  }
  function leave() {
    // The next one waits until she's gone (pup.css, stairs.js), so there is one small fox at a time.
    here = hot = false; const gone = () => { going = climbs = false; root.classList.remove('leaps'); pup.show(false); check(); };
    const { left, top: from } = way.getBoundingClientRect(); if (calm.matches || from < 0 || from > innerHeight) return gone();
    going = true; root.classList.add('leaps'); if (pup.hangs) return pup.drop(gone);
    // In front of the button and down below the screen. The button may already fade, she doesn't.
    way.classList.add('free'); if (long()) { document.body.append(way); Object.assign(way.style, { left: left + 'px', top: from + 'px' }); }
    pup.leap(long() ? pup.x + 40 : -30, long() ? innerHeight - from + 60 : 96, 50, gone, true);
  }
  // free: px above her head. Where the words stand close above the long button, there's no room for her.
  const free = () => store.getBoundingClientRect().top - store.parentNode.previousElementSibling.getBoundingClientRect().bottom - ROOM;
  // After a jump past the tour its first scene still is the one that shows, somewhere above.
  function check() {
    const to = store && shows && hero.matches('.here') && !root.matches('.moves:not(.touring)') && free() > 0 ? store : top.matches('.on:not(.away)') && !root.matches('.touring,.lined') && !busy ? top : null;
    if (!going && (here ? to !== button : to)) here ? leave() : come(to);
  }
  // She never catches the pointer, because something to click may lie behind her. A click that hits nothing else is for her.
  addEventListener('click', ({ target, clientX: x, clientY: y }) => {
    const b = pup.el.querySelector('.turn').getBoundingClientRect();
    if (!target.closest('a,button,summary,label,input') && x > b.left && x < b.right && y > b.top && y < b.bottom) { left = Math.max(left, 3); pause = 3; act('joy'); }
  });
  const act = name => {
    if (climbs) return void (next = name); if (!here || going) return;
    path = []; if (!WAYS[name]) pup.act(name); else if (roams()) { path = WAYS[name](); pup.hurry(name === 'romp'); }
  };
  for (const el of [top, root, hero].filter(Boolean)) new MutationObserver(check).observe(el, { attributeFilter: ['class'] });
  // Once she has been on the rows she's off the button before the first of them comes into view. The first time she stays here until
  // there's room for her down there (stairs.js).
  new IntersectionObserver(news => { const { isIntersecting: near, intersectionRatio: much } = news.at(-1); busy = near && (much > .6 || !!rows.querySelector('.pup:not([hidden])')); check(); }, { rootMargin: '90px 0px', threshold: [0, .61] }).observe(rows);
  if (store) new IntersectionObserver(news => { shows = news.at(-1).intersectionRatio > .9; check(); }, { threshold: [0, .91] }).observe(store);
  addEventListener('resize', () => { check(); if (!here || going) return; const was = way.style.width; lay(); if (way.style.width !== was) { climbs = false; pup.place(middle(), 0); } });
  addEventListener('scroll', () => { if (here && !left && Math.abs(scrollY - slept) > innerHeight * .8) { left = 4; pause = 1.4; act('wake'); } }, { passive: true });
  // The frost says when it comes and when it goes (rime.js).
  document.addEventListener('rime', ({ target, detail: cold }) => {
    if (target === button) { hot = !cold; bag = hot ? shuffle(WARM.slice(1)) : []; left = Math.max(left, hot ? MANY : 3); pause = cold ? 1.5 : 0; return void setTimeout(() => { if (hot === !cold) act(cold ? 'chill' : 'bask'); }, cold ? 500 : 60); }
    const box = target.getBoundingClientRect(), now = performance.now(); if (hot || climbs || !left || now - told < 9000 || box.bottom < 0 || box.top > innerHeight) return;
    told = now; pause = Math.max(pause, 2); pup.face(box.left > way.getBoundingClientRect().left ? 1 : -1); act('heed');
  });
  // What she had in mind belongs to the season before.
  document.addEventListener('season', () => { bag = []; path = []; if (here) temper(); });
  check();
  return { get acts() { return [...new Set([...ways(), ...alone(), ...WARM, 'chill', 'heed'])]; }, act };
})();
