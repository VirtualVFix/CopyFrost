// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The way through the take. The page scrolls as any other page does, as far and as fast as the visitor wants, and nothing
// stops it on the way. The scene is the one the page is nearest to. When the movement is over, the page rests on it: the
// stage is pinned, so nobody sees it being put there. A small push, like one notch of a wheel, is enough for the next scene.
// touched: the visitor has moved the page, and that ends the tour. Only the movement that begins at the top starts it: the tour
// goes on by itself from the scene where that movement ends.
'use strict';
window.CFFlow = ({ last, place, enter, touched }) => {
  // LITTLE: pixels that count as a push. QUIET: ms without a movement, then it's over. RUSH: a scene that would pass in
  // less than this many ms isn't shown on the way. TAIL: so many ms after the way from the top, another push still belongs to it
  // (the end of a swipe, the next notch of a wheel).
  const AFTER = last + 1, LITTLE = 24, QUIET = 160, RUSH = 260, TAIL = 600;
  // way: the movement that is going on, with the scene it began in, or null. opens: it is the one from the top. notch: when a
  // mouse wheel was turned last. opened: when the way from the top was over.
  let goal = 0, way = null, quiet = 0, gliding = false, limit = 0, finger = false, notch = -1e4, opened = -1e4;

  const set = (i, slowly) => scrollTo({ top: place(i), behavior: slowly ? 'smooth' : 'instant' });
  const nearest = y => y > place(AFTER) - innerHeight / 2 ? AFTER : Math.max(0, Math.min(last, Math.round(y / place(1))));
  // own: the tour goes on by itself. Everything else is the visitor.
  function choose(i, own) { if (i === goal) return; const was = goal; goal = i; enter(i, was, own); }

  const arrive = (i, opens) => choose(i, opens && i > 0 && i <= last);

  // Whoever has zoomed in with two fingers moves around in one scene. It changes when they leave the tour below, or with a control.
  let two = false, near = false;
  const large = () => two || window.visualViewport?.scale > 1.02, zoomed = () => large() && goal <= last && scrollY <= place(last) + 2 && (near = true);
  // Back at the usual size, the page goes back to that scene. That can be before the fingers are up, or after.
  const whole = () => { if (!near || large()) return; near = false; if (goal <= last && !gliding) { way = null; set(goal); } };
  window.visualViewport?.addEventListener('resize', whole);

  addEventListener('scroll', () => {
    if (gliding || zoomed()) return;
    const y = scrollY, time = performance.now();
    if (!way) {
      // Where a scene has put the page itself, or anywhere below the take
      if (goal === AFTER ? y >= place(AFTER) : Math.abs(y - place(goal)) <= 2) return;
      way = { from: goal, y: goal === AFTER ? y : place(goal), time: time - 16, sign: 1, opens: !goal || time - opened < TAIL };
    }
    const far = y - way.y, pace = Math.abs(far) / Math.max(1, time - way.time);
    if (far) way.sign = Math.sign(far);
    Object.assign(way, { y, time });
    // A tremble of the fingers isn't a movement yet. If it leads to another scene after all, that ends the tour, too.
    if (!way.opens && Math.abs(y - place(goal)) > LITTLE) touched();
    // Below the last scene the stage leaves the screen and is seen, so the last scene is on it however fast that goes.
    if (goal === AFTER || y > place(last) + 2 || pace * RUSH < place(1)) arrive(nearest(y), way.opens);
    wait();
  }, { passive: true });

  function wait() { clearTimeout(quiet); quiet = setTimeout(rest, QUIET); }
  function rest() {
    if (finger || !way) return;
    const { from, sign, time, opens } = way, y = scrollY;
    way = null; if (!from) opened = performance.now();
    let to = nearest(y);
    // It wasn't far enough for another scene, but it was meant. A slow notch of a mouse is only 4 px on a Mac.
    if (to === from && from <= last && (y - place(from)) * sign > (time - notch < 500 ? 2 : LITTLE)) to = Math.max(0, Math.min(last, from + sign));
    arrive(to, opens);
    // Below the last scene the page stays where the visitor leaves it.
    if (y <= place(last) && to <= last) set(to);
  }
  addEventListener('touchstart', event => { finger = true; gliding = false; two = event.touches.length > 1; }, { passive: true });
  for (const end of ['touchend', 'touchcancel']) addEventListener(end, event => { two = event.touches.length > 1; if (!event.touches.length) { finger = false; whole(); wait(); } }, { passive: true });
  // The deltas of a mouse wheel have a fraction on a Mac, those of a trackpad don't.
  addEventListener('wheel', event => { if (event.ctrlKey) return; gliding = false; if (event.deltaMode || !Number.isInteger(event.deltaY)) notch = performance.now(); }, { passive: true });
  // On the way out of the tour the jump to its last scene ends, too, and that isn't the end of the way.
  addEventListener('scrollend', () => { if (goal !== AFTER || scrollY > place(last) + 2) gliding = false; });

  return {
    go(i, own) { way = null; gliding = false; choose(i, own); set(i); },
    // A link has put the page somewhere else.
    free() { way = null; gliding = false; choose(nearest(scrollY)); },
    // Back to the start. From the part below the way is seen, so there the page moves softly. In the tour the stage stands still anyway.
    home() {
      const seen = scrollY > place(last) + 2;
      way = null; gliding = seen;
      clearTimeout(limit);
      limit = setTimeout(() => { gliding = false; }, 2500);
      choose(0); set(0, seen);
    },
    // Past the rest of the tour to what follows. The stage is pinned, so nobody sees the jump to its end, only the way out of it.
    skip(next) {
      way = null; gliding = true;
      clearTimeout(limit);
      limit = setTimeout(() => { gliding = false; }, 2500);
      choose(AFTER); if (scrollY < place(last)) set(last); next.scrollIntoView({ block: 'start', behavior: 'smooth' });
    },
    // The tour begins where the page stands. on: it goes on by itself from there, and the rest of the visitor's movement still belongs
    // to that. Is it a scene?
    begin(on) {
      const i = nearest(scrollY);
      if (i > last) { choose(i); return false; }
      if (i && on) opened = performance.now();
      choose(i, i > 0 && on); set(i);
      return i > 0;
    },
    // The window has another size, the scene is the same. While the page loads, the browser may still put it where it was.
    stay() { if (goal > last || way) return; if (goal || scrollY < 2) set(goal); else choose(nearest(scrollY)); },
    get busy() { return !!way; }, get goal() { return goal; },
  };
};
