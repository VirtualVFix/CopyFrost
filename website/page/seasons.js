// Copyright (C) 2027 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The window at the top right, like the one for the date on a watch. Behind it turns a disc with a sign for each season (events.js). It
// brings each one to the middle of the window, creeps on a little while it lasts, and turns on to the next one. The page follows. A click
// turns it on at once, and who holds it turns it by hand, forward and back. Each season has its whole time then.
// The seasons so far are kept in the browser of the visitor, so the next visit goes on from there.
(() => {
  'use strict';
  const place = document.querySelector('.season'), events = window.CFEvents, calm = matchMedia('(prefers-reduced-motion: reduce)');
  if (!place || !events?.now) return;
  // The signs stand on the disc twice, so the next one is always near. FAR: from the middle of the disc to the middle of a sign
  const { SEASONS } = events, [button, , label] = place.children, dial = button.firstElementChild, PLACES = [...SEASONS, ...SEASONS], EIGHTH = 360 / PLACES.length, FAR = 54;
  // CREEP and STEPS: so many degrees in a season, and so many steps of them. REST: ms until the page follows. ARC: degrees in the width of the window.
  const CREEP = 12, STEPS = 24, REST = 350, ARC = 59;

  // Two tones each, on 24 x 24. sky: the color of the disc around it.
  const CLOUD = 'M7 15.6a4.4 4.4 0 0 1-.4-8.8A5.7 5.7 0 0 1 17.5 8a3.85 3.85 0 0 1-.2 7.6z', DROP = (x, y, r) => `<path fill="#8accff" d="M${x} ${y - 2 * r}c${.9 * r} ${1.1 * r} ${r} ${1.5 * r} ${r} ${2 * r}a${r} ${r} 0 0 1-${2 * r} 0c0-${.5 * r} ${.1 * r}-${.9 * r} ${r}-${2 * r}z"/><path fill="none" stroke="#fff" stroke-width="1.1" stroke-linecap="round" d="M${x - r * .52} ${y + r * .1}a${r * .55} ${r * .55} 0 0 0 ${r * .45} ${r * .5}"/>`;
  const flake = (x, y, r = 1.35) => `<circle cx="${x}" cy="${y}" r="${r}" fill="#fff"/>`, ring = (many, draw) => Array.from({ length: many }, (_, i) => `<g transform="rotate(${i * 360 / many} 12 12)">${draw}</g>`).join('');
  const SIGNS = {
    frost: ['#123a86', '<path fill="#bfe2ff" d="M2.6 3.4h18.8v3.4c-1.5.4-2.2 2.4-2.8 6.4-.7-3.8-1.5-5.4-2.7-5.4-1.8 0-2.7 4.2-3.7 13-1-8.8-1.9-13-3.7-13-1.2 0-2 1.9-2.7 7.2-.6-5.3-1.3-7.7-3.2-8.2z"/><path fill="#fff" d="M2.6 3.4h18.8v2H2.6zM11.2 9l.8 5 .5-5.4z"/>'],
    'first-snow': ['#2a4f8d', `<path fill="#dce9fa" d="${CLOUD}"/>${flake(7.5, 19)}${flake(12, 20.8)}${flake(16.5, 19)}`],
    winter: ['#0a2358', `<g fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">${ring(6, '<path d="M12 12V2.3M9.3 4.3l2.7 2.5 2.7-2.5"/>')}</g>`],
    thaw: ['#1c5a93', DROP(10, 14.4, 5.6) + DROP(18.3, 8, 2.5)],
  };
  // The signs lie against the clock, so the disc turns with it.
  const sky = [...PLACES, SEASONS[0]].map(({ id }, i) => { const at = (PLACES.length - i) * EIGHTH, [tone] = SIGNS[id]; return [at, `${tone} ${Math.max(0, at - 16)}deg ${Math.min(360, at + 16)}deg`]; }).sort(([a], [b]) => a - b).map(([, tone]) => tone);
  dial.innerHTML = `<span class="disc"><svg viewBox="-80 -80 160 160" aria-hidden="true">${PLACES.map(({ id }, i) => `<g data-season="${id}" transform="rotate(${-i * EIGHTH}) translate(-12 -${FAR + 12})">${SIGNS[id][1]}</g>`).join('')}</svg></span>`;
  const disc = dial.firstChild; disc.style.backgroundImage = `radial-gradient(rgb(255 255 255/0) 40%,rgb(255 255 255/.16)),conic-gradient(${sky})`;

  // look: the season in the window. worn: the one that the page wears, a moment later. turned: how many signs the disc has gone on. Only a hand turns it back.
  const index = ({ season }) => SEASONS.findIndex(({ id }) => id === season), now = () => Date.now();
  let look = events.now, worn = look, turned = index(look), timer = 0, follows = 0, scrolled = -1e9, own = [];
  // Without a storage the page still knows what it has shown itself. What the address asks for has no history.
  const past = () => { const all = look.own ? events.kept() : []; return all.length ? all : own; };
  const note = (next, before) => { if (next.own) events.keep(own = [...before, [next.season, next.from, next.until]].slice(-16)); };

  // held: the pointer that has it, where it took it (at), where the disc was then (angle), and the px for each degree (arc). dragged: it has moved, so this is no click.
  let held = null, dragged = false;
  const nearest = angle => Math.round(angle / EIGHTH), sign = at => (at % SEASONS.length + SEASONS.length) % SEASONS.length;
  function show() {
    if (held && dragged) return; const share = look.stays ? 0 : Math.min(1, Math.max(0, (now() - look.from) / (look.until - look.from)));
    disc.style.rotate = turned * EIGHTH + CREEP * Math.floor(share * STEPS) / STEPS + 'deg';
  }
  function tell() {
    const at = index(look), next = SEASONS[(at + 1) % SEASONS.length];
    button.setAttribute('aria-label', `Season: ${SEASONS[at].name}. Turn to ${next.name}`); label.textContent = SEASONS[at].name;
  }
  // The page follows when the disc has come to rest, and when everything for the new look is here. If some of it gets lost, the page keeps
  // what it wears and asks again.
  function follow(after) {
    clearTimeout(follows);
    follows = setTimeout(async () => {
      const wish = look;
      try { await Promise.all(['fox', 'style'].map(group => CFLater.scripts(group, wish))); } catch { if (wish === look) follow(15000); return; }
      if (wish !== look) return;
      const same = ['style', 'line', 'over'].every(part => wish[part] === worn[part]); events.wear(worn = wish);
      if (!same) document.dispatchEvent(new Event('season'));
    }, after);
  }
  function turn(next, asked, to = turned + sign(index(next) - index(look))) {
    turned = to; look = next;
    // Only what somebody does here is told to a screen reader. Nobody wants to be interrupted every few minutes.
    label.setAttribute('aria-live', asked ? 'polite' : 'off'); tell(); show(); wait(); follow(calm.matches ? 0 : REST);
  }
  // The time is over. If the newest season in the history is one of another tab and still lasts, the next visit goes on from that one.
  function due() {
    const next = events.after(look, new Date(), Math.random(), location.search), all = past(), last = all.at(-1);
    if (!last || last[1] === look.from || last[2] <= now()) note(next, all); turn(next);
  }
  // The disc creeps on, one small step after the other. Nothing changes while nobody looks, while the page scrolls, or for those who want less motion.
  function wait() {
    clearTimeout(timer); if (document.hidden || look.stays || held) return;
    // more is left than there was when somebody sets the clock back
    const long = look.until - look.from, left = look.until - now();
    if (left > 0 && left <= long) timer = setTimeout(() => { show(); wait(); }, Math.min(left, long / STEPS) + 5);
    else if (!calm.matches) performance.now() - scrolled < 500 ? timer = setTimeout(wait, 500) : due();
  }
  // from: the season before the one that is wanted
  function choose(from, to) {
    const next = events.after({ ...look, season: from }, new Date(), Math.random(), location.search), before = past().map(entry => [...entry]), last = before.at(-1);
    if (last) last[2] = Math.max(last[1], Math.min(last[2], next.from));
    note(next, before); turn(next, true, to);
  }
  // The sign stays under the pointer, also outside of the window. Let go, the disc turns to the nearest one.
  const angle = ({ clientX }) => held.angle + (clientX - held.at) / held.arc;
  button.addEventListener('pointerdown', event => {
    if (event.button || !event.isPrimary) return;
    dragged = false; held = { id: event.pointerId, at: event.clientX, angle: parseFloat(disc.style.rotate), arc: dial.getBoundingClientRect().width / ARC }; button.setPointerCapture(held.id); clearTimeout(timer); place.classList.add('held');
  });
  button.addEventListener('pointermove', event => {
    if (held?.id !== event.pointerId || !dragged && Math.abs(event.clientX - held.at) < 4) return;
    dragged = true; place.classList.add('turned'); disc.style.rotate = angle(event) + 'deg';
  });
  for (const name of ['pointerup', 'pointercancel', 'lostpointercapture']) button.addEventListener(name, event => {
    if (held?.id !== event.pointerId) return; const to = dragged && name === 'pointerup' ? nearest(angle(event)) : turned; held = null; place.classList.remove('held', 'turned');
    if (sign(to) !== sign(turned)) return choose(SEASONS[sign(to - 1)].id, to);
    turned = to; show();
    // The click comes right after this. If the time was over during the press, the click alone turns on, by one.
    if (!dragged) return void (timer = setTimeout(wait, 400));
    wait();
  });
  // A press of a key has the detail 0, and comes without a pointer.
  button.addEventListener('click', ({ detail }) => { if (!detail || !dragged) choose(look.season); });
  addEventListener('scroll', () => { scrolled = performance.now(); }, { passive: true });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) { show(); wait(); } });

  if (look.own) { const all = past(), last = all.at(-1); if (!last || last[0] !== look.season || last[1] !== look.from) note(look, all); else own = all; }
  tell(); show(); wait(); place.hidden = false;
})();
