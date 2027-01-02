// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The small fox on the line of scenes. When the frost behind her reaches her paws she trots a few steps on, and when a scene is over she
// leaps to the next name. take.js tells her what the tour does (lead, play, act), and she decides herself how to stand, sit, look around
// and sleep. Her looks are drawings with the same joints (pup-looks.js).
// trail: the ground she leaves her steps on (trail.js, stairs.js). guide: leads her instead of the tour, asked in each frame in which
// she's free. temper: with the pointer she plays as with a mouse (hunt), or she runs to it wherever it goes (chase).
// ice: she slides. feel: is told in each frame where she touches the ground and what she does there, and says if there's snow or water that flies
// by itself (snow-caps.js, dust.js, water.js). Those also say what else she likes to do on it (likes), and what she wants to do now (wants).
// CFPup.more: poses and acts that come with snow or water on the ice, each under its name.
// roof: how high she may jump where she is, in px.
// stamina: so many seconds she goes after the pointer. Then she sleeps where she is (rests is called), until it has left and comes again.
const CFPup = (way, { trail = null, guide = null, temper = 'hunt', ice = false, stamina = Infinity, rests, feel, roof = () => 99 } = {}) => {
  const LOOK = CFPup.look, calm = matchMedia('(prefers-reduced-motion: reduce)');
  const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), mix = (a, b, t) => a + (b - a) * t;
  const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a)); return t * t * (3 - 2 * t); };
  const box = Object.assign(document.createElement('div'), { className: 'pup snow', hidden: true });
  box.setAttribute('aria-hidden', 'true');
  box.innerHTML = `<svg viewBox="-400 -460 800 520"><g class="turn">${LOOK.rig}<g class="curl" display="none">${LOOK.curl}</g></g></svg><i></i><i></i><i></i><i></i><i></i>`;
  // Her mirror image in the ice: the same drawing once more, upside down
  const id = box.querySelector('.turn').id = `pup-${CFPup.many = (CFPup.many || 0) + 1}`;
  box.insertAdjacentHTML('beforeend', `<b class="flip"><svg viewBox="-400 -460 800 520"><use href="#${id}"/></svg></b>`); const flip = box.lastChild;
  way.append(box);
  const svg = box.firstChild, turn = svg.firstChild, curl = turn.querySelector('.curl'), side = turn.querySelector('.side'), front = turn.querySelector('.front'), pupils = [...turn.querySelectorAll('.pupil')], tongues = [...turn.querySelectorAll('.tongue')];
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
  // On a small piece of ice, such as a button. mirror: she looks down into it, paw: one paw is in front.
  POSES.mirror = { root: 8, chest: 5, neck: 40, head: 30, earn: 8, earf: 10, tail: 30, tail2: 20, fn: 20, fn2: -95, fnp: 60, ff: 15, ff2: -95, ffp: 65, hn: -30, hn2: 35, hn3: -6, hnp: -8, hf: -40, hf2: 35, hf3: 20, hfp: -25 };
  Object.assign(POSES, {
    paw: { ...POSES.mirror, neck: 15, head: 12, fn: -45, fn2: -2, fnp: 40 }, tap: { ...POSES.mirror, neck: 26, head: 20, fn: -62, fn2: 30, fnp: 24 },
    lick: { ...POSES.mirror, neck: 47, head: 24, jaw: 15 }, licked: { ...POSES.mirror, neck: 36, head: 20, jaw: 8 },
    left: { ...STAND, neck: 6, head: 22, fn: -36, fn2: 74, fnp: -16 }, right: { ...STAND, neck: 6, head: 22, ff: -48, ff2: 78, ffp: -16 }, yawn: { ...SIT, neck: -4, head: -16, jaw: 26, earn: -22, earf: -18 },
  });
  // Up over an edge: she hangs on it by her front paws, first with stretched legs, then her eyes come over it, then her chest, and then one
  // hind leg. And down again: nose and front paws first.
  const HANG = { root: -78, chest: -4, neck: 66, head: 6, earn: -6, earf: -4, tail: -20, tail2: -10, hn: 20, hf: 40, hn2: 20, hf2: 10 };
  Object.assign(POSES, {
    reach: { ...HANG, fn: -92, fn2: 12, fnp: 150, ff: -88, ff2: 8, ffp: 150 }, peek: { ...HANG, fn: -78, fn2: 80, fnp: 80, ff: -70, ff2: 74, ffp: 78 },
    hang: { ...HANG, fn: -38, fn2: 70, fnp: 50, ff: -30, ff2: 62, ffp: 50 }, haul: { ...HANG, root: -66, neck: 50, head: 12, fn: -12, fn2: 46, fnp: 36, ff: -2, ff2: 34, ffp: 38 }, over: { ...SIT, neck: 14, head: 16, tail: 10, hf: 60, hf2: 10, hf3: 0 },
    fall: { root: 56, chest: 6, neck: -30, head: -8, earn: -34, earf: -30, tail: -40, tail2: -36, fn: -74, fn2: 14, fnp: 20, ff: -92, ff2: 24, ffp: 20, hn: 34, hn2: 10, hn3: -6, hnp: 40, hf: 48, hf2: 6, hf3: -4, hfp: 40 },
  });
  // On warm ground: flat on it, on her back with all four in the air, and treading with one paw after the other, as a cat does
  const FLAT = { ...POSES.down, neck: 56, head: -10, earn: 14, earf: 16, tail: 34, tail2: 22 }, BACK = { neck: 62, head: 10, earn: 40, earf: 40, tail: -8, tail2: -4, fn: 10, fn2: -70, fnp: 40, ff: -24, ff2: -50, ffp: 40, hn: -26, hn2: 40, hn3: -60, hnp: 30, hf: 10, hf2: 30, hf3: -50, hfp: 30 };
  const TREAD = { ...POSES.mirror, neck: 8, head: 16, earn: 12, earf: 14 };
  Object.assign(POSES, { flat: FLAT, press: { ...TREAD, fn: -46, fn2: -34, fnp: 50 }, press2: { ...TREAD, ff: -52, ff2: -30, ffp: 50 }, back: BACK, back2: { ...BACK, root: 7, hips: -8, neck: 54, fn: -14, fn2: -44, ff: 6, ff2: -76, hn: 2, hn3: -36, hf: -22, hf3: -70 } });
  // On ice. The angles come from a small program that puts each paw flat on the ground.
  const skim = { root: 5, chest: -3, neck: 6, head: 4, earn: -25, earf: -20, tail: 12, tail2: -4, fn: -50, fn2: -8, fnp: 55, ff: 75, ff2: -85, ffp: 10, hn: 60, hn2: -25, hn3: 12, hnp: -3, hf: -60, hf2: 50, hf3: 45, hfp: -40 };
  const skid = { root: 2, neck: 4, earn: -20, earf: -15, tail: 60, tail2: 30, fn: -45, fn2: -45, fnp: 90, ff: -45, ff2: -45, ffp: 90, hn: 10, hn2: 55, hn3: -12, hnp: -55, hf: -10, hf2: 75, hf3: -10, hfp: -60 };
  Object.assign(POSES, {
    // skim2: the same glide with the other legs in front
    skim, skim2: { ...skim, fn: 75, fn2: -85, fnp: 10, ff: -50, ff2: -8, ffp: 55, hn: -60, hn2: 50, hn3: 45, hnp: -40, hf: 60, hf2: -25, hf3: 12, hfp: -3 },
    skid, slip: { ...skid, root: -12, hips: -4, neck: -4, head: 10, fn: 0, hn: 95, hn2: -35, hn3: 20, hnp: -45, hf: -60, hf2: 75, hf3: 85, hfp: -85 }, splat: { ...skid, root: 0, fn: -95, fn2: 35, fnp: 60, ff: -95, ff2: 35, ffp: 60, hn: 70, hn2: 4, hn3: -15, hnp: -25, hf: 60, hf2: 20, hf3: -30, hfp: -25 },
    brake: { root: -20, chest: 3, neck: -4, head: 10, earn: -35, earf: -30, tail: 50, tail2: 20, fn: -30, fn2: -1, fnp: 50, ff: -30, ff2: -1, ffp: 45, hn: -90, hn2: 80, hn3: 65, hnp: -40, hf: -85, hf2: 65, hf3: 80, hfp: -45 },
  });
  // What she does at a word from the tour or by herself: [pose, seconds, what else]. face: she looks at the visitor. back: the other way round. tongue: it's out.
  const OWN = {
    sniff: [['sniff', .9], ['watch', .3]], listen: [['stand', .5, { prick: 1 }], ['watch', .4]], shake: [['stand', .62, { shake: 1 }], ['stand', .15]], shiver: [['crouch', .8, { shake: .35 }], ['watch', .2]],
    stretch: [['stretch', .8], ['stand', .2]], hop: [['crouch', .13], ['leap', .3, { hop: 13 }], ['land', .1]], joy: [['crouch', .14], ['leap', .32, { hop: 17 }], ['land', .1], ['crouch', .08], ['leap', .3, { hop: 12 }], ['land', .1], ['sit', .5, { wag: 2 }], ['sing', 1.1, { wag: 1 }]],
    nap: [['sit', 1.7, { shut: 1 }]], wake: [['stand', .1], ['stand', .4, { shake: 1 }]], greet: [['sit', 1.5, { face: 1, wag: 2 }]], glance: [['stand', 1.1, { face: 1, wag: 1 }]], flinch: [['crouch', .4, { shut: 1 }], ['stand', .3]],
    seek: [['watch', .8, { prick: 1 }], ['watch', .8, { back: 1 }], ['stand', .7, { back: 1, prick: 1 }], ['stand', 1.2, { face: 1 }]],
    lick: [['mirror', .4], ...[1, 2, 3, 4].flatMap(() => [['lick', .15, { tongue: 1 }], ['licked', .15, { tongue: 1 }]]), ['watch', .4, { prick: 1 }], ['sit', 1.1, { face: 1, tongue: 1, wag: 1 }]],
    bounce: [['crouch', .12], ['leap', .26, { hop: 10 }], ['land', .08], ['leap', .3, { hop: 15, back: 1 }], ['land', .08, { back: 1 }], ['leap', .28, { hop: 12 }], ['land', .1], ['sit', .9, { face: 1, wag: 1 }]],
    // After her own tail
    spin: [['watch', .35, { back: 1, prick: 1 }], ...[1, 2, 3].flatMap(() => [['crouch', .15], ['crouch', .15, { back: 1 }]]), ['stand', .3, { shake: .4 }], ['sit', .8, { face: 1 }]],
    tap: [['mirror', .5], ...[1, 2, 3].flatMap(() => [['tap', .16], ['paw', .13]]), ['mirror', .5, { prick: 1 }], ['watch', .4]],
    yawn: [['sit', .3], ['yawn', .9, { shut: 1 }], ['sit', .3], ['stretch', .8], ['stand', .2]], howl: [['sit', .3], ['sing', 1.4, { shut: 1 }], ['sit', .5, { wag: 1 }]],
    // Frost grows under her paws: she sees it come, lifts one after the other, and is cold.
    chill: [['mirror', .7], ['left', .2], ['right', .2], ['left', .2], ['crouch', .9, { shake: .35 }], ['stand', .4, { shake: 1 }], ['sit', .9, { face: 1 }]],
    heed: [['watch', 1.2, { prick: 1 }]],
    // hold: she hangs on the edge by her paws. y: the height she comes to, 0 is the edge. The second time she slips once.
    climb: [['reach', .2, { hold: 1, y: 0 }], ['reach', .22, { hold: 1 }], ['peek', .34, { hold: 1, prick: 1 }], ['peek', .62, { hold: 1, face: 1 }], ...[1, 2].flatMap(() => [['hang', .13, { hold: 1 }], ['haul', .13, { hold: 1 }]]), ['over', .2, { hold: 1 }], ['crouch', .14], ['stand', .42, { shake: 1 }]],
    slips: [['reach', .2, { hold: 1, y: 0 }], ['hang', .24, { hold: 1 }], ['haul', .12, { hold: 1 }], ['reach', .13, { hold: 1, y: 3 }], ['reach', .4, { hold: 1, shake: .3 }], ['peek', .5, { hold: 1, face: 1 }], ...[1, 2, 3].flatMap(() => [['hang', .1, { hold: 1, y: 0 }], ['haul', .1, { hold: 1 }]]), ['over', .2, { hold: 1 }], ['crouch', .14], ['stand', .42, { shake: 1 }]],
    drop: [['reach', .26, { hold: 1, y: 44 }]],
    // The ground is warm: she tries it with her paws, lies down on it, and enjoys it with her eyes shut. steam: the warmth rises around her.
    bask: [...[1, 2].flatMap(() => [['left', .14], ['right', .14]]), ['mirror', .4, { prick: 1 }], ['stretch', .6, { shut: 1 }], ['down', .3], ['flat', 1.7, { shut: 1, wag: .5, steam: 1 }], ['flat', 1.8, { shut: 1, wag: .4, steam: 1 }]],
    knead: [['mirror', .25], ...[1, 2, 3, 4].flatMap(() => [['press', .26, { shut: 1, wag: .6 }], ['press2', .26, { shut: 1 }]]), ['flat', 1.2, { shut: 1, steam: 1 }]],
    roll: [['flat', .3], ['back', .4, { roll: 1 }], ...[1, 2, 3, 4].flatMap(() => [['back2', .2, { roll: 1, shut: 1, wag: 1 }], ['back', .2, { roll: 1, shut: 1 }]]), ['back', .7, { roll: 1, shut: 1, steam: 1 }], ['flat', .8, { shut: 1 }]],
    toast: [['sit', .5, { face: 1 }], ['sit', 2.6, { face: 1, shut: 1, wag: 1, steam: 1 }]],
  };
  OWN.caught = [['dive', .9, { shake: .25, deep: 1 }], ['stand', .5, { shake: 1 }], ['watch', .6, { prick: 1 }], ['sit', 2.6, { face: 1, wag: 2 }]];
  const looks = [['mirror', .9], ['mirror', .9, { prick: 1, wag: 1 }], ['watch', .3]];
  const SLICK = {
    mirror: looks, sniff: looks, peer: [['mirror', .6]], hop: [...OWN.hop, ['slip', .4]],
    // A paw slides away, and she pulls it back.
    loose: [['paw', 1.5, { soft: 1.8 }], ['crouch', .12], ['stand', .3]],
    caught: [['splat', .55], ['stand', .5, { shake: 1 }], ['watch', .5, { prick: 1 }], ['sit', 2.6, { face: 1, wag: 2 }]],
  };
  // What she does on this ground. What comes with snow or water she learns when its script is here, and that may be later.
  const known = {}; let ACTS = OWN;
  const learn = () => { for (const name in CFPup.more) known[name] ||= Object.assign(OWN, CFPup.more[name](POSES)); ACTS = ice ? { ...OWN, ...SLICK } : OWN; flip.hidden = !ice; };
  learn();
  const now = Object.fromEntries(joints.map(j => [j.id, STAND[j.id] || 0])), GAIT = { trot: [30, 26], run: [44, 46], skate: [52, 38] };
  let x = 0, goal = 0, dir = 1, turned = 1, up = 0, phase = 0, speed = 0, leap = null, act = null, face = 0, asleep = false, drowsy = 0, rested = 0, wink = 2, shown = false;
  let playing = false, frame = 0, last = 0, clock = 0, size = 1, wide = 1, mouse = null, moved = 0, wag = 0;
  // home: where the tour wants her. astray: she is somewhere else, because of the pointer. game: what she is doing there.
  let home = 0, astray = false, game = null, tired = 0, sunk = 0, found = false, tongue = 0, trod = 0, reach = -30, spot = null, held = false, hurry = false;
  // ground: how far below the top of the way she stands. zone: where the pointer counts, from left to right and around the ground.
  let ground = 0, zone = null;
  // weary: when she got tired. away: the pointer has been somewhere else since then.
  let spent = 0, weary = 0, away = false;
  // grasp: how much she hangs by her front paws. rolled: 1 on her feet, -1 on her back. snowy: she stands in snow that flies by itself. stood: the paws that were on the ground in the last picture, and where, was: where she was then.
  let grasp = 0, rolled = 1, snowy = false, stood = new Map(), flew = 0, was = 0;
  // On ice. mode: how she slides just now (skate), since: for how long, grip: how much her paws hold, whirl: for how long she has been turning around
  // while she slides, round: how far. rim: where the ice begins and ends. bored: how long she has had nothing to do.
  let mode = '', since = 0, grip = 0, mark = 0, other = false, slips = false, whirl = 0, round = 0, after = null, rim = null, bored = 0;
  const slides = () => ice && !!(speed || mode), rims = () => rim || [-10, wide + 7];

  const measure = () => { wide = way.clientWidth; size = svg.getBoundingClientRect().width / 800 / (way.getBoundingClientRect().width / wide || 1) || .1; };
  const near = () => { if (!mouse || !shown) return 0; const b = box.getBoundingClientRect(), dx = mouse[0] - b.left, dy = mouse[1] - (b.top - 16); return Math.hypot(dx, dy * 1.2) < 130 ? [dx, dy] : 0; };
  const inside = () => { if (!guide || !mouse) return false; const b = way.getBoundingClientRect(); return mouse[0] > b.left - 20 && mouse[0] < b.right + 20 && mouse[1] > b.top - 20 && mouse[1] < b.bottom + 20; };
  const fresh = () => { spent = weary = 0; };
  // An act that ends early may have turned her around for a moment. She looks where she looked before it.
  const quit = () => { if (act?.dir) dir = act.dir; act = null; };
  const start = (name, then) => { quit(); act = { list: ACTS[name], i: 0, t: 0, name, then }; drowsy = 0; wake(); };

  /* One step of a gait, as angles. p runs from 0 to 1 in a stride: half of it the paw is on the ground and goes back, then it swings forward. */
  function leg(p, reach, fold, hind) {
    p -= Math.floor(p);
    const on = p < .5, a = on ? mix(-reach, reach, p * 2) : mix(reach, -reach, smooth(.5, 1, p)), bend = on ? 0 : Math.sin((p - .5) * 2 * Math.PI) * fold;
    return hind ? [a * .9 - bend * .45, bend * .9 + 4, -bend * .8, on ? -a * .5 : bend * .5] : [a - bend * .25, bend * 1.15, on ? -a * .5 : bend * .6];
  }
  function stride(kind) {
    const [reach, fold] = GAIT[kind], run = kind !== 'trot', put = {}, p = phase;
    const parts = run ? [['fn', p, 0], ['ff', p + .1, 0], ['hn', p + .52, 1], ['hf', p + .6, 1]] : [['fn', p, 0], ['ff', p + .5, 0], ['hn', p + .5, 1], ['hf', p, 1]];
    for (const [id, at, hind] of parts) { const [a, b, c, d] = leg(at, reach, fold, hind); put[id] = a; put[id + 2] = b; if (hind) { put[id + 3] = c; put[id + 'p'] = d; } else put[id + 'p'] = c; }
    const beat = Math.sin(p * 2 * Math.PI), quick = Math.sin(p * 4 * Math.PI);
    return Object.assign(put, run ? { root: beat * 6, hips: beat * 7, chest: -beat * 4, neck: 14 - beat * 7, head: 2 + beat * 4, tail: 2 + beat * 9, tail2: 4 + beat * 12, earn: -18, earf: -14 }
      : { root: quick * .8, neck: -6 + quick * 2, head: 10 - quick * 2, tail: 8 + beat * 5, tail2: 8 + beat * 8, earn: -2 + quick * 3, earf: 2 + quick * 3 });
  }
  // How far the lowest paw is below the root, so that she always stands on the line. spots: where all her joints are.
  let spots = {};
  function sole(paws = PAWS) {
    const at = spots = {}; let low = paws === PAWS ? 0 : -999;
    for (const { id, x: jx, y: jy, parent } of joints) {
      const [px, py, pa] = parent ? at[parent] : [0, 0, 0], c = Math.cos(pa), s = Math.sin(pa), own = pa + now[id] * Math.PI / 180;
      at[id] = parent ? [px + jx * c - jy * s, py + jx * s + jy * c, own] : [0, 0, own];
      if (paws.includes(id)) for (const [qx, qy] of [[-8, 12], [23, 12]]) low = Math.max(low, at[id][1] + qx * Math.sin(own) + qy * Math.cos(own));
    }
    // Lying down, it's the belly.
    if (paws === PAWS) for (const qx of [-60, 44]) low = Math.max(low, qx * Math.sin(at.root[2]) + 56 * Math.cos(at.root[2]));
    return low;
  }
  // Where she touches the ground: [place, half of its width] in px. In the air it's nowhere, and lying down it's all of her.
  function touches() {
    if (up > .6 || leap && leap.t > .15) return [];
    // The third part says which paw it is.
    const paws = grasp > .5 ? PAWS.slice(0, 2) : PAWS, low = sole(paws); if (asleep || rolled < .5 || grasp < .5 && low < 56 * Math.cos(now.root * Math.PI / 180) + 4) return [[x, 130 * size, 'all']];
    return paws.filter(id => spots[id][1] > low - 24).map(id => [x + turned * spots[id][0] * size, 28 * size, id]);
  }
  const puff = () => snowy || flakes.forEach((flake, i) => {
    const to = (i - 2) * 6;
    flake.animate([{ opacity: .95, transform: 'translate(0,0) scale(1)' }, { opacity: .9, transform: `translate(${to * .7}px,${-7 + Math.abs(to) * .3}px) scale(.9)`, offset: .45 }, { opacity: 0, transform: `translate(${to * 1.3}px,0) scale(.5)` }], { duration: 420 + i * 30, easing: 'ease-out' });
  });

  const steam = () => flakes.forEach((flake, i) => {
    const at = (i - 2) * 5.5; flake.animate([{ opacity: 0, transform: `translate(${at}px,-5px) scale(.7)` }, { opacity: .55, transform: `translate(${at + (i % 2 ? 2 : -2)}px,-15px) scale(1)`, offset: .4 }, { opacity: 0, transform: `translate(${at + (i % 2 ? -1 : 1)}px,-30px) scale(1.5)` }], { duration: 1500 + i * 130, delay: i * 5 % 4 * 190, easing: 'ease-out' });
  });

  /* How she moves on ice: speed (here it has a direction), what the ice takes from it, and what her paws can add. All numbers are px and
     seconds, for the fox on a wide screen (k: how large she is now). She brakes too late, because she never learns how slippery it is, and at the
     end of the ice she digs her claws in. */
  const BRAKE = 580, SKID = 210, BELLY = 105, GLIDE = 75, PUSH = 1050, sign = Math.sign;
  const turnTo = next => { if (mode !== next) { mode = next; since = 0; } }, stops = () => { speed = 0; mode = ''; };
  // Without speed she looks where she looked. dir is always 1 or -1: with anything between them she would stay as thin as in the middle of a turn.
  const ahead = () => { dir = sign(speed) || dir; };
  // Only from a side view, because a turn that begins in the middle of another one is a jump.
  const twirls = () => dir * turned > .9 ? .001 : 0;
  const lands = (fast, { dive, then }) => { speed = fast; whirl = dive ? twirls() : 0; slips = !dive && Math.abs(fast) > 60 && Math.random() < .45; after = then; mode = dive ? 'belly' : 'skid'; since = 0; };
  function skate(dt) {
    const k = size / .082, far = goal - x, near = Math.abs(far), to = sign(far) || dir, s = Math.abs(speed), way = Math.abs(goal - run.from), off = speed * to < 0, need = s * s / 2 / near, small = way < 42 && !hurry;
    const top = (small ? 70 + way : clamp(90 + way * 2, hurry ? 290 : 0, 640)) * k, stop = s * s / 2 / BRAKE / k, end = rims()[+(speed > 0)] - (speed > 0 ? 5 : -9), belly = mode === 'belly', wave = many => Math.sin(since * many);
    // How much too far she'll go: a part of her way to stand, but never over the end of the ice.
    const over = Math.min(stop * .2, hurry ? 5 : 22, Math.abs(end - goal));
    let pose = null, soft = 24, up = 0, force = 0, paws = 0, hard = 0, spray = 0; since += dt; round = 0;

    if ((belly || mode === 'skid') && since > .23 && s < 17) { stops(); if (near < 6) pose = POSES.stand; after?.(); after = null; }
    if (belly && mode || mode === 'skid' && (since < .38 || off || near < 60)) {
      force = belly ? -BELLY : -SKID; hard = .85; ahead(); if (since < .06) spray = 90;
      pose = belly ? POSES.splat : slips && since > .1 && since < .5 ? POSES.slip : POSES.skid;
    } else if (!pose && (mode === 'brake' ? s > 9 && near < (off ? 60 : stop * 2.5) : !off && s > 88 * k && near < stop - over)) {
      if (mode !== 'brake') { turnTo('brake'); other = !other; whirl = s > 300 * k && Math.random() < .55 ? twirls() : 0; }
      force = -BRAKE; hard = 1; spray = s * .3; if (!whirl) ahead();
      pose = whirl ? POSES.skid : { ...POSES.brake, root: -20 + wave(52) * 3 };
    } else if (mode === 'brake' && s <= 9 && near > 3.5) { speed = 0; turnTo('gasp'); }
    if (pose) force *= sign(speed) * k;
    else if (mode === 'gasp') {
      // Too far. She looks where she is, and goes back a step without turning around, as if nobody had seen it.
      pose = POSES.brake;
      if (near < 1 || near > 34) stops(); else if (since > .2) { speed = to * Math.min(52 * k, 12 + near * 9); phase += speed * dir * dt / size / 300; pose = stride('trot'); }
    } else if (off && s > 24 * k) {
      // The other way! She turns at once, but the ice carries her on. So she runs, and still goes backwards for a while.
      if (mode !== 'drift') { turnTo('drift'); grip = Math.min(grip, .3); }
      dir = to; paws = 420 * k; grip = Math.min(1, grip + dt * 2); force = to * (400 + 700 * grip) * k; hard = .95; spray = s * .3;
      pose = { ...stride('run'), root: -9, hips: 10 + wave(38) * 5, neck: 8, tail: 44, tail2: 24 };
    } else if (!off && s > 12 && s < (small ? 100 : 44) * k && need > GLIDE * k * .9) { turnTo('coast'); force = clamp(need, 24, 190 * k); }
    else if (near < (/coast|brake/.test(mode) ? 3.6 : 1.2) && s < 14) { stops(); pose = POSES.stand; }
    else if (mode === 'glide' && (since < mark || near < stop * 1.4)) force = 45 * k;
    else {
      if (mode !== 'push') { if (s < 20 && mode !== 'drift') grip = 0; turnTo('push'); mark = phase; other = !other; }
      // At first there is nothing to hold on to: the paws run, and she stays where she is.
      dir = to; grip = Math.min(1, grip + dt / (small ? .2 : hurry ? .3 : .4 + top / 3200)); const holds = grip * grip, spins = small ? 0 : 1 - grip;
      paws = mix(small ? 150 * k : Math.max(330 * k, top), Math.max(s, 60), holds); if (s < top) force = to * mix(30, small ? 420 : PUSH, holds) * k;
      pose = stride(small ? 'trot' : 'skate'); soft = 36; hard = spins * .5;
      if (spins > .2) { Object.assign(pose, { root: 7 + wave(40) * 3, hips: wave(27) * 12, neck: 20, tail: 34, tail2: 20 }); spray = -70 * spins; } else if (!small) up = Math.max(0, Math.sin(phase * 2 * Math.PI + 2.4)) * 1.6;
      if (phase - mark > .9 && s > top * .74) { turnTo('glide'); mark = clamp(.16 + s / top * .22, .2, .38); }
    }
    // Between two strides she glides with still legs.
    if (!pose) { pose = other ? POSES.skim : POSES.skim2; force *= -sign(speed); hard = .5; soft = 13; dir = to; }
    // At the end of the ice she stops, whatever it takes.
    const room = Math.abs(end - x) + .1;
    if (s > 20 && room < stop * 1.25) { force = -speed * s / 2 / room; hard = 1; spray = s * .3; ahead(); if (!/skid|belly/.test(mode)) pose = POSES.brake; }
    // Once around while she slides. If the slide ends before that, she turns back from where she is.
    if (whirl && hard > .8 && mode !== 'drift') { round = Math.cos(smooth(0, .8, whirl) * 2 * Math.PI) * dir || .01; whirl += dt; if (whirl > .8) whirl = 0; } else whirl = 0;
    const was = speed, from = x; speed += force * dt; if (was * speed < 0 && !/drift|push/.test(mode)) speed = 0;
    x += speed * dt; if ((x - end) * was > 0 && (end - from) * was >= 0) { x = end; speed = 0; }
    phase += paws * dt / size / (small ? 300 : 620);
    if (hard) trail.slide(from, x, hard * clamp(s / 60 + .3));
    if (trail.walk) trail.walk(x, dir, hard); else if (hard) trod = 0; else if (astray && (trod += Math.abs(x - from)) > 9) { trod = 0; trail.drop(x - dir * 4, dir); }
    if (spray) trail.spray(x + sign(spray) * dir * 7, spray < 0 ? -dir * 150 : speed * .7, Math.abs(spray) * dt);
    // Close enough: she stays where the ice has brought her.
    if (!slides() && Math.abs(goal - x) < 6) { goal = x; if (Math.abs(home - x) < 6) astray = false; }
    return { pose, soft, up };
  }
  const leapTo = (to, high, more) => { leap = { from: x, to, t: 0, y0: ground, y1: ground, high: Math.min(high, roof()), ...more }; leap.air = clamp(.26 + Math.hypot(to - x, leap.y1 - ground) / 420, .32, .6); dir = to < x ? -1 : 1; act = null;
    // On ice she flies only a part of the way. The rest is a slide.
    if (ice) { const f = (leap.dive ? BELLY : SKID) * size / .082 * leap.air ** 2; leap.to = x + dir * f * (Math.sqrt(1 + 2 * (Math.abs(to - x) + (leap.dive ? 0 : 4)) / f) - 1); stops(); } };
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
      const to = clamp(px, least + 36, most - 20); astray = true; if (Math.abs(to - goal) > (ice ? 13 : 1)) { goal = to; run.from = x; }
      if (Math.abs(goal - x) > 1 || slides()) return;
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
      const low = creep ? { ...stride('trot'), root: 9, neck: 34, head: -16, tail: -6, tail2: 8 } : POSES.crouch;
      return { pose: low, shake: creep ? 0 : .22, soft: 26, prick: .6 };
    }
    if (game.is === 'pounce') { if (leap) return; puff(); game = { is: 'dig', t: 0 }; goal = x; }
    if (game.is === 'dig') { if (game.t > .75) game = { is: 'lost', t: 0 }; return { pose: POSES.dive, soft: 22, shake: game.t > .25 && game.t < .6 ? .3 : 0, deep: true }; }
    if (game.t < .5) return { pose: POSES.stand, shake: game.t < .35 ? 1 : 0 };
    if (game.t < 1.1) return { pose: POSES.watch, prick: 1 };
    if (game.t < 1.6) return { pose: POSES.watch, look: 1 };
    return back(2.6);
  }

  const halt = () => { cancelAnimationFrame(frame); frame = last = 0; };
  function step(time) {
    frame = 0;
    const dt = Math.min(.05, last ? (time - last) / 1000 : .016); last = time; clock += dt;
    let pose = POSES.stand, soft = 13, shake = 0, shut, prick = 0, look, far = goal - x, deep, hold, roll, played;
    up = 0; tongue = false; const close = near();
    if (mouse) { const b = way.getBoundingClientRect(), z = b.width / wide || 1; spot = [(mouse[0] - b.left) / z, (mouse[1] - b.top) / z]; } else spot = null;
    if ((game || hurry) && (leap || Math.abs(far) > .8 || game && game.is !== 'run')) spent += dt;
    if (spent > stamina && !weary && !leap && !slides() && !(game && /pounce|dig|lost/.test(game.is))) {
      weary = performance.now(); away = false; game = null; astray = hurry = false; home = goal = x; far = 0; rests?.(); start('greet', () => { drowsy = 9.3; });
    }
    // Words like a greeting can wait, the others are finished first.
    if (guide && !weary && !leap && !game && !asleep && (!act || /greet|seek/.test(act.name))) { guide(dt, spot, clock - moved); far = goal - x; }
    if (slides()) act = null;
    if (trail && !asleep && !weary && !(act && act.name === 'caught')) { played = tease(dt); far = goal - x; }
    if (played) {
      ({ pose, soft = 14, shake = 0, prick = 0, look, deep } = played); speed = rested = drowsy = 0; act = null;
    } else if (leap) {
      leap.t += dt;
      const { from, to, t } = leap, pre = .15, air = leap.air, u = clamp((t - pre) / air);
      x = mix(from, to, u); ground = mix(leap.y0, leap.y1, u); up = leap.high * 4 * u * (1 - u); soft = leap.fall ? 18 : 26;
      pose = t < pre ? POSES.crouch : leap.dive && !ice ? u < .5 ? POSES.leap : POSES.dive : leap.fall ? u < .3 ? POSES.leap : POSES.fall : u < .72 ? POSES.leap : POSES.land;
      if (ice && u >= 1) { lands((to - from) / air, leap); trail.land(x); leap = null; }
      else if (u >= 1 && !leap.down) { leap.down = true; puff(); trail?.land?.(x, leap.dive); }
      if (leap && t > pre + air + (leap.dive ? 0 : .1)) { const { then } = leap; leap = null; then?.(); }
    } else if (ice && (slides() || Math.abs(far) > .8)) { ({ pose, soft, up } = skate(dt)); rested = 0; }
    else if (Math.abs(far) > .8) {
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
      const [name, seconds, more = {}] = act.list[act.i], { hop, y } = more; if (!act.t) { act.y = ground; if (more.steam) steam(); } act.t += dt;
      pose = POSES[name]; ({ soft = hop ? 24 : 15, shake = 0, shut, prick = 0, face: look, tongue, deep, hold, roll } = more); wag = Math.max(wag, more.wag || 0);
      if (y !== undefined) ground = mix(act.y, y, smooth(0, seconds, act.t));
      act.dir ||= dir; dir = more.back ? -act.dir : act.dir;
      if (hop) up = Math.min(hop, roof()) * 4 * clamp(act.t / seconds) * (1 - clamp(act.t / seconds));
      if (act.t >= seconds) { if (hop) ice ? trail.land(x) : puff(); act.t = 0; if (++act.i >= act.list.length) { const { then } = act; dir = act.dir; act = null; then?.(); } }
    } else {
      speed = 0; rested += dt;
      const wish = !weary && trail?.wants?.(rested), idle = [...trail?.likes?.(x) || [], 'mirror', 'loose', 'lick'];
      if (wish) start(wish); else if (ice && !weary && (bored += dt) > 4 && (playing ? !close : drowsy > 2 && drowsy < 4)) { bored = -6 * Math.random(); start(idle[Math.floor(Math.random() * idle.length)]); }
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
    // A step too far on the ice is no progress.
    if (!astray) reach = ice && (x - home) * (run.from - home) < 0 ? home : x;
    sunk *= Math.exp(-dt * 7);
    box.classList.toggle('deep', !!deep || sunk > .02);
    trail?.tick(dt, reach, asleep, x);
    // Joints follow their pose softly, so every change of mind is a movement.
    const k = 1 - Math.exp(-dt * soft), k2 = 1 - Math.exp(-dt * 11); wag *= Math.exp(-dt * .8);
    const sway = Math.sin(clock * 1.7) * 3 + Math.sin(clock * (wag > .3 ? 13 : 5)) * 13 * Math.min(1, wag), flick = clock % 4.3 < .24 ? Math.sin(clock % 4.3 / .24 * Math.PI) * 14 : 0, tremble = shake * Math.sin(clock * 62);
    for (const { id } of joints) {
      let to = pose[id] || 0;
      if (id === 'tail') to += sway + tremble * 16; else if (id === 'tail2') to += sway * 1.4 + tremble * 20; else if (id === 'head') to += tremble * 12; else if (id === 'root') to += tremble * 3; else if (id === 'earn') to -= flick + prick * 10; else if (id === 'earf') to -= prick * 10;
      now[id] += (to - now[id]) * (shake && !/[fh]/.test(id[0]) ? Math.max(k, .5) : k);
    }
    face += ((look && dir * turned > 0 ? 1 : 0) - face) * (hold ? 1 - Math.exp(-dt * 26) : k2); turned = round || turned + (dir - turned) * (1 - Math.exp(-dt * (slides() ? 13 : 20))); round = 0;
    grasp += ((hold ? 1 : 0) - grasp) * (1 - Math.exp(-dt * 16)); rolled += ((roll ? -1 : 1) - rolled) * k2;
    wink = wink < 0 ? 2.5 + (clock * 7919 % 3) : wink - dt;
    draw(shut || (wink < .13 && wink > 0), close, asleep);
    // Her paws come down one after the other, so a landing takes a moment.
    // fresh: the paws that have just come down. slides: those that move along the ground, and how far. One that is farther away than that was lifted.
    const at = touches(); flew = at.length ? Math.max(0, flew - dt * 1.4) : Math.min(.2, flew + dt); snowy = !!(feel || trail?.feel)?.(at, dt, { fresh: at.filter(([, , id]) => !stood.has(id)), slides: at.map(([x, , id]) => [x, x - stood.get(id)]).filter(([, by]) => Math.abs(by) > 45 * dt && Math.abs(by) < 30), speed: dt ? (x - was) / dt : 0, shake, tongue, wag, dir, lands: flew > .08 }); stood = new Map(at.map(([x, , id]) => [id, x])); was = x;
    // What has begun in this picture may have asked for the next one already. A second one would run beside it for good.
    if (!asleep && shown && !held) frame ||= requestAnimationFrame(step); else halt();
  }
  // Most of her stands still most of the time. Only what is new is written.
  const given = new Map();
  function put(el, name, value) {
    if (!given.has(el)) given.set(el, {});
    const own = given.get(el);
    if (own[name] !== value) el.setAttribute(name, own[name] = value);
  }
  function draw(shut, close, curled) {
    // On her back her legs are in the air, so it's her body that lies on the ground.
    const over = (1 - rolled) / 2, low = mix(grasp > .01 ? mix(sole(), sole(['fnp', 'ffp']), grasp) : sole(), 58, over), dark = curled || drowsy > 10.6;
    box.style.transform = `translate(${x.toFixed(2)}px,${(ground - up).toFixed(2)}px)`;
    if (ice) {
      // Her image is as far below the ice as she is above it, and there's none beside the ice or in the middle of a leap to another block.
      const [a, b] = rims(), half = 400 * size, { style } = flip; style.clipPath = `inset(0 ${Math.max(0, x + half - b)}px 0 ${Math.max(0, a - x + half)}px)`; style.opacity = +!(leap && leap.y0 !== leap.y1);
      style.transform = `translateY(${up}px)`; flip.firstChild.style.transform = `translateY(${up * .7}px) scaleY(-.7)`;
    }
    // She turns around and over like a sheet of paper, but never gets as thin as one.
    const thick = by => (Math.abs(by) < .3 ? by < 0 ? -.3 : .3 : by).toFixed(3);
    put(turn, 'transform', `translate(0 ${(sunk * 330 - over * 118).toFixed(1)}) scale(${thick(turned)} ${thick(rolled)})`);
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
    for (const it of tongues) put(it, 'display', tongue ? 'inline' : 'none');
    for (const lid of lids) put(lid, 'display', shut ? 'inline' : 'none');
    box.classList.toggle('asleep', !!dark);
    put(joints[0].g, 'display', dark ? 'none' : 'inline'); put(curl, 'display', dark ? 'inline' : 'none');
  }
  const run = { from: 0 };
  function wake() {
    if (asleep) { asleep = false; drowsy = 0; draw(false, 0, false); }
    if (!frame && shown && !held && !calm.matches) frame = requestAnimationFrame(step);
  }
  function still() { x = goal = home; astray = false; reach = x; stops(); trail?.tick(9, x, true, x); trail?.tick(9, x, true, x); Object.assign(now, Object.fromEntries(joints.map(j => [j.id, POSES.sit[j.id] || 0]))); face = 1; draw(false, 0, false); }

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
    el: box, get acts() { learn(); return Object.keys(ACTS); }, measure,
    // Another season has put new ground under her. She stays where she is and looks at it. If she was asleep, she soon sleeps on. by: her
    // way begins at another height now.
    on(is) {
      const { by = 0 } = is; ({ trail = trail, ice = ice, temper = temper } = is); ground += by; if (leap) { leap.y0 += by; leap.y1 += by; } learn(); stops(); after = null; whirl = tired = 0; if (game && !leap) { game = null; if (astray) { goal = home; run.from = x; } }
      if (!shown) return; if (calm.matches) return still();
      const slept = asleep || weary; if (asleep) wake(); if (!act && !leap && !held && Math.abs(goal - x) < 1) start('sniff', slept ? () => { drowsy = 9.3; } : undefined);
    },
    // She comes along the line from its beginning.
    show(is) {
      if (is === shown) return;
      shown = is; box.hidden = !is; measure();
      if (!is) { halt(); stops(); leap = act = game = null; astray = asleep = found = false; drowsy = sunk = grasp = 0; rolled = 1; turned = dir; } else { x = goal = home = reach = run.from = -30; if (calm.matches) still(); else wake(); }
    },
    // For a guide: put her somewhere (deep: under the snow, she comes out), let her leap to another height, hurry, and stop her
    // clock while nobody sees her.
    place(to, y, deep) { x = goal = home = reach = run.from = to; ground = y; stops(); leap = game = null; astray = false; if (deep) sunk = 1; if (calm.matches) still(); else { draw(asleep, 0, asleep); wake(); } },
    leap(to, y, high, then, fall) { goal = home = to; leapTo(to, high, { y1: y, then, fall }); if (asleep) wake(); }, face(to) { dir = to; if (act) act.dir = to; }, zone(is) { zone = is; rim = is[4]; }, hurry(is) { hurry = is; },
    hold(is) { held = is; if (is) { fresh(); halt(); } else if (!asleep) wake(); },
    get x() { return x; }, get to() { return dir; }, get reach() { return shown ? reach : undefined; },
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
      const [least, ahead, past] = trail ? [5, ice ? 30 : 19, end > wide - 9 ? ice && wide > 520 ? -58 : -24 : 1] : [270 * size, 460 * size, 240 * size], most = end + past;
      if (over !== undefined || home > most + 1 || home - tip < least) this.go(Math.min(most, tip + ahead), over);
    },
    // The end of the tour: she dives into the snow, comes out, shakes herself and is happy.
    dive() {
      if (!trail || calm.matches || !shown || x < wide - 130) return this.act('joy');
      wake(); game = null; astray = false; found = true; home = goal = wide - (ice ? 14 : 6);
      if (ice) return leapTo(goal, 16, { dive: true, then: () => start('caught') });
      leapTo(goal, 26, { dive: true, then: () => start('caught') });
    },
    get at() { return home; }, get sliding() { return slides(); }, get moving() { return !!leap || slides() || Math.abs(goal - x) > .8; },
    play(is) {
      if (is === playing) return;
      playing = is; drowsy = rested = 0;
      if (calm.matches || !shown) return;
      if (is) { const slept = asleep; wake(); if (!game) start(slept ? 'stretch' : 'hop'); } else { quit(); wag = 1.5; wake(); }
    },
    // Up over the edge that is ground 0, from y below it. slips: not at the first try. drop: she lets go, while she still hangs there.
    climb(to, y, slips, then) { this.place(to, y); grasp = 1; Object.assign(now, POSES.reach); start(slips ? 'slips' : 'climb', then); }, drop(then) { start('drop', then); }, get hangs() { return grasp > .5; },
    act(name) {
      learn();
      // On ice she may still be on her way at the great moment. Then she does it as soon as she's here.
      if (ice && name === 'joy' && !guide && !found && shown && !calm.matches && x >= wide - 130) return this.dive();
      if (ACTS[name] && shown && !calm.matches && !game && !(act?.name === 'caught') && !leap?.dive) { wake(); start(name); }
    },
    sleep() { quit(); playing = false; drowsy = 9.6; wake(); },
  };
};
