// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Snow on the buttons, for the styles snow and light-snow (events.js). It settles when a button comes into view. The pointer, a finger or the focus shakes it off,
// and some time after it has snowed again. The chosen tab stays clear, as with the frost (rime.js). Another season takes over what lies
// there: it gets deeper, sinks, or melts away.
// On Top and on the first button of the page the small fox walks in it (perch.js), and there it gives way: CFCaps has the snow of those two.
window.CFCaps ||= new Map();
{
  const { clamp, wave, sheet, bend, cover } = CFSnow, calm = matchMedia('(prefers-reduced-motion: reduce)');
  // the canvas reaches so far below a button, and the snow so far below its upper edge
  const FALL = 30, HANG = 16;
  // SETTLE: seconds until it lies as the season wants it
  const SETTLE = 1.8, AGAIN = 2400;
  // Under her paws so much of its height is left. After FILL seconds new snow has filled a print.
  const FILL = 26, root = document.documentElement; let FALLS, THIN, FLOOR;
  const season = () => { const { style } = root.dataset; FALLS = /snow/.test(style); THIN = style === 'light-snow'; FLOOR = THIN ? .06 : .3; }; season();
  function cap(button, n) {
    // soft: the fox walks here. Then there's room for what she throws up.
    const canvas = Object.assign(document.createElement('canvas'), { className: 'cap' }), c = canvas.getContext('2d'), soft = button.matches('.to-top,.hero .store'), SIDE = soft ? 18 : 7, OVER = soft ? 32 : 13, SLICE = button.matches('.to-top') ? 1 : 2;
    // For each px of its length. edge: where the button begins, lower at its round corners. high and low: how far the snow of this season reaches above that
    // and hangs below it, top and hang: how much of it is left where the fox was. was: both heights when it began to change, lag: how late it changes here.
    let edge = [], high = [], low = [], top = [], hang = [], was = [], lag = [], trodden = false, loose = 0, flew = true;
    // share: how far it has changed, from 0 to 1. melts: until there's none left. rises: it gets deeper. art: the picture that is deep enough for all of the change
    let w = 0, h = 0, sharp = 1, snow = null, art = null, thin, lies = false, share = 1, melts = false, rises = false, slices = [], flakes = [], last = 0, frame = 0, wait = 0, over = false, warm = false, seen = false, skips = n % 2;
    canvas.setAttribute('aria-hidden', 'true'); button.append(canvas);
    function measure() {
      const wide = button.offsetWidth, tall = button.offsetHeight, fine = Math.min(3, devicePixelRatio || 1); if (!wide || wide === w && tall === h && fine === sharp && thin === THIN) return;
      thin = THIN; w = wide; h = tall; sharp = fine; share = 1;
      Object.assign(canvas.style, { left: -SIDE - button.clientLeft + 'px', top: -OVER - button.clientTop + 'px', width: w + 2 * SIDE + 'px', height: h + OVER + FALL + 'px' }); canvas.width = (w + 2 * SIDE) * sharp; canvas.height = (h + OVER + FALL) * sharp;
      // A small button carries less.
      // 185: a place where some lies, also on the narrow button of a phone
      const size = clamp(h / 50, .6, 1), corner = parseFloat(getComputedStyle(button).borderTopLeftRadius), all = Array.from({ length: w + 2 * SIDE }, (_, x) => x + .5); let reaches;
      snow = sheet(w + 2 * SIDE, OVER + HANG, sharp, s => { reaches = cover(s, { x0: SIDE, x1: SIDE + w, y: OVER, high: (soft ? 1.1 : size) * (THIN ? .62 : 1), hang: size * (THIN ? .3 : .8), over: THIN ? -corner * .2 : .8, turn: 10, at: soft && THIN ? 185 : n * 37, thin: THIN, corner }, sharp); });
      edge = all.map(x => OVER + bend(x, SIDE, SIDE + w, corner)); lag = all.map(x => wave(x / 23 + n * 7)); [high, low] = [0, 1].map(i => all.map(x => reaches(x)[i])); level(); draw();
    }
    const level = () => { top = high.map(() => 1); hang = high.map(() => 1); trodden = false; };
    // How far it reaches above the edge at x now (side 0), or below it (1). It doesn't change everywhere at the same time.
    const reach = (x, side) => {
      const to = melts ? 0 : side ? low[x] && Math.max(.8, low[x] * hang[x]) : high[x] * top[x]; if (share === 1) return to;
      const t = clamp(share * 1.5 - lag[x] * .5), from = was[side][x]; return from + (to - from) * t * t * (3 - 2 * t);
    };
    // A piece of the snow, SLICE wide from x on: its part above the edge, and the part below it
    const piece = ({ x, y, above, below }) => {
      if (above > 0) c.drawImage(snow, x * sharp, 0, SLICE * sharp, OVER * sharp, x, y + OVER * (1 - above), SLICE, OVER * above);
      if (below > 0) c.drawImage(snow, x * sharp, OVER * sharp, SLICE * sharp, HANG * sharp, x, y + OVER, SLICE, HANG * below);
    };
    // The snow while it changes, or when she has walked in it: its outline as it is now, filled with the snow that lies there. Her trench is in the shade.
    function worn() {
      const up = x => edge[x] - reach(x, 0), shape = new Path2D(), floor = new Path2D();
      for (let x = 0; x < w + 2 * SIDE; x++) { shape.lineTo(x + .5, up(x)); if (top[x] < .8 && !melts) floor[top[x - 1] < .8 ? 'lineTo' : 'moveTo'](x + .5, up(x) + .5); }
      for (let x = w + 2 * SIDE; x--;) shape.lineTo(x + .5, edge[x] + reach(x, 1)); shape.closePath();
      c.save(); c.shadowColor = 'rgb(14 48 120/.6)'; c.shadowBlur = 5 * sharp; c.shadowOffsetY = 2 * sharp; c.fillStyle = '#f1f7ff'; c.fill(shape); c.restore();
      c.save(); c.clip(shape); c.drawImage(art || snow, 0, 0, w + 2 * SIDE, OVER + HANG); c.strokeStyle = 'rgb(96 138 204/.6)'; c.lineWidth = 1.8; c.stroke(floor); c.restore();
    }
    function draw() {
      // The water waits until nothing lies or falls there any more (dew.js).
      canvas.classList.toggle('lies', lies || flakes.length + slices.length > 0);
      c.setTransform(sharp, 0, 0, sharp, 0, 0); c.clearRect(0, 0, w + 2 * SIDE, h + OVER + FALL);
      if (lies) if (trodden || share < 1) worn(); else c.drawImage(snow, 0, 0, w + 2 * SIDE, OVER + HANG);
      // It slides off in thin slices. Those beside each other go nearly together, so they look like one piece.
      for (const l of slices) { c.globalAlpha = clamp((h + 16 - l.y) / 18); piece(l); }
      for (const f of flakes) { c.fillStyle = f.tone || '#fff'; c.globalAlpha = clamp(f.t * 3) * .95; c.beginPath(); c.arc(f.x, f.y, f.r, 0, 7); c.fill(); } c.globalAlpha = 1;
    }
    function tick(time) {
      // It changes slowly, so every second picture is enough for it, and the buttons take turns.
      if (share < 1 && !soft && !slices.length && (skips = !skips)) { frame = 0; return go(); }
      const dt = Math.min(.04, (time - last) / 1000 || .016); last = time; frame = 0;
      if (share < 1) {
        share = Math.min(1, share + dt / SETTLE); if (rises && Math.random() < dt * w / 9) fly();
        // Where it melts a drop falls now and then. The last one is down when the snow is gone.
        if (melts && share < .6 && Math.random() < dt * w / 60) { const x = Math.floor(SIDE + Math.random() * w), below = reach(x, 1); if (below > .6) fly({ x, y: edge[x] + below, g: 300, end: h + OVER + 16, r: 1, tone: '#9fd0fb' }); }
        if (share === 1) { art = null; if (melts) none(); }
      }
      for (const l of slices) if ((l.wait -= dt) < 0) { l.v += 420 * dt; l.y += l.v * dt; if (Math.random() < dt * 1.7) fly({ x: l.x, y: l.y + OVER, vx: (Math.random() - .5) * 40, vy: l.v * .5, g: 260, end: 999, t: .5 }); }
      slices = slices.filter(l => l.y < h + 16);
      for (const f of flakes) { f.vy += f.g * dt; f.x += f.vx * dt; f.y += f.vy * dt; if (f.g) f.t -= dt; } flakes = flakes.filter(f => f.t > 0 && f.y < f.end);
      if (trodden && lies) {
        trodden = false; for (const part of [top, hang]) part.forEach((left, x) => { if (left !== 1) { part[x] = left > 1 ? Math.max(1, left - dt / 9) : Math.min(1, left + dt / FILL); trodden = true; } });
        if (Math.random() < dt * 1.6) fly();
      }
      draw(); if (share < 1 || slices.length || flakes.length || trodden && lies) go();
    }
    const go = () => { frame ||= requestAnimationFrame(tick); };
    // A flake. If nothing else is said, it comes down from the sky and ends on the button.
    const fly = flake => flakes.push({ x: SIDE + Math.random() * w, y: 0, vx: 0, vy: 28, g: 0, end: OVER - 2, r: .5 + Math.random() * .7, t: 1, ...flake });
    const none = () => { lies = melts = false; share = 1; art = null; own(); };
    // x: where it was touched. The snow there goes first.
    function shake(x = w / 2) {
      clearTimeout(wait); if (!lies) return;
      if (!calm.matches) for (let at = 0; at < w + 2 * SIDE; at += SLICE) { const [above, below] = [high, low].map((all, side) => all[at] ? Math.min(1, reach(at, side) / all[at]) : 0); if (above || below) slices.push({ x: at, y: 0, v: 0, above, below, wait: Math.abs(at - SIDE - x) / 620 + wave(at / 13 + n * 3) * .13 }); }
      none(); if (calm.matches) return draw(); last = performance.now(); go();
    }
    // From what lies there now to what the season wants
    function change() {
      // Its group may be closed by now. Then it comes when the button does.
      if (!button.offsetWidth) { none(); return draw(); }
      const old = snow, deep = !thin, now = [0, 1].map(side => high.map((_, x) => lies ? reach(x, side) : 0)); melts = !FALLS;
      if (FALLS) { measure(); level(); } lies = true; was = now[0].length === high.length ? now : [0, 1].map(() => high.map(() => 0)); rises = FALLS && !(THIN && deep && now[0].some(up => up)); art = rises ? snow : old;
      // Nobody sees the button, or nobody wants to see it move.
      if (calm.matches || button.checkVisibility?.({ opacityProperty: true, visibilityProperty: true }) === false) { if (melts) none(); share = 1; art = null; return draw(); }
      // At once, because measure() has drawn it as it will be.
      share = 0; draw(); last = performance.now(); go();
    }
    // With reduced motion nothing waits for its turn.
    const start = after => { clearTimeout(wait); wait = setTimeout(change, calm.matches ? 0 : after); };
    function settle(after) {
      // What lies there may be about to change, and that has to go on.
      if (lies) return; clearTimeout(wait); if (!FALLS || warm || !seen || button.getAttribute('aria-selected') === 'true') return;
      start(after);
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
        stands += reach(clamp(Math.round(mid), 0, high.length - 1), 0); if (gone) trodden = true;
      }
      if (!frame && (trodden || flakes.length || loose !== before)) { last = performance.now(); go(); }
      return stands / touches.length;
    }
    // Until the last of it has melted she stands on it.
    const own = () => { if (!soft) return; if (FALLS || lies) CFCaps.set(button, press); else if (CFCaps.get(button) === press) CFCaps.delete(button); }; own();
    // The pointer may go while the button still has the focus of the keyboard, and the other way round. A tap leaves no such focus.
    const heat = on => event => { if (calm.matches) return; if (event.type.startsWith('pointer')) over = on; warm = over || button.matches(':focus-visible'); if (warm) shake(event.offsetX); else settle(AGAIN); };
    for (const name of ['pointerenter', 'pointerdown', 'focus']) button.addEventListener(name, heat(true));
    for (const name of ['pointerleave', 'pointercancel', 'blur']) button.addEventListener(name, heat(false));
    new MutationObserver(() => { if (button.getAttribute('aria-selected') === 'true') shake(); else settle(AGAIN); }).observe(button, { attributeFilter: ['aria-selected'] });
    // a zoom may keep the size
    const again = () => { if (w && FALLS) measure(); }; new ResizeObserver(again).observe(button); addEventListener('resize', again);
    new IntersectionObserver(news => { seen = news.at(-1).isIntersecting; if (seen) settle(300 + 70 * (n % 8)); }, { threshold: .7 }).observe(button);
    // Another season. It comes to one button after the other, and where nobody sees it, it comes when the button does.
    return after => { clearTimeout(wait); if (!seen) { none(); slices = []; flakes = []; draw(); } else if (lies) start(after); else settle(500 + after); own(); };
  }
  root.classList.add('snowed');
  const caps = [...document.querySelectorAll('.store,.go,.to-top,.onward,.pause,.show [role=tab]')].map(cap);
  document.addEventListener('season', () => { season(); caps.forEach((turn, n) => turn(60 * (n % 8))); });
}
