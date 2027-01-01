// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The small fox on the button Top. In the tour she's on the line, and at "How long a copy stays on ice" on the rows. Everywhere else
// below the first screen she's on this button. When the page scrolls there, she climbs up from behind it, and when it scrolls on, she jumps
// down in front of it. There's no room to run, so she does small things: she licks the ice, jumps on the spot, taps it with a paw, or
// goes after her tail. In the style snow she also walks and runs from one end to the other, and the snow gives way under her
// (snow-caps.js). She's cold when the button freezes, and while it's warm she lies on it and enjoys it. She looks up when others
// freeze or melt near her. After a while she sleeps, until the pointer comes or the page has moved on by nearly a screen.
const CFPerch = (() => {
  const button = document.querySelector('.to-top'), root = document.documentElement, rows = document.querySelector('.ice'), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const ALONE = ['lick', 'bounce', 'tap', 'spin', 'shake', 'howl', 'listen', 'yawn', 'hop'], WARM = ['bask', 'knead', 'roll', 'toast'], LOW = 40, MANY = 9;
  // Where she goes in the snow: -1 is the left end, 1 the right one.
  const WALKS = { pace: [-1, 1, 0], romp: [1, -1, 1, -1, 0] }, snow = () => window.CFCaps?.get(button);
  const way = Object.assign(document.createElement('i'), { className: 'perch' }); way.setAttribute('aria-hidden', 'true'); button.after(way);
  // left: so many things she does before she sleeps. pause: until the next one. told: when she last looked at another button.
  // came: how often she has climbed up. climbs: she's on her way up, and does next when she's there. path: where she still wants to go.
  // high: how high she stands on the snow. at: where she was in the last frame.
  let here = false, going = false, busy = false, hot = false, climbs = false, next = '', left = 0, pause = 0, came = 0, bag = [], path = [], high = 0, at = 0, slept = 0, told = 0;
  // A little snow and water have things of their own to do (dust.js, water.js).
  const alone = () => { if (!snow()) return [...ALONE]; const own = CFIce.over()?.likes() || []; return [...new Set(['pace', own[0], 'romp', own[1], 'bounce', ...own, 'roll', ...ALONE])].filter(Boolean); };
  const pup = CFPup(way, { guide(dt) {
    if (here && !climbs && path.length) { if (!pup.moving) pup.go(middle() + path.shift() * Math.max(5, button.offsetWidth / 2 - 15)); return; }
    if (!pup.moving) pup.hurry(false);
    if (!here || climbs || !left || (pause -= dt) > 0 || pup.moving) return;
    // First in this order, then in a new one each time. Warmth is enjoyed without a pause.
    if (!bag.length) bag = hot ? [...WARM].reverse() : left > MANY - 1 ? alone().reverse() : alone().sort(() => Math.random() - .5);
    pause = hot ? 0 : 2.4 + Math.random() * 2.6; if (!--left) slept = scrollY; act(snow()?.wants?.() || bag.pop());
  }, feel(touches, dt, how) {
    const to = here && snow()?.(touches, dt, dt && (pup.x - at) / dt, pup.hangs, how) || 0; at = pup.x;
    if (touches.length && Math.abs(high - to) > .02) way.style.translate = `0 ${-(high += (to - high) * (1 - Math.exp(-dt * 16))).toFixed(2)}px`;
    return high > .5 || root.dataset.style === 'wet';
  } });
  const middle = () => way.clientWidth / 2;
  function come() {
    here = true; way.classList.remove('free'); way.style.width = button.offsetWidth + 'px'; pup.show(true); left = MANY; bag = []; path = []; pause = 2.2; next = 'greet';
    if (calm.matches) return pup.place(middle(), 0);
    // She looks into the page.
    climbs = true; pup.face(-1); pup.climb(middle() + 2, LOW, came++ % 3 === 1, () => { climbs = false; act(next); });
  }
  function leave() {
    // The next one waits until she's gone (pup.css, stairs.js), so there is one small fox at a time.
    here = hot = false; const gone = () => { going = climbs = false; root.classList.remove('leaps'); pup.show(false); check(); };
    if (calm.matches) return gone();
    going = true; root.classList.add('leaps'); if (pup.hangs) return pup.drop(gone);
    // In front of the button and down below the screen. The button may already fade, she doesn't.
    way.classList.add('free'); pup.leap(-30, 96, 50, gone, true);
  }
  function check() {
    const fits = button.matches('.on:not(.away)') && !root.matches('.touring,.lined') && !busy;
    if (fits !== here && !going) fits ? come() : leave();
  }
  // She never catches the pointer, because something to click may lie behind her. A click that hits nothing else is for her.
  addEventListener('click', ({ target, clientX: x, clientY: y }) => {
    const b = pup.el.querySelector('.turn').getBoundingClientRect();
    if (!target.closest('a,button,summary,label,input') && x > b.left && x < b.right && y > b.top && y < b.bottom) { left = Math.max(left, 3); pause = 3; act('joy'); }
  });
  const act = name => {
    if (climbs) return void (next = name); if (!here || going) return;
    path = snow() && WALKS[name] ? [...WALKS[name]] : []; if (path.length) pup.hurry(name === 'romp'); else pup.act(name);
  };
  for (const el of [button, root]) new MutationObserver(check).observe(el, { attributeFilter: ['class'] });
  // Once she has been on the rows she's off the button before the first of them comes into view. The first time she stays here until
  // there's room for her down there (stairs.js).
  new IntersectionObserver(news => { const { isIntersecting: near, intersectionRatio: much } = news.at(-1); busy = near && (much > .6 || !!rows.querySelector('.pup:not([hidden])')); check(); }, { rootMargin: '90px 0px', threshold: [0, .61] }).observe(rows);
  addEventListener('resize', () => { if (here && way.clientWidth !== button.offsetWidth) { way.style.width = button.offsetWidth + 'px'; climbs = false; pup.place(middle(), 0); } });
  addEventListener('scroll', () => { if (here && !left && Math.abs(scrollY - slept) > innerHeight * .8) { left = 4; pause = 1.4; act('wake'); } }, { passive: true });
  // The frost says when it comes and when it goes (rime.js).
  document.addEventListener('rime', ({ target, detail: cold }) => {
    if (target === button) { hot = !cold; bag = hot ? WARM.slice(1).reverse() : []; left = Math.max(left, hot ? MANY : 3); pause = cold ? 4 : 0; return void setTimeout(() => { if (hot === !cold) act(cold ? 'chill' : 'bask'); }, cold ? 500 : 60); }
    const box = target.getBoundingClientRect(), now = performance.now(); if (hot || climbs || !left || now - told < 9000 || box.bottom < 0 || box.top > innerHeight) return;
    told = now; pause = Math.max(pause, 2); pup.face(box.left > way.getBoundingClientRect().left ? 1 : -1); act('heed');
  });
  // What she had in mind belongs to the season before.
  document.addEventListener('season', () => { bag = []; path = []; });
  check();
  return { get acts() { return [...new Set([...alone(), ...WARM, 'chill', 'heed'])]; }, act };
})();
