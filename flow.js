// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
'use strict';
window.CFFlow = ({ last, place, enter, touched }) => {
  const AFTER = last + 1, LITTLE = 24, QUIET = 160, RUSH = 260, TAIL = 600;
  let goal = 0, way = null, quiet = 0, gliding = false, limit = 0, finger = false, notch = -1e4, opened = -1e4;

  const set = (i, slowly) => scrollTo({ top: place(i), behavior: slowly ? 'smooth' : 'instant' });
  const nearest = y => y > place(AFTER) - innerHeight / 2 ? AFTER : Math.max(0, Math.min(last, Math.round(y / place(1))));
  function choose(i, own) { if (i === goal) return; const was = goal; goal = i; enter(i, was, own); }

  const arrive = (i, opens) => choose(i, opens && i > 0 && i <= last);

  let two = false, near = false;
  const large = () => two || window.visualViewport?.scale > 1.02, zoomed = () => large() && goal <= last && scrollY <= place(last) + 2 && (near = true);
  const whole = () => { if (!near || large()) return; near = false; if (goal <= last && !gliding) { way = null; set(goal); } };
  window.visualViewport?.addEventListener('resize', whole);

  addEventListener('scroll', () => {
    if (gliding || zoomed()) return;
    const y = scrollY, time = performance.now();
    if (!way) {
      if (goal === AFTER ? y >= place(AFTER) : Math.abs(y - place(goal)) <= 2) return;
      way = { from: goal, y: goal === AFTER ? y : place(goal), time: time - 16, sign: 1, opens: !goal || time - opened < TAIL };
    }
    const far = y - way.y, pace = Math.abs(far) / Math.max(1, time - way.time);
    if (far) way.sign = Math.sign(far);
    Object.assign(way, { y, time });
    if (!way.opens && Math.abs(y - place(goal)) > LITTLE) touched();
    if (goal === AFTER || y > place(last) + 2 || pace * RUSH < place(1)) arrive(nearest(y), way.opens);
    wait();
  }, { passive: true });

  function wait() { clearTimeout(quiet); quiet = setTimeout(rest, QUIET); }
  function rest() {
    if (finger || !way) return;
    const { from, sign, time, opens } = way, y = scrollY;
    way = null; if (!from) opened = performance.now();
    let to = nearest(y);
    if (to === from && from <= last && (y - place(from)) * sign > (time - notch < 500 ? 2 : LITTLE)) to = Math.max(0, Math.min(last, from + sign));
    arrive(to, opens);
    if (y <= place(last) && to <= last) set(to);
  }
  addEventListener('touchstart', event => { finger = true; gliding = false; two = event.touches.length > 1; }, { passive: true });
  for (const end of ['touchend', 'touchcancel']) addEventListener(end, event => { two = event.touches.length > 1; if (!event.touches.length) { finger = false; whole(); wait(); } }, { passive: true });
  addEventListener('wheel', event => { if (event.ctrlKey) return; gliding = false; if (event.deltaMode || !Number.isInteger(event.deltaY)) notch = performance.now(); }, { passive: true });
  addEventListener('scrollend', () => { if (goal !== AFTER || scrollY > place(last) + 2) gliding = false; });

  return {
    go(i, own) { way = null; gliding = false; choose(i, own); set(i); },
    free() { way = null; gliding = false; choose(nearest(scrollY)); },
    home() {
      const seen = scrollY > place(last) + 2;
      way = null; gliding = seen;
      clearTimeout(limit);
      limit = setTimeout(() => { gliding = false; }, 2500);
      choose(0); set(0, seen);
    },
    skip(next) {
      way = null; gliding = true;
      clearTimeout(limit);
      limit = setTimeout(() => { gliding = false; }, 2500);
      choose(AFTER); if (scrollY < place(last)) set(last); next.scrollIntoView({ block: 'start', behavior: 'smooth' });
    },
    begin(on) {
      const i = nearest(scrollY);
      if (i > last) { choose(i); return false; }
      if (i && on) opened = performance.now();
      choose(i, i > 0 && on); set(i);
      return i > 0;
    },
    stay() { if (goal > last || way) return; if (goal || scrollY < 2) set(goal); else choose(nearest(scrollY)); },
    get busy() { return !!way; }, get goal() { return goal; },
  };
};
