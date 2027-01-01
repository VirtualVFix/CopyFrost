// Copyright (C) 2027 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The window at the top right, like the one for the date on a watch. Behind it turns a disc with a sign for each season (events.js). It
// creeps on while a season lasts, so the sign stands upright in the middle of that time. Then it turns on to the next one, and the page
// follows. A click turns it on at once, and who holds it turns it by hand, forward and back.
// The seasons so far are kept in the browser of the visitor, so the next visit goes on from there.
(() => {
  'use strict';
  const place = document.querySelector('.season'), events = window.CFEvents, calm = matchMedia('(prefers-reduced-motion: reduce)');
  if (!place || !events?.now) return;
  // FAR: from the middle of the disc to the middle of a sign
  const { SEASONS } = events, [button, label] = place.children, dial = button.firstElementChild, EIGHTH = 360 / SEASONS.length, FAR = 54;
  // CREEP and STEPS: so many degrees in a season, and so many steps of them. REST: ms until the page follows, NAMED: ms that the name is seen. ARC: degrees in the width of the window.
  const CREEP = 24, STEPS = 48, REST = 350, NAMED = 2200, ARC = 59;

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
  const sky = [...SEASONS, SEASONS[0]].map(({ id }, i) => { const at = (SEASONS.length - i) * EIGHTH, [tone] = SIGNS[id]; return [at, `${tone} ${Math.max(0, at - 16)}deg ${Math.min(360, at + 16)}deg`]; }).sort(([a], [b]) => a - b).map(([, tone]) => tone);
  dial.innerHTML = `<span class="disc"><svg viewBox="-80 -80 160 160" aria-hidden="true">${SEASONS.map(({ id }, i) => `<g data-season="${id}" transform="rotate(${-i * EIGHTH}) translate(-12 -${FAR + 12})">${SIGNS[id][1]}</g>`).join('')}</svg></span>`;
  const disc = dial.firstChild; disc.style.backgroundImage = `radial-gradient(rgb(255 255 255/0) 40%,rgb(255 255 255/.16)),conic-gradient(${sky})`;

  // look: the season in the window. worn: the one that the page wears, a moment later. turned: how many signs the disc has gone on. Only a hand turns it back.
  const index = ({ season }) => SEASONS.findIndex(({ id }) => id === season), now = () => Date.now();
  let look = events.now, worn = look, turned = index(look), timer = 0, follows = 0, named = 0, scrolled = -1e9, own = [];
  // Without a storage the page still knows what it has shown itself. What the address asks for has no history.
  const past = () => { const all = look.own ? events.kept() : []; return all.length ? all : own; };
  const note = (next, before) => { if (next.own) events.keep(own = [...before, [next.season, next.from, next.until]].slice(-16)); };

  // held: the pointer that has it, where it took it (at), where the disc was then (angle), and the px for each degree (arc). dragged: it has moved, so this is no click.
  let held = null, dragged = false;
  const nearest = angle => Math.round(angle / EIGHTH), sign = at => (at % SEASONS.length + SEASONS.length) % SEASONS.length;
  function show() {
    if (held && dragged) return; const share = look.stays ? .5 : Math.min(1, Math.max(0, (now() - look.from) / (look.until - look.from)));
    disc.style.rotate = turned * EIGHTH + CREEP * (Math.floor(share * STEPS) / STEPS - .5) + 'deg';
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
    place.classList.add('named'); clearTimeout(named); named = setTimeout(() => place.classList.remove('named'), NAMED);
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
    dragged = false; held = { id: event.pointerId, at: event.clientX, angle: parseFloat(disc.style.rotate), arc: dial.getBoundingClientRect().width / ARC }; button.setPointerCapture(held.id); clearTimeout(timer); label.setAttribute('aria-live', 'off');
  });
  button.addEventListener('pointermove', event => {
    if (held?.id !== event.pointerId || !dragged && Math.abs(event.clientX - held.at) < 4) return;
    dragged = true; place.classList.add('held', 'named'); clearTimeout(named); const to = angle(event), { name } = SEASONS[sign(nearest(to))]; disc.style.rotate = to + 'deg'; if (label.textContent !== name) label.textContent = name;
  });
  for (const name of ['pointerup', 'pointercancel', 'lostpointercapture']) button.addEventListener(name, event => {
    if (held?.id !== event.pointerId) return; const to = dragged && name === 'pointerup' ? nearest(angle(event)) : turned; held = null; place.classList.remove('held');
    if (sign(to) !== sign(turned)) return choose(SEASONS[sign(to - 1)].id, to);
    turned = to; show();
    // The click comes right after this. If the time was over during the press, the click alone turns on, by one.
    if (!dragged) return void (timer = setTimeout(wait, 400));
    wait(); tell(); named = setTimeout(() => place.classList.remove('named'), NAMED);
  });
  // A press of a key has the detail 0, and comes without a pointer.
  button.addEventListener('click', ({ detail }) => { if (!detail || !dragged) choose(look.season); });
  addEventListener('scroll', () => { scrolled = performance.now(); }, { passive: true });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) { show(); wait(); } });

  if (look.own) { const all = past(), last = all.at(-1); if (!last || last[0] !== look.season || last[1] !== look.from) note(look, all); else own = all; }
  tell(); show(); wait(); place.hidden = false;
})();
