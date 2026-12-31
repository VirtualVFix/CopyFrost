// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// "How long a copy stays on ice": snow lies on the blocks of ice, and the small fox uses them as stairs. She comes out of the snow
// on the shortest block and goes down to the last one. Then she follows the pointer or a touch: a step up or down leads around
// the end of the block above, as on real stairs, and near the pointer she hunts it (pup.js). After a while she's tired and goes to
// sleep, and only her last steps stay in the snow. On ice there's no snow: she slides along a block to its end,
// looks down over the edge and hops to the next one. take.js says what lies there (data-line).
{
  const { clamp, sheet, print, cover } = CFSnow, list = document.querySelector('.ice'), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const { line = 'snow', chase } = document.documentElement.dataset, ice = line === 'ice' ? CFIce : null, slid = ice?.marks(() => [rows[row].x0, rows[row].x1]);
  // What lies on the ice, as in trail.js: a little snow or water
  const over = ice && document.documentElement.dataset.over ? window.CFOver?.() : null;
  const UP = 16, DOWN = 8, LEFT = 8, SIZE = 1, STEP = 8.8 * SIZE; // the canvas reaches so far over the list, under it and past its left edge
  const KEEP = 20, STAMINA = 12; // so many prints stay (her first walk down leaves that many), and so many seconds she goes after the pointer
  const way = Object.assign(document.createElement('i'), { className: 'stairs' }), canvas = document.createElement('canvas'), ctx = canvas.getContext('2d');
  way.setAttribute('aria-hidden', 'true'); way.append(canvas); list.append(way);
  // The ice doesn't end in a straight line, so it's drawn whole, behind the words.
  const bed = ice ? Object.assign(document.createElement('canvas'), { className: 'bed' }) : null; if (bed) list.append(bed);
  let rows = [], snow = null, w = 0, h = 0, sharp = 1, key = '', left = 0, row = 0, want = null, plan = [], came = false, count = 0, trod = null, lamp, looked;

  // Where the blocks lie: each row of the list is one.
  function measure() {
    w = list.clientWidth; h = list.clientHeight; sharp = Math.min(3, devicePixelRatio || 1);
    const screen = document.documentElement.clientWidth - list.getBoundingClientRect().left, old = rows;
    const next = [...list.querySelectorAll(':scope>div')].map((box, i) => {
      const x0 = box.offsetLeft, x1 = Math.min(x0 + box.offsetWidth, screen + 20), y = box.offsetTop + box.clientTop;
      return { x0, x1, y, lo: x0 + 15, hi: Math.min(x1 - (ice ? 5 : 11), screen - 30), steps: old[i]?.steps || {}, marks: old[i]?.marks || [], words: [...box.children], down: box.offsetHeight - box.clientTop - (i ? 0 : 16), wet: !i, open: x0 + box.offsetWidth > screen };
    });
    const is = [w, h, sharp, ...next.flatMap(r => [r.x0, r.x1, r.y])].map(Math.round).join();
    if (is === key || !w) return;
    // Another size: the steps would lie somewhere else.
    if (key) for (const r of next) { r.steps = {}; r.marks = []; }
    key = is; rows = next; const W = Math.max(...rows.map(r => r.x1)) + LEFT + 6, H = h + UP + DOWN;
    for (const it of [canvas, bed]) if (it) { Object.assign(it.style, { left: -LEFT + 'px', top: -UP + 'px', width: W + 'px', height: H + 'px' }); it.width = Math.ceil(W * sharp); it.height = Math.ceil(H * sharp); }
    if (ice) {
      // The shorter a row keeps a copy, the more its ice has melted.
      const c = bed.getContext('2d'); c.scale(sharp, sharp); c.translate(LEFT, UP); lamp = ice.lamps(SIZE, sharp);
      const blocks = rows.map((r, i) => { const block = { ...r, age: i / (rows.length - 1), words: r.words.map(word => [word.offsetLeft, word.offsetLeft + word.offsetWidth]) }; Object.assign(block, over?.ice(block.age)); return Object.assign(block, CFLooks.draw(c, block)); });
      over?.lay(blocks, W, H, sharp, LEFT, UP);
      // Only now the rows give up their own look. When a script is lost on the way, they keep it.
      list.classList.add('bare');
    } else snow = sheet(W, H, sharp, c => { c.translate(LEFT, UP); for (const r of rows) cover(c, r, sharp); });
    draw(); pup.measure(); zone();
    if (came) pup.place(clamp(pup.x, rows[row].lo, rows[row].hi), rows[row].y);
  }
  function draw() {
    const W = canvas.width / sharp, H = canvas.height / sharp;
    ctx.setTransform(sharp, 0, 0, sharp, 0, 0); ctx.clearRect(0, 0, W, H); if (snow) ctx.drawImage(snow, 0, 0, W, H); ctx.translate(LEFT, UP);
    const each = put => { for (const r of rows) for (const i in r.steps) { const { t, to, gone = 0 } = r.steps[i]; if (t > 0) put(r.x0 + i * STEP, r.y + (i % 2 ? 3.2 : -1.2) + .8, clamp(t / .16) * (1 - gone), t, to, r.y); } };
    over?.below(ctx, each, slid.lines, 0, 0);
    if (ice) each((x, y, a, t, to, edge) => lamp(ctx, x, y, t, a, to, edge + ice.NEAR));
    for (const r of ice ? [] : rows) {
      // Where she dived there's a hollow.
      for (const { x, hole, gone = 0 } of r.marks) if (hole) { ctx.globalAlpha = 1 - gone; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.ellipse(x, r.y + 2.4, 11, 4.6, 0, 0, 7); ctx.fill(); ctx.fillStyle = '#7fa0d2'; ctx.beginPath(); ctx.ellipse(x, r.y + 1.6, 8.6, 3, 0, 0, 7); ctx.fill(); ctx.fillStyle = '#5577b0'; ctx.beginPath(); ctx.ellipse(x, r.y + 1, 7, 1.9, 0, 0, 7); ctx.fill(); ctx.globalAlpha = 1; }
      for (const { x, to, hole, gone = 0 } of r.marks) if (!hole) { print(ctx, x, r.y - 1.8, SIZE * 1.14, 9, 1 - gone, to); print(ctx, x + to, r.y + 4, SIZE * 1.14, 9, 1 - gone, to); }
      for (const i in r.steps) { const { t, to, gone = 0 } = r.steps[i], x = r.x0 + i * STEP, y = r.y + (i % 2 ? 3.2 : -1.2), a = clamp(t / .16) * (1 - gone); print(ctx, x, y, SIZE, t, a, to); }
    }
    slid?.draw(ctx); over?.above(ctx);
  }
  // Fresh snow covers the oldest prints.
  const covered = (mark, dt) => { if (mark.n > count - KEEP) return false; left = 1; return (mark.gone = (mark.gone || 0) + dt / 1.5) >= 1; };
  const alone = over?.flows && ice.alone(canvas, dt => { if (over.tick(dt)) draw(); });
  const snowfield = {
    likes: x => over?.likes(x), wants: rested => over?.wants(rested),
    feel(touches, dt, how) { if (!over) return; over.feel(row, touches, dt, how, pup.x); return true; },
    tick(dt, reach, asleep) {
      if (over?.tick(dt)) left = 1; alone?.(asleep);
      if (slid?.any) { slid.tick(dt); left = 1; }
      for (const r of rows) {
        for (const i in r.steps) { const step = r.steps[i]; if (step.t < (ice ? 3 : .3)) { step.t += dt; left = 1; } if (covered(step, dt)) delete r.steps[i]; }
        r.marks = r.marks.filter(mark => !covered(mark, dt));
      }
      if (left) { left = 0; draw(); }
    },
    // The steps have fixed places, so the snow never turns to mush. The newest one decides which way it points.
    // late: she slides over it, so there's a scratch at first.
    walk(x, to, late) {
      const r = rows[row], i = Math.round((x - to * 3 - r.x0) / STEP), at = r.x0 + i * STEP;
      if (at < r.x0 + 5 || at > r.x1 - 5 || r.steps[i] && r.steps[i] === trod && trod.to === to || r.marks.some(m => Math.abs(m.x - at) < (m.hole ? 13 : 7))) return;
      trod = r.steps[i] = { t: late ? -1.1 : r.steps[i] ? .3 : .01, to, n: ++count }; left = 1;
    },
    slide(a, b, hard) { slid.slide(a, b, rows[row].y - .8, hard); }, spray(x, v, many) { over ? over.kick(row, x, v, many) : slid.spray(x, rows[row].y, v, many); },
    land(x, hole) {
      if (ice) return this.spray(x, 60 * pup.to, 7);
      const r = rows[row], near = hole ? 13 : 7; r.marks = r.marks.filter(m => Math.abs(m.x - x) > near + 3).slice(-5); r.marks.push({ x, hole, to: pup.to, n: ++count }); left = 1;
      for (const i in r.steps) if (Math.abs(r.x0 + i * STEP - x) < near) delete r.steps[i];
    },
  };
  const zone = () => { const r = rows[row]; pup.zone([r.x0 - 26, r.hi + 26, -32, 30, [r.x0, r.x1]]); };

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
    if (ice) {
      // She has to stand first. Then she looks over the edge, if nobody is waiting for her.
      if (pup.sliding || Math.abs(pup.x - edge) > 7) return void (Math.abs(pup.at - edge) > 1 && pup.go(edge));
      if (down && !looked && !(spot && still < 1.5)) { looked = true; return pup.act('peer'); }
      looked = false; row += down ? 1 : -1; zone(); return pup.leap(down ? Math.min(edge + 58, next.hi) : next.hi - 30, next.y, down ? 13 : 26);
    }
    if (Math.abs(pup.x - edge) > 1.5) return void (Math.abs(pup.at - edge) > 1 && pup.go(edge));
    row += down ? 1 : -1; zone(); pup.leap(down ? Math.min(edge + 36, next.hi) : next.hi - 3, next.y, down ? 15 : 26);
  }
  const pup = CFPup(way, { trail: snowfield, guide, ice: !!ice, stamina: STAMINA, rests: () => { want = null; plan = []; }, temper: chase ? 'chase' : 'hunt' });

  let soon = 0;
  // She comes when the stairs are in view, and rests while they're out of it.
  new IntersectionObserver(news => {
    const { isIntersecting: seen, intersectionRatio: much } = news.at(-1);
    clearTimeout(soon); if (!seen) return pup.hold(true);
    measure(); pup.hold(false);
    if (!came && much >= .6) enter();
  }, { threshold: [0, .6] }).observe(list);
  function enter() {
    // She may still be jumping off the button Top.
    if (document.documentElement.classList.contains('leaps')) return void (soon = setTimeout(enter, 60));
    came = true; pup.show(true); const last = rows.length - 1, at = i => rows[i].hi - (rows[i].hi - rows[i - 1].hi) * .45;
    if (calm.matches) { row = last; zone(); return pup.place(at(last), rows[last].y); }
    if (ice) {
      // She jumps up on the shortest block from the left, low enough to stay below the title.
      row = 0; zone(); pup.place(rows[0].x0 - 30, rows[0].y + 12); pup.leap(rows[0].x0 + 92, rows[0].y, 6);
      plan = [{ to: 2, x: at(2), act: 'mirror' }, { to: last, x: at(last), act: 'greet' }]; return;
    }
    row = 0; zone(); pup.place((rows[0].lo + rows[0].hi) / 2, rows[0].y, true); pup.act('shake');
    plan = [{ to: 2, x: at(2), act: 'sniff' }, { to: last, x: at(last), act: 'greet' }];
  }
  addEventListener('resize', () => { if (rows.length) measure(); });
}
