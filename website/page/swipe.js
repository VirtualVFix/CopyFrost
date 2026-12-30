// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// A swipe to the side, for the tour and for "What else it does". What the finger moves follows it a little, so it's felt before it
// is done. Up and down stays with the page: once the browser scrolls, it takes the finger away (pointercancel).
//   pull(px, held): how far it is drawn now. held is false when the finger is gone.
//   go(way): 1 for the next one (the finger goes to the left), -1 for the one before. Without a next one nothing happens.
//   not: a selector for parts that need the finger themselves.
'use strict';
window.CFSwipe = (box, { go, pull = () => {}, not = '' }) => {
  // FAR: px that are a swipe. FLICK: px that are enough if all of it took less than QUICK ms, or if the finger was FAST at the end
  // (px per ms). EDGE: the edge belongs to the browser, which goes back a page from there. SLOW: ms without a movement, then it's a
  // long press.
  const FAR = 56, FLICK = 22, QUICK = 300, FAST = .35, EDGE = 22, SLOW = 450, calm = matchMedia('(prefers-reduced-motion: reduce)');
  // last: where the finger was in the last 90 ms, for its speed at the end
  let id = null, x = 0, y = 0, at = 0, sideways = false, last = [];
  const recent = now => last.filter(([time]) => now - time < 90);

  // Whoever has zoomed in needs the finger to look around.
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
    // A finger that has turned back at the end doesn't want to go.
    const done = sideways && pace * dx >= -.05 * Math.abs(dx) && (Math.abs(dx) > FAR || Math.abs(dx) > FLICK && (event.timeStamp - at < QUICK || Math.abs(pace) > FAST));
    end(done ? -Math.sign(dx) : 0);
  }, { passive: true });
  addEventListener('pointercancel', event => { if (event.pointerId === id) end(); }, { passive: true });
};
