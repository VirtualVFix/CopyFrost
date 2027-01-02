// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
{
  const { clamp, sheet, print, cover } = CFSnow, list = document.querySelector('.ice'), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const worn = document.documentElement.dataset;
  const UP = 16, DOWN = 8, LEFT = 8, SIZE = 1, STEP = 8.8 * SIZE;
  const KEEP = 20, STAMINA = 12;
  const way = Object.assign(document.createElement('i'), { className: 'stairs' }), canvas = document.createElement('canvas'), ctx = canvas.getContext('2d');
  way.setAttribute('aria-hidden', 'true'); way.append(canvas); list.append(way);
  const bed = Object.assign(document.createElement('canvas'), { className: 'bed' }); list.append(bed);
  let ice = null, slid, over, alone, seen = false, rows = [], snow = null, w = 0, h = 0, sharp = 1, key = '', left = 0, row = 0, want = null, plan = [], came = false, count = 0, trod = null, lamp, looked;
  function dress() {
    ice = worn.line === 'ice' ? CFIce : null; slid = ice?.marks(() => [rows[row].x0, rows[row].x1]); over = ice ? ice.over() : null; snow = null; key = ''; bed.hidden = !ice;
    alone?.end(); alone = over?.flows && ice.alone(canvas, dt => { if (over.tick(dt)) draw(); }); if (!ice) list.classList.remove('bare');
  }
  function fade() {
    way.querySelector('.was')?.remove(); const was = Object.assign(document.createElement('i'), { className: 'was', inert: true }), copy = list.cloneNode(true), gone = () => was.remove();
    copy.classList.toggle('pale', !ice); copy.querySelectorAll('.pup,[hidden]').forEach(el => el.remove()); was.append(copy);
    for (const it of [canvas, bed]) copy.querySelector(it === bed ? '.bed' : '.stairs>canvas')?.getContext('2d').drawImage(it, 0, 0);
    canvas.after(was);
    const [to, from] = [list, copy].map(el => el.querySelector('dt').getBoundingClientRect().top); was.style.translate = `0 ${to - from}px`;
    was.animate([{ opacity: 1 }, { opacity: 0 }], 1400).finished.then(gone, gone);
  }

  function measure(stays) {
    w = list.clientWidth; h = list.clientHeight; sharp = Math.min(3, devicePixelRatio || 1);
    const screen = document.documentElement.clientWidth - list.getBoundingClientRect().left, old = rows;
    const next = [...list.querySelectorAll(':scope>div')].map((box, i) => {
      const x0 = box.offsetLeft, x1 = Math.min(x0 + box.offsetWidth, screen + 20), y = box.offsetTop + box.clientTop;
      return { x0, x1, y, lo: x0 + 15, hi: Math.min(x1 - (ice ? 5 : 11), screen - 30), steps: old[i]?.steps || {}, marks: old[i]?.marks || [], words: [...box.children], down: box.offsetHeight - box.clientTop - (i ? 0 : 16), wet: !i, open: x0 + box.offsetWidth > screen };
    });
    const is = [w, h, sharp, ...next.flatMap(r => [r.x0, r.x1, r.y])].map(Math.round).join();
    if (is === key || !w) return;
    if (key) for (const r of next) { r.steps = {}; r.marks = []; }
    key = is; rows = next; const W = Math.max(...rows.map(r => r.x1)) + LEFT + 6, H = h + UP + DOWN;
    for (const it of [canvas, bed]) { Object.assign(it.style, { left: -LEFT + 'px', top: -UP + 'px', width: W + 'px', height: H + 'px' }); it.width = Math.ceil(W * sharp); it.height = Math.ceil(H * sharp); }
    if (ice) {
      const c = bed.getContext('2d'); c.scale(sharp, sharp); c.translate(LEFT, UP); lamp = ice.lamps(SIZE, sharp);
      const blocks = rows.map((r, i) => { const block = { ...r, age: i / (rows.length - 1), words: r.words.map(word => [word.offsetLeft, word.offsetLeft + word.offsetWidth]) }; Object.assign(block, over?.ice(block.age)); return Object.assign(block, CFLooks.draw(c, block)); });
      over?.lay(blocks, W, H, sharp, LEFT, UP);
      list.classList.add('bare');
    } else snow = sheet(W, H, sharp, c => { c.translate(LEFT, UP); for (const r of rows) cover(c, r, sharp); });
    draw(); pup.measure(); zone();
    if (came && !stays) pup.place(clamp(pup.x, rows[row].lo, rows[row].hi), rows[row].y);
  }
  function draw() {
    const W = canvas.width / sharp, H = canvas.height / sharp;
    ctx.setTransform(sharp, 0, 0, sharp, 0, 0); ctx.clearRect(0, 0, W, H); if (snow) ctx.drawImage(snow, 0, 0, W, H); ctx.translate(LEFT, UP);
    const each = put => { for (const r of rows) for (const i in r.steps) { const { t, to, gone = 0 } = r.steps[i]; if (t > 0) put(r.x0 + i * STEP, r.y + (i % 2 ? 3.2 : -1.2) + .8, clamp(t / .16) * (1 - gone), t, to, r.y); } };
    over?.below(ctx, each, slid.lines, 0, 0);
    if (ice) each((x, y, a, t, to, edge) => lamp(ctx, x, y, t, a, to, edge + ice.NEAR));
    for (const r of ice ? [] : rows) {
      for (const { x, hole, gone = 0 } of r.marks) if (hole) { ctx.globalAlpha = 1 - gone; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.ellipse(x, r.y + 2.4, 11, 4.6, 0, 0, 7); ctx.fill(); ctx.fillStyle = '#7fa0d2'; ctx.beginPath(); ctx.ellipse(x, r.y + 1.6, 8.6, 3, 0, 0, 7); ctx.fill(); ctx.fillStyle = '#5577b0'; ctx.beginPath(); ctx.ellipse(x, r.y + 1, 7, 1.9, 0, 0, 7); ctx.fill(); ctx.globalAlpha = 1; }
      for (const { x, to, hole, gone = 0 } of r.marks) if (!hole) { print(ctx, x, r.y - 1.8, SIZE * 1.14, 9, 1 - gone, to); print(ctx, x + to, r.y + 4, SIZE * 1.14, 9, 1 - gone, to); }
      for (const i in r.steps) { const { t, to, gone = 0 } = r.steps[i], x = r.x0 + i * STEP, y = r.y + (i % 2 ? 3.2 : -1.2), a = clamp(t / .16) * (1 - gone); print(ctx, x, y, SIZE, t, a, to); }
    }
    slid?.draw(ctx); over?.above(ctx);
  }
  const covered = (mark, dt) => { if (mark.n > count - KEEP) return false; left = 1; return (mark.gone = (mark.gone || 0) + dt / 1.5) >= 1; };
  const snowfield = {
    likes: x => over?.likes(x), wants: rested => over?.wants(rested),
    feel(touches, dt, how) { if (!over) return; over.feel(row, touches, dt, how, pup.x); return true; },
    tick(dt, reach, asleep) {
      if (over?.tick(dt)) left = 1; alone?.on(asleep);
      if (slid?.any) { slid.tick(dt); left = 1; }
      for (const r of rows) {
        for (const i in r.steps) { const step = r.steps[i]; if (step.t < (ice ? 3 : .3)) { step.t += dt; left = 1; } if (covered(step, dt)) delete r.steps[i]; }
        r.marks = r.marks.filter(mark => !covered(mark, dt));
      }
      if (left) { left = 0; draw(); }
    },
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

  function guide(dt, spot, still) {
    if (spot && still < 1.5 && spot[0] > -20 && spot[1] > -30 && spot[1] < h + 30) {
      let to = 0; rows.forEach((r, i) => { if (Math.abs(spot[1] - r.y - 4) < Math.abs(spot[1] - rows[to].y - 4)) to = i; });
      const r = rows[to], x = clamp(spot[0], r.lo, r.hi), far = x - pup.x;
      plan = []; pup.hurry(true);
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
      if (pup.sliding || Math.abs(pup.x - edge) > 7) return void (Math.abs(pup.at - edge) > 1 && pup.go(edge));
      if (down && !looked && !(spot && still < 1.5)) { looked = true; return pup.act('peer'); }
      looked = false; row += down ? 1 : -1; zone(); return pup.leap(down ? Math.min(edge + 58, next.hi) : next.hi - 30, next.y, down ? 13 : 26);
    }
    if (Math.abs(pup.x - edge) > 1.5) return void (Math.abs(pup.at - edge) > 1 && pup.go(edge));
    row += down ? 1 : -1; zone(); pup.leap(down ? Math.min(edge + 36, next.hi) : next.hi - 3, next.y, down ? 15 : 26);
  }
  dress();
  const pup = CFPup(way, { trail: snowfield, guide, ice: !!ice, stamina: STAMINA, rests: () => { want = null; plan = []; }, temper: worn.chase ? 'chase' : 'hunt' });
  document.addEventListener('season', () => {
    if (rows.length && seen && !calm.matches) fade(); dress(); if (!rows.length) return; const { y } = rows[row];
    for (const r of rows) for (const i in r.steps) r.steps[i].t = 9;
    measure(true); pup.on({ ice: !!ice, temper: worn.chase ? 'chase' : 'hunt', by: rows[row].y - y });
  });

  let soon = 0;
  new IntersectionObserver(news => {
    const { isIntersecting, intersectionRatio: much } = news.at(-1); seen = isIntersecting;
    clearTimeout(soon); if (!seen) return pup.hold(true);
    measure(); pup.hold(false);
    if (!came && much >= .6) enter();
  }, { threshold: [0, .6] }).observe(list);
  function enter() {
    if (document.documentElement.classList.contains('leaps')) return void (soon = setTimeout(enter, 60));
    came = true; pup.show(true); const last = rows.length - 1, at = i => rows[i].hi - (rows[i].hi - rows[i - 1].hi) * .45;
    if (calm.matches) { row = last; zone(); return pup.place(at(last), rows[last].y); }
    if (ice) {
      row = 0; zone(); pup.place(rows[0].x0 - 30, rows[0].y + 12); pup.leap(rows[0].x0 + 92, rows[0].y, 6);
      plan = [{ to: 2, x: at(2), act: 'mirror' }, { to: last, x: at(last), act: 'greet' }]; return;
    }
    row = 0; zone(); pup.place((rows[0].lo + rows[0].hi) / 2, rows[0].y, true); pup.act('shake');
    plan = [{ to: 2, x: at(2), act: 'sniff' }, { to: last, x: at(last), act: 'greet' }];
  }
  addEventListener('resize', () => { if (rows.length) measure(); });
}
