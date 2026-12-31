// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
'use strict';
window.CFSwipe = (box, { go, pull = () => {}, not = '' }) => {
  const FAR = 56, FLICK = 22, QUICK = 300, FAST = .35, EDGE = 22, SLOW = 450, calm = matchMedia('(prefers-reduced-motion: reduce)');
  let id = null, x = 0, y = 0, at = 0, sideways = false, last = [];
  const recent = now => last.filter(([time]) => now - time < 90);

  const near = () => (window.visualViewport?.scale || 1) > 1.02, allow = () => { box.style.touchAction = near() ? '' : 'pan-y pinch-zoom'; };
  allow(); window.visualViewport?.addEventListener('resize', allow);

  const end = way => {
    if (sideways) pull(0, false);
    id = null; sideways = false;
    if (way) go(way);
  };
  box.addEventListener('pointerdown', event => {
    if (id !== null) return end();
    if (event.pointerType === 'mouse' || !event.isPrimary || near() || not && event.target.closest(not)) return;
    if (event.clientX < EDGE || event.clientX > document.documentElement.clientWidth - EDGE) return;
    [id, x, y, at, last] = [event.pointerId, event.clientX, event.clientY, event.timeStamp, [[event.timeStamp, event.clientX]]];
  }, { passive: true });
  addEventListener('pointermove', event => {
    if (event.pointerId !== id) return;
    const dx = event.clientX - x, dy = event.clientY - y;
    if (!sideways) {
      if (Math.hypot(dx, dy) < 9) return;
      if (Math.abs(dx) < Math.abs(dy) * 1.2 || event.timeStamp - at > SLOW || !getSelection().isCollapsed) return end();
      sideways = true;
    }
    last = [...recent(event.timeStamp), [event.timeStamp, event.clientX]];
    if (!calm.matches) pull(dx, true);
  }, { passive: true });
  addEventListener('pointerup', event => {
    if (event.pointerId !== id) return;
    const dx = event.clientX - x, [time, from] = recent(event.timeStamp)[0] || [event.timeStamp, event.clientX], pace = (event.clientX - from) / Math.max(8, event.timeStamp - time);
    const done = sideways && pace * dx >= -.05 * Math.abs(dx) && (Math.abs(dx) > FAR || Math.abs(dx) > FLICK && (event.timeStamp - at < QUICK || Math.abs(pace) > FAST));
    end(done ? -Math.sign(dx) : 0);
  }, { passive: true });
  addEventListener('pointercancel', event => { if (event.pointerId === id) end(); }, { passive: true });
};
