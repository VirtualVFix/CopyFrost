// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// "How long a copy stays on ice": snow lies on the blocks of ice, and the small fox uses them as stairs. She comes out of the snow
// on the shortest block and goes down to the last one. Then she follows the pointer or a touch: a step up or down leads around
// the end of the block above, as on real stairs, and near the pointer she hunts it (pup.js). After a while she's tired and goes to
// sleep, and only her last steps stay in the snow.
{
  const { clamp, rnd, wave, sheet, print, grain } = CFSnow, list = document.querySelector('.ice'), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const UP = 22, DOWN = 8, LEFT = 8, SIZE = 1.35, STEP = 8.8 * SIZE; // the canvas reaches so far over the list, under it and past its left edge
  const KEEP = 20, STAMINA = 12; // so many prints stay (her first walk down leaves that many), and so many seconds she goes after the pointer
  const way = Object.assign(document.createElement('i'), { className: 'stairs' }), canvas = document.createElement('canvas'), ctx = canvas.getContext('2d');
  way.setAttribute('aria-hidden', 'true'); way.append(canvas); list.append(way);
  let rows = [], snow = null, w = 0, h = 0, sharp = 1, key = '', left = 0, row = 0, want = null, plan = [], came = false, count = 0, trod = null;

  // Where the blocks lie: they are drawn by the style sheet (::after), in the last column of a row.
  function measure() {
    w = list.clientWidth; h = list.clientHeight; sharp = Math.min(3, devicePixelRatio || 1);
    const screen = document.documentElement.clientWidth - list.getBoundingClientRect().left, old = rows;
    const next = [...list.querySelectorAll(':scope>div')].map((box, i) => {
      const own = getComputedStyle(box), ice = getComputedStyle(box, '::after'), px = text => text.split(' ').map(parseFloat), cols = px(own.gridTemplateColumns), lines = px(own.gridTemplateRows), wide = cols.length > 2;
      const x0 = wide ? w - cols[2] : 0, x1 = Math.min(x0 + parseFloat(ice.width), screen + 20), y = box.offsetTop + parseFloat(own.paddingTop) + (wide ? 0 : lines[0] + parseFloat(own.rowGap));
      return { x0, x1, y, lo: x0 + 15, hi: Math.min(x1 - 11, screen - 30), steps: old[i]?.steps || {}, marks: old[i]?.marks || [] };
    });
    const is = [w, h, sharp, ...next.flatMap(r => [r.x0, r.x1, r.y])].map(Math.round).join();
    if (is === key || !w) return;
    // Another size: the steps would lie somewhere else.
    if (key) for (const r of next) { r.steps = {}; r.marks = []; }
    key = is; rows = next; const W = Math.max(...rows.map(r => r.x1)) + LEFT + 6, H = h + UP + DOWN;
    Object.assign(canvas.style, { left: -LEFT + 'px', top: -UP + 'px', width: W + 'px', height: H + 'px' });
    canvas.width = Math.ceil(W * sharp); canvas.height = Math.ceil(H * sharp);
    snow = sheet(W, H, sharp, c => { c.translate(LEFT, UP); for (const r of rows) cover(c, r); });
    draw(); pup.measure(); zone();
    if (came) pup.place(clamp(pup.x, rows[row].lo, rows[row].hi), rows[row].y);
  }
  // The snow on one block: a soft top, and a lower edge that hangs over the ice.
  function cover(c, { x0, x1, y }) {
    const from = x0 - 4, to = x1 + 4.5, at = y * 3.7, round = x => { const e = clamp(Math.min(x - from, to - x) / 9); return 1 - Math.sqrt(1 - (1 - e) ** 2); };
    const top = x => y - 5.4 - wave((x + at) / 23) * 4 - wave((x + at) / 6) * .8 + round(x) * 9, low = x => y + 6 + wave((x + at) / 11 + 70) ** 2 * 11 + wave((x + at) / 4.3) * .8 - round(x) * 5;
    c.beginPath(); c.moveTo(from, y + 3.6);
    for (let x = from; x <= to; x += 1.2) c.lineTo(x, top(x)); c.lineTo(to, y + 3.6); for (let x = to; x >= from; x -= 1.2) c.lineTo(x, Math.max(low(x), y + 3.6));
    c.closePath();
    const g = c.createLinearGradient(0, y - 9, 0, y + 17); g.addColorStop(0, '#fff'); g.addColorStop(.42, '#eef5ff'); g.addColorStop(.72, '#cfe1f9'); g.addColorStop(1, '#a3c3ec');
    c.save(); c.shadowColor = 'rgb(14 48 120/.6)'; c.shadowBlur = 5 * sharp; c.shadowOffsetY = 2 * sharp; c.fillStyle = g; c.fill(); c.restore();
    c.save(); c.clip(); grain(c, from, y - 8, to - from, 22, (to - from) * 1.3); c.restore();
  }
  function draw() {
    const W = canvas.width / sharp, H = canvas.height / sharp;
    ctx.setTransform(sharp, 0, 0, sharp, 0, 0); ctx.clearRect(0, 0, W, H); ctx.drawImage(snow, 0, 0, W, H); ctx.translate(LEFT, UP);
    for (const r of rows) {
      // Where she dived there's a hollow.
      for (const { x, hole, gone = 0 } of r.marks) if (hole) { ctx.globalAlpha = 1 - gone; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.ellipse(x, r.y + 2.4, 11, 4.6, 0, 0, 7); ctx.fill(); ctx.fillStyle = '#7fa0d2'; ctx.beginPath(); ctx.ellipse(x, r.y + 1.6, 8.6, 3, 0, 0, 7); ctx.fill(); ctx.fillStyle = '#5577b0'; ctx.beginPath(); ctx.ellipse(x, r.y + 1, 7, 1.9, 0, 0, 7); ctx.fill(); ctx.globalAlpha = 1; }
      for (const { x, to, hole, gone = 0 } of r.marks) if (!hole) { print(ctx, x, r.y - 1.8, SIZE * 1.14, 9, 1 - gone, to); print(ctx, x + to, r.y + 4, SIZE * 1.14, 9, 1 - gone, to); }
      for (const i in r.steps) { const { t, to, gone = 0 } = r.steps[i]; print(ctx, r.x0 + i * STEP, r.y + (i % 2 ? 3.2 : -1.2), SIZE, t, clamp(t / .16) * (1 - gone), to); }
    }
  }
  // Fresh snow covers the oldest prints.
  const covered = (mark, dt) => { if (mark.n > count - KEEP) return false; left = 1; return (mark.gone = (mark.gone || 0) + dt / 1.5) >= 1; };
  const snowfield = {
    tick(dt) {
      for (const r of rows) {
        for (const i in r.steps) { const step = r.steps[i]; if (step.t < .3) { step.t += dt; left = 1; } if (covered(step, dt)) delete r.steps[i]; }
        r.marks = r.marks.filter(mark => !covered(mark, dt));
      }
      if (left) { left = 0; draw(); }
    },
    // The steps have fixed places, so the snow never turns to mush. The newest one decides which way it points.
    walk(x, to) {
      const r = rows[row], i = Math.round((x - to * 3 - r.x0) / STEP), at = r.x0 + i * STEP;
      if (at < r.x0 + 5 || at > r.x1 - 5 || r.steps[i] && r.steps[i] === trod && trod.to === to || r.marks.some(m => Math.abs(m.x - at) < (m.hole ? 13 : 7))) return;
      trod = r.steps[i] = { t: r.steps[i] ? .3 : .01, to, n: ++count }; left = 1;
    },
    land(x, hole) {
      const r = rows[row], near = hole ? 13 : 7; r.marks = r.marks.filter(m => Math.abs(m.x - x) > near + 3).slice(-5); r.marks.push({ x, hole, to: pup.to, n: ++count }); left = 1;
      for (const i in r.steps) if (Math.abs(r.x0 + i * STEP - x) < near) delete r.steps[i];
    },
  };
  const zone = () => { const r = rows[row]; pup.zone([r.x0 - 26, r.hi + 26, -44, 40]); };

  // Where to now? Asked while she has nothing else to do. spot: the pointer in the list, still: how long it hasn't moved.
  function guide(dt, spot, still) {
    if (spot && still < 1.5 && spot[0] > -20 && spot[1] > -30 && spot[1] < h + 30) {
      // The block whose snow is the nearest one below or around the pointer
      let to = 0; rows.forEach((r, i) => { if (Math.abs(spot[1] - r.y - 4) < Math.abs(spot[1] - rows[to].y - 4)) to = i; });
      const r = rows[to], x = clamp(spot[0], r.lo, r.hi), far = x - pup.x;
      plan = []; pup.hurry(true);
      // She stops a few steps before it, and then she hunts it.
      want = { to, x: to !== row || Math.abs(far) > 90 ? clamp(x - Math.sign(far || 1) * 52, r.lo, r.hi) : pup.x };
    } else if (!want) { pup.hurry(false); if (plan.length) want = plan.shift(); }
    if (!want) return;
    const r = rows[row];
    if (want.to === row) {
      if (Math.abs(want.x - pup.at) > 1) pup.go(want.x);
      else if (!pup.moving) { const { act } = want; want = null; if (act) pup.act(act); }
      return;
    }
    const down = want.to > row, next = rows[row + (down ? 1 : -1)], edge = down ? r.hi : clamp(next.hi + 34, r.lo, r.hi);
    if (Math.abs(pup.x - edge) > 1.5) return void (Math.abs(pup.at - edge) > 1 && pup.go(edge));
    row += down ? 1 : -1; zone(); pup.leap(down ? Math.min(edge + 36, next.hi) : next.hi - 3, next.y, down ? 22 : 36);
  }
  const asked = new URLSearchParams(location.search), pup = CFPup(way, { trail: snowfield, guide, stamina: STAMINA, rests: () => { want = null; plan = []; }, temper: asked.get('line') === 'fire' || asked.get('cursor') === 'chase' ? 'chase' : 'hunt' });

  // She comes when the stairs are in view, and rests while they're out of it.
  new IntersectionObserver(news => {
    const { isIntersecting: seen, intersectionRatio: much } = news.at(-1);
    if (!seen) return pup.hold(true);
    measure(); pup.hold(false);
    if (came || much < .6) return;
    came = true; pup.show(true); const last = rows.length - 1, at = i => rows[i].hi - (rows[i].hi - rows[i - 1].hi) * .45;
    if (calm.matches) { row = last; zone(); return pup.place(at(last), rows[last].y); }
    row = 0; zone(); pup.place((rows[0].lo + rows[0].hi) / 2, rows[0].y, true); pup.act('shake');
    plan = [{ to: 2, x: at(2), act: 'sniff' }, { to: last, x: at(last), act: 'greet' }];
  }, { threshold: [0, .6] }).observe(list);
  addEventListener('resize', () => { if (rows.length) measure(); });
}
