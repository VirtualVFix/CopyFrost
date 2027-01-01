// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Water on the buttons, for the style wet (events.js), as on a cold glass in a warm room. It mists over, and beads sit in the mist. One of
// them gets too heavy, runs down, takes the others on its way along and leaves a clear path, hangs at the lower edge and falls. On the upper
// edge stands a thin puddle. The pointer, a finger or the focus warms the button: the mist goes from there, the water runs off, and some
// time after it's wet again. The chosen tab stays dry. When another season comes, all of it freezes as it is, and fades under the frost.
// On Top and on the first button of the page the small fox walks through the puddle (perch.js): CFCaps has their water, as it has the snow (snow-caps.js).
window.CFCaps ||= new Map();
// Without the water this is lost as well, and comes again with it (later.js).
if (typeof CFWater === 'undefined') document.currentScript.onerror?.(); else {
  const { clamp, ease, rnd, sheet } = CFSnow, { pool, spray, coat, force, FALL } = CFWater, calm = matchMedia('(prefers-reduced-motion: reduce)'), root = document.documentElement, mild = () => root.dataset.style === 'wet';
  // the canvas reaches so far beside a button. A bead of this size runs.
  const SIDE = 16, AGAIN = 2000, HEAVY = 2.5;
  // seconds until a button is misted, until it's clear, and until a path in the mist has closed. ms until the snow has melted (snow-caps.js), and until the frozen water has faded
  const COMES = 3.4, GOES = .8, CLOSES = 7, MELTS = 1900, FADES = 1500;
  // When the snow has melted. On the first thaw of a visit this file comes just before the change, and the buttons are seen just after it.
  let melted = 0;
  // The mist: a pale breath in soft clouds, and in it more fine drops than can be counted. Behind the words it's thinner.
  const breath = (c, w, h, r, n, words) => {
    c.beginPath(); c.roundRect(0, 0, w, h, r); c.clip();
    const g = c.createLinearGradient(0, 0, 0, h); g.addColorStop(0, 'rgb(196 220 248/.2)'); g.addColorStop(.5, 'rgb(196 220 248/.26)'); g.addColorStop(1, 'rgb(210 230 252/.36)'); c.fillStyle = g; c.fillRect(0, 0, w, h);
    for (let i = 0; i < w / 9; i++) { const x = rnd(i + n) * w, y = rnd(i + n + .4) * h, far = 9 + rnd(i + n + .7) * 16, cloud = c.createRadialGradient(x, y, 0, x, y, far); cloud.addColorStop(0, 'rgb(222 238 255/.13)'); cloud.addColorStop(1, 'rgb(222 238 255/0)'); c.fillStyle = cloud; c.fillRect(x - far, y - far, 2 * far, 2 * far); }
    const dark = new Path2D(), light = new Path2D(), dot = (to, x, y, r) => { to.moveTo(x + r, y); to.arc(x, y, r, 0, 7); };
    for (let i = 0; i < w * h / 7; i++) { const x = rnd(i * 1.7 + n) * w, y = rnd(i * 2.3 + n + .3) * h, r = .28 + rnd(i + .6) ** 3 * .6; dot(dark, x + .15, y + r * .5, r); dot(light, x, y, r * .8); }
    c.fillStyle = 'rgb(10 32 78/.34)'; c.fill(dark); c.fillStyle = 'rgb(226 240 255/.42)'; c.fill(light);
    c.globalCompositeOperation = 'destination-out'; c.fillStyle = 'rgb(0 0 0/.1)'; for (const [x0, x1, y0, y1] of words) for (let out = 6; out >= 0; out -= 1.5) { c.beginPath(); c.roundRect(x0 - out, y0 - out, x1 - x0 + 2 * out, y1 - y0 + 2 * out, 6); c.fill(); }
  };
  function dew(button, n) {
    const canvas = Object.assign(document.createElement('canvas'), { className: 'cap dew' }), c = canvas.getContext('2d'), top = button.matches('.to-top,.hero .store'), OVER = top ? 34 : 8, drops = spray(), fur = coat(drops);
    // full: how much of the puddle is there. words: where they stand. iced: it's frozen, and nothing moves
    let w = 0, h = 0, sharp = 1, beads = [], pools = [], hang = [], last = 0, frame = 0, wait = 0, over = false, warm = false, near = false, seen = false, wet = false, her = 0, dry = false, full = 0, iced = false, words = [];
    // fog: how much of the mist has come, gone: how much of it warmth has taken. paths: where it's clear. warmth: where the button was touched
    let mist = null, fog = 0, gone = 0, paths = [], warmth = 0;
    canvas.setAttribute('aria-hidden', 'true'); button.append(canvas);
    // The words stay easy to read: behind them there are only fine beads, and what runs through is pale.
    const behind = (x, y) => words.some(box => x > box[0] - 1 && x < box[1] + 1 && y > box[2] && y < box[3]);
    const bead = (x = 5 + Math.random() * (w - 10), y = 4 + Math.random() * (h - 9)) => ({ x, y, r: .2, full: .55 + Math.random() ** 2.6 * (behind(x, y) ? .3 : 1.7), v: 0 });
    function measure() {
      if (!button.offsetWidth) return; const real = getComputedStyle(button), wide = parseFloat(real.width), tall = parseFloat(real.height), fine = Math.min(3, devicePixelRatio || 1); if (wide === w && tall === h && fine === sharp) return;
      w = wide; h = tall; sharp = fine; Object.assign(canvas.style, { left: -SIDE - button.clientLeft + 'px', top: -OVER - button.clientTop + 'px', width: w + 2 * SIDE + 'px', height: h + OVER + FALL + 'px' }); canvas.width = (w + 2 * SIDE) * sharp; canvas.height = (h + OVER + FALL) * sharp;
      const texts = document.createTreeWalker(button, NodeFilter.SHOW_TEXT), range = document.createRange(), at = button.getBoundingClientRect(); words = [];
      while (texts.nextNode()) { range.selectNodeContents(texts.currentNode); for (const box of range.getClientRects()) words.push([box.left - at.left, box.right - at.left, box.top - at.top + box.height * .16, box.bottom - at.top - box.height * .16]); }
      mist = sheet(w, h, sharp, c => breath(c, w, h, parseFloat(real.borderTopLeftRadius), n * 91, words)); paths = [];
      beads = []; hang = []; pools = top ? [pool(w / 2, 0, w / 2 - 7, 3, true)] : w < 90 ? [pool(w * (.3 + n * .37 % .4), 0, w * .2, 1.7, true)] : [pool(w * .24, 0, w * .15, 2, true), pool(w * .7, 0, w * .2, 2.2, true)]; draw();
    }
    function draw() {
      c.setTransform(sharp, 0, 0, sharp, 0, 0); c.clearRect(0, 0, w + 2 * SIDE, h + OVER + FALL); c.translate(SIDE, OVER); if (!wet) return drops.draw(c);
      if (fog && gone < 1) {
        c.globalAlpha = ease(fog); c.drawImage(mist, 0, 0, w, h); c.globalCompositeOperation = 'destination-out'; c.fillStyle = '#000';
        // Around a bead the glass is clear, because it has drunk the mist there.
        for (const { x, y, r } of beads) if (r > .9) { c.globalAlpha = .7; c.beginPath(); c.arc(x, y, r + .7, 0, 7); c.fill(); }
        for (const { x, y, r, t } of paths) { c.globalAlpha = clamp(t * 1.5); c.beginPath(); c.arc(x, y, r, 0, 7); c.fill(); }
        c.globalAlpha = 1; if (gone) { const far = gone * (w + 40), g = c.createRadialGradient(warmth, h / 2, 0, warmth, h / 2, far + 24); g.addColorStop(0, '#000'); g.addColorStop(far / (far + 24), '#000'); g.addColorStop(1, 'rgb(0 0 0/0)'); c.fillStyle = g; c.fillRect(0, 0, w, h); }
        c.globalCompositeOperation = 'source-over';
      }
      for (const { x, y, r, v } of [...beads, ...hang]) {
        const long = 1 + clamp(v / 90) * .7; c.globalAlpha = behind(x, y) ? .5 : 1; c.fillStyle = 'rgb(2 12 40/.42)'; c.beginPath(); c.ellipse(x + .2, y + r * .34, r, r * long, 0, 0, 7); c.fill();
        const g = c.createLinearGradient(0, y - r * long, 0, y + r * long); g.addColorStop(0, 'rgb(34 66 118/.9)'); g.addColorStop(.55, 'rgb(92 142 206/.8)'); g.addColorStop(1, 'rgb(206 228 252/.95)'); c.fillStyle = g; c.beginPath(); c.ellipse(x, y, r * .94, r * long, 0, 0, 7); c.fill();
        c.fillStyle = '#fff'; c.beginPath(); c.arc(x - r * .32, y - r * long * .45, Math.max(.3, r * .24), 0, 7); c.fill();
      }
      c.globalAlpha = full; for (const one of pools) { one.draw(c); one.shine(c); } drops.draw(c);
    }
    function tick(time) {
      const dt = Math.min(.04, (time - last) / 1000 || .016); last = time; frame = 0; let busy = drops.any;
      if (dry ? gone < 1 : fog < 1) { if (dry) gone = clamp(gone + dt / GOES); else fog = clamp(fog + dt / COMES); busy = true; }
      // without the mist nobody sees them
      if (gone === 1) paths = [];
      if (paths.length) { paths = paths.filter(one => (one.t -= dt / CLOSES) > 0); busy = true; }
      for (const one of beads) {
        if (one.v) {
          one.v = Math.min(120, one.v + (30 + one.r * 34) * dt); one.y += one.v * dt; one.x = clamp(one.x + Math.sin(one.y / 3.1 + one.full * 40) * dt * 5, 3, w - 3); if (!dry && !(one.y - one.left < 1)) { one.left = one.y; paths.push({ x: one.x, y: one.y - 1, r: one.r * .85 + .5, t: 1 }); }
          // What it meets it takes along, and it leaves a few small ones behind.
          for (const other of beads) if (other !== one && other.r && Math.hypot(other.x - one.x, other.y - one.y) < other.r + one.r) { one.r = Math.min(3.3, Math.cbrt(one.r ** 3 + other.r ** 3)); other.r = 0; }
          if (!dry && one.r > 1.3 && Math.random() < dt * 5) { beads.push({ ...bead(one.x, one.y - one.r * 2), r: .5, full: .6 }); one.r *= .97; }
          if (one.y > h - one.r * .4) { hang.push({ x: one.x, y: h, r: one.r, v: 0, t: .5 + Math.random() * .7 }); one.r = 0; } busy = true;
        } else if (dry) { if ((one.wait = (one.wait ?? Math.random() * .5) - dt) < 0) one.v = 12; busy = true; } else if (one.r < one.full) { one.r = Math.min(one.full, one.r + dt * (.2 + fog)); busy = true; } else if (one.r > one.full) { one.r -= dt * .6; busy = true; }
      }
      beads = beads.filter(one => one.r > 0);
      for (const one of hang) { one.y = Math.min(h + one.r * .8, one.y + dt * 5); if ((one.t -= dt) < 0) { drops.add({ x: one.x, y: one.y, r: one.r * .6, floor: h + FALL - 4, t: .8 }); one.r = 0; } busy = true; } hang = hang.filter(one => one.r > 0);
      if (full !== +!dry) { full = clamp(full + (dry ? -1.4 : 1) * dt); busy = true; }
      for (const one of pools) if (one.tick(dt) && full) busy = true; drops.tick(dt, d => { const it = !d.out && d.y < 8 && pools.find(one => one.holds(d.x)); if (it) it.hit(d.x, .1); return it || d.y > h; });
      if (top && fur.wet > .03 && busy && full) fur.tick(dt, her, 0, { shake: 0 });
      draw(); if (busy) go(); else if (dry) { wet = false; draw(); settle(AGAIN); }
    }
    const go = () => { if (!frame && near && !iced) { last = performance.now(); frame = requestAnimationFrame(tick); } };
    const fill = () => { while (beads.length < w * h / 170) beads.push(bead()); };
    // One bead gets too heavy, and then it takes a while until the next one does. Some of the fine ones dry away, so there's room for new ones that grow.
    function rain() {
      clearTimeout(wait); if (!wet || warm || !seen || calm.matches) return; wait = setTimeout(() => {
        if (!button.offsetWidth) return; if (button.checkVisibility?.({ opacityProperty: true, visibilityProperty: true }) === false) return rain(); measure(); const big = beads.filter(one => !one.v && one.r > .9), one = big[Math.floor(Math.random() * big.length)]; if (one) { one.r = Math.max(one.r, HEAVY * .8); one.v = 6; }
        for (const one of beads) if (!one.v && one.full < .9 && Math.random() < .25) one.full = 0; fill(); if (Math.random() < .4) pools[0].hit(pools[0].x + (Math.random() - .5) * pools[0].wide, .16); go(); rain();
      }, 1500 + Math.random() * 4200);
    }
    function settle(after) {
      clearTimeout(wait); if (!mild() || warm || !seen || button.getAttribute('aria-selected') === 'true') return;
      wait = setTimeout(() => { if (!button.offsetWidth) return; measure(); if (gone) fog = gone = 0; wet = true; dry = false; own(); fill(); if (calm.matches) { fog = full = 1; for (const one of beads) one.r = one.full; return draw(); } go(); rain(); }, Math.max(0, melted - performance.now()) + after);
    }
    // She stands at touches (pup.js) and moves with speed. She stands in the water, not on it, so she's never lifted.
    function press(touches, dt, speed, hangs, how) {
      if (!wet || dry || iced || !pools[0] || !dt || !how) return 0; const [water] = pools, fast = Math.abs(speed); let moves = false;
      for (const [at] of how.fresh) if (at > 1 && at < w - 1) {
        const hard = force(how); water.hit(at, hard, false); drops.burst(at, -1, -speed * .25, hard * 4, 32 + fast * .22 + how.lands * 80, 0); fur.soak(hard * .05); moves = true;
        // Some of it spills over the edge and runs down the glass, but never in many places at once.
        if (paths.length < 40 && Math.random() < hard * .5) beads.push({ ...bead(at, 3), r: 1.6, full: 1.6, v: 14 });
      }
      for (const [at] of how.slides) { water.hit(at, .06, false); moves = true; }
      if (touches[0]) her = touches.reduce((sum, [at]) => sum + at, 0) / touches.length; if (touches[0]?.[2] === 'all') fur.soak(dt * .2); if (how.tongue && Math.random() < dt * 4) { water.hit(her + how.dir * 20, .2, false); moves = true; }
      if (fur.wet > .03 && how.shake > .5) { fur.tick(dt, her, 0, how); moves = true; }
      if (moves) go(); return 0;
    }
    press.wants = () => fur.wet > .42 ? 'dry' : '';
    // Until it's wet, the last of the snow may be there.
    const own = () => { if (!top) return; if (mild()) CFCaps.set(button, press); else if (CFCaps.get(button) === press) CFCaps.delete(button); };
    const heat = on => event => { if (event.type.startsWith('pointer')) over = on; warm = over || button.matches(':focus-visible'); if (calm.matches) { if (!warm) return settle(0); clearTimeout(wait); wet = false; draw(); } else if (warm) { if (!dry) warmth = event.offsetX ?? w / 2; dry = true; clearTimeout(wait); if (wet) go(); } else if (!wet) settle(AGAIN); };
    for (const name of ['pointerenter', 'pointerdown', 'focus']) button.addEventListener(name, heat(true));
    for (const name of ['pointerleave', 'pointercancel', 'blur']) button.addEventListener(name, heat(false));
    new MutationObserver(() => { if (button.getAttribute('aria-selected') === 'true') { clearTimeout(wait); if (calm.matches) { wet = false; draw(); } else { if (!dry) warmth = w / 2; dry = true; if (wet) go(); } } else settle(AGAIN); }).observe(button, { attributeFilter: ['aria-selected'] });
    const again = () => { if (!w || !mild()) return; const is = w + h; measure(); if (w + h !== is && wet && !dry) settle(200); }; new ResizeObserver(again).observe(button); addEventListener('resize', again);
    // Out of view it stands still. In view it goes on, and mist comes when most of it is there.
    new IntersectionObserver(news => { const { isIntersecting, intersectionRatio } = news.at(-1); near = isIntersecting; seen = intersectionRatio > .69; if (!near) { cancelAnimationFrame(frame); frame = 0; } else if (wet) go(); if (!seen) clearTimeout(wait); else if (wet) { if (!dry) rain(); } else settle(300 + 70 * (n % 8)); }, { threshold: [0, .7] }).observe(button);
    // Another season
    return after => {
      clearTimeout(wait); if (mild()) return settle(after); own(); if (iced || !wet && !drops.any) return;
      const clear = () => { iced = wet = dry = false; fog = gone = full = 0; beads = []; hang = []; paths = []; drops.clear(); draw(); };
      if (!near || calm.matches) return clear(); cancelAnimationFrame(frame); frame = 0; iced = true; canvas.animate([{}, { opacity: 0 }], FADES).finished.then(clear, clear);
    };
  }
  root.classList.add('snowed', 'damp');
  const dews = [...document.querySelectorAll('.store,.go,.to-top,.onward,.pause,.show [role=tab]')].map(dew);
  document.addEventListener('season', () => { melted = mild() && !calm.matches ? performance.now() + MELTS : 0; dews.forEach((turn, n) => turn(60 * (n % 8))); });
}
