// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Snow on the buttons, for the style snow (events.js). It settles when a button comes into view. The pointer, a finger or the focus shakes it off,
// and some time after it has snowed again. The chosen tab stays clear, as with the frost (rime.js).
{
  const { clamp, ease, wave, sheet, cover } = CFSnow, calm = matchMedia('(prefers-reduced-motion: reduce)');
  const SIDE = 7, OVER = 13, FALL = 30; // the canvas reaches so far past the ends of a button, over it and below it
  const SETTLE = 1.5, AGAIN = 2400, SLICE = 2;
  function cap(button, n) {
    const canvas = Object.assign(document.createElement('canvas'), { className: 'cap' }), c = canvas.getContext('2d');
    let w = 0, h = 0, sharp = 1, snow = null, lies = 0, comes = false, slices = [], flakes = [], last = 0, frame = 0, wait = 0, over = false, warm = false, seen = false;
    canvas.setAttribute('aria-hidden', 'true'); button.append(canvas);
    function measure() {
      const wide = button.offsetWidth, high = button.offsetHeight, fine = Math.min(3, devicePixelRatio || 1); if (!wide || wide === w && high === h && fine === sharp) return;
      w = wide; h = high; sharp = fine;
      Object.assign(canvas.style, { left: -SIDE + 'px', top: -OVER + 'px', width: w + 2 * SIDE + 'px', height: h + OVER + FALL + 'px' }); canvas.width = (w + 2 * SIDE) * sharp; canvas.height = (h + OVER + FALL) * sharp;
      // A small button carries less.
      const size = clamp(h / 50, .6, 1); snow = sheet(w + 2 * SIDE, OVER + 14, sharp, s => cover(s, { x0: SIDE, x1: SIDE + w, y: OVER, high: size, hang: size * .8, over: 1.5, turn: 10, at: n * 37 }, sharp));
      draw();
    }
    function draw() {
      c.setTransform(sharp, 0, 0, sharp, 0, 0); c.clearRect(0, 0, w + 2 * SIDE, h + OVER + FALL); const W = w + 2 * SIDE, H = OVER + 14, deep = ease(lies);
      if (lies) { c.globalAlpha = clamp(lies * 4); c.drawImage(snow, 0, OVER * (1 - deep), W, H * deep); }
      // It slides off in thin slices. Those beside each other go nearly together, so they look like one piece.
      for (const l of slices) { c.globalAlpha = clamp((h + 16 - l.y) / 18); c.drawImage(snow, l.x * sharp, 0, SLICE * sharp, H * sharp, l.x, l.y, SLICE, H); }
      c.fillStyle = '#fff'; for (const f of flakes) { c.globalAlpha = clamp(f.t * 3) * .95; c.beginPath(); c.arc(f.x, f.y, f.r, 0, 7); c.fill(); } c.globalAlpha = 1;
    }
    function tick(time) {
      const dt = Math.min(.04, (time - last) / 1000 || .016); last = time; frame = 0;
      if (comes) { lies = Math.min(1, lies + dt / SETTLE); if (lies === 1) comes = false; else if (Math.random() < dt * w / 9) flakes.push({ x: SIDE + Math.random() * w, y: 0, vx: 0, vy: 26, g: 0, end: OVER - 2, r: .6 + Math.random() * .7, t: 1 }); }
      for (const l of slices) if ((l.wait -= dt) < 0) { l.v += 420 * dt; l.y += l.v * dt; if (Math.random() < dt * 1.7) flakes.push({ x: l.x, y: l.y + OVER, vx: (Math.random() - .5) * 40, vy: l.v * .5, g: 260, end: 999, r: .5 + Math.random() * .9, t: .5 }); }
      slices = slices.filter(l => l.y < h + 16);
      for (const f of flakes) { f.vy += f.g * dt; f.x += f.vx * dt; f.y += f.vy * dt; if (f.g) f.t -= dt; } flakes = flakes.filter(f => f.t > 0 && f.y < f.end);
      draw(); if (comes || slices.length || flakes.length) go();
    }
    const go = () => { frame ||= requestAnimationFrame(tick); };
    // x: where it was touched. The snow there goes first.
    function shake(x = w / 2) {
      clearTimeout(wait); comes = false; if (!lies) return;
      if (calm.matches) { lies = 0; return draw(); }
      if (lies > .3) for (let at = 0; at < w + 2 * SIDE; at += SLICE) slices.push({ x: at, y: 0, v: 0, wait: Math.abs(at - SIDE - x) / 620 + wave(at / 13 + n * 3) * .13 });
      lies = 0; last = performance.now(); go();
    }
    function settle(after) {
      clearTimeout(wait); if (warm || !seen || lies || button.getAttribute('aria-selected') === 'true') return;
      wait = setTimeout(() => { /* Its group may be closed by now. */ if (!button.offsetWidth) return; measure(); if (calm.matches) { lies = 1; return draw(); } comes = true; last = performance.now(); go(); }, after);
    }
    // The pointer may go while the button still has the focus of the keyboard, and the other way round. A tap leaves no such focus.
    const heat = on => event => { if (calm.matches) return; if (event.type.startsWith('pointer')) over = on; warm = over || button.matches(':focus-visible'); if (warm) shake(event.offsetX); else settle(AGAIN); };
    for (const name of ['pointerenter', 'pointerdown', 'focus']) button.addEventListener(name, heat(true));
    for (const name of ['pointerleave', 'pointercancel', 'blur']) button.addEventListener(name, heat(false));
    new MutationObserver(() => { if (button.getAttribute('aria-selected') === 'true') shake(); else settle(AGAIN); }).observe(button, { attributeFilter: ['aria-selected'] });
    const again = () => { if (w) measure(); }; new ResizeObserver(again).observe(button); addEventListener('resize', again); // a zoom may keep the size
    new IntersectionObserver(news => { seen = news.at(-1).isIntersecting; if (seen) settle(300 + 70 * (n % 8)); }, { threshold: .7 }).observe(button);
  }
  document.documentElement.classList.add('snowed');
  document.querySelectorAll('.store,.go,.to-top,.onward,.pause,.show [role=tab]').forEach(cap);
}
