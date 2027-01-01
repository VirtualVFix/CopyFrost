// Copyright (C) 2027 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The window at the top right, like the one for the date on a watch. Behind it turns a disc with a sign for each season (events.js). It
// creeps on while a season lasts, and when the time is over it jumps to the next one, and the page follows. A click turns it on at once.
// The seasons so far are kept in the browser of the visitor, so the next visit goes on from there.
(() => {
  'use strict';
  const root = document.documentElement, place = document.querySelector('.season'), events = window.CFEvents, calm = matchMedia('(prefers-reduced-motion: reduce)');
  if (!place || !events?.now) return;
  const { SEASONS } = events, [button, label] = place.children, dial = button.firstElementChild, EIGHTH = 360 / SEASONS.length, FAR = 49; // FAR: from the middle of the disc to the middle of a sign
  const CREEP = 12, STEPS = 24, REST = 350, NAMED = 2200; // degrees, and steps of them, in a season. ms until the page follows, and how long the name is seen.

  // Two tones each, on 24 x 24. sky: the color of the disc around it.
  const CLOUD = 'M7 15.6a4.4 4.4 0 0 1-.4-8.8A5.7 5.7 0 0 1 17.5 8a3.85 3.85 0 0 1-.2 7.6z', DROP = (x, y, r) => `<path fill="#8accff" d="M${x} ${y - 2 * r}c${.9 * r} ${1.1 * r} ${r} ${1.5 * r} ${r} ${2 * r}a${r} ${r} 0 0 1-${2 * r} 0c0-${.5 * r} ${.1 * r}-${.9 * r} ${r}-${2 * r}z"/><path fill="none" stroke="#fff" stroke-width="1.1" stroke-linecap="round" d="M${x - r * .52} ${y + r * .1}a${r * .55} ${r * .55} 0 0 0 ${r * .45} ${r * .5}"/>`;
  const flake = (x, y, r = 1.35) => `<circle cx="${x}" cy="${y}" r="${r}" fill="#fff"/>`, ring = (many, draw) => Array.from({ length: many }, (_, i) => `<g transform="rotate(${i * 360 / many} 12 12)">${draw}</g>`).join('');
  const SIGNS = {
    frost: ['#123a86', '<path fill="#bfe2ff" d="M2.6 3.4h18.8v3.4c-1.5.4-2.2 2.4-2.8 6.4-.7-3.8-1.5-5.4-2.7-5.4-1.8 0-2.7 4.2-3.7 13-1-8.8-1.9-13-3.7-13-1.2 0-2 1.9-2.7 7.2-.6-5.3-1.3-7.7-3.2-8.2z"/><path fill="#fff" d="M2.6 3.4h18.8v2H2.6zM11.2 9l.8 5 .5-5.4z"/>'],
    'first-snow': ['#2a4f8d', `<path fill="#dce9fa" d="${CLOUD}"/>${flake(7.5, 19)}${flake(12, 20.8)}${flake(16.5, 19)}`],
    winter: ['#0a2358', `<g fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">${ring(6, '<path d="M12 12V2.3M9.3 4.3l2.7 2.5 2.7-2.5"/>')}</g>`],
    'last-snow': ['#35619f', `<g fill="#ffdf9c"><circle cx="16.3" cy="6.8" r="3.9"/></g><path fill="#dce9fa" d="${CLOUD}"/>${flake(8, 19.3)}${DROP(15.5, 20, 1.6)}`],
    thaw: ['#1c5a93', DROP(10, 14.4, 5.6) + DROP(18.3, 8, 2.5)],
    spring: ['#3b74b6', `${ring(5, '<path fill="#ffe6f1" d="M12 11.4C8.3 9.4 8 4.6 10.4 2.6L12 4l1.6-1.4C16 4.6 15.7 9.4 12 11.4z"/>')}<circle cx="12" cy="12" r="2.3" fill="#ffc766"/>`],
    summer: ['#2f86cf', `<circle cx="12" cy="12" r="4.7" fill="#ffe29a"/><g stroke="#ffe29a" stroke-width="1.9" stroke-linecap="round">${ring(8, '<path d="M12 4.3V2"/>')}</g>`],
    autumn: ['#3f5590', '<path fill="#ffb877" d="M20.8 3.2c.9 8.3-2.3 14.3-8.6 14.3-2 0-3.5-.8-4.6-2C6.8 8.3 12.7 4 20.8 3.2z"/><path fill="none" stroke="#a0531f" stroke-width="1.3" stroke-linecap="round" d="M16.5 7.4c-3.3 2.3-6 5-8.9 8.1"/><path fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" d="M7.6 15.5 4.8 19M2.5 8.5h3.2M1.8 12h2.5"/>'],
  };
  // The signs lie against the clock, so the disc turns with it.
  const sky = [...SEASONS, SEASONS[0]].map(({ id }, i) => { const at = (SEASONS.length - i) * EIGHTH, [tone] = SIGNS[id]; return [at, `${tone} ${Math.max(0, at - 13)}deg ${Math.min(360, at + 13)}deg`]; }).sort(([a], [b]) => a - b).map(([, tone]) => tone);
  const marks = Array.from({ length: 72 }, (_, i) => `<path transform="rotate(${i * 5})" d="M0-${FAR + 18}v${i % 9 ? 2.2 : 3.8}"/>`).join('');
  dial.innerHTML = `<span class="disc"><svg viewBox="-80 -80 160 160" aria-hidden="true"><g class="marks">${marks}</g>${SEASONS.map(({ id }, i) => `<g data-season="${id}" transform="rotate(${-i * EIGHTH}) translate(-12 -${FAR + 12})">${SIGNS[id][1]}</g>`).join('')}</svg></span>`;
  const disc = dial.firstChild; disc.style.backgroundImage = `radial-gradient(rgb(255 255 255/0) 40%,rgb(255 255 255/.16)),conic-gradient(${sky})`;

  // look: the season in the window. worn: the one that the page wears, a moment later. turned: how many signs the disc has gone on, never back.
  const index = ({ season }) => SEASONS.findIndex(({ id }) => id === season), now = () => Date.now();
  let look = events.now, worn = look, turned = index(look), timer = 0, follows = 0, named = 0, scrolled = -1e9, own = [];
  // Without a storage the page still knows what it has shown itself. What the address asks for has no history.
  const past = () => { const all = look.own ? events.kept() : []; return all.length ? all : own; };
  const note = (next, before) => { if (next.own) events.keep(own = [...before, [next.season, next.from, next.until]].slice(-16)); };

  function show() {
    const share = look.stays ? 0 : Math.min(1, Math.max(0, (now() - look.from) / (look.until - look.from)));
    disc.style.rotate = turned * EIGHTH + CREEP * Math.floor(share * STEPS) / STEPS + 'deg';
  }
  function tell() {
    const at = index(look), next = SEASONS[(at + 1) % SEASONS.length];
    button.setAttribute('aria-label', `Season: ${SEASONS[at].name}. Turn to ${next.name}`); label.textContent = SEASONS[at].name;
  }
  // All parts of the page are here.
  const ready = new Promise(done => { const look = () => root.classList.contains('loaded') && (watch.disconnect(), done()), watch = new MutationObserver(look); watch.observe(root, { attributeFilter: ['class'] }); look(); });
  // The page follows when the disc has come to rest, and when everything for the new look is here. If some of it gets lost, the page keeps
  // what it wears and asks again.
  function follow(after) {
    clearTimeout(follows);
    follows = setTimeout(async () => {
      const wish = look; await ready;
      try { await Promise.all(['fox', 'style'].map(group => CFLater.scripts(group, wish))); } catch { if (wish === look) follow(15000); return; }
      if (wish !== look) return;
      const same = ['style', 'line', 'over'].every(part => wish[part] === worn[part]); events.wear(worn = wish);
      if (!same) document.dispatchEvent(new Event('season'));
    }, after);
  }
  function turn(next, asked) {
    turned += (index(next) - index(look) + SEASONS.length) % SEASONS.length || 0; look = next;
    // Only a click is told to a screen reader. Nobody wants to be interrupted every few minutes.
    label.setAttribute('aria-live', asked ? 'polite' : 'off'); tell(); show(); wait(); follow(calm.matches ? 0 : REST);
    place.classList.add('named'); clearTimeout(named); named = setTimeout(() => place.classList.remove('named'), NAMED);
  }
  // The time is over. Another tab may have gone on already, and then this one goes where that one is.
  function due() {
    const all = past(), there = look.own && events.look(location.search, new Date(), Math.random(), all);
    const next = there && there.season !== look.season ? there : events.after(look, new Date(), Math.random(), location.search);
    if (!all.some(([, from]) => from === next.from)) note(next, all);
    turn(next);
  }
  // The disc creeps on, one small step after the other. Nothing changes while nobody looks, while the page scrolls, or for those who want less motion.
  function wait() {
    clearTimeout(timer); if (document.hidden || look.stays) return;
    const left = look.until - now();
    if (left > 0) timer = setTimeout(() => { show(); wait(); }, Math.min(left, (look.until - look.from) / STEPS) + 5);
    else if (!calm.matches) performance.now() - scrolled < 500 ? timer = setTimeout(wait, 500) : due();
  }
  button.addEventListener('click', () => {
    const next = events.after(look, new Date(), Math.random(), location.search), before = past().map(entry => [...entry]), last = before.at(-1);
    if (last) last[2] = Math.max(last[1], Math.min(last[2], next.from));
    note(next, before); turn(next, true);
  });
  addEventListener('scroll', () => { scrolled = performance.now(); }, { passive: true });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) { show(); wait(); } });

  if (look.own) { const all = past(), last = all.at(-1); if (!last || last[0] !== look.season || last[1] !== look.from) note(look, all); else own = all; }
  tell(); show(); wait(); place.hidden = false;
})();
