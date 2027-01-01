// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Snow on the buttons, for the styles snow and light-snow (events.js). It settles when a button comes into view. The pointer, a finger or the focus shakes it off,
// and some time after it has snowed again. The chosen tab stays clear, as with the frost (rime.js). When another season comes, it slides off, and
// when a little snow becomes much, more of it falls on what lies there.
// On Top and on the first button of the page the small fox walks in it (perch.js), and there it gives way: CFCaps has the snow of those two.
window.CFCaps ||= new Map();
{
  const { clamp, ease, wave, sheet, bend, cover } = CFSnow, calm = matchMedia('(prefers-reduced-motion: reduce)');
  // the canvas reaches so far below a button, and the snow so far below its upper edge
  const FALL = 30, HANG = 16;
  const SETTLE = 1.5, AGAIN = 2400;
  // Under her paws so much of its height is left. After FILL seconds new snow has filled a print.
  const FILL = 26, root = document.documentElement; let FALLS, THIN, FLOOR;
  const season = () => { const { style } = root.dataset; FALLS = /snow/.test(style); THIN = style === 'light-snow'; FLOOR = THIN ? .06 : .3; }; season();
  function cap(button, n) {
    // soft: the fox walks here. Then there's room for what she throws up, and top and hang say for each px of its length how much of the snow
    // is left, above the edge and hanging over it. high and low: how far it reached there. edge: where the button begins, lower at its round corners.
    const canvas = Object.assign(document.createElement('canvas'), { className: 'cap' }), c = canvas.getContext('2d'), soft = button.matches('.to-top,.hero .store'), SIDE = soft ? 18 : 7, OVER = soft ? 32 : 13, SLICE = button.matches('.to-top') ? 1 : 2;
    let top = [], hang = [], high = [], low = [], edge = [], trodden = false, loose = 0, flew = true;
    // under: the little snow on which more is falling now
    let w = 0, h = 0, sharp = 1, snow = null, thin, under = null, lies = 0, comes = false, slices = [], flakes = [], last = 0, frame = 0, wait = 0, over = false, warm = false, seen = false;
    canvas.setAttribute('aria-hidden', 'true'); button.append(canvas);
    function measure() {
      const wide = button.offsetWidth, tall = button.offsetHeight, fine = Math.min(3, devicePixelRatio || 1); if (!wide) return; const same = wide === w && tall === h && fine === sharp; if (same && thin === THIN) return;
      if (!same) under = null; thin = THIN; w = wide; h = tall; sharp = fine;
      Object.assign(canvas.style, { left: -SIDE - button.clientLeft + 'px', top: -OVER - button.clientTop + 'px', width: w + 2 * SIDE + 'px', height: h + OVER + FALL + 'px' }); canvas.width = (w + 2 * SIDE) * sharp; canvas.height = (h + OVER + FALL) * sharp;
      // A small button carries less.
      // 185: a place where some lies, also on the narrow button of a phone
      const size = clamp(h / 50, .6, 1), corner = parseFloat(getComputedStyle(button).borderTopLeftRadius); snow = sheet(w + 2 * SIDE, OVER + HANG, sharp, s => cover(s, { x0: SIDE, x1: SIDE + w, y: OVER, high: (soft ? 1.1 : size) * (THIN ? .62 : 1), hang: size * (THIN ? .3 : .8), over: THIN ? -corner * .2 : .8, turn: 10, at: soft && THIN ? 185 : n * 37, thin: THIN, corner }, sharp));
      if (soft) {
        const { data, width, height } = snow.getContext('2d').getImageData(0, 0, snow.width, snow.height), filled = (x, y) => data[(y * width + Math.floor((x + .5) * sharp)) * 4 + 3] > 200; edge = Array.from({ length: w + 2 * SIDE }, (_, x) => OVER + bend(x + .5, SIDE, SIDE + w, corner));
        const reach = way => Array.from({ length: w + 2 * SIDE }, (_, x) => { const from = Math.round(edge[x] * sharp); let y = [0, 1, 2].map(i => from + way * i).find(y => filled(x, y)); /* A point that is only partly covered isn't the end of it. */ if (y === undefined) return 0; while (y >= 0 && y < height && filled(x, y)) y += way; return Math.abs(y - from) / sharp; }); [high, low] = [reach(-1), reach(1)]; level();
      }
      draw();
    }
    const level = () => { top = high.map(() => 1); hang = high.map(() => 1); trodden = false; };
    // A piece of the snow, wide px from x on: its part above the edge, and the part below it
    const piece = (x, wide, y, above, below) => {
      if (above > 0) c.drawImage(snow, x * sharp, 0, wide * sharp, OVER * sharp, x, y + OVER * (1 - above), wide, OVER * above);
      if (below > 0) c.drawImage(snow, x * sharp, OVER * sharp, wide * sharp, HANG * sharp, x, y + OVER, wide, HANG * below);
    };
    // The snow she has walked in: its outline as it is now, filled with the snow that lay there. The trench is in the shade.
    function worn(deep) {
      const from = high.findIndex(up => up > .5), to = high.findLastIndex(up => up > .5), above = x => edge[x] - high[x] * top[x] * deep, shape = new Path2D(), floor = new Path2D(); shape.moveTo(from, edge[from] + .8);
      for (let x = from; x <= to; x++) { shape.lineTo(x + .5, above(x)); if (top[x] < .8) floor[top[x - 1] < .8 ? 'lineTo' : 'moveTo'](x + .5, above(x) + .5); } shape.lineTo(to + 1, edge[to] + .8);
      for (let x = to; x >= from; x--) shape.lineTo(x + .5, edge[x] + Math.max(.8, low[x] * hang[x] * deep)); shape.closePath();
      c.save(); c.shadowColor = 'rgb(14 48 120/.6)'; c.shadowBlur = 5 * sharp; c.shadowOffsetY = 2 * sharp; c.fillStyle = '#f1f7ff'; c.fill(shape); c.restore();
      c.save(); c.clip(shape); c.drawImage(snow, 0, 0, w + 2 * SIDE, OVER + HANG); c.strokeStyle = 'rgb(96 138 204/.6)'; c.lineWidth = 1.8; c.stroke(floor); c.restore();
    }
    function draw() {
      c.setTransform(sharp, 0, 0, sharp, 0, 0); c.clearRect(0, 0, w + 2 * SIDE, h + OVER + FALL); const deep = ease(lies); if (under) c.drawImage(under, 0, 0, w + 2 * SIDE, OVER + HANG);
      if (lies) { c.globalAlpha = clamp(lies * 4); if (trodden) worn(deep); else piece(0, w + 2 * SIDE, 0, deep, deep); }
      // It slides off in thin slices. Those beside each other go nearly together, so they look like one piece.
      for (const l of slices) { c.globalAlpha = clamp((h + 16 - l.y) / 18); piece(l.x, SLICE, l.y, l.above, l.below); }
      c.fillStyle = '#fff'; for (const f of flakes) { c.globalAlpha = clamp(f.t * 3) * .95; c.beginPath(); c.arc(f.x, f.y, f.r, 0, 7); c.fill(); } c.globalAlpha = 1;
    }
    function tick(time) {
      const dt = Math.min(.04, (time - last) / 1000 || .016); last = time; frame = 0;
      if (comes) { lies = Math.min(1, lies + dt / SETTLE); if (lies === 1) { comes = false; under = null; } else if (Math.random() < dt * w / 9) fly(); }
      for (const l of slices) if ((l.wait -= dt) < 0) { l.v += 420 * dt; l.y += l.v * dt; if (Math.random() < dt * 1.7) fly({ x: l.x, y: l.y + OVER, vx: (Math.random() - .5) * 40, vy: l.v * .5, g: 260, end: 999, t: .5 }); }
      slices = slices.filter(l => l.y < h + 16);
      for (const f of flakes) { f.vy += f.g * dt; f.x += f.vx * dt; f.y += f.vy * dt; if (f.g) f.t -= dt; } flakes = flakes.filter(f => f.t > 0 && f.y < f.end);
      if (trodden && lies) {
        trodden = false; for (const part of [top, hang]) part.forEach((left, x) => { if (left !== 1) { part[x] = left > 1 ? Math.max(1, left - dt / 9) : Math.min(1, left + dt / FILL); trodden = true; } });
        if (Math.random() < dt * 1.6) fly();
      }
      draw(); if (comes || slices.length || flakes.length || trodden && lies) go();
    }
    const go = () => { frame ||= requestAnimationFrame(tick); };
    // A flake. If nothing else is said, it comes down from the sky and ends on the button.
    const fly = flake => flakes.push({ x: SIDE + Math.random() * w, y: 0, vx: 0, vy: 28, g: 0, end: OVER - 2, r: .5 + Math.random() * .7, t: 1, ...flake });
    // x: where it was touched. The snow there goes first.
    function shake(x = w / 2) {
      clearTimeout(wait); comes = false; if (under) { snow = under; under = null; lies = 1; thin = undefined; } if (!lies) return;
      if (calm.matches) { lies = 0; return draw(); }
      if (lies > .3) for (let at = 0; at < w + 2 * SIDE; at += SLICE) slices.push({ x: at, y: 0, v: 0, above: top[at] ?? 1, below: hang[at] ?? 1, wait: Math.abs(at - SIDE - x) / 620 + wave(at / 13 + n * 3) * .13 });
      lies = 0; last = performance.now(); go();
    }
    function settle(after) {
      clearTimeout(wait); if (!FALLS || warm || !seen || lies || button.getAttribute('aria-selected') === 'true') return;
      wait = setTimeout(() => { /* Its group may be closed by now. */ if (!button.offsetWidth) return; measure(); if (calm.matches) { lies = 1; return draw(); } if (soft) level(); comes = true; last = performance.now(); go(); }, after);
    }
    // Some of what hangs over the edge lets go, and falls as one lump.
    function lump(mid) {
      if (!(hang[mid] > .6)) return;
      for (let x = mid - 7; x <= mid + 7; x++) if (hang[x]) { const stays = ((x - mid) / 8) ** 2; hang[x] = Math.min(hang[x], stays); top[x] = Math.min(top[x], Math.max(FLOOR, stays)); }
      for (let i = 0; i < 7; i++) fly({ x: mid - 4 + i * 1.3, y: OVER + (i % 3) * 1.3, vx: (i - 3) * .9, vy: 8, g: 420, end: h + OVER + 14, r: 1.3 + (i * 5 % 4) * .4, t: .7 });
      trodden = true;
    }
    // She stands at touches (pup.js), and moves with speed. The snow there goes down, some of it to both sides, and some of it flies. Returns how
    // high she stands on it. hangs: she holds on to the edge, and the snow under her paws comes down.
    function press(touches, dt, speed, hangs, how) {
      if (!lies || !touches.length) { flew = true; return 0; }
      // Her tail sweeps some of it away.
      if (how?.wag > .9 && Math.random() < dt * 14) fly({ x: SIDE + touches[0][0] - how.dir * (17 + Math.random() * 5), y: OVER - 2, vx: -how.dir * (20 + Math.random() * 34), vy: -22 - Math.random() * 30, g: 270, end: 999, t: .6 });
      const lands = flew, before = loose; let stands = 0; flew = false;
      for (const [at, half] of touches) {
        const mid = SIDE + at; let gone = 0;
        for (let x = Math.max(0, Math.floor(mid - half - 3)); x < Math.min(top.length, mid + half + 3); x++) {
          const under = clamp((half + 3 - Math.abs(x + .5 - mid)) / 3), left = 1 - under * (1 - FLOOR);
          if (top[x] > left) { const less = (top[x] - left) * (1 - Math.exp(-dt * (lands ? 60 : 26))); top[x] -= less; gone += less * high[x]; }
        }
        if (hangs) lump(Math.round(mid));
        for (const to of [-1, 1]) for (let far = 3; far < 7; far++) { const x = Math.round(mid + to * (half + far)); if (top[x] && high[x]) top[x] = Math.min(1.35, top[x] + gone * .07 / high[x]); }
        // What she moves flies: a landing throws it up, and running throws it back.
        for (loose += gone * (lands ? .34 : .16) + Math.abs(speed) * dt * .16; loose > 1; loose--) { const to = Math.random() < .5 ? -1 : 1; fly({ x: mid + to * half, y: OVER - 3 - Math.random() * 2, vx: to * (6 + Math.random() * (lands ? 46 : 20)) - speed * .45, vy: -24 - Math.random() * (lands ? 62 : 34), g: 270, end: 999, t: .55 }); }
        const x = clamp(Math.round(mid), 0, high.length - 1); stands += high[x] * top[x]; if (gone) trodden = true;
      }
      if (!frame && (trodden || flakes.length || loose !== before)) { last = performance.now(); go(); }
      return stands / touches.length * ease(lies);
    }
    const own = () => { if (!soft) return; if (FALLS) CFCaps.set(button, press); else if (CFCaps.get(button) === press) CFCaps.delete(button); }; own();
    // The pointer may go while the button still has the focus of the keyboard, and the other way round. A tap leaves no such focus.
    const heat = on => event => { if (calm.matches) return; if (event.type.startsWith('pointer')) over = on; warm = over || button.matches(':focus-visible'); if (warm) shake(event.offsetX); else settle(AGAIN); };
    for (const name of ['pointerenter', 'pointerdown', 'focus']) button.addEventListener(name, heat(true));
    for (const name of ['pointerleave', 'pointercancel', 'blur']) button.addEventListener(name, heat(false));
    new MutationObserver(() => { if (button.getAttribute('aria-selected') === 'true') shake(); else settle(AGAIN); }).observe(button, { attributeFilter: ['aria-selected'] });
    // a zoom may keep the size
    const again = () => { if (w && FALLS) measure(); }; new ResizeObserver(again).observe(button); addEventListener('resize', again);
    new IntersectionObserver(news => { seen = news.at(-1).isIntersecting; if (seen) settle(300 + 70 * (n % 8)); }, { threshold: .7 }).observe(button);
    // Another season
    return () => {
      const more = FALLS && !THIN && thin && lies === 1 && !soft && !calm.matches; own();
      if (more) { under = snow; lies = 0; measure(); } else shake();
      if (!seen) { slices = []; flakes = []; draw(); }
      settle(more || calm.matches ? 0 : 1300);
    };
  }
  root.classList.add('snowed');
  const caps = [...document.querySelectorAll('.store,.go,.to-top,.onward,.pause,.show [role=tab]')].map(cap);
  document.addEventListener('season', () => { season(); for (const turn of caps) turn(); });
}
