// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The small fox on the line of scenes. The frost creeps along the line behind her. When it reaches her paws she trots a few
// steps on, and when a scene is over she leaps to the next name. take.js tells her what the tour does (lead, play, act), and she
// decides herself how to stand, sit, look around and sleep. Her looks are drawings with the same joints (pup-looks.js).
// trail: the snow she leaves her steps in (trail.js, stairs.js). temper: what she does with the pointer: she hunts it like a
// mouse, she runs to it wherever it goes (chase), or she only looks at it, as on the line without steps. guide: a function that leads her instead of the tour, asked in each frame in which she's free (stairs.js).
// stamina: so many seconds she goes after the pointer. Then she goes to sleep where she is (rests is called), until the pointer has left and comes again.
const CFPup = (way, { trail = null, guide = null, temper = 'hunt', stamina = Infinity, rests } = {}) => {
  const LOOK = CFPup.look, calm = matchMedia('(prefers-reduced-motion: reduce)');
  const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), mix = (a, b, t) => a + (b - a) * t;
  const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a)); return t * t * (3 - 2 * t); };
  const box = Object.assign(document.createElement('div'), { className: 'pup snow', hidden: true });
  box.setAttribute('aria-hidden', 'true');
  box.innerHTML = `<svg viewBox="-400 -460 800 520"><g class="turn">${LOOK.rig}<g class="curl" display="none">${LOOK.curl}</g></g></svg><i></i><i></i><i></i><i></i><i></i>`;
  way.append(box);
  const svg = box.firstChild, turn = svg.firstChild, curl = turn.querySelector('.curl'), side = turn.querySelector('.side'), front = turn.querySelector('.front'), pupils = [...turn.querySelectorAll('.pupil')];
  const lids = [...turn.querySelectorAll('.lid')], eyes = [...turn.querySelectorAll('.eye')], flakes = [...box.querySelectorAll('i')];

  // The joints: where each one sits on the one before it. The angle comes from a pose. Positive turns clockwise, so a leg goes back.
  const joints = [...turn.querySelectorAll('[data-j]')].map(g => {
    const [x, y] = g.dataset.at.split(' ').map(Number), up = g.parentNode.closest('[data-j]');
    return { id: g.dataset.j, g, x, y, parent: up && up.dataset.j };
  }), PAWS = ['fnp', 'ffp', 'hnp', 'hfp'];
  const STAND = { neck: -14, head: 16, earn: 6, earf: 10, tail: 14, tail2: 14, fn: 2, ff: -12, hn: 4, hnp: -2, hf: -14, hfp: -6, fn2: -4, fnp: 2, ff2: 12, hn3: -2, hf2: 4.5, hf3: 15.5 };
  const SIT = { root: -42, hips: -4, neck: 28, head: 14, earn: 2, earf: 6, tail: 52, tail2: 4, fn: 41, fn2: 6, fnp: -4, ff: 60, ff2: -8, ffp: -2, hn: 14, hf: 24, hn2: 111, hn3: -163, hnp: 86, hf2: 102, hf3: -164, hfp: 86 };
  const POSES = {
    stand: STAND,
    watch: { ...STAND, neck: -30, head: -6, tail: 22, tail2: 24, earn: -4, earf: 0 },
    sit: SIT, gaze: { ...SIT, neck: 8, head: -2, earn: -6, earf: -2 },
    crouch: { root: 12, chest: -4, neck: 34, head: -20, earn: 10, earf: 12, tail: -4, tail2: 10, fn: 48, fn2: -96, fnp: 40, ff: 34, ff2: 14, ffp: -56, hn: -28, hn2: 27, hn3: -25, hnp: 14, hf: -40, hf2: 35.5, hf3: -17.5, hfp: 10 },
    leap: { root: -16, chest: -4, neck: 10, head: 4, earn: -22, earf: -18, tail: 6, tail2: -10, fn: -58, fn2: 30, fnp: 30, ff: -44, ff2: 38, ffp: 30, hn: 46, hn2: 14, hn3: -8, hnp: 50, hf: 60, hf2: 8, hf3: -4, hfp: 50 },
    land: { root: 9, neck: 6, head: 2, earn: -12, earf: -8, tail: 34, tail2: 20, fn: -20, fn2: 14, ff: -34, ff2: 22, hn: 4, hn2: 34, hn3: -28, hf: 22, hf2: 24, hf3: -20 },
    sniff: { ...STAND, root: 5, chest: 6, neck: 46, head: 6, earn: -8, earf: -4, tail: 0, tail2: 6, fn: -14, ff: -26 },
    stretch: { root: 15, chest: 6, neck: -24, head: -4, earn: -10, earf: -8, tail: -44, tail2: -30, fn: -62, fn2: 14, fnp: 34, ff: -70, ff2: 14, ffp: 40, hn: -14, hf: -22, hn2: 0, hf2: 4, hf3: 6 },
    sing: { ...SIT, neck: -6, head: -18, jaw: 15, earn: -26, earf: -22 },
    // Nose first into the snow, as foxes catch mice
    dive: { root: 44, hips: -10, chest: 4, neck: 34, head: 12, earn: -30, earf: -26, tail: -58, tail2: -24, fn: -58, fn2: 34, fnp: 30, ff: -66, ff2: 40, ffp: 30, hn: -34, hf: -44, hn2: 8, hf2: 10 },
    bow: { root: 17, chest: 6, neck: -34, head: -8, earn: -8, earf: -4, tail: -52, tail2: -30, fn: -64, fn2: 14, fnp: 34, ff: -72, ff2: 14, ffp: 40, hn: -16, hf: -24, hn2: 0, hf2: 4, hf3: 6 },
    down: { neck: 44, head: -8, earn: -8, earf: -4, tail: 26, tail2: 10, fn: -70, fn2: -14, fnp: 74, ff: -76, ff2: -8, ffp: 74, hn: -34, hn2: 96, hn3: -148, hnp: 86, hf: -30, hf2: 92, hf3: -146, hfp: 84 },
  };
  // What she does at a word from the tour or by herself: [pose, seconds, what else]. face: she looks at the visitor.
  const ACTS = {
    sniff: [['sniff', .9], ['watch', .3]], listen: [['stand', .5, { prick: 1 }], ['watch', .4]], shake: [['stand', .62, { shake: 1 }], ['stand', .15]], shiver: [['crouch', .8, { shake: .35 }], ['watch', .2]],
    stretch: [['stretch', .8], ['stand', .2]], hop: [['crouch', .13], ['leap', .3, { hop: 13 }], ['land', .1]], joy: [['crouch', .14], ['leap', .32, { hop: 17 }], ['land', .1], ['crouch', .08], ['leap', .3, { hop: 12 }], ['land', .1], ['sit', .5, { wag: 2 }], ['sing', 1.1, { wag: 1 }]],
    nap: [['sit', 1.7, { shut: 1 }]], wake: [['stand', .1], ['stand', .4, { shake: 1 }]], greet: [['sit', 1.5, { face: 1, wag: 2 }]], glance: [['stand', 1.1, { face: 1, wag: 1 }]], flinch: [['crouch', .4, { shut: 1 }], ['stand', .3]],
    seek: [['watch', .8, { prick: 1 }], ['watch', .8, { back: 1 }], ['stand', .7, { back: 1, prick: 1 }], ['stand', 1.2, { face: 1 }]],
  };
  const now = Object.fromEntries(joints.map(j => [j.id, STAND[j.id] || 0])), GAIT = { trot: [30, 26], run: [44, 46] };
  let x = 0, goal = 0, dir = 1, turned = 1, up = 0, phase = 0, speed = 0, leap = null, act = null, face = 0, asleep = false, drowsy = 0, rested = 0, wink = 2, shown = false;
  let playing = false, frame = 0, last = 0, clock = 0, size = 1, wide = 1, mouse = null, moved = 0, wag = 0;
  // home: where the tour wants her. astray: she is somewhere else, because of the pointer. game: what she is doing there.
  let home = 0, astray = false, game = null, tired = 0, sunk = 0, found = false, trod = 0, reach = -30, spot = null, held = false, hurry = false;
  // ground: how far below the top of the way she stands. zone: where the pointer counts, from left to right and around the ground.
  let ground = 0, zone = null;
  // weary: when she got tired. away: the pointer has been somewhere else since then.
  let spent = 0, weary = 0, away = false;

  const measure = () => { wide = way.clientWidth; size = svg.getBoundingClientRect().width / 800 / (way.getBoundingClientRect().width / wide || 1) || .1; };
  const near = () => { if (!mouse || !shown) return 0; const b = box.getBoundingClientRect(), dx = mouse[0] - b.left, dy = mouse[1] - (b.top - 16); return Math.hypot(dx, dy * 1.2) < 130 ? [dx, dy] : 0; };
  const inside = () => { if (!guide || !mouse) return false; const b = way.getBoundingClientRect(); return mouse[0] > b.left - 20 && mouse[0] < b.right + 20 && mouse[1] > b.top - 20 && mouse[1] < b.bottom + 20; };
  const fresh = () => { spent = weary = 0; };
  const start = (name, then) => { act = { list: ACTS[name], i: 0, t: 0, name, then }; drowsy = 0; wake(); };

  /* One step of a gait, as angles. p runs from 0 to 1 in a stride: half of it the paw is on the ground and goes back, then it swings forward. */
  function leg(p, reach, fold, hind) {
    p -= Math.floor(p);
    const on = p < .5, a = on ? mix(-reach, reach, p * 2) : mix(reach, -reach, smooth(.5, 1, p)), bend = on ? 0 : Math.sin((p - .5) * 2 * Math.PI) * fold;
    return hind ? [a * .9 - bend * .45, bend * .9 + 4, -bend * .8, on ? -a * .5 : bend * .5] : [a - bend * .25, bend * 1.15, on ? -a * .5 : bend * .6];
  }
  function stride(kind) {
    const [reach, fold] = GAIT[kind], run = kind === 'run', put = {}, p = phase;
    const parts = run ? [['fn', p, 0], ['ff', p + .1, 0], ['hn', p + .52, 1], ['hf', p + .6, 1]] : [['fn', p, 0], ['ff', p + .5, 0], ['hn', p + .5, 1], ['hf', p, 1]];
    for (const [id, at, hind] of parts) { const [a, b, c, d] = leg(at, reach, fold, hind); put[id] = a; put[id + 2] = b; if (hind) { put[id + 3] = c; put[id + 'p'] = d; } else put[id + 'p'] = c; }
    const beat = Math.sin(p * 2 * Math.PI), quick = Math.sin(p * 4 * Math.PI);
    return Object.assign(put, run ? { root: beat * 6, hips: beat * 7, chest: -beat * 4, neck: 14 - beat * 7, head: 2 + beat * 4, tail: 2 + beat * 9, tail2: 4 + beat * 12, earn: -18, earf: -14 }
      : { root: quick * .8, neck: -6 + quick * 2, head: 10 - quick * 2, tail: 8 + beat * 5, tail2: 8 + beat * 8, earn: -2 + quick * 3, earf: 2 + quick * 3 });
  }
  // How far the lowest paw is below the root, so that she always stands on the line
  function sole() {
    const at = {}; let low = 0;
    for (const { id, x: jx, y: jy, parent } of joints) {
      const [px, py, pa] = parent ? at[parent] : [0, 0, 0], c = Math.cos(pa), s = Math.sin(pa), own = pa + now[id] * Math.PI / 180;
      at[id] = parent ? [px + jx * c - jy * s, py + jx * s + jy * c, own] : [0, 0, own];
      if (PAWS.includes(id)) for (const [qx, qy] of [[-8, 12], [23, 12]]) low = Math.max(low, at[id][1] + qx * Math.sin(own) + qy * Math.cos(own));
    }
    // Lying down, it's the belly.
    for (const qx of [-60, 44]) low = Math.max(low, qx * Math.sin(at.root[2]) + 56 * Math.cos(at.root[2]));
    return low;
  }
  const puff = () => flakes.forEach((flake, i) => {
    const to = (i - 2) * 6;
    flake.animate([{ opacity: .95, transform: 'translate(0,0) scale(1)' }, { opacity: .9, transform: `translate(${to * .7}px,${-7 + Math.abs(to) * .3}px) scale(.9)`, offset: .45 }, { opacity: 0, transform: `translate(${to * 1.3}px,0) scale(.5)` }], { duration: 420 + i * 30, easing: 'ease-out' });
  });

  const leapTo = (to, high, more) => { leap = { from: x, to, t: 0, y0: ground, y1: ground, high, ...more }; leap.air = clamp(.26 + Math.hypot(to - x, leap.y1 - ground) / 420, .32, .6); dir = to < x ? -1 : 1; act = null; };
  // The pointer is near the line: what does she do? Returns a pose, or nothing when she does what she would do anyway.
  function tease(dt) {
    tired = Math.max(0, tired - dt);
    const [px, py] = spot ? [spot[0], spot[1] - ground] : [0, 0], [least, most, over, under] = zone || [-26, wide + 8, -84, 46], dx = px - x, side = dx < 0 ? -1 : 1;
    const lately = clock - moved < (guide ? 5 : 1.3), seen = spot && py > over && py < under && px > least && px < most;
    const back = rest => { game = null; tired = rest; if (astray) { goal = home; run.from = x; } };
    // She runs to it, asks it to play, and sits down beside it when it keeps still.
    if (temper === 'chase') {
      if (!game) { if (seen && lately && !tired && Math.abs(dx) > 16) game = { is: 'run', t: 0, still: 0 }; else return; }
      if (!seen) return back(.2);
      game.still = clock - moved > .1 ? game.still + dt : 0; if (game.still > 6) return back(3);
      const to = clamp(px, least + 36, most - 20); astray = true; if (Math.abs(to - goal) > 1) { goal = to; run.from = x; }
      if (Math.abs(goal - x) > 1) return;
      dir = Math.abs(dx) > 4 ? side : dir; wag = 1;
      return game.still > 1.6 ? { pose: SIT, look: 1, prick: .6 } : { pose: POSES.bow, prick: .6 };
    }
    if (!game) { if (seen && lately && !tired && !act && Math.abs(dx) < 170 && Math.abs(dx) > 5 && Math.abs(goal - x) < 1) game = { is: 'notice', t: 0 }; else return; }
    game.t += dt;
    if (game.is === 'notice') { dir = side; if (!seen) return back(.4); if (game.t > .4) game = { is: 'stalk', t: 0 }; return { pose: POSES.watch, prick: 1 }; }
    if (game.is === 'stalk') {
      if (!seen || Math.abs(dx) > 230) return back(.8);
      dir = side; astray = true;
      const creep = Math.abs(dx) > 48 && Math.abs(x + side - home) < 110;
      if (creep) { x += side * 32 * dt; phase += 32 * dt / (size * 300); goal = x; trail.walk?.(x, side); }
      if (game.t > 1.9 || !creep && game.t > .8) { game = { is: 'pounce', t: 0 }; leapTo(clamp(px, Math.max(least + 38, home - 130), Math.min(most - 22, home + 130)), 24, { dive: true }); return; }
      const low = creep ? { ...stride('trot'), root: 9, neck: 34, head: -16, tail: -6, tail2: 8 } : { ...POSES.crouch };
      return { pose: low, shake: creep ? 0 : .22, soft: 26, prick: .6 };
    }
    if (game.is === 'pounce') { if (leap) return; puff(); game = { is: 'dig', t: 0 }; goal = x; }
    if (game.is === 'dig') { if (game.t > .75) game = { is: 'lost', t: 0 }; return { pose: POSES.dive, soft: 22, shake: game.t > .25 && game.t < .6 ? .3 : 0, deep: true }; }
    if (game.t < .5) return { pose: POSES.stand, shake: game.t < .35 ? 1 : 0 };
    if (game.t < 1.1) return { pose: POSES.watch, prick: 1 };
    if (game.t < 1.6) return { pose: POSES.watch, look: 1 };
    return back(2.6);
  }

  function step(time) {
    frame = 0;
    const dt = Math.min(.05, last ? (time - last) / 1000 : .016); last = time; clock += dt;
    let pose = POSES.stand, soft = 13, shake = 0, shut = 0, prick = 0, look = 0, far = goal - x;
    up = 0;
    const close = near(); let deep = false, played;
    if (mouse) { const b = way.getBoundingClientRect(), z = b.width / wide || 1; spot = [(mouse[0] - b.left) / z, (mouse[1] - b.top) / z]; } else spot = null;
    if ((game || hurry) && (leap || Math.abs(far) > .8 || game && game.is !== 'run')) spent += dt;
    if (spent > stamina && !weary && !leap && !(game && /pounce|dig|lost/.test(game.is))) {
      weary = performance.now(); away = false; game = null; astray = hurry = false; home = goal = x; far = 0; rests?.(); start('greet', () => { drowsy = 9.3; });
    }
    // Words like a greeting can wait, the others are finished first.
    if (guide && !weary && !leap && !game && !asleep && (!act || /greet|seek/.test(act.name))) { guide(dt, spot, clock - moved); far = goal - x; }
    if (trail && !asleep && !weary && !(act && act.name === 'caught')) { played = tease(dt); far = goal - x; }
    if (played) {
      ({ pose, soft = 14, shake = 0, shut = 0, prick = 0, look = 0, deep = false } = played); speed = 0; rested = 0; drowsy = 0; act = null;
    } else if (leap) {
      leap.t += dt;
      const { from, to, t } = leap, pre = .15, air = leap.air, u = clamp((t - pre) / air);
      x = mix(from, to, u); ground = mix(leap.y0, leap.y1, u); up = leap.high * 4 * u * (1 - u); soft = 26;
      pose = t < pre ? POSES.crouch : leap.dive ? u < .5 ? POSES.leap : POSES.dive : u < .72 ? POSES.leap : POSES.land;
      if (u >= 1 && !leap.down) { leap.down = true; puff(); trail?.land?.(x, leap.dive); }
      if (t > pre + air + (leap.dive ? 0 : .1)) { const { then } = leap; leap = null; then?.(); }
    } else if (Math.abs(far) > .8) {
      // She starts fast and slows down on the last steps.
      const top = game ? clamp(Math.abs(far) * 5, 120, 760) : Math.abs(far) > 70 || speed > 130 ? clamp(Math.abs(goal - run.from) * 1.5, 170, 900) : hurry ? 230 : 62;
      speed = Math.min(top, speed + top * 5 * dt, 16 + Math.sqrt(Math.abs(far) * (top > 100 ? 5200 : 700)));
      const by = Math.min(Math.abs(far), speed * dt), quick = speed > 110; dir = far > 0 ? 1 : -1; act = null;
      x += by * dir; phase += by / (size * (quick ? 460 : 300)); pose = stride(quick ? 'run' : 'trot'); soft = 34; rested = 0;
      if (quick) up = Math.max(0, Math.sin(phase * 2 * Math.PI + 2.4)) * 3;
      // In the snow she follows her nose.
      else if (trail && !astray) pose = { ...pose, root: 5 + pose.root, neck: 22 + pose.neck, head: pose.head - 12, tail: pose.tail - 12 };
      if (trail?.walk) trail.walk(x, dir); else if (astray && (trod += by) > 9) { trod = 0; trail.drop(x - dir * 4, dir); }
    } else if (act) {
      speed = 0;
      const [name, seconds, more = {}] = act.list[act.i]; act.t += dt;
      pose = POSES[name]; soft = more.hop ? 24 : 15; shake = more.shake || 0; shut = more.shut || 0; prick = more.prick || 0; look = more.face || 0; wag = Math.max(wag, more.wag || 0);
      deep = more.deep;
      if (more.back) dir = act.dir * -1; else if (act.dir) dir = act.dir; else act.dir = dir;
      if (more.hop) up = more.hop * 4 * clamp(act.t / seconds) * (1 - clamp(act.t / seconds));
      if (act.t >= seconds) { if (more.hop) puff(); act.t = 0; if (++act.i >= act.list.length) { const { then } = act; dir = act.dir; act = null; then?.(); } }
    } else {
      speed = 0; rested += dt;
      if (playing && !found) { pose = rested > 2.6 ? POSES.gaze : POSES.watch; if (close) look = 1; }
      else {
        // At rest: she sits and looks at the visitor, then she looks for the visitor, and then she sleeps.
        if (!weary && (close || clock - moved < .3)) drowsy = Math.min(drowsy, 1.5);
        drowsy += dt;
        pose = drowsy > 9.5 ? POSES.down : POSES.sit; look = drowsy < 4 || close && !weary ? 1 : 0; shut = drowsy > 10.3 ? 1 : 0;
        if (drowsy > 5 && drowsy < 5 + dt * 1.5) start('seek', () => { drowsy = 7; });
        if (drowsy > 11) { asleep = true; spent = 0; }
      }
    }
    if (astray && !game && !leap && Math.abs(home - x) < 1) astray = false;
    if (!astray) reach = x;
    sunk *= Math.exp(-dt * 7);
    box.classList.toggle('deep', !!deep || sunk > .02);
    trail?.tick(dt, reach, asleep);
    // Joints follow their pose softly, so every change of mind is a movement.
    const k = 1 - Math.exp(-dt * soft), k2 = 1 - Math.exp(-dt * 11); wag *= Math.exp(-dt * .8);
    const sway = Math.sin(clock * 1.7) * 3 + Math.sin(clock * (wag > .3 ? 13 : 5)) * 13 * Math.min(1, wag), flick = clock % 4.3 < .24 ? Math.sin(clock % 4.3 / .24 * Math.PI) * 14 : 0, tremble = shake * Math.sin(clock * 62);
    for (const { id } of joints) {
      let to = pose[id] || 0;
      if (id === 'tail') to += sway + tremble * 16; else if (id === 'tail2') to += sway * 1.4 + tremble * 20; else if (id === 'head') to += tremble * 12; else if (id === 'root') to += tremble * 3; else if (id === 'earn') to -= flick + prick * 10; else if (id === 'earf') to -= prick * 10;
      now[id] += (to - now[id]) * (shake && !/[fh]/.test(id[0]) ? Math.max(k, .5) : k);
    }
    face += ((look && dir * turned > 0 ? 1 : 0) - face) * k2; turned += (dir - turned) * (1 - Math.exp(-dt * 20));
    wink = wink < 0 ? 2.5 + (clock * 7919 % 3) : wink - dt;
    draw(shut || (wink < .13 && wink > 0), close, asleep);
    if (!asleep && shown && !held) frame = requestAnimationFrame(step); else last = 0;
  }
  // Most of her stands still most of the time. Only what is new is written.
  const given = new Map();
  function put(el, name, value) {
    if (!given.has(el)) given.set(el, {});
    const own = given.get(el);
    if (own[name] !== value) el.setAttribute(name, own[name] = value);
  }
  function draw(shut, close, curled) {
    const low = sole(), dark = curled || drowsy > 10.6;
    box.style.transform = `translate(${x.toFixed(2)}px,${(ground - up).toFixed(2)}px)`;
    put(turn, 'transform', `translate(0 ${(sunk * 330).toFixed(1)}) scale(${turned.toFixed(3)} 1)`);
    for (const { id, g, x: jx, y: jy, parent } of joints) put(g, 'transform', `translate(${jx} ${(parent ? jy : -low).toFixed(1)}) rotate(${now[id].toFixed(1)})`);
    // The head turns to the visitor: the one from the side gets narrow, and the one from the front comes.
    const s = Math.cos(face * Math.PI), facing = face > .5;
    put(side, 'display', facing ? 'none' : 'inline'); put(front, 'display', facing ? 'inline' : 'none');
    if (facing) {
      const lean = now.root + now.chest + now.neck + now.head, [dx, dy] = close || [0, -60];
      put(front, 'transform', `translate(16 6) rotate(${(-lean * .92).toFixed(1)}) scale(${(-s).toFixed(2)} 1)`);
      for (const pupil of pupils) put(pupil, 'transform', `translate(${clamp(dx / 14, -6, 6) * dir} ${clamp(dy / 12, -4, 4)})`);
    } else put(side, 'transform', `scale(${s.toFixed(2)} 1)`);
    for (const eye of eyes) put(eye, 'display', shut ? 'none' : 'inline');
    for (const lid of lids) put(lid, 'display', shut ? 'inline' : 'none');
    box.classList.toggle('asleep', !!dark);
    put(joints[0].g, 'display', dark ? 'none' : 'inline'); put(curl, 'display', dark ? 'inline' : 'none');
  }
  const run = { from: 0 };
  function wake() {
    if (asleep) { asleep = false; drowsy = 0; draw(false, 0, false); }
    if (!frame && shown && !held && !calm.matches) frame = requestAnimationFrame(step);
  }
  function still() { x = goal = home; astray = false; reach = x; trail?.tick(9, x, true); trail?.tick(9, x, true); Object.assign(now, Object.fromEntries(joints.map(j => [j.id, POSES.sit[j.id] || 0]))); face = 1; draw(false, 0, false); }

  const lost = () => { mouse = null; away = true; if (shown && !asleep) wake(); };
  const resting = () => { if (weary && away && performance.now() - weary > 4000) fresh(); return weary; };
  document.documentElement.addEventListener('pointerleave', event => { if (event.pointerType !== 'touch') lost(); });
  // A finger has no way to be near, so a touch at the line counts for a moment.
  let finger = 0;
  const touched = event => { mouse = [event.clientX, event.clientY]; moved = clock; clearTimeout(finger); finger = setTimeout(() => { finger = 0; lost(); }, guide ? 7000 : temper === 'chase' ? 5000 : 2400); wake(); };
  addEventListener('pointerdown', event => {
    if (event.pointerType !== 'touch' || !shown) return;
    const b = way.getBoundingClientRect(); if (event.clientY < b.top - (guide ? 10 : 60) || event.clientY > (guide ? b.bottom + 10 : b.top + 50) || event.clientX > b.right + 8) return;
    away = true; if (!resting()) touched(event);
  }, { passive: true });
  addEventListener('pointermove', event => {
    if (event.pointerType === 'touch') return void (finger && !weary && touched(event));
    mouse = [event.clientX, event.clientY]; moved = clock;
    if (!near() && !inside()) return void (away = true);
    if (resting()) return;
    if (asleep) { wake(); start('stretch', () => start('greet')); } else wake();
  }, { passive: true });
  box.addEventListener('click', () => { if (!leap && !game && shown) { fresh(); if (asleep) wake(); start('joy'); } });

  return {
    el: box, acts: Object.keys(ACTS), measure,
    // She comes along the line from its beginning.
    show(is) {
      if (is === shown) return;
      shown = is; box.hidden = !is; measure();
      if (!is) { cancelAnimationFrame(frame); frame = last = 0; leap = act = game = null; astray = asleep = found = false; drowsy = sunk = 0; } else { x = goal = home = reach = run.from = -30; if (calm.matches) still(); else wake(); }
    },
    // For a guide: put her somewhere (deep: under the snow, she comes out), let her leap to another height, hurry, and stop her
    // clock while nobody sees her.
    place(to, y, deep) { x = goal = home = reach = run.from = to; ground = y; leap = game = null; astray = false; if (deep) sunk = 1; if (calm.matches) still(); else { draw(asleep, 0, asleep); wake(); } },
    leap(to, y, high) { goal = home = to; leapTo(to, high, { y1: y }); }, zone(is) { zone = is; }, hurry(is) { hurry = is; },
    hold(is) { held = is; if (is) { fresh(); cancelAnimationFrame(frame); frame = last = 0; } else if (!asleep) wake(); },
    get x() { return x; }, get to() { return dir; },
    // to: a place on the line in px. over: a scene has ended by itself, so she leaps there.
    go(to, over = false) {
      if (!guide) to = clamp(to, Math.min(16, 400 * size * .5), wide - 60 * size);
      if (Math.abs(to - home) < .5) return;
      const far = Math.abs(to - home) > 160; home = to; drowsy = 0; rested = 0;
      if (calm.matches) return still();
      // She is busy with the pointer. She comes after that, unless the tour has gone far away.
      if (astray && !far) { if (!game) { goal = to; run.from = x; } return wake(); }
      if (astray) { game = null; tired = 1; }
      goal = to; run.from = x;
      const by = to - x; if (act?.name === 'caught') act = null;
      if (over && by > 4 && by < 190) leapTo(to, clamp(8 + by * .16, 10, 26));
      else if (leap) leap = null;
      wake();
    },
    // The frost has come to tip, and this scene ends at end. She keeps a few steps ahead of it.
    lead(tip, end, over) {
      // After her dive at the end she stays there until another scene comes.
      if (found && end > wide - 9) return; found = false;
      // Without a line of frost behind her she herself shows how far the tour is.
      const [least, ahead, past] = trail ? [5, 19, end > wide - 9 ? -24 : 1] : [270 * size, 460 * size, 240 * size], most = end + past;
      if (over !== undefined || home > most + 1 || home - tip < least) this.go(Math.min(most, tip + ahead), over);
    },
    // The end of the tour: she dives into the snow, comes out, shakes herself and is happy.
    dive() {
      if (!trail || calm.matches || !shown || x < wide - 130) return this.act('joy');
      wake(); game = null; astray = false; found = true; home = goal = wide - 6;
      ACTS.caught = [['dive', .9, { shake: .25, deep: 1 }], ['stand', .5, { shake: 1 }], ['watch', .6, { prick: 1 }], ['sit', 2.6, { face: 1, wag: 2 }]];
      leapTo(goal, 26, { dive: true, then: () => start('caught') });
    },
    get at() { return home; }, get moving() { return !!leap || Math.abs(goal - x) > .8; },
    play(is) {
      if (is === playing) return;
      playing = is; drowsy = rested = 0;
      if (calm.matches || !shown) return;
      if (is) { const slept = asleep; wake(); if (!game) start(slept ? 'stretch' : 'hop'); } else { act = null; wag = 1.5; wake(); }
    },
    act(name) { if (ACTS[name] && shown && !calm.matches && !game && !(act?.name === 'caught') && !leap?.dive) { wake(); start(name); } },
    sleep() { act = null; playing = false; drowsy = 9.6; wake(); },
  };
};
