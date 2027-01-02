// SPDX-License-Identifier: GPL-3.0-or-later
// node tools/fox.cjs [SEED]     plays the small fox (pup.js) on the line, on the rows, on a button and on a wide one, with a clock of its own, so an hour of her
// takes seconds: each act, each act cut off, and many situations in a random order. She looks to the right (1) or to the left (-1), and between
// them she's thin only for the moment of a turn. After each act her joints come back. A fault names what she did before it. The same SEED plays
// the same again. Once more with the acts of each style that brings its own (CFPup.more, one entry for the snow and one for the water),
// each in a run of its own, and then with both, as on a page that has been through both seasons.
const { chromium } = require('playwright-core'), { exe, gpu } = require('./browser.cjs'), { readFileSync } = require('node:fs'), path = require('node:path');
const seed = +process.argv[2] || 1, page = file => readFileSync(path.join(process.env.PAGE || path.join(__dirname, '../page'), file), 'utf8');

// Runs in the page.
function play([ground, seed, rounds, coats]) {
  const random = Math.random = () => (seed = seed * 16807 % 2147483647) / 2147483647, pick = list => list[Math.floor(random() * list.length)];
  // wide: the store button of the first screen.
  const onButton = ground === 'button' || ground === 'wide', wide = { button: 90, wide: 299, line: 900, rows: 400 }[ground], middle = wide / 2, bad = {}, log = [], nothing = () => {};
  const way = document.body.appendChild(Object.assign(document.createElement('div'), { style: `position:absolute;left:100px;top:300px;height:34px;width:${wide}px` }));
  const trail = Object.fromEntries(['tick', 'land', 'spray', 'slide', 'drop', 'walk', 'measure'].map(name => [name, nothing])), ice = { trail, ice: true, temper: 'chase' };
  // Whoever leads her starts things from inside a picture, as perch.js and stairs.js do.
  let word = null; const guide = () => { const now = word; word = null; now?.(); };
  const pup = CFPup(way, { button: { guide }, wide: { guide }, line: ice, rows: { ...ice, guide, stamina: 8 } }[ground]), turn = pup.el.querySelector('.turn');
  const fault = (what, now) => { bad[what] ||= `${what}: ${log.slice(-5).join(', ')} (${now})`; };
  let was = null, thin = 0;
  function run(seconds) {
    for (let i = 0; i < seconds * 60; i++) {
      const goes = tick(1000 / 60), shape = turn.getAttribute('transform'), [a, b] = shape.match(/scale\((\S+) (\S+)\)/).slice(1).map(Number), narrow = Math.abs(a) < .85 || Math.abs(b) < .85;
      if (goes > 1) fault('her clock runs more than once in a picture', `${goes} times`);
      if (Math.abs(pup.to) !== 1 || !Number.isFinite(a + b)) fault('she has no direction', `${pup.to}, ${shape}`);
      thin = narrow ? thin + 1 : 0; if (thin === 40 || narrow && !goes) fault('she stays in the middle of a turn', shape);
      if (was && Math.max(Math.abs(a - was[0]), Math.abs(b - was[1])) > .72) fault('she jumps from one side to the other', `${was} to ${a},${b}`);
      was = [a, b];
    }
  }
  const come = () => { pup.show(false); pup.show(true); pup.place(middle, 0); was = null; }, mouse = (x, y) => dispatchEvent(new PointerEvent('pointermove', { clientX: x, clientY: y, pointerType: 'mouse' }));
  // The angles of her legs, her back and her neck, which don't sway, and how she stands, a moment into listening.
  const angles = () => Object.fromEntries([...turn.querySelectorAll('[data-j]')].filter(g => /^([fh]|root|chest|neck)/.test(g.dataset.j)).map(g => [g.dataset.j, +g.getAttribute('transform').match(/rotate\((.*)\)/)?.[1]]));
  const listens = () => { pup.act('listen'); run(.45); return { joints: angles(), shape: turn.getAttribute('transform').match(/scale\((.*)\)/)[1].split(' ').map(by => Math.abs(by)) }; };
  come(); pup.face(-1); run(.4); const still = listens(), own = coats.flatMap(coat => { const acts = Object.keys(CFPup.more?.[coat]?.({}) || {}); if (!acts.length) fault(`CFPup.more has no acts for ${coat}`); return acts; });
  if (coats.length === 1) for (const act of own) if (!pup.acts.includes(act)) fault('she doesn\'t know an act of the style', act);
  // Nothing cuts off caught, the end of the tour: it's always played whole.
  for (const act of pup.acts) for (const cut of onButton && act !== 'caught' ? [9, .2, .5, .8, 1.1, 1.4, 2] : [9]) {
    come(); pup.face(-1); run(.4); log.push(`${act}${cut < 9 ? ` for ${cut} s` : ''}`); pup.act(act); run(Math.min(cut, 5)); if (cut < 9) { log.push('listen'); pup.act('listen'); run(1.2); }
    if (onButton && pup.to !== -1) fault('she looks the other way after an act', pup.to);
    const is = listens(), off = Object.keys(still.joints).filter(id => !(Math.abs(is.joints[id] - still.joints[id]) <= 1.5));
    if (off.length) fault('her joints don\'t come back after an act', off.map(id => `${id} ${is.joints[id]} and not ${still.joints[id]}`).slice(0, 3).join(', '));
    if (is.shape.some((by, i) => !(Math.abs(by - still.shape[i]) <= .05))) fault('she stays squeezed after an act', `${is.shape} and not ${still.shape}`);
    run(.75);
  }
  // An act that is asked for during it is refused. By then she sits, and listening would stand her up.
  const during = asks => { come(); pup.face(-1); run(.4); pup.act('caught'); run(2); if (asks) pup.act('listen'); run(.6); return angles(); };
  const alone = during(false), asked = during(true), took = Object.keys(alone).filter(id => !(Math.abs(asked[id] - alone[id]) <= 1.5));
  log.push('caught, and listen during it');
  if (!pup.acts.includes('caught')) fault('she doesn\'t know caught', 'at the start');
  else if (took.length) fault('another act cuts off caught', took.map(id => `${id} ${asked[id]} and not ${alone[id]}`).slice(0, 3).join(', '));
  run(5); const after = listens(), left = Object.keys(still.joints).filter(id => !(Math.abs(after.joints[id] - still.joints[id]) <= 1.5));
  if (left.length) fault('she doesn\'t stand right after caught', left.map(id => `${id} ${after.joints[id]} and not ${still.joints[id]}`).slice(0, 3).join(', '));
  run(.75);
  const deeds = {
    act: () => { const act = pick(pup.acts); pup.act(act); return act; }, go: () => { const to = Math.round(random() * wide); pup.go(to, random() < .3); return `go to ${to}`; }, mouse: () => { const x = Math.round(random() * wide); mouse(100 + x, 280 + random() * 30); return `pointer at ${x}`; }, off: () => { mouse(5, 5); return 'pointer away'; },
    hold: () => { pup.hold(true); for (let i = 0; i < 9; i++) tick(16); pup.hold(false); was = null; return 'out of sight for a moment'; }, come: () => { come(); return 'comes anew'; }, leap: () => { pup.leap(random() * wide, 0, 20, null, random() < .5); return 'leap'; }, sleep: () => { pup.sleep(); return 'sleep'; }, rest: () => { run(4); return 'rest'; },
    ...ground !== 'line' ? { word: () => { const act = pick(pup.acts), to = random() * wide; word = () => random() < .5 ? pup.act(act) : pup.go(to); return `is told ${act}`; } } : {},
    ...onButton ? { climb: () => { pup.face(-1); pup.climb(middle, 40, random() < .5); return 'climb'; } } : { play: () => { const is = random() < .5; pup.play(is); return is ? 'play' : 'pause'; }, dive: () => { pup.dive(); return 'dive'; }, lead: () => { const at = Math.round(random() * wide); pup.lead(at, at + 90); return `frost at ${at}`; } },
  }, names = [...Object.keys(deeds), 'act', 'mouse'];
  for (let i = 0; i < rounds; i++) { log.push(deeds[pick(names)]()); run(random() * random() * 3); }
  return Object.values(bad);
}
(async () => {
  const browser = await chromium.launch({ executablePath: exe, args: gpu });
  const FILES = { snow: 'dust.js', water: 'water.js' };
  const faults = (await Promise.all([[], ['snow'], ['water'], ['snow', 'water']].flatMap(coats => ['button', 'wide', 'line', 'rows'].map(ground => [coats, ground])).map(async ([coats, ground]) => {
    const tab = await browser.newPage({ viewport: { width: 1200, height: 600 } }), errors = []; tab.on('pageerror', error => errors.push(error.message)); tab.on('console', line => { if (line.type() === 'error') errors.push(line.text()); });
    await tab.evaluate(() => {
      let time = 0, count = 0; const calls = new Map(); performance.now = () => time;
      window.requestAnimationFrame = call => (calls.set(++count, call), count); window.cancelAnimationFrame = id => calls.delete(id);
      // One picture. Says if she's still moving.
      window.tick = ms => { time += ms; const now = [...calls.values()]; calls.clear(); for (const call of now) call(time); return calls.size; };
    });
    await tab.addStyleTag({ content: page('pup.css') }); for (const file of ['pup.js', ...coats.length ? ['trail.js', ...coats.map(coat => FILES[coat])] : [], 'pup-looks.js']) await tab.addScriptTag({ content: page(file) });
    // An error inside one of her pictures ends the play.
    const found = await tab.evaluate(play, [ground, seed, 1500, coats]).catch(error => [`error ${error.message.split('\n')[0]}`]);
    return [...found, ...errors.slice(0, 1).map(text => `error ${text}`)].map(text => `${ground}${coats.length ? ` with ${coats.map(coat => FILES[coat]).join(' and ')}` : ''}: ${text}`);
  }))).flat();
  await browser.close(); console.log(faults.join('\n') || `the fox, seed ${seed}: no faults`); process.exit(faults.length ? 1 : 0);
})();
