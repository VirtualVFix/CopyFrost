// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Snow and the paw prints in it: what the line of the tour and the steps of "How long a copy stays on ice" (stairs.js) share.
const CFSnow = (() => {
  const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), ease = t => 1 - (1 - clamp(t)) ** 3;
  const rnd = n => { const v = Math.sin(n * 127.1 + 11.7) * 43758.5453; return v - Math.floor(v); };
  const wave = x => { const i = Math.floor(x), t = x - i, s = t * t * (3 - 2 * t); return rnd(i) * (1 - s) + rnd(i + 1) * s; };
  const sheet = (w, h, sharp, draw) => { const c = document.createElement('canvas'); c.width = Math.ceil(w * sharp); c.height = Math.ceil(h * sharp); const x = c.getContext('2d'); x.scale(sharp, sharp); draw(x); return c; };
  // One paw, seen from above and a little from the side: a pad and four toes. to: 1 when she goes to the right, -1 to the left.
  const paw = (c, x, y, s, to = 1) => {
    c.beginPath(); c.ellipse(x - 1.25 * s * to, y, 1.8 * s, 1.35 * s, 0, 0, 7);
    for (const [a, b] of [[.95, -1.62], [2.6, -.72], [2.6, .72], [.95, 1.62]]) { c.moveTo(x + (a * to + .95) * s, y + b * s); c.ellipse(x + a * s * to, y + b * s, .95 * s, .54 * s, 0, 0, 7); }
  };
  // A print has a dark ground and a light edge below. t: how long ago she stepped there.
  const print = (c, x, y, size, t, a, to) => {
    const s = size * (.7 + .3 * ease(t / .2));
    c.globalAlpha = a; c.fillStyle = '#fff'; paw(c, x, y + .75, s * 1.08, to); c.fill(); c.fillStyle = '#33558f'; paw(c, x, y, s, to); c.fill(); c.globalAlpha = 1;
  };
  // The grain of the snow, on what is drawn already
  const grain = (c, x, y, w, h, many) => {
    c.globalCompositeOperation = 'source-atop';
    for (let i = 0; i < many; i++) { c.fillStyle = rnd(i + .2) > .45 ? 'rgb(255 255 255/.85)' : 'rgb(110 150 212/.35)'; c.fillRect(x + rnd(i) * w, y + rnd(i + .5) * h, .7, .7); }
    c.globalCompositeOperation = 'source-over';
  };
  // A step of light: hot at first, then it cools down.
  const glow = (c, x, y, s, size, t, a, to) => {
    s *= .7 + .3 * ease(t / .2); const heat = 1 - ease(t / 2.8), r = (6 + heat * 7) * size, g = c.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, `rgb(96 176 255/${.38 + heat * .5})`); g.addColorStop(1, 'rgb(40 110 255/0)'); c.globalCompositeOperation = 'lighter';
    c.globalAlpha = a; c.fillStyle = g; c.fillRect(x - r, y - r, 2 * r, 2 * r); c.fillStyle = heat > .3 ? '#fff' : '#c8e8ff'; paw(c, x, y, s * .95, to); c.fill(); c.globalCompositeOperation = 'source-over';
  };
  /* Snow that lies on an edge: a soft top, and a lower edge that hangs over. x0, x1: the ends of what it lies on, y: its upper edge.
     high: how much of it there is, hang: how far it hangs down, turn: how round the ends are, at: a number, so no two look the same.
     thin: only a little has fallen, and in some places nearly none. corner: how round the corners below it are. It follows them down, and over says how far.
     Returns how far it reaches above that edge at x, and how far below it. */
  const bend = (x, x0, x1, r) => r - Math.sqrt(r * r - (r - clamp(Math.min(x - x0, x1 - x), 0, r)) ** 2);
  const cover = (c, { x0, x1, y, high = 1, hang = 1, over = 4, turn = 7, at = y * 3.7, thin, corner = 0 }, sharp) => {
    const much = x => thin ? clamp(wave((x + at) / 27 + 5) * 1.9 - .35, .1) : 1;
    const from = x0 - over, to = x1 + over + (corner ? 0 : .5), step = corner ? .5 : 1.2, round = x => { const e = clamp(Math.min(x - from, to - x) / turn); return 1 - Math.sqrt(1 - (1 - e) ** 2); };
    const up = x => (4 + wave((x + at) / 19) * 2.8 + wave((x + at) / 5) * .6) * high * much(x), down = x => (4 + wave((x + at) / 9 + 70) ** 2 * 6.5 + wave((x + at) / 3.6) * .6) * hang * much(x), least = thin ? .8 : 2.6, ground = x => y + bend(x, x0, x1, corner);
    const tip = x => { const e = clamp(Math.min(x - from, to - x) / 3.5); return Math.sqrt(1 - (1 - e) ** 2); }, lip = x => thin ? 0 : 3.2 * clamp(ground(x) - y);
    const top = x => corner ? ground(x) - up(x) * (1 - round(x)) : y - up(x) + round(x) * 6.5, low = x => corner ? ground(x) + Math.max(down(x) * (1 - round(x)), least, lip(x)) * (thin ? 1 : tip(x)) : Math.max(y + down(x) - round(x) * 3.4, y + least);
    c.beginPath(); c.moveTo(from, low(from));
    for (let x = from; x <= to; x += step) c.lineTo(x, top(x)); c.lineTo(to, low(to)); for (let x = to; x >= from; x -= step) c.lineTo(x, low(x));
    c.closePath();
    const g = c.createLinearGradient(0, y - 7, 0, y + 11); g.addColorStop(0, '#fff'); g.addColorStop(.42, '#eef5ff'); g.addColorStop(.72, '#cfe1f9'); g.addColorStop(1, '#a3c3ec');
    c.save(); c.shadowColor = 'rgb(14 48 120/.6)'; c.shadowBlur = 5 * sharp; c.shadowOffsetY = 2 * sharp; c.fillStyle = g; c.fill(); c.restore();
    c.save(); c.clip(); grain(c, from, y - 7, to - from, 17, to - from); c.restore();
    return x => x < from || x > to ? [0, 0] : [ground(x) - top(x), low(x) - ground(x)];
  };
  return { clamp, ease, rnd, wave, sheet, paw, print, grain, glow, bend, cover };
})();

// Ice instead of snow: what she leaves on it. How it looks is in ice-looks.js, and how she slides in pup.js.
const CFIce = (() => {
  // the edge in front of her, seen from the line she stands on
  const { clamp, ease, rnd, sheet, paw } = CFSnow, NEAR = 6.5;

  // Soft streaks of light on the top. On the line they hang back when she passes, as a reflection does.
  const sheen = (c, x, end, y) => {
    for (let i = x; x < end - 60; x += 60 + rnd(++i) * 110) { const g = c.createLinearGradient(x, y, x + 24, y + 13); [0, .3, 0].forEach((a, k) => g.addColorStop(k / 2, `rgb(255 255 255/${a})`)); c.fillStyle = g; c.fillRect(x - 9, y, 60, 12); }
  };

  /* Her steps. On pale ice a light one wouldn't be seen, so they have melted in: deep blue, with a light rim below. A fresh one glows and cools
     down. Each one shines through the edge into the front. edge: where the front begins. */
  const lamps = (big, sharp) => {
    const done = {}, R = 10 * big, step = (hot, to) => sheet(2 * R, 2 * R, sharp, c => {
      const g = c.createRadialGradient(R, R, 0, R, R, 8.6 * big); g.addColorStop(0, `rgb(20 104 255/${hot ? .62 : .24})`); g.addColorStop(1, 'rgb(20 104 255/0)'); c.fillStyle = g; c.fillRect(0, 0, 2 * R, 2 * R);
      for (const [tone, size, y] of [['#fff', 1.24, R + .8], [hot ? '#0a49d8' : '#1c4a8e', 1.16, R]]) { c.fillStyle = tone; paw(c, R, y, big * size, to); c.fill(); }
    });
    return (c, x, y, t, a, to = 1, edge) => {
      const [hot, cold] = done[to] ||= [step(true, to), step(false, to)], put = (one, a, y, high) => { c.globalAlpha = a; c.drawImage(one, x - R, y, 2 * R, high); };
      put(cold, a * .3, edge + 3 - R / 2, R); put(cold, a, y - R, 2 * R); if (t < 2.8) put(hot, a * (1 - ease(t / 2.8)), y - R, 2 * R); c.globalAlpha = 1;
    };
  };

  /* What her paws leave where they slide: two thin white scratches with a blue edge, and the dust of the ice. ends: where the ice begins and
     where it's over. Beside it there are no scratches, and the dust falls past it. */
  const marks = ends => {
    let lines = [], dust = [];
    return {
      get any() { return lines[0] || dust[0]; }, get lines() { return lines; },
      slide(a, b, y, hard) {
        [a, b] = [a, b].map(x => clamp(x, ...ends())); if (a === b) return;
        const last = lines.at(-1);
        if (last && last.b === a && Math.abs(b - last.a) < 5 && last.t < .04) { last.b = b; last.hard = Math.max(last.hard, hard); } else lines.push({ a, b, y, hard, t: 0 });
      },
      // v: the dust flies on with her.
      spray(x, y, v, many) { for (many += Math.random(); many >= 1 && dust.length < 70; many--) dust.push({ x, y, ice: ends(), floor: y + 3 * Math.random(), vx: v * (.35 + Math.random() * .75) + Math.random() * 40 - 20, vy: -24 - Math.random() * 74, r: .9 + Math.random() * 1.4, t: .35 + Math.random() * .45 }); },
      tick(dt) {
        lines = lines.filter(l => (l.t += dt / 2.6) < 1);
        dust = dust.filter(d => { d.vy += 330 * dt; d.x += d.vx * dt; d.y += d.vy * dt; if (d.y > d.floor && d.x > d.ice[0] && d.x < d.ice[1]) { d.y = d.floor; d.vy *= -.3; d.vx *= .5; } return (d.t -= dt) > 0; });
      },
      draw(c) {
        const bar = (tone, a, { a: from, b: to, y }, high, low = 0) => { c.fillStyle = tone; c.globalAlpha = a; for (const at of [.8, 5]) c.fillRect(Math.min(from, to), y + at + low - high / 2, Math.abs(to - from), high); };
        for (const l of lines) { const a = l.hard * (1 - l.t) ** 1.6; bar('#fff', a * .34, l, 3.2); bar('#1c56a8', a * .7, l, .9, 1); bar('#fff', a, l, .8); }
        c.fillStyle = '#eef8ff';
        for (const d of dust) { c.globalAlpha = clamp(d.t * 5); c.fillRect(d.x, d.y, d.r, d.r); }
        c.globalAlpha = 1;
      },
    };
  };

  // What lies on the ice may move while the small fox sleeps, as long as somebody can see it and hasn't asked for less motion. step gets the seconds since the last picture.
  const alone = (el, step) => {
    let on = false, seen = false, frame = 0, last = 0; const calm = matchMedia('(prefers-reduced-motion: reduce)');
    const run = time => { step(Math.min(.05, (time - last) / 1000)); last = time; frame = requestAnimationFrame(run); };
    const go = () => { cancelAnimationFrame(frame); frame = 0; if (on && seen && !calm.matches) { last = performance.now(); frame = requestAnimationFrame(run); } };
    const watch = new IntersectionObserver(news => { seen = news.at(-1).isIntersecting; go(); }); watch.observe(el);
    return { on(is) { if (is !== on) { on = is; go(); } }, end() { this.on(false); watch.disconnect(); } };
  };

  // What lies on the ice in this season: a little snow (dust.js) or water (water.js)
  const over = () => window.CFOver?.[document.documentElement.dataset.over]?.();

  return { NEAR, sheen, lamps, marks, alone, over };
})();

// The line of scenes as the way of the small fox: her steps in the snow are the progress. A row of steps is a scene, and a gap
// is the leap to the next one. The steps have fixed places, so the line looks the same however the visitor came to a scene.
// pup.js calls tick() with every frame of hers. kind: snow, or fire: steps of light (in Finland the northern lights are called
// fox fires), or ice: blue steps that have melted in, and scratches where she slides. went: how far she has been already, when another season
// puts new ground under her.
const CFTrail = (way, kind = 'snow', went = -99) => {
  const { clamp, ease, wave, sheet, print, grain, glow } = CFSnow, fire = kind === 'fire', ice = kind === 'ice' && CFIce;
  // What lies on the ice moves on when she sleeps, so it asks for pictures of its own then.
  const over = ice ? ice.over() : null, shift = list => list.map(([x, ...more]) => [x + SIDE, ...more]);
  // the canvas reaches so far over the line, under it and past its ends
  const UP = 34, DOWN = ice ? 20 : 14, SIDE = 18, LIFE = fire || ice ? 3 : .25;
  const canvas = document.createElement('canvas'), ctx = canvas.getContext('2d'), light = document.createElement('canvas');
  canvas.className = 'trail'; canvas.style.height = UP + DOWN + 'px'; canvas.setAttribute('aria-hidden', 'true'); way.classList.add('tread');
  // Deep snow rises over the ground that was there. Every other ground lies below it already, and comes out when it fades.
  const was = kind === 'snow' && way.querySelector('.trail'); if (was) was.after(canvas); else way.prepend(canvas); if (went > -99) canvas.style.animation = was ? 'rise 1.1s ease-out' : 'none';
  let w = 0, sharp = 0, key = '', prints = [], loose = [], sparks = [], ground = null, fresh = null, curtain = null, clock = 0, left = 1, seen = went, fox = Math.max(0, went), slides = false, sheen, lamp, marks;

  function measure(spans) {
    w = way.clientWidth; sharp = Math.min(3, (devicePixelRatio || 1) * (way.getBoundingClientRect().width / w || 1));
    const is = [w, sharp, spans.flat().map(Math.round)].join();
    if (is === key || !w) return;
    key = is;
    canvas.width = light.width = Math.round((w + 2 * SIDE) * sharp); canvas.height = light.height = Math.round((UP + DOWN) * sharp);
    const step = 8.8, old = seen; prints = []; let n = 0;
    const put = (x, y, deep) => { n++; prints.push({ x, y, t: x <= old ? 9 : 0, deep }); };
    for (const [a, b] of spans) {
      if (b - a < 26) { put((a + b) / 2, n % 2 ? 4.6 : .6); continue; }
      // She lands with two paws side by side, and walks on from there.
      put(a + 5, -.4, 1); put(a + 6, 5.4, 1);
      for (let x = a + 8 + step, k = 0; x < b - 1; x += step, k++) put(x, k % 2 ? 4.9 : .3);
    }
    paint(); left = 1; draw();
  }
  // The snow before she comes, in the light and in the dark
  function paint() {
    const W = w + 2 * SIDE, H = UP + DOWN;
    if (fire) curtain = sheet(420, 30, sharp, c => {
      for (let x = 0; x < 420; x += 1) { const at = Math.min(x, 420 - x) < 40 ? Math.min(x, 420 - x) / 40 : 1, h = 6 + wave(x / 17) * 15 + wave(x / 4.1) * 5, g = c.createLinearGradient(0, 30 - h, 0, 30); g.addColorStop(0, 'rgb(90 150 255/0)'); g.addColorStop(.6, `rgb(98 172 255/${.24 * at})`); g.addColorStop(1, `rgb(176 226 255/${.5 * at})`); c.fillStyle = g; c.fillRect(x, 30 - h, 1, h); }
    });
    else if (ice) {
      // On a phone the dots of the scenes stand below it.
      const block = { x0: 8, x1: W - 11, y: UP, down: w > 520 ? 13.4 : 9.4, ...over?.ice(.5) };
      ground = sheet(W, H, sharp, c => Object.assign(block, CFLooks.draw(c, block))); over?.lay([block], W, H, sharp, 0, 0);
      sheen = sheet(W + 120, 12, sharp, c => ice.sheen(c, 0, W + 120, 0)); lamp = ice.lamps(1, sharp); marks ||= ice.marks(() => [-10, w + 7]);
    } else [ground, fresh] = [['#f4f9ff', '#d3e4fa', '128 164 220'], ['#dbe8fc', '#9dbbe8', '80 116 184']].map(([light, mid, low]) => sheet(W, H, sharp, c => {
      const top = x => UP - 4.6 - wave(x / 21) * 2.6 - wave(x / 5.3) * .8, end = 1 / W;
      c.beginPath(); c.moveTo(0, H); for (let x = 0; x <= W; x += 1.5) c.lineTo(x, top(x)); c.lineTo(W, H); c.closePath();
      const g = c.createLinearGradient(0, UP - 8, 0, UP + 12); g.addColorStop(0, light); g.addColorStop(.3, mid); g.addColorStop(.74, `rgb(${low}/.72)`); g.addColorStop(1, `rgb(${low}/0)`);
      c.fillStyle = g; c.fill(); grain(c, 0, UP - 6, W, 13, W * .8);
      c.globalCompositeOperation = 'destination-in';
      const f = c.createLinearGradient(0, 0, W, 0); f.addColorStop(0, 'transparent'); f.addColorStop(12 * end, '#000'); f.addColorStop(1 - 12 * end, '#000'); f.addColorStop(1, 'transparent'); c.fillStyle = f; c.fillRect(0, 0, W, H);
    }));
  }
  // The light over the way she has gone, and the sparks of her tail
  function lights(W, H) {
    ctx.fillStyle = 'rgb(170 210 255/.34)'; for (let x = Math.max(0, seen + 12); x < w; x += 6) ctx.fillRect(SIDE + x, UP + 2.2, 1.6, 1.1);
    if (seen > 0) {
      const end = SIDE + seen, fade = ctx.createLinearGradient(end - 40, 0, end, 0); fade.addColorStop(0, 'transparent'); fade.addColorStop(1, '#000');
      ctx.save(); ctx.beginPath(); ctx.rect(0, 0, end, H); ctx.clip(); ctx.globalCompositeOperation = 'lighter';
      for (const [speed, alpha] of [[9, .75], [-6, .6]]) for (let x = -((clock * speed % 340) + 340) % 340 - 40; x < w + SIDE; x += 340) { ctx.globalAlpha = alpha; ctx.drawImage(curtain, SIDE + x, UP - 27, 420, 30); }
      ctx.restore(); ctx.globalCompositeOperation = 'destination-out'; ctx.fillStyle = fade; ctx.fillRect(end - 40, 0, 41, H);
    }
    ctx.globalCompositeOperation = 'lighter';
    for (const s of sparks) { ctx.globalAlpha = clamp(s.t * 8) * clamp((s.long - s.t) * 2); ctx.fillStyle = s.t < .25 ? '#fff' : '#8fd0ff'; ctx.beginPath(); ctx.arc(SIDE + s.x, UP + s.y, s.r * (1 - .5 * s.t / s.long), 0, 7); ctx.fill(); }
    ctx.globalCompositeOperation = 'source-over'; ctx.globalAlpha = 1;
  }
  function draw() {
    const W = w + 2 * SIDE, H = UP + DOWN;
    ctx.setTransform(sharp, 0, 0, sharp, 0, 0); ctx.clearRect(0, 0, W, H);
    if (fire) lights(W, H); else if (ice) ctx.drawImage(ground, 0, 0, W, H); else drifts(W, H);
    const put = ice ? (p, a) => lamp(ctx, p.x + SIDE, p.y + UP, p.t, a, p.to, UP + ice.NEAR) : fire ? (p, a) => glow(ctx, p.x + SIDE, p.y + UP, p.deep ? 1.14 : 1, 1, p.t, a, p.to) : (p, a) => print(ctx, p.x + SIDE, p.y + UP, p.deep ? 1.14 : 1, p.t, a, p.to);
    const each = put => { for (const p of prints) if (p.t > 0) put(p, clamp(p.t / .16)); for (const p of loose) put(p, clamp(p.t / .16) * clamp((3.4 - p.t) / 1.2)); };
    // Snow shines in the dark, and water has the color of the ice below it.
    if (ice && !over?.flows) night(W, H);
    over?.below(ctx, put => each((p, a) => put(p.x + SIDE, p.y + UP, a)), marks.lines, SIDE, UP);
    if (over?.flows) night(W, H);
    each(put); ctx.globalAlpha = 1;
    if (ice && marks.any) { ctx.save(); ctx.translate(SIDE, UP); marks.draw(ctx); ctx.restore(); }
    over?.above(ctx);
  }
  // Where she hasn't been yet the ice is darker. The light on it hangs back a little when she passes.
  function night(W, H) {
    const lit = clamp(seen + SIDE + 6, 0, W), dusk = ctx.createLinearGradient(lit - 22, 0, lit + 14, 0); dusk.addColorStop(0, CFLooks.dusk.replace(/\/.+/, '/0)')); dusk.addColorStop(1, CFLooks.dusk);
    ctx.globalCompositeOperation = 'source-atop'; ctx.fillStyle = dusk; ctx.fillRect(0, 0, W, H); ctx.drawImage(sheen, fox * .05 - 30, UP - 5.5, W + 120, 12); ctx.globalCompositeOperation = 'source-over';
  }
  function drifts(W, H) {
    const lit = clamp(seen + SIDE + 6, 0, W);
    // Where she hasn't been yet it's darker, and the light part fades out around her.
    ctx.globalAlpha = .88; ctx.drawImage(fresh, 0, 0, W, H);
    const c = light.getContext('2d'), fade = c.createLinearGradient((lit - 22) * sharp, 0, (lit + 14) * sharp, 0); fade.addColorStop(0, '#000'); fade.addColorStop(1, 'transparent');
    c.globalCompositeOperation = 'copy'; c.drawImage(ground, 0, 0, canvas.width, canvas.height); c.globalCompositeOperation = 'destination-in'; c.fillStyle = fade; c.fillRect(0, 0, light.width, light.height);
    ctx.globalAlpha = 1; ctx.drawImage(light, 0, 0, W, H);
  }
  const burst = (x, many) => { if (fire) for (let i = 0; i < many; i++) sparks.push({ x: x + (Math.random() - .5) * 12, y: -2 - Math.random() * 8, vx: (Math.random() - .6) * 22, vy: -14 - Math.random() * 26, r: .6 + Math.random() * .8, t: 0, long: .7 + Math.random() * .9 }); };
  const alone = over?.flows && ice.alone(canvas, dt => { if (over.tick(dt)) draw(); });
  return {
    measure, likes: x => over?.likes(x + SIDE), wants: rested => over?.wants(rested),
    feel(touches, dt, how) { if (!over) return; over.feel(0, shift(touches), dt, { ...how, fresh: shift(how.fresh), slides: shift(how.slides) }, fox + SIDE); return true; },
    // reach: how far the steps go. While she plays with the pointer she is somewhere else.
    tick(dt, reach, asleep, x) {
      if (!w) return;
      if (over?.tick(dt)) left = .1; alone?.on(asleep);
      if (ice) { if (Math.abs(x - fox) > .3) { fox = x; left = .1; } if (marks.any) { marks.tick(dt); left = .1; } }
      if (fire) { clock += dt; if (!asleep) left = .1; for (const s of sparks) { s.t += dt; s.x += s.vx * dt + Math.sin(clock * 5 + s.r * 9) * 5 * dt; s.y += s.vy * dt; s.vy *= 1 - .7 * dt; } sparks = sparks.filter(s => s.t < s.long); }
      if (reach !== seen) { seen = reach; left = LIFE + .1; }
      for (const p of prints) {
        const on = p.x < reach - 2;
        // Where she slides there's a scratch at first, and the step comes when it fades.
        if (on && !p.t && slides) p.t = -1.1;
        if (on && p.t < LIFE) { p.t = Math.min(LIFE, p.t + dt); left = Math.max(left, .1); } else if (!on && p.t) { p.t = Math.max(0, Math.min(p.t, .3) - dt * 1.2); left = .1; }
      }
      slides = false;
      for (const p of loose) p.t += dt; loose = loose.filter(p => p.t < 3.4); if (loose.length) left = .1;
      if (left > 0) { left -= dt; draw(); }
    },
    // Steps off the way: they fade.
    drop(x, to) { loose.push({ x, y: loose.length % 2 ? 4.6 : .8, t: .01, to }); if (loose.length > 60) loose.shift(); burst(x, 3); },
    land(x) { burst(x, 9); },
    slide(a, b, hard) { slides = true; marks?.slide(a, b, 0, hard); }, spray(x, v, many) { over ? over.kick(0, x + SIDE, v, many) : marks?.spray(x, 1, v, many); },
    // It lies over the ground of the next season and fades. Deep snow sinks.
    end() { const gone = () => canvas.remove(); alone?.end(); canvas.animate([{}, { offset: .3, opacity: 1 }, { opacity: 0, translate: kind === 'snow' ? '0 8px' : 'none' }], 1600).finished.then(gone, gone); },
  };
};
