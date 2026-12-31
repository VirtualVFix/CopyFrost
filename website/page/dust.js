// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// A little snow on the ice, for the style light-snow (events.js): it lies on the line of the tour and on the rows of "How long a copy
// stays on ice", thick in some places and thin in others. The small fox treads it away, so the clear ice shows under her steps. It
// flies where she runs, she pushes it along where she slides, and what she carries in her fur flies off when she shakes herself.
// CFOver() is the snow of one drawing. trail.js and stairs.js ask it for the same things as the water (water.js).
window.CFOver = () => {
  const { clamp, rnd, wave, sheet } = CFSnow, R = 9, light = a => `rgb(238 246 255/${a})`;
  let blocks = [], W = 0, H = 0, sharp = 1, ox = 0, oy = 0, snow, work, pit, bank;
  // flakes fly. heaps lie in front of where she has stopped, and push is what lies before her paws now. hollow: where she lies or has lain.
  // coat: how much snow is in her fur. way: where she went last, last: where each paw was.
  let flakes = [], heaps = [], hollow = null, coat = 0, push = 0, way = 1, last = {};

  // The snow on one block. up and lip are the edges of the ice behind her and in front of her (ice-looks.js).
  function lay(c, { x0, e, y, up, lip }) {
    const at = x0 * 2.3 + y * 1.9, ends = x => Math.sqrt(clamp(Math.min(x - x0 - 2, e - 2 - x) / 12)), thick = x => clamp(wave((x + at) / 27) * 1.9 - .55), back = [], front = [];
    for (let x = x0 + 2; x <= e - 2; x++) {
      const t = thick(x), high = (.2 + t * 1.9 + wave((x + at) / 4.3) * .5 * t) * ends(x);
      back.push([x, up(x) - high]); front.push([x, up(x) + (lip(x) + 1.4 - up(x)) * clamp(.06 + t ** .7 * .9 + (wave((x + at) / 6) - .5) * .24) * ends(x) + .7]);
    }
    const shape = new Path2D(); [...back, ...front.slice().reverse()].forEach(([x, y], i) => shape[i ? 'lineTo' : 'moveTo'](x, y)); shape.closePath();
    const g = c.createLinearGradient(0, y - 8, 0, y + 9); g.addColorStop(0, '#fff'); g.addColorStop(.5, '#e6f0fd'); g.addColorStop(1, '#b9d1f0');
    c.save(); c.shadowColor = 'rgb(4 20 62/.7)'; c.shadowBlur = 2.5 * sharp; c.shadowOffsetY = 1.2 * sharp; c.fillStyle = g; c.globalAlpha = .95; c.fill(shape); c.restore();
    // Single flakes lie on the clear places, and some have fallen on the front.
    for (let i = 0; i < (e - x0) * 1.9; i++) {
      const x = x0 + 4 + rnd(i + at) * (e - x0 - 8), over = rnd(i + at + .3), spot = i % 7 ? up(x) + over * (lip(x) - up(x)) : lip(x) + over * 5;
      c.fillStyle = rnd(i + .7) > .3 ? light(.5 + over * .4) : 'rgb(120 160 218/.55)'; c.beginPath(); c.arc(x, spot, .35 + rnd(i + at + .6) * .5, 0, 7); c.fill();
    }
  }
  // Where a paw has been there's no snow, and what lay there is a small bank around it.
  const stamp = tones => sheet(2 * R, 2 * R, sharp, c => { c.translate(R, R); c.scale(1, .74); const g = c.createRadialGradient(0, 0, 0, 0, 0, R); for (const [at, a] of tones) g.addColorStop(at, `rgb(255 255 255/${a})`); c.fillStyle = g; c.beginPath(); for (let i = 0; i < 24; i++) { const r = R * (.86 + rnd(i * 1.7) * .14); c.lineTo(Math.cos(i * Math.PI / 12) * r, Math.sin(i * Math.PI / 12) * r); } c.fill(); });

  const fly = (x, y, row, more) => { if (flakes.length < 160) flakes.push({ x, y, floor: blocks[row].y - 3 + Math.random() * 7, ends: [blocks[row].x0 + 2, blocks[row].e - 2], vx: 0, vy: 0, r: .5 + Math.random() * .8, t: .7 + Math.random() * .6, ...more }); };
  // many may be less than one: then it's a chance. v: the snow flies on with her.
  const throws = (row, x, v, many, high = 60, y = blocks[row].y) => { for (many += Math.random(); many >= 1; many--) fly(x + Math.random() * 6 - 3, y - Math.random() * 3, row, { vx: v * (.3 + Math.random() * .7) + Math.random() * 46 - 23, vy: -14 - Math.random() * high }); };
  const heap = (row, x, size) => { heaps.push({ row, x: clamp(x, blocks[row].x0 + 8, blocks[row].e - 8), size, t: 1 }); if (heaps.length > 8) heaps.shift(); };

  return {
    // What she likes to do in it (the acts are below), and what she does before anything else
    likes: () => ['catch', 'sneeze', 'sweep'], wants: rested => rested > .4 && coat > .6 ? 'dust' : '', ice: () => ({}),
    lay(list, w, h, fine, left, top) {
      [blocks, W, H, sharp, ox, oy] = [list, w, h, fine, left, top]; hollow = null; heaps = []; flakes = [];
      snow = sheet(W, H, sharp, c => { c.translate(ox, oy); for (const block of blocks) lay(c, block); }); work = sheet(W, H, sharp, () => {});
      pit = stamp([[0, 1], [.66, .97], [1, 0]]); bank = stamp([[0, .95], [.8, .9], [1, 0]]);
    },
    // steps(put): calls put(x, y, a) for each of her steps. lines: where she has slid, dx and dy to the right and down from their own zero.
    below(c, steps, lines, dx, dy) {
      const g = work.getContext('2d'), all = []; steps((x, y, a) => all.push([x, y, a]));
      g.setTransform(1, 0, 0, 1, 0, 0); g.globalCompositeOperation = 'copy'; g.globalAlpha = 1; g.drawImage(snow, 0, 0); g.setTransform(sharp, 0, 0, sharp, ox * sharp, oy * sharp);
      const put = (one, x, y, a, wide, high) => { g.globalAlpha = a; g.drawImage(one, x - wide, y - high, 2 * wide, 2 * high); }, slid = (one, l, a, wide, high) => { for (let x = Math.min(l.a, l.b), end = Math.max(l.a, l.b); x < end + 5; x += 5) { const r = rnd(Math.round(x / 5)); put(one, Math.min(x, end) + dx, l.y + dy + 2.4 + r, clamp(l.hard * (1 - l.t) * 1.5) * a, wide * (.9 + r * .2), high * (.86 + r * .3)); } };
      g.globalCompositeOperation = 'source-over'; for (const [x, y, a] of all) put(bank, x, y + .5, a * .55, R * 1.06, R * .74); for (const l of lines) slid(bank, l, .5, R * .9, R * .8);
      if (hollow) put(bank, hollow.x, hollow.y + 1.2, hollow.a, hollow.half * 1.35, 8.2);
      g.globalCompositeOperation = 'destination-out'; for (const [x, y, a] of all) { const r = rnd(Math.round(x)); put(pit, x + r - .5, y, a, R * (.9 + r * .16), R * (.56 + r * .1)); } for (const l of lines) slid(pit, l, 1, R * .8, R * .62); if (hollow) put(pit, hollow.x, hollow.y + .4, hollow.a, hollow.half * 1.1, 6.6);
      c.drawImage(work, -ox, -oy, W, H);
      for (const { row, x, size, t } of heaps) {
        const y = blocks[row].y + 4.4, wide = 5 + size * 6, high = 2 + size * 4.6, shade = c.createLinearGradient(0, y - high, 0, y + 1.5); shade.addColorStop(0, '#fff'); shade.addColorStop(1, '#b4cdee');
        c.globalAlpha = clamp(t * 3); c.fillStyle = shade; c.beginPath(); c.moveTo(x - wide, y); c.bezierCurveTo(x - wide * .5, y - high * .5, x - wide * .4, y - high * 1.2, x, y - high); c.bezierCurveTo(x + wide * .5, y - high * .9, x + wide * .5, y - high * .3, x + wide, y); c.quadraticCurveTo(x, y + 2.6, x - wide, y); c.fill();
      }
      c.globalAlpha = 1;
    },
    above(c) { c.fillStyle = '#fff'; for (const f of flakes) { c.globalAlpha = clamp(f.t * 4) * .95; c.beginPath(); c.arc(f.x, f.y, f.r, 0, 7); c.fill(); } c.globalAlpha = 1; },
    tick(dt) {
      const busy = flakes[0] || heaps[0] || hollow; if (!busy) return false;
      flakes = flakes.filter(f => { f.vy += 250 * dt; f.vx *= 1 - 1.6 * dt; f.x += f.vx * dt; f.y += f.vy * dt; if (f.y > f.floor && f.vy > 0 && f.x > f.ends[0] && f.x < f.ends[1]) { f.y = f.floor; f.vy = f.vx = 0; f.t = Math.min(f.t, .5); } return (f.t -= dt) > 0; });
      // New snow covers it after a while.
      heaps = heaps.filter(one => (one.t -= dt / 12) > 0); if (hollow && !hollow.lies && (hollow.a -= dt / 9) <= 0) hollow = null; return true;
    },
    kick(row, x, v, many) { throws(row, x, v, many * .8); },
    // Told in each picture where she touches the ground, and what she does there (pup.js). x: where she is.
    feel(row, touches, dt, { fresh, speed, shake, wag, dir, lands }, x) {
      const block = blocks[row]; if (!block || !dt) return; const on = at => at > block.x0 + 2 && at < block.e - 2;
      for (const [at] of fresh) if (on(at)) throws(row, at, -speed * .3, .7 + Math.abs(speed) / 90 + lands * 2.4, 26 + Math.abs(speed) * .12 + lands * 34);
      // Paws that move while they're on the ground push the snow along. Where she stops, it stays as a small heap.
      let slides = false; for (const [at, , id] of touches) { const slip = id in last ? at - last[id] : 0; if (Math.abs(slip) > 45 * dt && Math.abs(slip) < 30 && on(at)) slides = true; } last = Object.fromEntries(touches.map(([at, , id]) => [id, at]));
      if (slides) push = Math.min(1, push + Math.abs(speed) * dt / 110); else if (push && Math.abs(speed) < 14) { if (push > .3 && on(x)) heap(row, x + way * 19, push); push = 0; } if (Math.abs(speed) > 14) way = Math.sign(speed);
      const lying = touches[0]?.[2] === 'all' && touches[0];
      if (lying && on(x)) { if (!hollow?.lies) hollow = { a: hollow?.a || 0, lies: true }; Object.assign(hollow, { x: lying[0], y: block.y, half: lying[1], a: Math.min(1, hollow.a + dt * 2.5) }); coat = Math.min(1, coat + dt * .4); } else if (hollow) hollow.lies = false;
      if (shake > .5 && coat > .04) { for (let many = 90 * dt * coat + Math.random(); many >= 1; many--) { const to = Math.random() * 2 - 1; fly(x + to * 15, block.y - 8 - Math.random() * 14, row, { vx: to * 95, vy: -50 * Math.random() - 12 }); } coat *= Math.exp(-dt * 2.6); }
      // Her tail sweeps it away behind her.
      if (wag > .9 && touches[0] && Math.random() < dt * 9) throws(row, x - dir * 20, -dir * 46, 1.5, 34);
    },
  };
};
// What she does in it: she jumps for a flake and eats it, gets some of it into her nose, sweeps it with her tail, and shakes it out of her fur.
CFPup.more = poses => {
  Object.assign(poses, { snap: { ...poses.leap, root: -30, neck: -22, head: -20, jaw: 22 }, gasp: { ...poses.stand, neck: -34, head: -26, jaw: 10, earn: 16, earf: 18 }, achoo: { ...poses.crouch, neck: 52, head: 4, jaw: 14, earn: 18, earf: 20 } });
  return {
    catch: [['watch', .5, { prick: 1 }], ['gaze', .5, { prick: 1 }], ['crouch', .16], ['snap', .34, { hop: 17 }], ['land', .1], ['licked', .16, { tongue: 1 }], ['mirror', .14], ['licked', .16, { tongue: 1 }], ['sit', 1, { face: 1, wag: 1 }]],
    sneeze: [['sniff', .8], ['gasp', .32, { shut: 1 }], ['stand', .12, { shut: 1 }], ['gasp', .36, { shut: 1 }], ['achoo', .16, { shut: 1, shake: .6 }], ['stand', .4, { shake: .7 }], ['sit', .9, { face: 1 }]],
    sweep: [['sit', .4, { face: 1 }], ['sit', 1.9, { face: 1, wag: 2.4 }], ['watch', .3, { prick: 1 }]],
    dust: [['crouch', .14], ['stand', .85, { shake: 1 }], ['stand', .15], ['sit', .7, { face: 1 }]],
  };
};
