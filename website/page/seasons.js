// Copyright (C) 2027 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The button at the top right: it shows what the page wears, and lets the visitor take another style (events.js). The choice stands in
// the address and nowhere else. So it holds for a reload and for a link, and the next visit wears one by chance again.
(() => {
  'use strict';
  const place = document.querySelector('.season'), styles = window.CFEvents?.STYLES, { style: now } = document.documentElement.dataset;
  if (!place || !styles?.[now]) return;
  // Icicles, a cloud with some flakes, a drop and a flake, on 24 x 24.
  const SIGNS = {
    ice: '<path d="M2.800 6.800V5.200c0-1 .7-1.700 1.700-1.700h15c1 0 1.700.7 1.700 1.700v1.600c0 1-.5 1.600-1.200 1.600-.9 0-1 1-1.300 4.600-.3-3.600-.5-4.600-1.600-4.600-1.500 0-1.700 2-2.100 9-.3-5.500-.5-7-1.700-7-1.300 0-1.500 2.500-2 11.300-.6-9-.9-13.300-2.500-13.300-1.300 0-1.500 1.300-1.900 6-.4-4.700-.7-6-2-6-1.100 0-2.100-.5-2.100-1.600z"/>',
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
  menu.addEventListener('click', ({ target }) => {
    const wish = target.closest('button')?.dataset.style;
    if (!wish) return;
    turn(false);
    if (wish === now) return;
    // A line of its own belongs to the style that was asked for with it. At the top the page stays there, so the address names no part of it then.
    const to = new URL(location); to.searchParams.set('style', wish); to.searchParams.delete('line');
    if (scrollY < 3) to.hash = '';
    try { history.replaceState(history.state, '', to); location.reload(); } catch { location.replace(to); }
  });
  // In an open list the keys move in the list, and not through the tour.
  place.addEventListener('keydown', event => {
    const { key } = event, at = items.indexOf(document.activeElement), to = { ArrowDown: at + 1, ArrowUp: at < 0 ? -1 : at - 1, Home: 0, End: -1 }[key];
    if (event.altKey || event.ctrlKey || event.metaKey) return;
    if (isOpen() && key === 'Escape') turn(false);
    else if (to !== undefined && (isOpen() || key.startsWith('Arrow'))) { if (!isOpen()) turn(true); else items.at(to % items.length).focus({ preventScroll: true }); }
    else { if (key === 'Enter' || key === ' ' || isOpen() && key.startsWith('Arrow')) event.stopPropagation(); return; }
    event.preventDefault(); event.stopPropagation();
  });
  // Whoever goes on elsewhere doesn't get the focus back.
  addEventListener('pointerdown', ({ target }) => { if (isOpen() && !place.contains(target)) turn(false, false); });
  place.addEventListener('focusout', ({ relatedTarget }) => { if (isOpen() && relatedTarget && !place.contains(relatedTarget)) turn(false, false); });
  // On a phone the button leaves when the tour begins, and the list with it.
  addEventListener('scroll', () => { if (isOpen() && !button.offsetWidth) turn(false, false); }, { passive: true });
  place.hidden = false;
})();
