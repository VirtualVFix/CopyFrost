// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The small fox on the button Top. In the tour she's on the line, and at "How long a copy stays on ice" on the rows. Everywhere else
// below the first screen she sits on this button. There's no room to run, so she does small things: she licks the ice, jumps on the
// spot, taps it with a paw, or goes after her tail. She feels it when the button freezes and when it melts, and she looks up when
// others freeze near her. After a while she sleeps, until the pointer comes or the page has moved on by nearly a screen.
const CFPerch = (() => {
  const button = document.querySelector('.to-top'), root = document.documentElement, rows = document.querySelector('.ice'), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const acts = ['lick', 'bounce', 'tap', 'spin', 'shake', 'howl', 'listen', 'yawn', 'hop', 'chill', 'thaw', 'heed'], ALONE = acts.slice(0, 9), LOW = 36, MANY = 9;
  const way = Object.assign(document.createElement('i'), { className: 'perch' }); way.setAttribute('aria-hidden', 'true'); button.after(way);
  // left: so many things she does before she sleeps. pause: until the next one. told: when she last looked at another button.
  let here = false, going = false, busy = false, left = 0, pause = 0, bag = [], slept = 0, told = 0;
  const pup = CFPup(way, { guide(dt) {
    if (!here || !left || (pause -= dt) > 0 || pup.moving) return;
    // First in this order, then in a new one each time
    if (!bag.length) bag = left > MANY - 1 ? [...ALONE].reverse() : [...ALONE].sort(() => Math.random() - .5);
    pause = 2.4 + Math.random() * 2.6; if (!--left) slept = scrollY; pup.act(bag.pop());
  } });
  const middle = () => way.clientWidth / 2;
  function come() {
    here = true; way.style.width = button.offsetWidth + 'px'; pup.show(true); left = MANY; bag = []; pause = 2.2;
    if (calm.matches) return pup.place(middle(), 0);
    // She jumps up from behind it, and looks into the page.
    pup.place(middle() + 9, LOW); pup.leap(middle(), 0, 14, () => pup.act('greet'));
  }
  function leave() {
    here = false; const gone = () => { going = false; pup.show(false); check(); };
    if (calm.matches) return gone();
    // When the button itself goes, she fades with it (pup.css).
    going = true; if (!button.matches('.on:not(.away)') || root.classList.contains('touring')) setTimeout(gone, 300); else pup.leap(middle() - 6, LOW, 12, gone);
  }
  function check() {
    const fits = button.matches('.on:not(.away)') && !root.classList.contains('touring') && !busy;
    if (fits !== here && !going) fits ? come() : leave();
  }
  // She never catches the pointer, because something to click may lie behind her. A click that hits nothing else is for her.
  addEventListener('click', ({ target, clientX: x, clientY: y }) => {
    const b = pup.el.querySelector('.turn').getBoundingClientRect();
    if (!target.closest('a,button,summary,label,input') && x > b.left && x < b.right && y > b.top && y < b.bottom) { left = Math.max(left, 3); pause = 3; act('joy'); }
  });
  const act = name => { if (here && !going) pup.act(name); };
  for (const el of [button, root]) new MutationObserver(check).observe(el, { attributeFilter: ['class'] });
  new IntersectionObserver(news => { busy = news.at(-1).isIntersecting; check(); }).observe(rows);
  addEventListener('resize', () => { if (here && way.clientWidth !== button.offsetWidth) { way.style.width = button.offsetWidth + 'px'; pup.place(middle(), 0); } });
  addEventListener('scroll', () => { if (here && !left && Math.abs(scrollY - slept) > innerHeight * .8) { left = 4; pause = 1.4; act('wake'); } }, { passive: true });
  // The frost says when it comes and when it goes (rime.js).
  document.addEventListener('rime', ({ target, detail: cold }) => {
    if (target === button) { left = Math.max(left, 3); pause = 4; return void setTimeout(act, cold ? 500 : 60, cold ? 'chill' : 'thaw'); }
    const box = target.getBoundingClientRect(), now = performance.now(); if (!cold || !left || now - told < 9000 || box.bottom < 0 || box.top > innerHeight) return;
    told = now; pause = Math.max(pause, 2); pup.face(box.left > way.getBoundingClientRect().left ? 1 : -1); act('heed');
  });
  check();
  return { acts, act };
})();
