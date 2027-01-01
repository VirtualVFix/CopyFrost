// Copyright (C) 2027 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The button at the top right: it shows what the page wears, and lets the visitor take another style (events.js). The choice stands in
// the address and nowhere else. So it holds for a reload and for a link, and the next visit wears one by chance again.
(() => {
  'use strict';
  const place = document.querySelector('.season'), styles = window.CFEvents?.STYLES, { style: now, chosen } = document.documentElement.dataset;
  if (!place || !styles?.[now]) return;
  // Icicles, a cloud with some flakes, a drop and a flake, on 24 x 24.
  const SIGNS = {
    ice: '<path d="M2.800 3.500h18.400v3.300c-1.500.4-2.200 2.400-2.800 6.400-.7-3.800-1.500-5.400-2.700-5.400-1.800 0-2.700 4.200-3.700 13-1-8.800-1.900-13-3.700-13-1.200 0-2 1.900-2.700 7.200-.6-5.300-1.300-7.700-2.800-8.200z"/>',
    'light-snow': '<path d="M7.200 14.700a4.100 4.100 0 0 1-.3-8.200 5.400 5.400 0 0 1 10.300 1.300 3.500 3.500 0 0 1-.3 6.900z"/><path stroke-width="2.400" d="M7.500 19h.01M12 20.700h.01M16.500 19h.01"/>',
    wet: '<path d="M12 2.800c3.700 4.700 6.300 7.900 6.300 11.400a6.300 6.300 0 0 1-12.600 0c0-3.500 2.600-6.700 6.300-11.400zM9 14.400a3 3 0 0 0 2.600 2.900"/>',
    snow: [0, 60, 120].map(turn => `<path transform="rotate(${turn} 12 12)" d="M12 2.500v19M9.400 4.600l2.600 2.300 2.600-2.300M9.400 19.400l2.600-2.300 2.600 2.300"/>`).join(''),
  };
  const sign = name => `<svg viewBox="0 0 24 24" aria-hidden="true">${SIGNS[name] || ''}</svg>`;
  const [button, menu] = place.children;
  button.innerHTML = sign(now);
  button.setAttribute('aria-label', `Style: ${styles[now].name}. Choose another one`);
  button.title = 'Style of the page';
  menu.innerHTML = Object.entries(styles).map(([name, style]) => `<button type="button" role="menuitemradio" tabindex="-1" data-style="${name}" aria-checked="${name === now}">${sign(name)}${style.name}</button>`).join('');
  const items = [...menu.children], isOpen = () => !menu.hidden;
  function turn(open, back = true) {
    menu.hidden = !open; button.setAttribute('aria-expanded', open);
    if (open) items.find(item => item.dataset.style === now).focus({ preventScroll: true }); else if (back) button.focus({ preventScroll: true });
  }
  button.addEventListener('click', () => turn(!isOpen()));
  // One is lit at a time, whether the pointer or a key leads there.
  menu.addEventListener('pointermove', ({ target }) => target.closest('button')?.focus({ preventScroll: true }));
  menu.addEventListener('click', ({ target, detail }) => {
    const wish = target.closest('button')?.dataset.style;
    if (!wish) return;
    turn(false);
    if (wish === now) return;
    // A line of its own belongs to the style that was asked for with it. At the top the page stays there, so the address names no part of it then.
    const to = new URL(location); to.searchParams.set('style', wish); to.searchParams.delete('line');
    if (scrollY < 3) to.hash = '';
    // detail is 0 when a key was pressed. Then the button has the focus again after the page has loaded (take.js).
    try { history.replaceState({ ...history.state, ...!detail && { chosen: true } }, '', to); location.reload(); } catch { location.replace(to); }
  });
  // In an open list the keys move in the list, and not through the tour.
  place.addEventListener('keydown', event => {
    const { key } = event, at = items.indexOf(document.activeElement), to = { ArrowDown: at + 1, ArrowUp: at < 0 ? -1 : at - 1, Home: 0, End: -1 }[key];
    if (event.altKey || event.ctrlKey || event.metaKey) return;
    if (isOpen() && key.startsWith('Page')) return turn(false, false);
    if (isOpen() && key === 'Escape') turn(false);
    else if (to !== undefined && (isOpen() || key.startsWith('Arrow'))) { if (!isOpen()) turn(true); else items.at(to % items.length).focus({ preventScroll: true }); }
    else { if (key === 'Enter' || key === ' ' || isOpen() && key.startsWith('Arrow')) event.stopPropagation(); return; }
    event.preventDefault(); event.stopPropagation();
  });
  // Whoever goes on elsewhere doesn't get the focus back, so Space plays the tour again.
  for (const type of ['pointerdown', 'wheel']) addEventListener(type, ({ target }) => { if (isOpen() && !place.contains(target)) turn(false, false); }, { passive: true });
  place.addEventListener('focusout', ({ relatedTarget }) => { if (isOpen() && relatedTarget && !place.contains(relatedTarget)) turn(false, false); });
  // On a phone the button leaves when the tour begins, and the list with it.
  addEventListener('scroll', () => { if (isOpen() && !button.offsetWidth) turn(false, false); }, { passive: true });
  place.hidden = false;
  if (chosen && document.activeElement === document.body) button.focus({ preventScroll: true });
})();
