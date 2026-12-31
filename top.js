// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
(() => {
  'use strict';
  const head = document.querySelector('h1'), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const button = Object.assign(document.createElement('button'), { type: 'button', className: 'to-top', textContent: 'Top' });
  const look = () => button.classList.toggle('on', scrollY > innerHeight / 2);
  button.addEventListener('click', () => {
    head.tabIndex = -1;
    head.focus({ preventScroll: true });
    if (dispatchEvent(new CustomEvent('gotop', { cancelable: true }))) scrollTo({ top: 0, behavior: calm.matches ? 'instant' : 'smooth' });
  });
  function aside({ target }) {
    if (button === target || button === document.activeElement) return;
    const other = target.closest?.('a,button,label,summary,input'), a = other?.getBoundingClientRect(), b = button.getBoundingClientRect();
    button.classList.toggle('away', !!a && a.right > b.left && a.left < b.right && a.bottom > b.top && a.top < b.bottom);
  }
  document.body.append(button);
  for (const kind of ['pointerover', 'focusin']) addEventListener(kind, aside);
  addEventListener('focusout', () => button.classList.remove('away'));
  addEventListener('scroll', look, { passive: true });
  addEventListener('resize', look);
  look();
})();
