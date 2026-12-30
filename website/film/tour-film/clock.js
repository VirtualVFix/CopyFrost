// SPDX-License-Identifier: GPL-3.0-or-later
// One clock for the page, and capture.mjs moves it. It runs before any script of the page and takes the place of
// performance.now, Date, requestAnimationFrame, setTimeout and setInterval. CSS transitions, keyframes and
// element.animate() are paused when they begin and moved by the same step, so nothing in the picture follows the
// real time. A step is 50 ms or less, because take.js takes no more than that for one frame.
(() => {
  'use strict';
  const real = { raf: requestAnimationFrame.bind(window), timeout: setTimeout.bind(window), now: performance.now.bind(performance), Date };
  let now = 0, last = 0;
  const frames = new Map(), timers = new Map(), moving = new Set(), seen = new WeakSet();
  // The evening of the tour, so nothing depends on the day the film is rendered
  const BASE = real.Date.UTC(2026, 11, 27, 20, 8, 0);

  performance.now = () => now;
  class Clock extends real.Date {
    constructor(...parts) { if (parts.length) super(...parts); else super(BASE + now); }
    static now() { return BASE + now; }
  }
  window.Date = Clock;
  window.requestAnimationFrame = run => { frames.set(++last, run); return last; };
  window.cancelAnimationFrame = id => { frames.delete(id); };
  const later = every => (run, wait = 0, ...parts) => {
    if (typeof run !== 'function') return 0;
    timers.set(++last, { at: now + Math.max(0, +wait || 0), every: every ? Math.max(1, +wait || 0) : 0, run, parts });
    return last;
  };
  window.setTimeout = later(false); window.setInterval = later(true);
  window.clearTimeout = window.clearInterval = id => { timers.delete(id); };

  const careful = (run, ...parts) => { try { run(...parts); } catch (error) { console.error('[clock]', error && error.stack || error); } };
  // New animations stand at their first moment until the next step.
  function hold() {
    for (const one of document.getAnimations()) {
      if (seen.has(one)) continue;
      seen.add(one); moving.add(one);
      careful(() => { one.pause(); one.currentTime = 0; });
    }
  }
  function move(ms) {
    for (const one of moving) {
      if (one.playState === 'idle') { moving.delete(one); continue; }
      const end = one.effect ? one.effect.getComputedTiming().endTime : Infinity, at = (Number(one.currentTime) || 0) + ms;
      if (at >= Number(end)) { moving.delete(one); careful(() => one.finish()); } else careful(() => { one.currentTime = at; });
    }
  }
  function step(ms) {
    hold();
    now += ms;
    move(ms);
    for (;;) {
      let next = null, id = 0;
      for (const [key, timer] of timers) if (timer.at <= now && (!next || timer.at < next.at)) { next = timer; id = key; }
      if (!next) break;
      if (next.every) next.at += next.every; else timers.delete(id);
      careful(next.run, ...next.parts);
    }
    const due = [...frames.values()]; frames.clear();
    for (const run of due) careful(run, now);
    hold();
  }
  // seconds: how far the page goes on. It's cut into steps of 40 ms or less.
  function advance(seconds) {
    const ms = seconds * 1000;
    if (ms <= 0) { hold(); return; }
    const count = Math.ceil(ms / 40 - 1e-9);
    for (let i = 0; i < count; i++) step(ms / count);
  }
  // The browser itself draws when it likes. Two of its own frames, and what was changed is on the screen.
  const drawn = () => new Promise(done => real.raf(() => real.raf(done)));
  const wait = ms => new Promise(done => real.timeout(done, ms));
  window.tourClock = { advance, drawn, wait, get now() { return now / 1000; }, get waiting() { return frames.size; } };
})();
