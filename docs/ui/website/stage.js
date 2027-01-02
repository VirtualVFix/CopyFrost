// SPDX-License-Identifier: GPL-3.0-or-later
// One stage of ../website.html: the real line, time rows, buttons and fox of the website, in any kind of ice and any style. The page
// says { act: name } to it, and it says { stage, high, acts } back. Everything works from the disk, where a page may not look into
// another one and may not read a file. See stage.html for what the address may say.
(async () => {
  const asked = new URLSearchParams(location.search), get = (name, usual) => asked.get(name) || usual, root = document.documentElement, page = new URL('../../../website/page/', location.href);
  const style = get('style', 'ice'), show = get('show', 'both'), [from, kind] = get('ice', '-').split('-');
  const OVER = { 'light-snow': 'snow', wet: 'water' }, CAPS = { snow: 'snow-caps', 'light-snow': 'snow-caps', wet: 'dew' }, line = get('line', style === 'snow' ? 'snow' : 'ice'), over = OVER[style] || '', temper = get('temper', line === 'snow' ? 'hunt' : 'chase');
  // A kind of ice that was asked for stays below each style, below deep snow, too. The ones in old/ are dark. DUSK: those that need kinds.js, and how
  // much darker each of them is where she hasn't been.
  const here = location.href, DUSK = { first: .54, melting: .54, clear: .44, frosted: .44 }, dark = DUSK[from] || from === 'fine', looks = new URL(...from === 'pale' ? ['pale.js', here] : dark ? [`old/${from}.js`, here] : ['ice-looks.js', page]), deep = from && line === 'snow';
  // The time rows of the page (#privacy). Ferns of frost grow in them on every ground but the ice (events.js).
  const ROWS = '<dl class="ice"><div><dt>Secrets</dt><dd>10 minutes</dd></div><div><dt>Media</dt><dd>24 hours</dd></div><div><dt>Text, code and data</dt><dd>7 days</dd></div><div><dt>Links and files</dt><dd>30 days</dd></div><div><dt>Colors and pins</dt><dd>No time limit</dd></div></dl>';
  const lay = box => { box.innerHTML = ROWS; box.firstChild.classList.toggle('pale', line !== 'ice' && !deep); };
  const NAMES = ['Kept', 'Find', 'Filter', 'Paste', 'Menu', 'Screenshot', 'Transform', 'Edit', 'Four views', 'Key and pin', 'Customize', 'Enjoy'], LONG = 3.4, PLAIN = ['plain', 'fox'];
  const make = html => { const box = document.createElement('div'); box.innerHTML = html; document.body.append(box.firstElementChild); return document.body.lastElementChild; };
  const load = name => new Promise((done, fail) => document.body.append(Object.assign(document.createElement('script'), { src: name.href || new URL(name + '.js', page), onload: done, onerror: fail })));
  const sheet = (href, first) => new Promise(done => document.head[first ? 'prepend' : 'append'](Object.assign(document.createElement('link'), { rel: 'stylesheet', href, onload: done, onerror: done })));
  // The scripts of the page ask for their pictures beside the page. The ferns come as text, because the frost reads their points (art.js).
  if (DUSK[from] || /top|motion|buttons/.test(show)) await load(new URL('art.js', here));
  document.head.prepend(Object.assign(document.createElement('base'), { href: page }));
  const { get: read, set: write } = Object.getOwnPropertyDescriptor(HTMLImageElement.prototype, 'src');
  Object.defineProperty(HTMLImageElement.prototype, 'src', { configurable: true, get: read, set(to) { write.call(this, /ice-bloom-dark/.test(to) ? FERNS : to); } });
  Object.assign(root.dataset, { style, line, over, tone: from === 'pale' ? kind : '' }); if (temper === 'chase') root.dataset.chase = 'yes';
  // The large stages are enlarged by CSS, so their canvases need more points.
  if (/fox|top|motion/.test(show)) { const real = devicePixelRatio; Object.defineProperty(window, 'devicePixelRatio', { get: () => real * 3.4 }); }
  // In the order of the page, and before the style of the stage
  await Promise.all(['below', 'pup', 'take'].map(name => sheet(new URL(name + '.css', page), true)));

  const scripts = async () => {
    await load('pup'); await load('trail'); if (line === 'ice' || deep) await load(looks); if (dark) await load(new URL('old/dark.js', here));
    if (from) { await load(new URL('kinds.js', here)); if (DUSK[from]) { await CFLooks.ready?.(kind); CFKinds.wrap(CFLooks, kind, DUSK[from], DUSK[from] < .5); } }
    if (over) await load(over === 'snow' ? 'dust' : 'water'); await load('pup-looks');
  };

  // The line of the tour, with a short tour of its own
  function live() {
    const steps = !PLAIN.includes(line), none = () => {}, ACTS = ['sniff', 'listen', 'shake', 'glance', 'stretch', 'hop'];
    const night = document.querySelector('.night'), row = night.querySelector('.row'), bits = document.querySelector('.bits'), play = bits.querySelector('[data-do=play]');
    row.innerHTML = `<div class="way">${!steps ? '<i class="track"><i></i></i>' : ''}<ol>${NAMES.map(n => `<li>${n}</li>`).join('')}</ol></div>`;
    const way = row.firstChild, cells = [...way.querySelectorAll('li')], trail = steps ? CFTrail(way, line) : null, pup = line === 'plain' ? { measure: none, play: none, lead: none, act: none, dive: none, show: none } : CFPup(way, { trail, temper, ice: steps && !/snow|fire/.test(line) });
    if (!steps) way.classList.add('was');
    let scene = 0, sec = 0, last = 0, going = false, leaps, trick = false, spans = [], wide = 0;
    const measure = () => { wide = way.clientWidth; spans = cells.map(li => [li.offsetLeft, li.offsetLeft + li.offsetWidth]); pup.measure(); trail?.measure(spans); };
    const go = (to, leap) => { scene = to; sec = 0; leaps = leap; trick = false; cells.forEach((li, i) => li.classList.toggle('now', i === to)); };
    const set = on => { going = on; pup.play(on); play.textContent = on ? 'Pause' : 'Play'; };
    function tick(time) {
      const dt = Math.min(.05, (time - last) / 1000 || 0), [a, b] = spans[scene]; last = time; if (going) sec += dt;
      const tip = a + (b - a) * Math.min(1, sec / LONG); way.style.setProperty('--done', tip / wide); pup.lead(tip, b, leaps); leaps = undefined;
      if (!trick && !pup.moving && sec > (scene === 11 ? .9 : 1.5)) { trick = true; if (scene === 11) pup.dive(); else if (scene % 2) pup.act(ACTS[scene >> 1]); }
      if (night.classList.contains('near')) { const room = night.clientWidth / 2.2; row.style.translate = `${-Math.max(0, Math.min(wide + 28 - room, tip - room * .45))}px`; } else row.style.translate = '';
      if (sec > LONG) { if (scene < 11) go(scene + 1, true); else if (sec > 9) { set(false); sec = LONG; } }
      requestAnimationFrame(tick);
    }
    cells.forEach((li, i) => li.onclick = () => { go(i); if (!going) set(true); });
    bits.onclick = ({ target }) => {
      const what = target.dataset?.do; if (what === 'play') { if (!going && scene === 11 && sec >= LONG) go(0); set(!going); } if (what === 'end') { go(10); set(true); }
      if (what === 'near') { const on = target.getAttribute('aria-pressed') !== 'true'; target.setAttribute('aria-pressed', on); night.classList.toggle('near', on); way.style.setProperty('--full', (on ? night.clientWidth - 52 : 0) + 'px'); requestAnimationFrame(measure); }
    };
    addEventListener('resize', measure); measure(); go(0); pup.show(true); requestAnimationFrame(tick);
    new IntersectionObserver((seen, eye) => { if (seen[0].isIntersecting) { eye.disconnect(); set(true); } }, { threshold: .8 }).observe(night);
  }

  // The fox alone, large, on one long block. Between two acts of the gallery she stands where she is.
  function large() {
    const row = make('<div class="big"><div class="row"><div class="way"><ol><li></li></ol></div></div></div>').firstChild, way = row.firstChild, trail = CFTrail(way, line); let wide = 0;
    const pup = CFPup(way, { trail, temper, ice: line === 'ice', guide: temper === 'chase' ? () => {} : null });
    const measure = () => { wide = (innerWidth || 900) / 3.4 - 32; way.style.width = wide + 'px'; row.parentNode.style.setProperty('--row', '1'); row.style.top = 330 / 3.4 - 50 + 'px'; pup.measure(); trail.measure([[0, wide]]); };
    measure(); pup.show(true); pup.play(true); pup.place?.(wide * .3, 0); addEventListener('resize', () => { measure(); pup.place(wide * .5, 0); });
    let steps = 0, frame = time => { const { x } = way.querySelector('.pup').getBoundingClientRect(), at = (x - way.getBoundingClientRect().x) / 3.4; steps = Math.max(steps * .998, at); way.style.setProperty('--done', at / wide); requestAnimationFrame(frame); }; requestAnimationFrame(frame);
    // What she does in a puddle she does in the nearest one.
    let wait = 0; const place = name => { const fits = x => trail.likes?.(x)?.includes(name); if (!fits() && !['paddle', 'plop', 'drink'].includes(name)) return null; for (let far = 0; far < wide; far += 4) for (const x of [pup.at - far, pup.at + far]) if (x > 24 && x < wide - 24 && fits(x) && (name === 'drink' || fits(x - 9) && fits(x + 9))) return far ? x : null; return null; };
    const side = () => pup.at > wide / 2 ? wide * .12 : wide * .88;
    // Ways to get from one side to the other
    const MOVES = { walk() { pup.hurry(false); pup.go(pup.at + (pup.at > wide / 2 ? -1 : 1) * wide * .3); }, run() { pup.hurry(true); pup.go(side()); }, leap() { pup.go(pup.at + (pup.at > wide / 2 ? -46 : 46), true); }, sleep() { pup.sleep(); },
      // Luck decides if she turns around when she brakes, and if she slips when she lands. Here she always does.
      twirl() { sure(MOVES.run); }, slip() { sure(MOVES.leap); },
      // What she does at the end of the tour
      dive() { const go = () => { pup.dive(); }; if (wide - pup.at < 100) return go(); pup.hurry(true); pup.go(wide - 90); then(go); },
      // A pointer comes, moves a little and keeps still.
      [temper === 'chase' ? 'follow' : 'pounce']() {
        const box = way.getBoundingClientRect(), far = Math.min(temper === 'chase' ? wide * .6 : 95, wide * .7), to = pup.at + (pup.at > wide / 2 ? -far : far); let t = 0;
        hand = setInterval(() => { t += 60; if (t > 5600) return leave(); if (t < 900) window.dispatchEvent(new PointerEvent('pointermove', { pointerType: 'mouse', clientX: box.x + (to + Math.sin(t / 90) * 3) * 3.4, clientY: box.y - 6 * 3.4 })); }, 60);
      } };
    if (line !== 'ice') delete MOVES.twirl, delete MOVES.slip; if (wide < 200) delete MOVES.twirl;
    const chance = Math.random; let hand = 0;
    const leave = () => { clearInterval(hand); if (hand) document.documentElement.dispatchEvent(new PointerEvent('pointerleave', { pointerType: 'mouse' })); hand = 0; };
    const then = next => { wait = setInterval(() => { if (!pup.moving) { clearInterval(wait); next(); } }, 60); };
    const sure = move => { Math.random = () => 0; move(); then(() => { Math.random = chance; }); };
    return { acts: [...Object.keys(MOVES), ...pup.acts], act(name) { clearInterval(wait); leave(); Math.random = chance; if (MOVES[name]) return MOVES[name](); const to = place(name); if (to === null) return pup.act(name); pup.hurry(false); pup.go(to); then(() => setTimeout(() => pup.act(name), 160)); } };
  }

  // Frost, snow or water on the buttons that are there, and the fox on Top (perch.js). The hidden rows are for her rule about them.
  // It gets warm from its middle, as if somebody pointed there (rime.js).
  const heat = (button, type) => { const { x, y, width, height } = button.getBoundingClientRect(); button.dispatchEvent(new PointerEvent(type, { clientX: x + width / 2, clientY: y + height / 2 })); };
  // perch.js asks where the first screen and its button are. Where a stage has none, they're there and can't be seen.
  const cover = async () => { lay(make('<div hidden></div>')); if (!document.querySelector('.hero')) document.body.prepend(Object.assign(document.createElement('div'), { className: 'hero', hidden: true, innerHTML: '<i class="pause"></i>' })); await load('rime'); if (CAPS[style]) await load(CAPS[style]); await load('perch'); };
  async function top() {
    const row = make('<div class="big"><div class="row"><button class="to-top on" type="button">Top</button></div></div>').firstChild, button = row.firstChild; row.style.cssText = `left:${innerWidth / 6.8 - button.offsetWidth / 2}px;top:46px;width:120px;height:50px`;
    await cover();
    // The button goes, and she comes back up with it. She slips each third time, the second time first. Here the gallery says when, so
    // she climbs unseen until it's her turn for it.
    let climbs = 1, turn = 0, wait = 0; const soon = ms => new Promise(done => setTimeout(done, ms)), come = () => { climbs++; button.classList.add('on'); };
    const gone = async () => { button.classList.remove('on'); do await soon(50); while (root.classList.contains('leaps')); };
    async function climb(slips) {
      const mine = ++turn; await Promise.all([gone(), soon(900)]); if (mine !== turn) return; row.classList.add('waits');
      while (climbs % 3 === 1 !== slips) { come(); await soon(50); await gone(); if (mine !== turn) return; }
      row.classList.remove('waits'); come(); return mine;
    }
    const MOVES = { climb: () => climb(false), slips: () => climb(true),
      // The button goes while she still hangs there.
      async fall() { const mine = await climb(true); await soon(900); if (mine && mine === turn) climb(false); },
      warm() { heat(button, 'pointerenter'); clearTimeout(wait); wait = setTimeout(() => heat(button, 'pointerleave'), 7000); } };
    return { acts: [...Object.keys(MOVES), 'greet', 'joy', 'wake', ...CFPerch.acts], act: name => MOVES[name] ? MOVES[name]() : CFPerch.act(name) };
  }

  // Play and Pause freeze while they rest, as on the page (take.js, opening.js).
  function rests(button, play, pause) {
    const frost = CFRime(button, FERNS); let is; const set = on => { is = on; button.dataset.is = on ? 'play' : 'pause'; button.querySelector('span').textContent = on ? play : pause; frost.set(on); };
    button.onclick = () => set(!is); return set;
  }

  // On the button of the motion, where she has room to walk, hop and leap. It rests, so it's frozen until a click warms it.
  const WAYS = ['stroll', 'hops', 'vault'];
  async function motion() {
    const row = make('<div class="big"><div class="row hero here"><p></p><div><button class="pause" type="button"><span>Play motion</span></button></div></div></div>').firstChild, button = row.querySelector('button'), fit = () => { row.style.zoom = 1; row.style.zoom = Math.min(3.4, innerWidth / (button.offsetWidth + 24)); };
    make('<button class="to-top" type="button" hidden></button>'); fit(); addEventListener('resize', fit);
    await cover(); const set = rests(button, 'Play motion', 'Pause motion'); set(true); let wait = 0; const warm = () => { set(false); clearTimeout(wait); wait = setTimeout(set, 7000, true); };
    return { acts: [...WAYS, 'warm', 'greet', 'wake', ...CFPerch.acts], act: name => name === 'warm' ? warm() : CFPerch.act(name) };
  }

  // All buttons that freeze, in their real size
  async function buttons() {
    const tab = (name, on) => `<button type="button" role="tab" aria-selected="${on}">${name}</button>`;
    const keys = make(`<div class="all-buttons"><button class="store" type="button">Coming to the Mac App Store</button><button class="onward" type="button"><span>Play</span><kbd aria-hidden="true">Space</kbd></button><a class="go" role="button" tabindex="0">Open the full tutorial</a><button class="pause" type="button"><span>Pause motion</span></button><div class="tabs group show">${tab('Photo', true)}${tab('PDF', false)}${tab('Code', false)}</div><div class="corner"><button class="to-top on" type="button">Top</button></div></div>`);
    await cover(); const rest = [['.onward', 'Play', 'Pause'], ['.pause', 'Play motion', 'Pause motion']].map(([name, ...words]) => { const set = rests(keys.querySelector(name), ...words); set(name === '.onward'); return set; });
    keys.querySelector('.tabs').onclick = ({ target }) => { if (target.role === 'tab') for (const one of keys.querySelectorAll('[role=tab]')) one.setAttribute('aria-selected', one === target); };
    const all = [...keys.querySelectorAll('button,a')], MOVES = { warm() { for (const one of all) heat(one, 'pointerenter'); for (const set of rest) set(false); }, freeze() { for (const one of all) heat(one, 'pointerleave'); for (const set of rest) set(true); } };
    return { acts: Object.keys(MOVES), act: name => MOVES[name]() };
  }

  // The clock window of the seasons, large. A click turns it, as on the page, but nothing else is here that could follow.
  async function clock() {
    make('<div class="big clock"><div class="season" hidden><button class="season-button" type="button"><span class="dial"></span></button><span class="season-hint" aria-hidden="true">Change the season</span><span class="season-name unseen" role="status" aria-live="off"></span></div></div>');
    window.CFLater = { scripts: async () => {} }; root.classList.add('loaded'); await load('events'); CFEvents.wear(CFEvents.look('?season=frost')); await load('seasons');
  }

  if (show === 'line' || show === 'both') make('<div class="night"><div class="row"></div></div>'), make(`<div class="bits"><button data-do="play">Play</button><button data-do="end">Jump to the end</button><button data-do="near" aria-pressed="false">Look closer</button></div>`);
  if (show === 'rows' || show === 'both') lay(make('<div class="rows"></div>'));
  if (show === 'clock') await clock(); else await scripts(); if (show === 'line' || show === 'both') live(); if (show === 'rows' || show === 'both') await load('stairs');
  if (deep) CFKinds.under(document.querySelector('.way'), document.querySelector('.ice'));
  const high = () => Math.ceil(Math.max(...[...document.body.children].filter(el => el.matches('.big,.bits,.rows,.all-buttons')).map(el => el.getBoundingClientRect().bottom)) + (/both|line|rows/.test(show) ? 14 : 0));
  const stage = { fox: large, top, motion, buttons }[show]; const { acts, act } = stage ? await stage() : {}, tell = what => parent.postMessage({ stage: what, high: high(), acts }, '*');
  addEventListener('message', ({ source, data }) => { if (source === parent && acts?.includes(data?.act)) act(data.act); });
  addEventListener('resize', () => tell('size')); root.classList.add('ready'); tell('ready');
})();
