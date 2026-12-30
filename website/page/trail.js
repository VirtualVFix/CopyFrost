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
  return { clamp, ease, rnd, wave, sheet, paw, print, grain };
})();

// The line of scenes as the way of the small fox: her steps in the snow are the progress. A row of steps is a scene, and a gap
// is the leap to the next one. The steps have fixed places, so the line looks the same however the visitor came to a scene.
// pup.js calls tick() with every frame of hers. kind: snow, or fire: steps of light (in Finland the northern lights are called
// fox fires).
const CFTrail = (way, kind = 'snow') => {
  const { clamp, ease, wave, sheet, paw, print, grain } = CFSnow, fire = kind === 'fire';
  const UP = 34, DOWN = 14, SIDE = 18, LIFE = fire ? 3 : .25; // the canvas reaches so far over the line, under it and past its ends
  const canvas = document.createElement('canvas'), ctx = canvas.getContext('2d'), light = document.createElement('canvas');
  canvas.className = 'trail'; canvas.setAttribute('aria-hidden', 'true'); way.prepend(canvas); way.classList.add('tread');
  let w = 0, sharp = 0, key = '', prints = [], loose = [], sparks = [], ground = null, fresh = null, curtain = null, clock = 0, left = 1, seen = -99, size = 1;

  function measure(spans) {
    w = way.clientWidth; sharp = Math.min(3, (devicePixelRatio || 1) * (way.getBoundingClientRect().width / w || 1));
    const is = [w, sharp, spans.flat().map(Math.round)].join();
    if (is === key || !w) return;
    key = is; size = w > 520 ? 1.3 : 1.1;
    canvas.width = light.width = Math.round((w + 2 * SIDE) * sharp); canvas.height = light.height = Math.round((UP + DOWN) * sharp);
    const step = 8.8 * size, old = seen; prints = []; let n = 0;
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
    else [ground, fresh] = [['#f4f9ff', '#d3e4fa', '128 164 220'], ['#a9c4ee', '#6f93cf', '64 98 168']].map(([light, mid, low]) => sheet(W, H, sharp, c => {
      const top = x => UP - 4.6 - wave(x / 21) * 2.6 - wave(x / 5.3) * .8, end = 1 / W;
      c.beginPath(); c.moveTo(0, H); for (let x = 0; x <= W; x += 1.5) c.lineTo(x, top(x)); c.lineTo(W, H); c.closePath();
      const g = c.createLinearGradient(0, UP - 8, 0, UP + 12); g.addColorStop(0, light); g.addColorStop(.3, mid); g.addColorStop(.74, `rgb(${low}/.72)`); g.addColorStop(1, `rgb(${low}/0)`);
      c.fillStyle = g; c.fill(); grain(c, 0, UP - 6, W, 13, W * .8);
      c.globalCompositeOperation = 'destination-in';
      const f = c.createLinearGradient(0, 0, W, 0); f.addColorStop(0, 'transparent'); f.addColorStop(12 * end, '#000'); f.addColorStop(1 - 12 * end, '#000'); f.addColorStop(1, 'transparent'); c.fillStyle = f; c.fillRect(0, 0, W, H);
    }));
  }
  // A step of light: hot at first, then it cools down.
  function glow(p, a) {
    const x = p.x + SIDE, y = p.y + UP, s = size * (p.deep ? 1.14 : 1) * (.7 + .3 * ease(p.t / .2)), heat = 1 - ease(p.t / 2.8), r = (6 + heat * 7) * size, g = ctx.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, `rgb(96 176 255/${.38 + heat * .5})`); g.addColorStop(1, 'rgb(40 110 255/0)'); ctx.globalCompositeOperation = 'lighter';
    ctx.globalAlpha = a; ctx.fillStyle = g; ctx.fillRect(x - r, y - r, 2 * r, 2 * r); ctx.fillStyle = heat > .3 ? '#fff' : '#c8e8ff'; paw(ctx, x, y, s * .95, p.to); ctx.fill(); ctx.globalCompositeOperation = 'source-over';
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
    if (fire) lights(W, H); else drifts(W, H);
    const put = fire ? glow : (p, a) => print(ctx, p.x + SIDE, p.y + UP, size * (p.deep ? 1.14 : 1), p.t, a, p.to);
    for (const p of prints) if (p.t > 0) put(p, clamp(p.t / .16));
    for (const p of loose) put(p, clamp(p.t / .16) * clamp((3.4 - p.t) / 1.2));
    ctx.globalAlpha = 1;
  }
  function drifts(W, H) {
    const lit = clamp(seen + SIDE + 6, 0, W);
    // Where she hasn't been yet it's darker, and the light part fades out around her.
    ctx.globalAlpha = .8; ctx.drawImage(fresh, 0, 0, W, H);
    const c = light.getContext('2d'), fade = c.createLinearGradient((lit - 22) * sharp, 0, (lit + 14) * sharp, 0); fade.addColorStop(0, '#000'); fade.addColorStop(1, 'transparent');
    c.globalCompositeOperation = 'copy'; c.drawImage(ground, 0, 0, canvas.width, canvas.height); c.globalCompositeOperation = 'destination-in'; c.fillStyle = fade; c.fillRect(0, 0, light.width, light.height);
    ctx.globalAlpha = 1; ctx.drawImage(light, 0, 0, W, H);
  }
  const burst = (x, many) => { if (fire) for (let i = 0; i < many; i++) sparks.push({ x: x + (Math.random() - .5) * 12, y: -2 - Math.random() * 8, vx: (Math.random() - .6) * 22, vy: -14 - Math.random() * 26, r: .6 + Math.random() * .8, t: 0, long: .7 + Math.random() * .9 }); };
  return {
    measure,
    // reach: how far the steps go. While she plays with the pointer she is somewhere else.
    tick(dt, reach, asleep) {
      if (!w) return;
      if (fire) { clock += dt; if (!asleep) left = .1; for (const s of sparks) { s.t += dt; s.x += s.vx * dt + Math.sin(clock * 5 + s.r * 9) * 5 * dt; s.y += s.vy * dt; s.vy *= 1 - .7 * dt; } sparks = sparks.filter(s => s.t < s.long); }
      if (reach !== seen) { seen = reach; left = LIFE + .1; }
      for (const p of prints) {
        const on = p.x < reach - 2;
        if (on && p.t < LIFE) { p.t = Math.min(LIFE, p.t + dt); left = Math.max(left, .1); } else if (!on && p.t > 0) { p.t = Math.max(0, Math.min(p.t, .3) - dt * 1.2); left = .1; }
      }
      for (const p of loose) p.t += dt; loose = loose.filter(p => p.t < 3.4); if (loose.length) left = .1;
      if (left > 0) { left -= dt; draw(); }
    },
    // Steps off the way: they fade.
    drop(x, to) { loose.push({ x, y: loose.length % 2 ? 4.6 : .8, t: .01, to }); if (loose.length > 60) loose.shift(); burst(x, 3); },
    land(x) { burst(x, 9); },
  };
};
