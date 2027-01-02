// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Water on the ice, for the style wet (events.js): the ice melts. Puddles stand on the line of the tour and on the rows of "How long a
// copy stays on ice", and the icicles drip on the row below. The small fox makes waves and rings where she steps, she splashes
// where she runs and lands, and with a wet coat she shakes herself dry. CFWater is the water itself, for the buttons, too
// (dew.js). CFOver.water() is the water of one drawing. trail.js and stairs.js ask it for the same things as the snow (dust.js).
const CFWater = (() => {
  const { clamp } = CFSnow, ROUND = 7 /* a little more than a full circle */, FALL = 26, GAP = 2, SPEED = 74, light = a => `rgb(220 238 255/${a})`;
  /* A puddle: its middle, half of its width, half of its depth as it's seen. flat: it stands on the edge of a button and is seen from the side. Its surface is a row of points on springs, so a wave runs to
     the edge and comes back. rings are what a drop draws on it. */
  const pool = (x, y, wide, deep, flat) => {
    const many = Math.max(6, Math.round(2 * wide / GAP)), high = new Float32Array(many + 1), fast = new Float32Array(many + 1); let rings = [], moves = 0, level = 1;
    const rim = (i, to) => { const u = 2 * i / many - 1, out = Math.sqrt(Math.max(0, 1 - u * u)); return [x + u * wide * (.8 + .2 * level), flat && to > 0 ? y + .4 : y + to * out ** (flat ? 1.3 : 1) * deep - high[i] * (to < 0 ? 1 : .55) * Math.min(1, out * 2.2)]; };
    return {
      x, y, wide, holds: at => Math.abs(at - x) < wide * .96, get busy() { return moves > 0; },
      hit(at, force, ring = true) {
        const i = clamp(Math.round((at - x + wide) / GAP), 1, many - 1); for (let k = -2; k <= 2; k++) if (fast[i + k] !== undefined) fast[i + k] -= force * 60 / (1 + k * k); moves = 2.6;
        if (ring && rings.length < 9) rings.push({ x: at, y: y + Math.random() * deep * .7 - deep * .2, r: 1.2, a: Math.min(1, .5 + force * .5) }); level = Math.max(.72, level - force * .025);
      },
      tick(dt) {
        if (level < 1) level = Math.min(1, level + dt / 30); if (moves <= 0) return false; moves -= dt;
        for (let left = dt; left > 0; left -= .012) { const step = Math.min(left, .012), pull = (SPEED / GAP) ** 2; for (let i = 0; i <= many; i++) fast[i] += (((high[i - 1] ?? high[i]) + (high[i + 1] ?? high[i]) - 2 * high[i]) * pull - high[i] * 90 - fast[i] * 2.4) * step; for (let i = 0; i <= many; i++) high[i] = clamp(high[i] + fast[i] * step, -2.4, 4.6); }
        rings = rings.filter(ring => { ring.r += 30 * dt; ring.a -= dt * 1.15; return ring.a > 0; }); if (moves <= 0) { high.fill(0); fast.fill(0); rings = []; } return true;
      },
      // The water itself. On the pale ice it's shallow and light, so her blue steps are seen in it, and a dark rim shows where it begins. On a button it's darker, like the glass.
      draw(c) {
        const body = new Path2D(); for (let i = 0; i <= many; i++) body[i ? 'lineTo' : 'moveTo'](...rim(i, -1)); for (let i = many; i >= 0; i--) body.lineTo(...rim(i, 1)); body.closePath();
        const g = c.createLinearGradient(0, y - deep - 1, 0, y + (flat ? 1 : deep)); (flat ? ['120 172 232/.62', '38 82 150/.66', '150 196 246/.5'] : ['112 172 236/.8', '138 194 246/.8', '186 224 255/.85']).forEach((tone, i) => g.addColorStop([0, .38, 1][i], `rgb(${tone})`)); c.fillStyle = g; c.fill(body);
        if (!flat) { c.strokeStyle = 'rgb(20 78 162/.6)'; c.lineWidth = 1.2; c.stroke(body); }
      },
      // Its surface: the rings, the sky in it, and the light on its edges
      shine(c) {
        const edge = to => { c.beginPath(); for (let i = 0; i <= many; i++) c.lineTo(...rim(i, to)); };
        if (flat) { edge(-1); c.lineWidth = .9; c.strokeStyle = light(.9); return c.stroke(); }
        c.save(); edge(-1); for (let i = many; i >= 0; i--) c.lineTo(...rim(i, 1)); c.clip(); c.lineWidth = .9;
        for (const { x, y, r, a } of rings) for (const [far, k] of [[r, 1], [r - 4.5, .55]]) if (far > 0) { c.strokeStyle = light(a * k); c.beginPath(); c.ellipse(x, y, far, far * .3, 0, 0, ROUND); c.stroke(); }
        c.fillStyle = light(.2); c.beginPath(); c.ellipse(x - wide * .3, y - deep * .34 - high[many >> 2] * .6, wide * .42, deep * .24, 0, 0, ROUND); c.fill(); c.restore();
        edge(-1); c.lineWidth = .7; c.strokeStyle = light(.42); c.stroke(); edge(1); c.lineWidth = 1; c.strokeStyle = light(.85); c.stroke();
      },
    };
  };
  // Drops in the air. ends(drop): called when one has fallen to its floor, and says if it's gone.
  const spray = () => {
    let all = [];
    return {
      get any() { return !!all[0]; }, clear() { all = []; }, add(drop) { if (all.length < 140) all.push({ vx: 0, vy: 0, r: .6 + Math.random() * .8, t: 1.6, ...drop }); },
      // many may be less than one: then it's a chance.
      burst(x, y, v, many, high, floor) { for (many += Math.random(); many >= 1; many--) this.add({ x: x + Math.random() * 6 - 3, y, vx: v * (.25 + Math.random() * .75) + (Math.random() - .5) * (30 + high * .7), vy: -high * (.35 + Math.random() * .65), floor: floor + Math.random() * 5 - 1.5 }); },
      tick(dt, ends) { all = all.filter(d => { d.vy += 430 * dt; d.x += d.vx * dt; d.y += d.vy * dt; if (d.y >= d.floor && d.vy > 0 && ends(d)) return false; return (d.t -= dt) > 0; }); },
      draw(c) { for (const { x, y, vx, vy, r, t } of all) { const long = clamp(Math.hypot(vx, vy) / 170, 0, 1.3); c.globalAlpha = clamp(t * 5); c.fillStyle = '#7fb4ec'; c.beginPath(); c.ellipse(x, y, r * (1 + long), r, Math.atan2(vy, vx), 0, ROUND); c.fill(); c.fillStyle = '#fff'; c.beginPath(); c.arc(x - r * .3, y - r * .35, r * .42, 0, ROUND); c.fill(); } c.globalAlpha = 1; },
    };
  };
  // Her coat gets wet in the water, and she shakes it out. It drips for a while, too.
  const coat = drops => {
    let wet = 0;
    return {
      get wet() { return wet; }, soak(more) { wet = Math.min(1, wet + more); },
      tick(dt, x, y, { shake }) {
        if (wet < .03) return; const many = shake > .5 ? 120 * dt * wet : dt * wet * 1.6;
        for (let left = many + Math.random(); left >= 1; left--) { const to = Math.random() * 2 - 1; drops.add({ x: x + to * 15, y: y - 7 - Math.random() * 15 * +(shake > .5), vx: shake > .5 ? to * 120 : 0, vy: shake > .5 ? -70 * Math.random() - 14 : 0, floor: y + Math.random() * 5 - 1.5 }); }
        wet *= Math.exp(-dt * (shake > .5 ? 2.8 : .035));
      },
    };
  };
  // How hard she steps into it: harder when she runs, and much harder when she lands
  const force = ({ speed, lands }) => clamp(.16 + Math.abs(speed) / 420 + lands * .6, 0, 1.3);
  return { pool, spray, coat, force, light, FALL };
})();

(window.CFOver ||= {}).water = () => {
  const { clamp } = CFSnow, { pool, spray, coat, force, light, FALL } = CFWater, DEEP = 4.3;
  // tips: the ends of the icicles, each with the drop that grows on it. runs: the water on its way down there. next: until the next one starts.
  // at, turn: her row, and where she looks
  let blocks = [], pools = [], tips = [], runs = [], next = 1, licked = 0, at = 0, turn = 1;
  const drops = spray(), fur = coat(drops);
  const under = (row, x) => pools[row]?.find(one => one.holds(x));
  const splash = (row, x, v, force, high) => {
    const it = under(row, x), { y, x0, e } = blocks[row]; if (x < x0 + 3 || x > e - 3) return;
    if (it) { it.hit(x, force); drops.burst(x, y - 1, v, .8 + force * 4.4, high, y); fur.soak(force * .05); } else drops.burst(x, y, v, .5 + force * 2.4, high * .7, y);
  };
  // A drop has come down: in a puddle it makes a ring, on the ice it breaks, and beside it it falls on.
  function ends(d) {
    const row = blocks.findIndex(({ x0, e, y }) => Math.abs(d.y - y) < 14 && d.x > x0 && d.x < e); if (row < 0) { d.floor = Infinity; d.t = Math.min(d.t, .35); return false; }
    const it = under(row, d.x); if (it) it.hit(d.x, d.falls ? .5 : .1); if (d.falls) drops.burst(d.x, blocks[row].y - 1, 0, 3, 46, blocks[row].y); return true;
  }
  const drop = (c, x, y, wide, high) => { c.fillStyle = '#8fc0f2'; c.beginPath(); c.ellipse(x, y, wide, high, 0, 0, 7); c.fill(); c.fillStyle = '#fff'; c.beginPath(); c.arc(x - .38, y - high * .28, .3 + wide * .13, 0, 7); c.fill(); };
  return {
    // The water moves on when she sleeps. likes: what she may do where she stands (the acts are below): she plays only in a puddle, and next to one
    // she drinks. wants: what she does before anything else
    flows: true, likes: x => x === undefined ? ['paddle', 'plop', 'fuss', 'drink'] : [...under(at, x) ? ['paddle', 'plop', 'plop'] : [], 'fuss', ...under(at, x + turn * 21) ? ['drink', 'drink'] : []], wants: rested => rested > .5 && fur.wet > .42 ? 'dry' : '',
    // All ice is wet now. The youngest has nearly gone, and the oldest only begins to melt.
    ice: age => ({ age: .06 + age * .38, years: age, wet: true, pools: [] }),
    lay(list) {
      blocks = list; pools = blocks.map(({ pools, y }) => pools.map(([x, wide]) => pool(x, y + .6, wide * 1.55, DEEP))); runs = [];
      tips = blocks.flatMap(({ tips }, row) => tips.map(([x, y]) => ({ x, y, row, size: 0 })));
    },
    below(c) { for (const row of pools) for (const one of row) one.draw(c); },
    above(c) {
      for (const row of pools) for (const one of row) one.shine(c);
      for (const { x, y, from } of runs) {
        const at = x + Math.sin(y / 5) * .9, long = Math.min(15, y - from), g = c.createLinearGradient(0, y - long, 0, y); g.addColorStop(0, light(0)); g.addColorStop(1, light(.5));
        c.fillStyle = g; c.fillRect(at - .5, y - long, 1, long); drop(c, at, y, 1.15, 1.7);
      }
      for (const { x, y, size } of tips) if (size) drop(c, x, y + size * 1.4, .5 + size * .95, .6 + size * 1.35);
      drops.draw(c);
    },
    tick(dt) {
      let busy = drops.any; for (const row of pools) for (const one of row) if (one.tick(dt)) busy = true;
      if (tips[0] && (next -= dt) < 0) { const tip = tips[Math.floor(Math.random() ** 1.5 * tips.length)], from = blocks[tip.row].lip(tip.x); if (!tip.size && !runs.some(run => run.tip === tip)) runs.push({ x: tip.x, y: from, from, v: 7 + Math.random() * 9, tip }); next = 9 / (tips.length + 6) + Math.random() * 1.1; }
      runs = runs.filter(run => { busy = true; run.v += 26 * dt; run.y += run.v * dt; if (run.y < run.tip.y - 1) return true; run.tip.size = .3; });
      for (const tip of tips) if (tip.size) {
        busy = true; tip.size += dt / 2.2; if (tip.size < 1) continue; tip.size = 0;
        const to = blocks.find(({ x0, e, y }, i) => i > tip.row && tip.x > x0 && tip.x < e); drops.add({ x: tip.x, y: tip.y + 1.5, r: 1.35, falls: true, t: to ? 2 : .5, floor: to ? to.y : tip.y + FALL });
      }
      drops.tick(dt, ends); return busy;
    },
    kick(row, x, v, many) { splash(row, x, v * .8, Math.min(1.4, many * .5), 40 + Math.abs(v) * .25); },
    // Told in each picture where she touches the ground, and what she does there (pup.js). x: where she is.
    feel(row, touches, dt, how, x) {
      const block = blocks[row]; at = row; turn = how.dir; if (!block || !dt) return; const { fresh, slides, speed, tongue, dir, lands } = how, fast = Math.abs(speed);
      for (const [paw] of fresh) splash(row, paw, -speed * .25, force(how), 34 + fast * .22 + lands * 105);
      // Where she slides through a puddle, she pushes a wave along.
      for (const [paw, slip] of slides) if (under(row, paw)) { under(row, paw).hit(paw + Math.sign(slip) * 4, .1 + fast * dt * .02, Math.random() < dt * 9); drops.burst(paw + Math.sign(slip) * 6, block.y - 1, speed * .7, fast * dt * .13, 26 + fast * .2, block.y); fur.soak(dt * .12); }
      if (touches[0]?.[2] === 'all' && under(row, x)) fur.soak(dt * .2);
      // She drinks.
      if (tongue && touches[0] && (licked -= dt) < 0) { licked = .28; under(row, x + dir * 21)?.hit(x + dir * 21, .22); }
      fur.tick(dt, x, block.y, how);
    },
  };
};
// What she does in it: she splashes with a paw, jumps into it, drinks, shakes the water off one paw after the other, and then out of her coat.
(CFPup.more ||= {}).water = poses => {
  Object.assign(poses, { high: { ...poses.left, neck: -8, head: 14, fn: -58, fn2: 92, fnp: -30 }, high2: { ...poses.right, neck: -8, head: 14, ff: -66, ff2: 94, ffp: -30 } });
  return {
    paddle: [['mirror', .5, { prick: 1 }], ...[1, 2, 3, 4].flatMap(() => [['tap', .15], ['paw', .14]]), ['mirror', .6, { prick: 1, wag: 1 }], ['sit', .9, { face: 1, wag: 1 }]],
    plop: [['mirror', .4, { prick: 1 }], ['crouch', .2, { shake: .15 }], ['leap', .36, { hop: 19 }], ['land', .13], ['crouch', .1], ['leap', .32, { hop: 15, back: 1 }], ['land', .12, { back: 1 }], ['sit', .8, { face: 1, wag: 2 }]],
    fuss: [['mirror', .4], ...['high', 'high2', 'high', 'high2'].flatMap(name => [[name, .16], [name, .24, { shake: .45 }], ['stand', .1]]), ['sit', .9, { face: 1 }]],
    drink: [['mirror', .4], ...[1, 2, 3, 4, 5].flatMap(() => [['lick', .15, { tongue: 1 }], ['licked', .15, { tongue: 1 }]]), ['watch', .4, { prick: 1 }], ['sit', .9, { face: 1, tongue: 1 }]],
    dry: [['crouch', .16], ['stand', 1.05, { shake: 1 }], ['stand', .2], ['stretch', .5, { shake: .3 }], ['sit', .8, { face: 1, wag: 1 }]],
  };
};
