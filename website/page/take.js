// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// One take. Twelve scenes, each with its own clock. The visitor chooses the scene (flow.js), then time plays it once, and it
// rests on a complete picture. Only the tour goes on from scene to scene: Play the tour, the button Play and the Space key
// start it, and whatever the visitor does with the page stops it.
(() => {
  'use strict';
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const one = (selector, root = document) => root.querySelector(selector);
  const clamp = (value, low = 0, high = 1) => Math.min(high, Math.max(low, value));
  const smooth = (a, b, value) => { const t = clamp((value - a) / (b - a)); return t * t * (3 - 2 * t); };
  const mix = (a, b, t) => a + (b - a) * t;
  const calm = matchMedia('(prefers-reduced-motion: reduce)'), root = document.documentElement;
  // ?style=simplify in the address: the page stays as a slow line shows it, with slides, and loads no more. ?simple=10 holds it for ten seconds.
  const asked = new URLSearchParams(location.search), held = asked.get('style') === 'simplify' ? '' : /^\d*$/.test(asked.get('simple') ?? 'no') ? asked.get('simple') : null;
  // What the page wears today, or what the address asks for (events.js). On ice and fire, and with ?cursor=chase, the small fox runs to
  // the pointer. Everywhere else she hunts it.
  // Without events.js it's the usual ice.
  const { style, line: ground, over = '' } = window.CFEvents?.look(location.search) || { style: 'ice', line: 'ice' };
  Object.assign(root.dataset, { style, line: ground, over });
  // A key has just chosen this style, so its button gets the focus back when it's here (seasons.js).
  const { chosen, ...place } = history.state || {}; if (chosen) { root.dataset.chosen = 'yes'; try { history.replaceState(place, ''); } catch { /* A browser may limit how often. */ } }
  if (!/plain|fox|snow/.test(ground) || asked.get('cursor') === 'chase') root.dataset.chase = 'yes';
  // The rows are plain ice from the beginning. On every other ground ferns of frost grow in them.
  root.classList.toggle('pale', ground !== 'ice');
  // The page is the tour, or the scenes stand one below the other (reduced motion, or a script is missing).
  const touring = () => root.classList.contains('moves');
  // To the scene beside this one, with an arrow key or a swipe. This one is for scenes below each other.
  let step = way => { if (seen() < scenery.length) scenery[seen() + way]?.scrollIntoView({ block: 'start', behavior: 'instant' }); };
  const none = () => {}, FERNS = '../shared/art/ice-bloom-dark.webp', UPRIGHT = matchMedia('(max-aspect-ratio:1079/1000)');
  const next = one('#more'), scenery = [one('#top'), ...all('.scenes>.scene')], opening = window.CFOpening?.(held === '');
  // The film of the opening goes first. This ends when it doesn't need the line.
  const free = () => Promise.resolve(opening?.free());
  calm.addEventListener('change', () => location.reload());
  stand();
  load();

  // The page loads in steps, so a slow line never carries two of them at once. "Loading" in docs/engineering/site-style.md says why
  // they come in this order. Whoever is in the tour gets the pictures of the setup earlier and the film of the opening last.
  async function load() {
    const idle = () => new Promise(done => window.requestIdleCallback ? requestIdleCallback(done, { timeout: 1500 }) : setTimeout(done, 200));
    // A part that doesn't load is left out. A fault in it is told, and the next part comes.
    const part = (group, then = none) => free().then(() => CFLater.scripts(group)).then(idle).then(() => true, none).then(here => here && then()).catch(error => setTimeout(() => { throw error; }));
    const loaded = new Promise(done => document.readyState === 'complete' ? done() : addEventListener('load', done, { once: true }));
    // All scripts have run then, so what follows the tour has its height.
    await new Promise(done => document.readyState === 'complete' ? done() : addEventListener('DOMContentLoaded', done, { once: true }));
    const tour = touring() ? begin() : null;
    await loaded;
    opening?.turn();
    if (held !== null) await new Promise(done => { if (+held) setTimeout(done, held * 1000); });
    if (tour) { await pictures(); tour.run(); }
    if (window.CFLater) opening?.load();
    await free();
    if (tour?.seen()) await tour.setup();
    root.classList.add('frosted');
    if (!window.CFLater) return;
    await part('frost', () => { opening?.rime(CFRime(one('.pause'), FERNS)); tour?.frost(); });
    await part('season');
    await part('fox', tour?.fox);
    await part('style');
    if (tour) { await part('night', tour.night); await part('ice', tour.ice); await tour.setup(); }
    root.classList.add('loaded');
    // Now the film loads for whoever is in the tour and may come back up. Below the tour nobody needs it.
    if (opening) new IntersectionObserver(([{ intersectionRatio }], watch) => { if (intersectionRatio) { watch.disconnect(); opening.last(); } }).observe(one('.take'));
  }

  // The tour begins as slides, at the scene that is seen. If something of it is missing, the page stays early, and index.html
  // puts the scenes below each other.
  function begin() {
    try {
      if (!(window.CFOpening && window.CFWindow && window.CFMenu && window.CFFlow && window.CFLater)) throw null;
      const { from, play, times, since } = root.dataset;
      // Play was pressed before the tour was here, or the visitor has made the first movement from the top (index.html counts).
      const plays = !(times > 1) && (!!play || times === '1' && !from);
      // Whoever has read a scene already, or has stopped it (since is 0 then), goes on seeing its end.
      return stage(plays, !plays && performance.now() - since > 1200, since === '0');
    } catch (error) {
      root.classList.replace('posing', 'early');
      if (error) setTimeout(() => { throw error; });
    }
  }
  // What the tour needs to move: the small pictures in the rows of the window, and the big fox.
  function pictures() {
    const fur = one('.fox image'), rows = new Set(['img/aurora.svg', ...Object.values(CFWindow.ITEMS).map(item => item.picture).filter(Boolean)]);
    const skin = () => new Promise(done => { fur.addEventListener('load', done); fur.addEventListener('error', done); fur.setAttribute('href', fur.dataset.src); });
    const left = [...[...rows].map(src => () => Object.assign(new Image(), { src }).decode().catch(none)), skin];
    const lane = async () => { while (left.length) await left.shift()(); };
    return Promise.all([lane(), lane(), lane()]);
  }

  // The place after a reload and after a turn of the phone, swipes, and the arrow keys for scenes that stand one below the other.
  function stand() {
    const take = one('.take');
    let resting = 0;
    // A reload leads back to where the visitor was: in the tour by the address, everywhere else by what remember() has kept. All
    // scripts have run then, so the parts of the page have their height. The fonts may change it once more.
    let touched = !!root.dataset.moved, left = null;
    for (const sign of ['wheel', 'touchstart', 'pointerdown', 'keydown']) addEventListener(sign, () => { touched = true; }, { once: true, passive: true, capture: true });
    addEventListener('DOMContentLoaded', () => {
      const { by = 0 } = history.state || {}, mark = CFPlace.find(history.state || {}), named = document.getElementById(location.hash.slice(1));
      const back = () => { if (!touched) { scrollTo({ top: scrollY + mark.getBoundingClientRect().top + by, behavior: 'instant' }); left = scrollY; } };
      if (calm.matches) return;
      if (mark && (scrollY < 2 || !take.contains(mark))) { back(); document.fonts?.ready.then(back); addEventListener('load', back, { once: true }); }
      else if (scrollY < 2) named?.scrollIntoView({ block: 'start', behavior: 'instant' });
    }, { once: true });
    // left: where the page was put. A scrollbar and a search in the page scroll without any other sign.
    addEventListener('scroll', () => { if (left !== null && Math.abs(scrollY - left) > 100) touched = true; clearTimeout(resting); resting = setTimeout(() => { remember(); keep(); }, 300); }, { passive: true });
    // When a phone is turned or a window gets another width, what was in the middle stays there. Not every browser does that by
    // itself. Another height alone is the toolbar of a phone. In the tour the scene stays, see flow.js.
    let wide = root.clientWidth, kept = null;
    function keep() {
      // Pictures come and go, their frame stays.
      const middle = innerHeight / 2, at = document.elementFromPoint(wide / 2, middle)?.closest(':not(img,canvas,video)'), box = at?.getBoundingClientRect();
      kept = scrollY > 2 && box?.height && !(touring() && take.contains(at)) ? { at, part: (middle - box.top) / box.height } : null;
    }
    addEventListener('resize', () => {
      if (wide === (wide = root.clientWidth) || !kept) return;
      const box = kept.at.getBoundingClientRect();
      if (box.height) scrollTo({ top: scrollY + box.top + box.height * kept.part - innerHeight / 2, behavior: 'instant' });
    });
    addEventListener('keydown', event => { const way = !touring() && arrow(event); if (way && seen() < scenery.length) { event.preventDefault(); step(way); } });
    // A soft way to the top would drive past all scenes.
    addEventListener('gotop', event => { if (!touring()) { event.preventDefault(); scrollTo({ top: 0, behavior: 'instant' }); } });
    // The words and the window go with the finger, the night and the big fox behind them stay. On the line a finger leads the small fox.
    window.CFSwipe?.(take, { not: '.line', go: way => step(way), pull(px, held) {
      take.classList.toggle('pulled', held); take.style.setProperty('--pull', clamp(px * (step.ends?.(px) ? .08 : .3), -80, 80).toFixed(1) + 'px');
    } });
  }
  // Where the visitor is, for a reload: a scene that isn't in the tour, and how far it has gone up, or a title below it.
  function remember() {
    const mark = scrollY > 2 && !touring() ? scenery[seen()] : null, was = history.state;
    const now = next.getBoundingClientRect().top < innerHeight / 2 ? CFPlace.keep() : mark && { at: mark.id, by: -Math.round(mark.getBoundingClientRect().top) };
    if (now?.at !== was?.at || now?.nth !== was?.nth || now?.by !== was?.by) try { history.replaceState(now || null, ''); } catch { /* A browser may limit how often. */ }
  }
  // The scene that is seen if they stand one below the other. One more stands for all that follows.
  const seen = () => one('.take').getBoundingClientRect().bottom < innerHeight / 2 ? scenery.length : Math.max(0, scenery.findLastIndex(place => place.getBoundingClientRect().top < innerHeight / 2));
  // Keys belong to the thing that has the focus first.
  const plain = event => !(event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey || event.shiftKey);
  function arrow(event) {
    const way = { ArrowLeft: -1, ArrowRight: 1 }[event.key];
    return way && plain(event) && !event.target.closest?.('input,select,textarea,[role=tab],[role=radio],[role=menuitemradio],.season-button[aria-expanded=true]') ? way : 0;
  }

  // plays: it goes on by itself from the scene it begins with. over: that scene has been seen.
  function stage(plays, over, halted) {
    const take = one('.take'), box = one('.stage'), win = one('.win'), glass = one('.glass'), room = one('.room'), sheets = one('.sheets');
    const part = name => one('.' + name, box);
    const sky = part('sky'), fox = part('fox'), film = part('loop'), chart = part('chart'), cross = part('cross');
    const bar = one('.bar'), clockFace = one('time', bar), paw = one('.paw', bar);
    const keys = part('keys'), file = part('icon'), fly = part('fly'), block = part('block'), rime = part('rime'), rim = one('.win>.rim');
    const mail = part('mail'), slip = part('slip'), layer = part('layer');
    const dark = new CFWindow.Pane(one('.face'), layer.firstElementChild);
    const live = part('live'), links = all('.line a'), line = one('.line'), onward = one('.onward');
    let winter = { set: none };

    const IDS = ['top', 'kept', 'find', 'filter', 'paste', 'menu', 'screenshot', 'transform', 'edit', 'views', 'key', 'customize', 'enjoy'], LAST = IDS.length - 1;
    // Names that older links use
    const place = hash => IDS.indexOf({ setup: 'customize' }[hash.slice(1)] || hash.slice(1));
    const scenes = IDS.map(id => document.getElementById(id));

    // Seconds: how long a scene plays, and how long its last picture rests before the next one.
    const TIME = { top: [0, 0], kept: [5, 1.2], find: [5.4, 1.2], filter: [7.7, 1.3], paste: [7, 1.5], menu: [7.6, 1.4], screenshot: [7.6, 1.4], transform: [8.2, 1.4], edit: [6.8, 1.3], views: [7.4, 1.2], key: [7, 1.5], customize: [11.2, 1.4], enjoy: [4.6, 1.6] };
    const VIEWS = ['side', 'peek', 'list', 'strip'], VIEW_AT = [0, 1.9, 3.7, 5.3];
    // The scene Transform: Replace item… asks first, and then the item is the tidy one.
    const ASK = 4.95, TIDY = 6.5;
    // The seven steps of the setup, and when each one comes. In Activities and in Capture something is chosen: DONE_AT.
    const STEP_AT = [.3, 3, 4.2, 5.4, 6.6, 9, 10.2], DONE_AT = { 0: 1.9, 4: 7.8 };
    // The last scene: Finish setup is pressed at FINISH, and the small preview in the setup grows into the window until OPEN.
    const FINISH = .6, OPEN = 1.75;
    // The scene Paste: the switch goes on at FLIP, Return is pressed at PICK, and with the switch off ⌘V at OWN.
    // turned is what the visitor made of the switch. Null means that the scene turns it on by itself.
    const pasting = one('.flip input'), FLIP = 3.3, PICK = 4.9, OWN = 6.4;
    let turned = null;
    const placed = () => turned === false ? OWN + .15 : PICK + .35;
    const playing = id => id === 'paste' && turned === false ? 8.2 : TIME[id][0];
    // Two scenes are written as a way from 0 to 1. This is their pace: [second, place on the way].
    const PACE = {
      screenshot: [[0, 0], [.8, .04], [1.4, .12], [2.2, .22], [2.4, .24], [3.6, .44], [4, .5], [4.8, .6], [5.5, .62], [6.2, .7], [6.9, .8], [7.6, .94]],
      key: [[0, 0], [.9, .1], [1.6, .2], [1.8, .22], [5.2, .82], [5.5, .84], [6.1, .94], [7, 1]],
    };
    const SAVED = { screenshot: 6.2, edit: 5.4, key: .9 };

    // Until everything is here the tour poses: the same scenes, words and seconds, but the stage shows slides. They are the scene
    // itself, standing still: [from this second on, the second that is seen]. The last one is the picture the scene rests on.
    const SLIDES = {
      top: [[0, 0]], kept: [[0, 0], [1.6, 1.95], [2.7, 2.95], [3.8, 4.2], [4.9, 5]], find: [[0, 1.2], [1.6, 3], [4.2, 5.4]],
      filter: [[0, 0], [1.6, 2.1], [3.4, 4.95], [5.3, 7.7]], paste: [[0, 1.55], [1.8, 3.1], [FLIP, 3.7], [4.6, 4.95], [5.4, 7]],
      menu: [[0, 1.9], [2.3, 3.45], [3.6, 4.7], [5.4, 6.35], [6.6, 7.6]], screenshot: [[0, 1.95], [2.3, 3.7], [4.3, 5.1], [5.9, 6.85], [6.9, 7.6]],
      transform: [[0, 1.35], [1.6, 2.8], [3.1, 4.8], [5, 6.4], [TIDY, 8.2]], edit: [[0, 1.4], [1.6, 2.6], [3.2, 5.38], [5.5, 6.8]],
      views: VIEW_AT.map((from, i) => [from, [1.6, 3.4, 5, 7.4][i]]), key: [[0, .5], [.9, 1.9], [2.8, 4], [5.3, 7]],
      customize: [[0, 1.8], [DONE_AT[0], 2.9], [3, 4.1], [4.2, 5.3], [5.4, 6.5], [6.6, 7.7], [DONE_AT[4], 8.9], [9, 10.1], [10.2, 11.2]],
      enjoy: [[0, .5], [.9, 2.6], [2.8, 4.6]],
      copied: [[0, 1.55], [1.8, 3.5], [4.6, 4.95], [5.4, 6.45], [6.6, 8.2]], // Paste with the switch off
    };
    let posing = true, slide = '';
    const pose = id => { const list = SLIDES[id === 'paste' && turned === false ? 'copied' : id]; return (list.findLast(([from]) => clock >= from) || list[0])[1]; };
    // One slide turns into the next: a copy of the last one fades over it, and what comes to a new place comes softly.
    function dissolve(moved) {
      for (const el of all('.gone', box)) el.remove();
      const gone = live.cloneNode(true), over = () => gone.remove(), fade = { duration: 420, easing: 'ease-out' };
      one('canvas', gone).getContext('2d').drawImage(block, 0, 0);
      gone.classList.add('gone'); live.after(gone);
      gone.animate([{ opacity: 1 }, { opacity: 0 }], fade).finished.then(over, over);
      if (moved) live.animate([{ opacity: 0 }, { opacity: 1 }], fade);
      pointer.animate([{ opacity: 0, offset: 0 }], fade);
    }
    const along = (table, x) => { const i = table.findIndex(([at]) => at >= x); return i < 1 ? table[i ? table.length - 1 : 0][1] : mix(table[i - 1][1], table[i][1], (x - table[i - 1][0]) / (table[i][0] - table[i - 1][0])); };
    const pace = (id, c) => PACE[id] ? along(PACE[id], c) : 0;

    // Where the page rests for each scene. One more covers all that follows, so it can be scrolled freely.
    const stops = IDS.map((id, i) => {
      const stop = Object.assign(document.createElement('i'), { className: 'stop' });
      stop.style.top = `calc(${i}*var(--d))`;
      take.append(stop);
      return stop;
    });

    // The pictures of the setup. Two steps have a second one for what the click changes: Code is chosen, Paste into active app is on.
    const SETUP = i => i ? 'setup-code-' + i : 'setup-0', shot = name => `<img alt="" width="894" height="680" data-src="../shared/app/${name}-dark.webp">`;
    const AFTER = { 0: shot('setup-code-0'), 4: shot('setup-code-4-paste') };
    sheets.innerHTML = [6, 5, 4, 3, 2, 1, 0].map(i => `<div>${shot(SETUP(i))}${AFTER[i] || ''}</div>`).join('') + '<i class="hot"></i><i class="probe"></i>';
    const steps = all('div', sheets).reverse(), hot = one('.hot', sheets), SHEET = { w: 894, h: 680, top: 45 };
    // Where the pointer goes in them: the tile Code, the switch, Continue. [left, top, width, height]
    const SPOTS = { tile: [27, 192, 119, 77], switch: [350, 224, 40, 25], next: [773, 638, 94, 29] };
    // They are the heaviest part of the tour, so each of them comes twice, two at a time: a small one (img/still) when the tour gets
    // near it, and the large one when the line is free, or after the small ones. dataset.here: which one is on the stage.
    const views = steps.flatMap(step => all('img', step)), asking = {};
    const lanes = async (images, get) => { const left = [...images], lane = async () => { while (left.length) await get(left.shift()); }; await Promise.all([lane(), lane()]); };
    const small = image => {
      if (image.dataset.here) return;
      const src = 'img/still/' + image.dataset.src.split('/').pop();
      return Object.assign(new Image(), { fetchPriority: 'high', src }).decode().then(() => { if (!image.dataset.here) { image.src = src; image.dataset.here = 'small'; wake(); } }, none);
    };
    const large = image => asking[image.dataset.src] ||= Object.assign(new Image(), { src: image.dataset.src }).decode().then(() => { image.src = image.dataset.src; }, none).then(() => { image.dataset.here = 'large'; wake(); });
    const sketch = () => lanes(views, small), fetchSetup = () => lanes(views, image => free().then(() => large(image)));
    // Is a picture missing at this second? The second one of a step is needed only for what the click changes.
    function lacks(c) {
      const i = Math.max(0, STEP_AT.findLastIndex(from => c >= from)), [first, after] = all('img', steps[i]);
      return !first.dataset.here || !!after && c >= DONE_AT[i] && !after.dataset.here;
    }
    one('.put', mail).textContent = CFWindow.ITEMS.team.text;

    // The word that is written anew in the scene Edit
    const TEXT = CFWindow.ITEMS.team.text, WORD = { at: 4, end: 8 }, TYPED = 'everyone', EDITED = TEXT.slice(0, WORD.at) + TYPED + TEXT.slice(WORD.end);

    // What the window shows in a scene after c seconds
    const { BASE } = CFWindow, others = BASE.filter(key => !['team', 'sail', 'key'].includes(key));
    const later = ['team', 'sail', 'shot', ...BASE.slice(2)], copied = ['team', 'sail', 'key', 'shot', ...others], gone = ['team', 'sail', 'shot', ...others];
    function state(id, c) {
      const t = pace(id, c);
      const s = { view: 'side', items: BASE, sel: 'team', query: '', typing: false, set: 'Basic', filter: '', left: '9 min', tone: 'soon', minute: 8, glow: false, fresh: '', step: -1, seen: 0, paste: IDS.indexOf(id) >= IDS.indexOf('paste') };
      if (IDS.indexOf(id) > IDS.indexOf('edit')) s.edited = EDITED;
      if (IDS.indexOf(id) > IDS.indexOf('transform')) s.tidy = true;
      if (id === 'kept') { s.minute = 9; s.sel = c < 1.9 ? 'sail' : c < 2.9 ? 'json' : c < 3.9 ? 'clip' : 'team'; }
      if (id === 'find') { s.minute = 12; s.query = 'review'.slice(0, clamp(Math.floor((c - 1.3) / .16) + 1, 0, 6)); s.typing = c > .9 && c < 4.2; }
      if (id === 'filter') {
        s.minute = 12;
        if (c >= 1.7) { s.filter = 'Images'; s.sel = 'sail'; }
        if (c >= 3.7 && c < 5.2) s.menu = 'sets';
        if (c >= 5.2) { s.set = 'Documents'; s.filter = ''; s.sel = 'team'; }
        if (c >= 6.7) { s.filter = 'Documents'; s.sel = 'coast'; }
      }
      if (id === 'paste') { s.minute = 12; s.view = 'list'; s.paste = turned ?? c >= FLIP; }
      if (id === 'menu') s.minute = 13;
      if (id === 'screenshot') { s.minute = t < .5 ? 13 : 14; if (t >= .7) { s.items = later; s.fresh = s.bring = 'shot'; } if (t >= .8) s.sel = 'shot'; }
      if (id === 'transform') {
        s.minute = 15; s.items = later; s.sel = 'json';
        if (c >= 1.5 && c < 2.96) s.menu = 'transforms';
        if (c >= 2.96 && c < TIDY) s.sheet = c < ASK ? 'result' : 'ask';
        if (c >= TIDY) { s.tidy = true; s.flash = 'json'; }
      }
      if (id === 'edit') {
        s.minute = 16; s.items = later;
        const typed = clamp(Math.floor((c - 3.2) / .14) + 1, 0, TYPED.length);
        if (c >= 1.5 && c < SAVED.edit) s.edit = { text: TEXT, ...WORD, word: typed ? TYPED.slice(0, typed) : 'team', marked: c >= 2.5 && !typed, changed: typed > 0 };
        if (c >= SAVED.edit) { s.edited = EDITED; s.flash = 'team'; }
      }
      if (id === 'views') { s.minute = 17; s.items = later; s.seen = VIEW_AT.findLastIndex(from => c >= from); s.view = VIEWS[s.seen]; s.sel = s.seen ? 'team' : 'shot'; }
      if (id === 'key') {
        const spent = clamp((t - .22) / .6) * 10, open = 10 - spent;
        s.view = 'list'; s.minute = 18 + Math.floor(spent);
        s.items = t < .1 ? later : t < .82 ? copied : gone;
        s.sel = t < .1 ? 'team' : t < .82 ? 'key' : 'shot';
        s.fresh = 'key'; s.glow = t >= .84; s.ahead = Math.floor(spent);
        s.left = open < 1 ? Math.max(1, Math.ceil(open * 60 / 5) * 5) + ' sec' : Math.ceil(open) + ' min';
        s.tone = open < 1 ? 'urgent' : open < 5 ? 'near' : 'soon';
      }
      if (id === 'customize') { s.minute = 29; s.page = chosen ?? STEP_AT.findLastIndex(from => c >= from); s.step = Math.max(0, s.page); }
      s.later = Math.max(0, s.minute - 12);
      // The window that opens has what the preview in the setup shows.
      if (id === 'enjoy') Object.assign(s, { minute: 30, later: 0, page: 6, set: 'Code', items: ['team', 'sail', ...others].slice(0, 17), sel: c < 2.7 ? 'team' : 'sail', edited: undefined, tidy: false });
      return s;
    }

    // Sizes, and the way of the camera in each scene: [second, place]
    let W = 0, H = 0, full = 0, tall = false, lying = false, den = null, S = 1, Z = 1, sizes = {}, way = {}, desk = {}, stack = {}, rests = [], names = [], long = 1, frames = {}, lift = 0, sprung = 0;
    const P = (x, y, s, ry, rx = 1.5, ox = 0, oy = 0) => ({ x, y, s, ry, rx, ox, oy });
    // The same two questions as in take.css: is the window higher than wide, and is it a phone on its side?
    const LYING = matchMedia('(min-aspect-ratio:108/100) and (max-height:500px),(min-aspect-ratio:108/100) and (max-width:759px)');
    // On a small screen the camera goes nearer where something happens: [second, x, y of the window, how much nearer].
    // Without a place it sees the whole window. h is the height of the window, e the middle of the editor.
    const SHOTS = (h, e) => ({
      find: [[0], [.5], [1.1, 200, 110, 1.6], [3, 200, 130, 1.6], [3.7], [5.4]],
      filter: [[0], [.5], [1.2, 330, 90, 1.45], [2.1, 330, 90, 1.45], [2.7], [3.1], [3.6, 130, 240, 1.45], [5.2, 130, 240, 1.45], [5.9, 300, 100, 1.35], [6.8, 300, 100, 1.35], [7.5]],
      transform: [[0], [.5], [1.1, 560, h - 170, 1.45], [2.9, 560, h - 170, 1.45], [3.5, 340, h / 2, 1.08], [6.5, 340, h / 2, 1.08], [7.2, 500, 190, 1.4], [8.2, 500, 190, 1.4]],
      edit: [[0], [.5], [1.2, e, 150, 1.6], [5.5, e, 150, 1.6], [6.3], [6.8]],
    });
    // The way of such a scene. The window lies in a frame around x, y, and its edges stay at the edges of that frame.
    const shoot = (shots, turn, [w, h], fit, x, y, wide, tall) => shots.map(([at, px, py, near = 1]) => {
      const s = fit * near, spare = Math.max(0, w * s - wide) / 2, over = Math.max(0, h * s - tall) / 2;
      return [at, near === 1 ? P(x, y, s, turn * (1 - .7 * at / shots.at(-1)[0])) : P(x - clamp((px - w / 2) * s, -spare, spare), y - clamp((py - h / 2) * s, -over, over), s, 0, 1)];
    });
    function measure() {
      W = box.clientWidth; full = box.clientHeight; H = one('#kept .say').offsetHeight;
      tall = UPRIGHT.matches; lying = LYING.matches;
      // cap: how large a pressed key is. The keys have a place of their own beside the window, the same one in every scene.
      const edge = Math.max(16, W * .036), middle = 26 + (H - 80) / 2, cap = tall ? clamp(W * .125, 46, 84) : clamp(W * .05, 46, 92), low = id => H * parseFloat(getComputedStyle(document.getElementById(id)).getPropertyValue('--low'));
      // The small preview in the last step of the setup: its middle and its width, in points of the picture
      const small = (wide, ry) => P(stack.x, stack.y, 396 * stack.k / wide, ry, 0, 200 * stack.k, 9 * stack.k);
      let menuTop, menuHigh, menuWide;
      if (!tall) {
        // The button Play reaches 9 px above the line of scenes, and the window ends above it.
        S = Math.min(W * .615 / 720, (H - 80) * .885 / 560);
        sizes = { side: [720, 560], peek: [520, 560], list: [520, 560], strip: [984, 174] };
        const { paddingRight, fontSize } = getComputedStyle(one('#kept .say')), side = parseFloat(paddingRight), room = Math.floor(W - edge - 720 * S - side - 30), col = Math.min(room, 43 * parseFloat(fontSize));
        // On a very wide screen the words keep the width of a column and stay beside the window.
        take.style.setProperty('--col', col + 'px'); take.style.setProperty('--beside', W - side - room + 'px');
        const L = edge + 360 * S, R = W - edge - 360 * S, LN = edge + 270 * S, strip = Math.min(1.5, (W - 2 * edge) / 984);
        const k = Math.min(720 * S / SHEET.w, (H - 112) / (SHEET.h + SHEET.top));
        stack = { x: W - edge - SHEET.w / 2 * k, y: middle + SHEET.top / 2 * k, k };
        // The take begins where the window of the loop stands. The loop is a picture of 1280 x 800, take.css says where it lies.
        const frame = film.getBoundingClientRect(), own = box.getBoundingClientRect(), big = frame.width / 1280, fx = frame.left - own.left, fy = frame.top - own.top;
        const [[left, top, right, bottom], [el, et, er, eb]] = film.dataset[opening.far ? 'far' : 'home'].split(' ').map(part => part.split(',').map(n => n / 2));
        const start = P(fx + ((left + right) / 2 + 9.5) * big, fy + ((top + bottom) / 2 - 2) * big, (right - left) / 720 * 1.0374 * big, 11.5);
        // The big fox begins where her eye is in the loop. The numbers are the middle and the width of the eye, there and in her own picture.
        const fox = Math.max(W / 1586, full / 992), k0 = big * (er - el) / 122 / fox;
        den = { k: k0, x: fx + (el + er) / 2 * big - (W - 309 * fox) * k0, y: fy + (et + eb) / 2 * big - (full / 2 - 103 * fox) * k0 };
        way = {
          top: [[0, start]], fresh: [[0, start], [1.1, start], [2.3, P(R, middle, S, 9)], [5, P(R, middle, S, 6)]],
          kept: [[0, P(R, middle, S, 9)], [5, P(R, middle, S, 6)]], find: [[0, P(L, middle, S, -10)], [5.4, P(L, middle, S, -4)]], filter: [[0, P(R, middle, S, 9)], [7.7, P(R, middle, S, 4)]],
          paste: [[0, P(L + 118 * S, middle + 26 * S, .86 * S, -8)], [7, P(L + 118 * S, middle + 26 * S, .86 * S, -5)]],
          screenshot: [[0, P(L, middle, .97 * S, -9)], [7.6, P(L, middle, .97 * S, -3)]],
          transform: [[0, P(R, middle, S, 9)], [8.2, P(R, middle, S, 4)]], edit: [[0, P(L, middle, .97 * S, -9)], [6.8, P(L, middle, .97 * S, -4)]],
          views: [[0, P(R, middle, S, 10)], [1.8, P(R, middle, S, 6)], [2.4, P(R, middle, S, 9)], [3.6, P(R, middle, S, 5)], [4.2, P(R, middle, 1.01 * S, 8)], [5.2, P(R, middle, 1.01 * S, 4)],
            [6, P(W / 2, H - 74 - 87 * strip, strip, 0, 8)], [7.4, P(W / 2, H - 78 - 87 * strip, strip, 0, 3)]],
          key: [[0, P(LN, middle, S, -9)], [7, P(LN, middle, 1.02 * S, -3)]],
          enjoy: [[0, small(720, 4)], [FINISH, small(720, 4)], [OPEN, P(R, middle, S, 9)], [4.6, P(R, middle, S, 5)]],
        };
        if (lying) for (const [id, shots] of Object.entries(SHOTS(560, 540))) way[id] = shoot(shots, way[id][0][1].ry, sizes.side, way[id][0][1].s, way[id][0][1].x, middle, 720 * S, 560 * S);
        const next = edge + 720 * .97 * S + W * .024, space = W - next - edge * .7, heads = id => one(`#${id} h2`).offsetTop;
        const keyed = Math.max(34, Math.min(...['paste', 'screenshot', 'edit'].map(heads)) - cap * 1.45);
        // In a low window there's no room for the chart above the keys, so it stands beside or below them.
        const flat = keyed < 190, under = flat && space < cap * 7, aside = flat && !under ? cap * 4 : 0, roof = under ? keyed + cap + 16 : 46;
        const wide = Math.min(space - aside, ((flat ? heads('screenshot') - 42 : keyed - 52) - roof) * 1144 / 736), broad = Math.min(space, Math.max(col, wide + aside));
        // The ice stands between the narrow window and the right edge, above the words and above the eye of the big fox:
        // the block itself fills the picture from 8.5 to 60 % of its height, and only drops hang below that.
        const sight = H > 500 ? full / 2 - 128 * fox - 8 : 0, beside = LN + 272 * S, free = W - beside - edge * .4;
        const block = Math.min(free, W * .4, (heads('key') - 70) * ICE, sight ? (sight - 46) / .515 * ICE : W), rise = 34 + (heads('key') - 54 - block / ICE) / 2;
        desk = { flat, chart: [next + (broad + aside - wide) / 2, roof, wide], keys: () => [next + (flat ? cap * 1.8 : broad / 2), keyed], file: [W - edge * .5 - 112, 44], block: [beside + (free - block) / 2, sight ? Math.min(rise, sight - .6 * block / ICE) : rise, block],
          mail: [L - 40 * S, middle - 14 * S, 640 * S, 500 * S, 18.5 * S] };
        [menuTop, menuHigh, menuWide] = [46, H - 118, W * .38];
      } else {
        den = null;
        lift = full / 2 - 103 * Math.max(W / 1586, full / 992) - 84;
        const under = low('kept'), big = clamp(W / 390, 1, 1.7), high = under - 46, half = 38 + high / 2, M = W / 2, own = cap + 22, note = low('paste') - 46 - own, near = Math.min((W - 20) / 400, (high - own) / 430), melts = low('key') - 46;
        // The whole window as wide as the page, with the list and the preview. The camera goes nearer where something happens (at).
        // The narrow windows are larger, but 500 x 470 points of them fit, so an open item stays in sight.
        S = Math.min(big, (W - 24) / 500, high / 470);
        const fits = (W - 20) / 680, whole = [680, clamp(high / fits, 470, 720)], strip = .6 * big, room = low('customize') - 46, k = Math.min((W - 20) / SHEET.w, room / (SHEET.h + SHEET.top)), mid = 38 + room / 2;
        const shotHigh = low('screenshot') - 46 - own - 84 * Math.min(big, 1.3), editHigh = high - own;
        sizes = { side: whole, peek: [(W - 24) / S, high / S], list: [(W - 24) / S, high / S], edit: [680, clamp(editHigh / fits, 400, 640)], strip: [984, 174], screenshot: [680, clamp(shotHigh / fits, 300, 560)], paste: [(W - 40) / S, Math.max(note * .76, Math.min(note, 186)) / S], key: [(W - 24) / S, melts * .62 / S] };
        stack = { x: M, y: mid + SHEET.top / 2 * k, k };
        const T = (s, ry, y = half, x = M) => P(x, y, s, ry, 1);
        const all = ry => T(fits, ry);
        way = {
          top: [[0, all(6)]], fresh: [[0, all(6)], [5, all(2)]], kept: [[0, all(6)], [5, all(2)]],
          paste: [[0, T(S, -3, 38 + note * .6)], [7, T(S, 0, 38 + note * .6)]], screenshot: [[0, T(fits, -4, low('screenshot') - 8 - own - sizes.screenshot[1] * fits / 2)], [7.6, T(fits, 0, low('screenshot') - 8 - own - sizes.screenshot[1] * fits / 2)]],
          views: [[0, T(fits, 5)], [1.8, T(fits, 2)], [2.3, T(S, 4)], [3.6, T(S, 1)], [4.1, T(S, -4)], [5.2, T(S, -1)], [5.9, T(strip, 0, half, 10 + 492 * strip)], [7.4, T(strip, 0, half, 10 + 470 * strip)]],
          key: [[0, T(S, -4, 40 + melts * .31)], [7, T(S, 0, 40 + melts * .31)]],
          enjoy: [[0, small(680, 0)], [FINISH, small(680, 0)], [OPEN, all(5)], [4.6, all(1)]],
        };
        for (const [id, shots] of Object.entries(SHOTS(whole[1], 500))) {
          const size = id === 'edit' ? sizes.edit : whole, space = id === 'edit' ? editHigh : high;
          way[id] = shoot(shots, id === 'filter' || id === 'transform' ? 4 : -4, size, fits, M, 38 + space / 2, W - 20, space);
        }
        const wide = Math.min(W - 64, (high - own - 40) * 1144 / 736), block = Math.min(W - 40, melts * .36 * ICE);
        desk = { chart: [(W - wide) / 2, 60, wide], keys: id => [M, low(id === 'menu' ? 'paste' : id) - cap - 14], file: [W - 128, 38], block: [(W - block) / 2, 48 + melts * .63, block],
          mail: [M, 38 + note / 2, W - 24, note, clamp(note / 25, 11, 15) * Math.min(big, 1.3)] };
        [menuTop, menuHigh, menuWide] = [44, low('menu') - 52, W - 20];
      }
      // The bar grows a little for the menu, and the fox in it says where the menu hangs.
      const pinned = bar.classList.contains('on'), large = bar.classList.contains('big');
      bar.classList.add('on', 'big', 'fixed');
      const spot = paw.getBoundingClientRect(), at = spot.left - box.getBoundingClientRect().left + spot.width / 2, k = clamp(Math.min(menuHigh / 563, menuWide / 380), .5, 1.5), wide = 380 * k;
      bar.classList.toggle('on', pinned); bar.classList.toggle('big', large); void bar.offsetWidth; bar.classList.remove('fixed');
      desk.menu = { fox: at, k, x: clamp(at - wide / 2, 10, W - wide - 12), y: menuTop };
      Object.assign(cub.style, { left: at - 22 + 'px' });
      Object.assign(sheet.style, { zoom: k, left: desk.menu.x / k + 'px', top: desk.menu.y / k + 'px' });
      const [mx, my, wideMail, highMail, size] = desk.mail;
      Object.assign(mail.style, { width: wideMail + 'px', height: highMail + 'px', fontSize: size + 'px', transform: `translate3d(${mx - wideMail / 2}px,${my - highMail / 2}px,0) perspective(${Math.round(W * 1.7)}px) rotateY(${tall ? 0 : -6}deg)` });
      box.style.setProperty('--cap', cap.toFixed(1) + 'px');
      // The copy that isn't saved lies above the keys that make it.
      const [slipped, on] = desk.keys('menu');
      slip.style.fontSize = clamp(17 * S, 16, 26) + 'px';
      Object.assign(slip.style, desk.flat ? { left: W - edge - slip.offsetWidth / 2 + 'px', top: on + cap + 22 + 'px' } : { left: slipped + 'px', top: on - slip.offsetHeight - 26 + 'px' });
      Z = Math.max(1, Math.round(S * 105) / 100);
      box.style.setProperty('--z', Z);
      glass.style.zoom = layer.style.zoom = Z;
      room.style.perspective = Math.round(Math.max(1500, W * 1.7)) + 'px';
      room.style.perspectiveOrigin = '50% ' + H / 2 + 'px';
      const near = SHOTS(0, 0);
      frames = Object.fromEntries(IDS.map(id => {
        const { x, y } = way[id]?.[0][1] || {}, wide = 360 * S + 12, deep = 280 * S + 10, open = [-90, -90, W + 90, full + 90];
        return [id, !(id in near) ? open : tall ? [-90, -90, W + 90, low(id) - 8] : lying ? [x - wide, y - deep, x + wide, y + deep] : open];
      }));
      rests = [...stops.map(stop => stop.getBoundingClientRect().top), take.getBoundingClientRect().bottom].map(y => y + scrollY);
      rule();
      drawn = ''; spots = {};
    }
    // The line reaches from name to name.
    function rule() {
      long = one('.way').clientWidth;
      names = links.map(({ parentNode: { offsetLeft: x, offsetWidth: wide } }) => [x / long, (x + wide) / long]);
      pup.measure(); trail?.measure(names.map(ends => ends.map(end => end * long)));
    }
    function camera(frames, c) {
      const next = frames.findIndex(([at]) => at >= c);
      if (next < 1) return frames[next === 0 ? 0 : frames.length - 1][1];
      const [from, a] = frames[next - 1], [to, b] = frames[next], t = (c - from) / (to - from), s = to - from > 1.3 ? t : t * t * (3 - 2 * t);
      return Object.fromEntries(Object.keys(a).map(key => [key, mix(a[key], b[key], s)]));
    }

    // All that glides: the camera, how much of the window, the loop, the frost and the fox is there. A new scene starts
    // from what is on the stage at that moment, whatever it is.
    let scene = 0, came = 0, clock = 0, since = 9, shown = null, kept = null;
    // The old words go first (ahead), then the window moves (GLIDE), and the new words wait until it has left their place.
    const GLIDE = .85, GOING = .18;
    let ahead = 0, speaking = true;
    function wish(id, c) {
      const fresh = id === 'kept' && came === 0 && !posing, path = way[fresh ? 'fresh' : id] || way.kept, still = { film: 0, alpha: 1, frost: 1, fox: .34, close: 0, formed: 1, rim: 0, rime: 0, cold: .8, wave: 0, lift: 0 };
      [still.left, still.top, still.right, still.foot] = frames[id];
      const last = Math.min(c, playing(id));
      const open = id === 'paste' ? smooth(1.65, 1.9, c) * (1 - smooth(PICK + .15, PICK + .35, c)) : 1;
      // The camera of a slide stands still, too. It only goes nearer.
      Object.assign(still, camera(path, posing && path.length === 2 ? path[1][0] : last), { time: scene * .5 + last * .11 });
      if (id === 'top') Object.assign(still, { film: 1, alpha: 0, frost: 0, fox: .95, close: 1, formed: 0, rim: 1, rime: .3, cold: 0 });
      if (fresh) Object.assign(still, { film: 1 - smooth(.3, 1.1, c), alpha: tall ? 1 : smooth(0, .4, c), frost: smooth(0, 1.4, c), fox: mix(.95, .35, smooth(1.4, 2.4, c)), close: 1 - smooth(1, 2.3, c),
        formed: clamp(c / 1.1), rim: (1 - smooth(1.4, 2.6, c)) * clamp(c / 1.1), rime: .3 * (1 - smooth(1.1, 1.9, c)), cold: smooth(0, 1, c) * .8, wave: clamp(c / 1.7) });
      if (['find', 'paste', 'menu', 'screenshot', 'edit', 'key'].includes(id)) Object.assign(still, { frost: .03, fox: id === 'find' ? .9 : 1 });
      if (id === 'paste') Object.assign(still, { alpha: open, s: still.s * mix(.95, 1, open), fox: .9 });
      if (id === 'menu') still.alpha = 0;
      if (id === 'views') { const strip = smooth(5.2, 6, c); still.frost = 1 - .97 * strip; still.fox = mix(.34, 1, strip); }
      if (id === 'customize') Object.assign(still, { fox: .25, alpha: 0 });
      // Frost runs along the edge of the window while it opens, as it did in the beginning.
      if (id === 'enjoy') Object.assign(still, { fox: mix(.25, .5, smooth(FINISH, 2.6, c)), alpha: smooth(FINISH + .05, FINISH + .25, c), rim: smooth(FINISH + .1, OPEN - .3, c) * (1 - smooth(OPEN, 3, c)), rime: .3 * smooth(FINISH + .1, OPEN, c) * (1 - smooth(OPEN, 2.8, c)) });
      if (tall) still.fox *= id === 'top' ? 0 : fresh ? .62 * smooth(0, 1.6, c) : id === 'screenshot' ? 1 : .62;
      // On a phone the window covers the eye of the big fox. When a screenshot lands, she looks over it.
      if (tall && id === 'screenshot') still.lift = 1;
      return still;
    }
    function glide(id) {
      const to = wish(id, clock);
      const run = Math.max(0, since - ahead) / GLIDE;
      if (run >= 1 || !kept) return to;
      const e = smooth(0, 1, 1 - (1 - run) ** 1.6), quick = smooth(0, .47, run), fades = to.alpha < .02 && id !== 'top';
      // A window that goes away does it where it is.
      return Object.fromEntries(Object.keys(to).map(key => [key, fades && PLACE.includes(key) ? kept[key] : mix(kept[key], to[key], key === 'alpha' || key === 'film' ? quick : e)]));
    }
    const PLACE = ['x', 'y', 's', 'ry', 'rx', 'ox', 'oy'];
    // Is the window off the place of the words? What else the last scene had is gone after .3 seconds.
    function clear(alpha) {
      if (posing) return since > .24;
      if (since < .32) return false;
      if (alpha < .06 || since > ahead + GLIDE + .1) return true;
      const a = win.getBoundingClientRect();
      return ![...one('.say', scenes[scene]).children].some(part => {
        if (part.matches('.cm,.cub,.unseen,.pause,:empty')) return false;
        const b = part.getBoundingClientRect();
        return a.right - 4 > b.left && a.left + 4 < b.right && a.bottom - 2 > b.top && a.top + 2 < b.bottom;
      });
    }

    // The menu belongs to its scene, among the words, so it comes with the Tab key at the right place.
    const words = one('#menu .say'), told = one('.told', words), cub = Object.assign(document.createElement('button'), { type: 'button', className: 'cub' });
    const sheet = Object.assign(document.createElement('div'), { className: 'cf cm', hidden: true }), pointer = document.createElement('div');
    pointer.className = 'pointer'; pointer.innerHTML = CFWindow.icon('hand');
    cub.setAttribute('aria-label', 'The fox in the menu bar: menu of CopyFrost');
    sheet.dataset.nosnippet = ''; sheet.setAttribute('role', 'group'); sheet.setAttribute('aria-label', 'Menu of CopyFrost, drawn');
    words.append(cub, sheet); take.append(pointer);
    let mine = false;
    const menu = new CFMenu(sheet, { say: text => { told.textContent = text; }, changed(closed) {
      const { open, paused, locked } = this.state;
      cub.setAttribute('aria-expanded', open);
      bar.classList.toggle('open', open); paw.classList.toggle('paused', paused && !locked); paw.classList.toggle('locked', locked);
      if (closed === true && sheet.contains(document.activeElement)) cub.focus({ preventScroll: true });
    } });
    // What the small fox on the line does in a scene: she notices what happens in the window.
    const TRICKS = { kept: [2.95, 'sniff'], find: [1.45, 'listen'], filter: [4.3, 'sniff'], paste: [PICK + .2, 'hop'], menu: [3.6, 'nap'], screenshot: [4.4, 'flinch'], transform: [5.7, 'shake'], edit: [3, 'listen'], views: [2.3, 'glance'], key: [1.8, 'shiver'], customize: [2.6, 'stretch'], enjoy: [OPEN, 'joy'] };
    // She comes when everything else is here. Until then the line is a plain one.
    let trail = null, pup = { el: document.createElement('i'), measure: none, show: none, play: none, lead: none, act: none, dive: none };
    function whelp() {
      if (ground === 'plain') return;
      trail = ground === 'fox' ? null : CFTrail(one('.way'), ground); pup = CFPup(one('.way'), { trail, temper: root.dataset.chase ? 'chase' : 'hunt', ice: ground === 'ice' });
      // She stands beside Play, so she's cold when it freezes.
      onward.addEventListener('rime', ({ detail: cold }) => { if (cold) setTimeout(() => { if (!going && clock < length()) pup.act('chill'); }, 800); });
      rule(); wake();
    }
    let trick = null, jump;
    function lead() {
      const id = IDS[scene], [from, until] = names[scene - 1] || [0, 0], [at, act] = TRICKS[id] || [], over = clock >= length();
      pup.show(scene > 0 && root.classList.contains('touring'));
      pup.play(going);
      if (!scene) return;
      pup.lead(mix(from, until, share()) * long, until * long, jump);
      jump = undefined;
      if (trick !== id && clock >= at && clock < at + .3 && !pup.moving) { trick = id; if (id === 'enjoy') pup.dive(); else pup.act(act); }
      // A scene that is over and isn't followed by the next one: she turns to the visitor.
      if (over && !going && trick !== 'over') { trick = 'over'; pup.act(scene === LAST ? 'joy' : 'greet'); }
    }
    // [second, what is different from then on]
    const SCRIPT = [[0, { open: false, paused: false }], [1.4, { open: true }], [3.55, { open: false, paused: true }], [5.5, { open: true }], [6.45, { open: false, paused: false }], [7.1, { open: true }]];
    function menuScene(id, c) {
      const on = id === 'menu';
      bar.classList.toggle('big', on);
      if (!on) { if (sheet.dataset.on) { delete sheet.dataset.on; mine = false; menu.reset(); told.textContent = ''; } }
      else {
        if (!sheet.dataset.on) sheet.dataset.on = 'yes';
        if (!mine) menu.set(Object.assign({}, ...SCRIPT.filter(([at]) => c >= at).map(([, change]) => change)));
      }
      const copying = on && !mine && c > 3.8 && c < 5.3;
      slip.classList.toggle('on', copying); slip.classList.toggle('lost', c > 4.6);
    }
    // From the first click on, the menu does what the visitor wants, not what the scene had in mind.
    function own() {
      if (mine) return;
      mine = true; hold(TIME.menu[0]);
    }
    // While the scene plays, the first click always shows it, even when the scene has just opened it by itself.
    cub.addEventListener('click', () => { const first = !mine && clock < TIME.menu[0]; own(); told.textContent = ''; menu.set({ open: first || !menu.state.open }); });
    sheet.addEventListener('pointerdown', own); sheet.addEventListener('keydown', event => { if (event.key !== 'Tab') own(); }); sheet.addEventListener('click', own, true);

    // ready.ice: undefined while it loads, false when it can't be drawn here and still pictures take its place.
    let ready = { sky: false, ice: undefined }, onto = null, drawn = '', redrawn = 0, gauged = -1, spoken = '', before = null, wet = '', beat = 0, slow = 0, spots = {};
    const box2 = (el, x, y, w, opacity) => { el.style.opacity = opacity; el.style.transform = `translate(${x.toFixed(1)}px,${y.toFixed(1)}px)`; if (w) el.style.width = w.toFixed(1) + 'px'; };

    function paint(moves) {
      const id = IDS[scene], c = posing ? pose(id) : clock;
      if (posing && slide !== (slide = [id, c, turned].join()) && moves) dissolve(spoken !== id);
      const s = state(id, c), t = pace(id, c), cam = shown = posing ? wish(id, c) : glide(id), hidden = cam.alpha < .02, [w, h] = tall && sizes[id] || sizes[s.view];

      // Words and the line at the bottom
      if (spoken !== id) {
        spoken = id;
        for (const other of scenes) { other.classList.toggle('on', other.id === id); other.classList.remove('here'); }
        speaking = false;
        for (const link of links) link.hash === '#' + id ? link.setAttribute('aria-current', 'true') : link.removeAttribute('aria-current');
        take.classList.toggle('at-top', id === 'top');
        bar.classList.toggle('on', id !== 'top');
      }
      if (!speaking && (id !== 'enjoy' || clock > OPEN - .3) && (!moves || clear(cam.alpha))) { speaking = true; scenes[scene].classList.add('here'); }
      label();
      for (const [list, now] of [['views', s.seen], ['customize', s.step]]) if (id === list) all(`#${list} .pick li`).forEach((li, i) => li.classList.toggle('now', i === now));
      if (id === 'find') all('#find .caps kbd').forEach((key, i) => key.classList.toggle('lit', i < 3 ? c >= .95 && c < 1.4 : c >= 4.3));

      // The window. While nobody sees it, it can change without a move. It stays as it was while it goes, and until the old words are gone.
      if (since >= ahead && wish(id, c).alpha > 0 || !drawn) {
        const show = { ...s, width: w, height: h }; for (const key of ['step', 'page', 'seen', 'minute', 'ahead']) delete show[key];
        const key = JSON.stringify(show);
        if (key !== drawn) {
          const jump = posing || !moves || !before || hidden, turned = before && before.view !== s.view, whole = !jump && !turned;
          box.classList.toggle('quick', jump);
          dark.draw(show, whole);
          if (turned && !jump) sweep(rime, [{ opacity: 0 }, { opacity: .5, offset: .3 }, { opacity: 0 }], 620);
          drawn = key; before = s; redrawn = since;
          win.style.width = w * Z + 'px'; win.style.height = h * Z + 'px';
        }
      }
      win.style.opacity = cam.alpha.toFixed(3);
      win.style.visibility = hidden ? 'hidden' : '';
      win.style.transform = `translate3d(${cam.x.toFixed(2)}px,${cam.y.toFixed(2)}px,0) rotateY(${cam.ry.toFixed(2)}deg) rotateX(${cam.rx.toFixed(2)}deg) translate(${cam.ox.toFixed(2)}px,${cam.oy.toFixed(2)}px) scale(${(cam.s / Z).toFixed(4)}) translate(-50%,-50%)`;
      // On a wide screen the window lies over the one in the loop and only the frost comes from the right.
      const edge = cam.formed * 150, veil = tall ? win : rime, bare = tall ? rime : win;
      bare.style.webkitMaskImage = bare.style.maskImage = '';
      veil.style.webkitMaskImage = veil.style.maskImage = cam.formed < 1 ? `linear-gradient(to left,#000 ${edge - 45}%,transparent ${edge}%)` : '';
      // On a small screen a window that comes nearer ends before the words.
      const cut = (to, from, until) => `linear-gradient(${to},transparent ${from.toFixed(1)}px,#000 ${(from + 14).toFixed(1)}px,#000 ${(until - 14).toFixed(1)}px,transparent ${until.toFixed(1)}px)`;
      room.style.webkitMaskImage = room.style.maskImage = cam.foot > full + 89 ? '' : cut('180deg', cam.top, cam.foot) + (tall ? '' : ',' + cut('90deg', cam.left, cam.right));
      rim.style.opacity = cam.rim.toFixed(3); rime.style.opacity = cam.rime.toFixed(3);

      setup(id, s.page, c);
      desktop(id, t, c);
      write(id, c);
      menuScene(id, c);
      melt(id, t);
      if (id === 'paste') flip(s.paste);
      hand(id, c, w, h, hidden);

      // Behind it all
      film.style.opacity = cam.film.toFixed(3); film.style.visibility = cam.film ? '' : 'hidden';
      opening.near(cam.film > 0 && flow.goal <= LAST);
      fox.style.opacity = cam.fox.toFixed(3);
      const close = den ? cam.close : 0;
      fox.style.transform = close ? `translate(${(den.x * close).toFixed(1)}px,${(den.y * close).toFixed(1)}px) scale(${mix(1, den.k, close).toFixed(4)})` : tall && cam.lift ? `translate(0,${(-cam.lift * lift).toFixed(1)}px)` : '';
      fox.style.setProperty('--near', close.toFixed(2));
      sky.style.visibility = cam.film < 1 ? '' : 'hidden';
      // The aurora drifts so slowly that every second picture is enough, and every fourth on a computer that is busy.
      beat++;
      if (ready.sky && cam.film < 1 && (beat % (slow > .045 ? 4 : 2) === 0 || since < 1 || !moves)) Sky.draw(W, full, { time: cam.time, frost: cam.frost, cold: cam.cold, dim: tall ? .26 : .62, wave: cam.wave });
      face(s.ahead);
    }
    // The clock in the menu bar has the date and the time of the visitor, written as their Mac does it in English. While the key
    // melts it runs ahead. A screenshot gets its name from it.
    const TONGUE = /^en\b/i.test(navigator.language) ? navigator.language : 'en-GB', says = options => { const form = new Intl.DateTimeFormat(TONGUE, options); return date => form.format(date).replace(/,/g, ''); };
    const day = says({ weekday: 'short', day: 'numeric', month: 'short' }), hour = says({ hour: 'numeric', minute: '2-digit' }), second = says({ hour: 'numeric', minute: '2-digit', second: '2-digit' });
    let early = 0;
    let struck = 0;
    function face(minutes = 0) {
      const time = Date.now() + (early = minutes) * 6e4, minute = Math.floor(time / 6e4);
      if (minute === struck) return;
      struck = minute;
      const now = new Date(time), parts = [day(now), ' ' + hour(now)];
      // A phone has no room for the day.
      [clockFace.firstElementChild.firstChild, clockFace.lastChild].forEach((node, i) => { if (node.data !== parts[i]) node.data = parts[i]; });
    }
    setInterval(() => face(early), 5000);
    function snap() {
      const now = new Date(), two = number => String(number).padStart(2, '0');
      file.lastElementChild.textContent = CFWindow.ITEMS.shot.name = `Screenshot ${now.getFullYear()}-${two(now.getMonth() + 1)}-${two(now.getDate())} at ${second(now).replace(/:/g, '.')}.png`;
    }
    snap();
    // The steps of the setup lie on each other. A new one comes from the right and covers the last one, so there's always one
    // to read and never two through each other.
    let pile = [], chosen = null;
    function setup(id, page, c) {
      // Large pictures take a moment, so they get ready while the scene before is still on.
      const end = id === 'enjoy', shut = end ? smooth(FINISH + .1, FINISH + .55, c) : 0, on = id === 'customize' || end && shut < 1, soon = id === 'key' && c > 2.5, { x, y, k } = stack;
      sheets.style.opacity = on ? 1 - shut : soon ? .004 : 0;
      sheets.style.visibility = on || soon ? '' : 'hidden';
      if (!on && !soon) return;
      if (soon) pile = [];
      sheets.style.transform = `translate(${x.toFixed(1)}px,${y.toFixed(1)}px) rotateY(${tall ? 0 : 4}deg) scale(${k.toFixed(4)}) translate(-50%,-50%)`;
      const away = `translate(${Math.round((W - x) / k + SHEET.w / 2 + 90)}px,0)`;
      if (on && page >= 0 && pile.at(-1) !== page) {
        pile = [...pile.filter(other => other !== page), page];
        const { style } = steps[page];
        style.transition = 'none'; style.zIndex = pile.length; style.filter = ''; style.transform = away;
        void sheets.offsetWidth; style.transition = '';
      }
      steps.forEach((sheet, i) => {
        const at = pile.indexOf(i), deep = pile.length - 1 - at, waits = on && at < 0;
        sheet.classList.toggle('did', on && (end || chosen !== null || c >= DONE_AT[i]));
        sheet.style.visibility = waits ? 'hidden' : '';
        sheet.style.zIndex = at + 1;
        sheet.style.filter = at >= 0 && deep ? `brightness(${Math.max(.4, 1 - deep * .2).toFixed(2)})` : '';
        sheet.style.transform = waits ? away : at < 0 ? '' : `translate(0,${-deep * 15}px) scale(${(1 - deep * .03).toFixed(3)})`;
      });
    }
    const sweep = (el, frames, duration, easing = 'ease-out') => el.animate(frames, { duration, easing });

    // The pointer: where it is at which second, and when it presses. A press ends at the moment that shows what it did, and it's
    // held for HOLD seconds before that. Two that follow each other at once are a double click.
    // A name is a thing in the window (Pane.spot), in the menu, in the setup (SPOTS) or among the words.
    // `then` is a second way in the same scene, in the window instead of the setup.
    let waned = 0;
    const HOLD = .22;
    const HANDS = {
      kept: { way: [[1, 'far'], [1.6, 'row:json'], [2, 'row:json'], [2.6, 'row:clip'], [3, 'row:clip'], [3.6, 'row:team'], [4.5, 'row:team']], press: [1.9, 2.9, 3.9] },
      filter: { way: [[.5, 'far'], [1.4, 'chip:Images'], [2.7, 'chip:Images'], [3.4, '.cf-set'], [3.9, '.cf-set'], [4.8, 'item:Documents'], [5.4, 'item:Documents'], [6.35, 'chip:Documents'], [7.4, 'chip:Documents']], press: [1.7, 3.7, 5.2, 6.7] },
      paste: { way: [[2, 'far'], [3, 'flip'], [4, 'flip']], press: [FLIP] },
      menu: { way: [[.4, 'far'], [1.1, 'fox'], [2.4, 'fox'], [3.2, 'pause'], [4.4, 'pause'], [5.2, 'fox'], [5.6, 'fox'], [6.15, 'card'], [6.5, 'card'], [6.8, 'fox'], [7.6, 'fox']], press: [1.4, 3.55, 5.5, 6.45, 7.1] },
      transform: { way: [[.3, 'far'], [1.15, '.wand'], [1.6, '.wand'], [2.6, 'item:JSON pretty-print'], [3.6, 'item:JSON pretty-print'], [4.5, 'sheet:Replace item…'], [5.1, 'sheet:Replace item…'], [6, 'sheet:Replace stored item'], [7, 'sheet:Replace stored item']], press: [1.5, 2.96, ASK, TIDY] },
      edit: { way: [[.4, 'far'], [1.2, '.cf-pencil'], [1.7, '.cf-pencil'], [2.25, '.word'], [2.8, '.word'], [3.3, 'aside'], [6.4, 'aside']], press: [1.5, 2.37, 2.5] },
      customize: { way: [[.8, 'far'], [1.55, 'tile'], [2.1, 'tile'], [2.65, 'next'], [6.7, 'next'], [7.4, 'switch'], [8.1, 'switch'], [8.6, 'next'], [13, 'next']], press: [DONE_AT[0], ...STEP_AT.slice(1, 5), DONE_AT[4], ...STEP_AT.slice(5)] },
      screenshot: { way: [[6.2, 'near'], [6.6, 'row:shot'], [7.6, 'row:shot']], press: [6.9] },
      enjoy: { way: [[-.1, 'next'], [1.05, 'next']], press: [FINISH], then: { way: [[1.9, 'far'], [2.4, 'row:sail'], [3.3, 'row:sail']], press: [2.7] } },
    };
    // A press lands on the right part of a wide control, so its words can still be read.
    const AIM = .74, center = el => { const a = el.getBoundingClientRect(), b = box.getBoundingClientRect(); return [a.left - b.left + a.width / 2, a.top - b.top + a.height / 2]; };
    function point(id, name, wide, high) {
      if (id === 'paste') return name === 'far' ? [shown.x, shown.y + 40 * S] : center(pasting.nextSibling);
      if (id === 'customize' || id === 'enjoy' && SPOTS[name]) { const [x, y, w, h] = SPOTS[name] || [560, 560, 0, 0]; return [x + w * (name === 'switch' ? .5 : AIM), y + h * .56]; }
      if (id === 'menu') { const { fox: x, k, x: left, y: top } = desk.menu; return { far: [x - 260 * k, top + 330 * k], fox: [x, 22], pause: [left + 78 * k, top + 300 * k], card: [left + 332 * k, top + 42 * k] }[name]; }
      if (name === 'far') return [wide * .6, high * .82];
      if (name === 'near') { const [x, y] = dark.spot('row:shot', AIM) || [wide * .3, high * .3]; return [x + 110, y + 130]; }
      if (name === 'aside') { const [x, y] = spots['.word'] || [wide * .6, high * .5]; return [x + 60, y + 90]; }
      // A word that is marked already has the other name.
      return dark.spot(name, AIM) || name === '.word' && dark.spot('.marked', AIM);
    }
    // There's one pointer, and it's above everything. In the window and in the setup it's counted in their own points,
    // and a probe there says where that is on the stage.
    function hand(id, c, wide, high, hidden) {
      const plan = HANDS[id] || {}, { then } = plan, late = then && c > then.way[0][0] - .2, { way: path, press } = late ? then : plan, inside = id === 'customize' || id === 'enjoy' && !late ? sheets : id === 'paste' || id === 'menu' ? null : layer;
      const on = path && !(id === 'menu' && mine) && !(id === 'paste' && turned !== null) && chosen === null && !(inside === layer && hidden);
      // It doesn't move with the page, so it's gone as soon as the tour begins to leave the window.
      const leaves = scrollY + full > rests[LAST + 1] + 2, alpha = on && !leaves ? smooth(path[0][0] - .2, path[0][0] + .1, c) * (1 - smooth(path.at(-1)[0] - .3, path.at(-1)[0], c)) : 0;
      // A scene that is left early takes its pointer along, not from one picture to the next.
      pointer.style.opacity = leaves ? 0 : Math.max(alpha, waned * (1 - since / .2));
      // The window takes the size of the new scene in the first moment, and what's in it moves after each change. So the places
      // are measured anew until it's quiet, some times in a second. A thing that has gone keeps its last place.
      const restless = (id === 'paste' || since < ahead + .9 || since - redrawn < .9) && !(Math.abs(since - gauged) < .07);
      if (restless) gauged = since;
      const find = name => { const now = (restless || !spots[name]) && point(id, name, wide, high); if (now) spots[name] = now; return spots[name]; };
      let x, y, down = false, goal = '';
      if (alpha) {
        const i = path.findIndex(([at]) => at >= c), [from, to] = i < 1 ? [path.at(i), path.at(i)] : [path[i - 1], path[i]];
        const a = find(from[1]), b = find(to[1]);
        if (a && b) {
          const e = from === to ? 0 : smooth(from[0], to[0], c), twice = at => press.some(other => other !== at && Math.abs(other - at) < .3);
          goal = to[1]; down = press.some(at => c > at - (twice(at) ? .07 : HOLD) && c < at);
          [x, y] = [mix(a[0], b[0], e), mix(a[1], b[1], e)];
          let at = [x, y];
          if (inside) { const probe = one('.probe', inside); probe.style.transform = `translate(${x}px,${y}px)`; at = center(probe); }
          pointer.style.transform = `translate(${at[0].toFixed(1)}px,${at[1].toFixed(1)}px) scale(${(clamp(S, 1, 1.6) * (down ? .8 : 1)).toFixed(2)})`;
          if (id === 'menu') {
            const key = at.map(Math.round) + menu.drawn;
            if (key !== felt) { felt = key; under = document.elementFromPoint(at[0], at[1])?.closest('.cm button'); }
            lit(under, down);
          }
        }
      }
      paw.classList.toggle('down', down && goal === 'fox');
      // What it points at lights up.
      dark.touch(inside === layer && x, y, down, restless);
      if (id !== 'menu' || !alpha) lit(null);
      pasting.parentNode.classList.toggle('down', id === 'paste' && down);
      // Nothing lights up while the next step still slides in.
      // The switch goes on at the press and moves down a little, as in the app, so its ring ends there.
      const spot = inside === sheets && x && (id === 'enjoy' || c > STEP_AT[pile.at(-1)] + .4) && [{ 0: 'tile', 4: c < DONE_AT[4] && 'switch' }[pile.at(-1)], 'next'].map(name => SPOTS[name]).find(spot => spot && x > spot[0] && x < spot[0] + spot[2] && y > spot[1] && y < spot[1] + spot[3]);
      hot.className = 'hot' + (spot ? down ? ' on down' : ' on' : '');
      if (spot) Object.assign(hot.style, { left: spot[0] + 'px', top: spot[1] + 'px', width: spot[2] + 'px', height: spot[3] + 'px', borderRadius: (spot === SPOTS.switch ? spot[3] / 2 : 9) + 'px' });
    }
    let felt = '', under = null;
    function lit(el, down) {
      if (onto !== el) onto?.classList.remove('over', 'down');
      onto = el || null;
      onto?.classList.add('over'); onto?.classList.toggle('down', down);
    }

    // Pressed keys: [from, until, pressed at]
    const CAPS = { screenshot: [[1.2, 2.5, 1.8, '⇧⌘4']], paste: [[.7, 2.1, 1.5, '⌥⌘V'], [4.1, 5.5, PICK, '↩'], [5.6, 7.2, OWN, '⌘V', 'off']], menu: [[3.8, 5.3, 4.5, '⌘C']], edit: [[4.4, 6.2, SAVED.edit - .05, '⌘S']] };
    function caps(id, c) {
      const cap = (id === 'menu' && mine ? [] : CAPS[id] || []).find(([from, until, , , off]) => c >= from && c < until && !(off && turned !== false));
      keys.style.opacity = cap ? smooth(cap[0], cap[0] + .2, c) * (1 - smooth(cap[1] - .2, cap[1], c)) : 0;
      if (!cap) return;
      if (keys.dataset.of !== cap[3]) { keys.dataset.of = cap[3]; keys.innerHTML = [...cap[3]].map(key => `<kbd>${key}</kbd>`).join(''); }
      keys.classList.toggle('down', c >= cap[2] && c < cap[2] + .3);
      const [x, y] = desk.keys(id);
      keys.style.transform = `translate(${x.toFixed(1)}px,${y.toFixed(1)}px) translate(-50%,0)`;
    }

    // The letter, and the text that lands in it
    function write(id, c) {
      mail.classList.toggle('on', id === 'paste');
      if (id === 'paste') mail.classList.toggle('done', c >= placed());
      else if (since > .4) mail.classList.remove('done');
    }

    // Shift-Command-4, a frame, a file, a row
    function desktop(id, t, c) {
      const on = id === 'screenshot', [cx, cy, cw] = desk.chart, ch = cw * 736 / 1144;
      caps(id, c);
      const shut = smooth(.5, .6, t);
      box2(chart, cx, cy, cw, on ? smooth(.02, .12, t) * (1 - shut) : 0);
      const drag = smooth(.24, .44, t);
      box2(cross, cx, cy + 26, 0, on && t > .2 && t < .5 ? 1 : 0);
      cross.style.width = Math.max(1, cw * drag) + 'px'; cross.style.height = Math.max(1, ch * drag) + 'px';
      cross.lastElementChild.textContent = Math.round(572 * drag) + '\n' + Math.round(368 * drag);
      const [fx, fy] = desk.file;
      box2(file, fx, fy, 0, on && t >= .6 ? 1 : 0);
      // One picture makes the whole way: from the frame to the desktop, then from the desktop into the row.
      let x = 0, y = 0, scale = 1, opacity = 0;
      if (on && t >= .48 && t < .6) {
        const k = smooth(.5, .6, t);
        x = mix(cx, fx + 14, k); y = mix(cy + 26, fy, k); scale = mix(cw, 84, k) / 84; opacity = 1;
      } else if (on && t >= .62 && t < .7) {
        const k = smooth(.62, .7, t), row = dark.rows.get('json')?.getBoundingClientRect(), base = box.getBoundingClientRect();
        const rx = row ? row.left - base.left + 38 * S : 0, ry = row ? row.top - base.top + 10 * S : 0;
        x = mix(fx + 14, rx, k); y = mix(fy, ry, k) - Math.sin(Math.PI * k) * 40; scale = mix(1, .36 * S, k); opacity = 1 - .5 * k;
      }
      fly.style.opacity = opacity;
      fly.style.transformOrigin = '0 0';
      fly.style.transform = `translate(${x.toFixed(1)}px,${y.toFixed(1)}px) scale(${scale.toFixed(3)})`;
    }

    // The ice around the copied key
    // Until the ice can be drawn, or where it can't, it's one of five pictures.
    const ICE = 1040 / 740, STILLS = [[0, 1], [.3, 2], [.5, 3], [.68, 4], [.86, 5]], stills = {};
    const frozenAt = number => stills[number] ||= Object.assign(new Image(), { src: `img/ice-secret-${number}.webp`, onload: wake });
    function melt(id, t) {
      const on = id === 'key' && t > .1 && t < .94;
      block.style.visibility = on ? '' : 'hidden';
      if (!on) { wet = ''; return; }
      const [x, y, wide] = desk.block, freeze = mix(.3, 1, smooth(.1, .22, t)), gone = t < .82 ? clamp((t - .22) / .6) * .87 : mix(.87, 1.02, clamp((t - .82) / .12));
      const ratio = ready.ice ? Ice.shape('secret').ratio : ICE, high = wide / ratio, scale = Math.min(devicePixelRatio || 1, 2, 1600 / wide);
      Object.assign(block.style, { left: x + 'px', top: y + 'px', width: wide + 'px', height: high + 'px' });
      block.style.opacity = smooth(.1, .13, t);
      const key = [wide, freeze.toFixed(3), gone.toFixed(3)].join();
      if (key === wet) return;
      const w = Math.round(wide * scale), h = Math.round(high * scale);
      if (block.width !== w || block.height !== h) { block.width = w; block.height = h; }
      if (ready.ice) { if (Ice.draw(block, 'secret', { freeze, melt: gone, light: [t - .5, .1] })) wet = key; return; }
      const image = frozenAt(STILLS.findLast(([from]) => gone >= from)[1]);
      // A picture that got lost on the way is complete, too, but it can't be drawn.
      if (!image.complete || !image.naturalWidth) return;
      const pen = block.getContext('2d');
      pen.clearRect(0, 0, w, h); pen.globalAlpha = (1 - smooth(.86, 1.02, gone));
      pen.drawImage(image, 0, 0, w, h); pen.globalAlpha = 1;
      wet = key;
    }

    // The clock. It sleeps when a scene is over and the tour isn't on.
    // going: the tour is on, the next scene comes by itself. stopped: Pause was pressed, nothing moves.
    // pinned: the visitor picked one view or step, the picture stays on it.
    let waiting = false, last = 0, going = false, stopped = false, pinned = false, eye = 0, leaving = 0, said = '', done = 0;
    const length = () => { const id = IDS[scene]; return playing(id) + TIME[id][1]; };
    // How much of the scene is over
    const share = () => clamp(clock / (length() || 1));
    const running = () => !stopped && !pinned && scene > 0 && clock < length();
    function wake() { if (!waiting) { waiting = true; last = 0; requestAnimationFrame(tick); } }
    function tick(time) {
      waiting = false;
      const gap = last ? clamp((time - last) / 1000, 0, .05) : 0, was = clock, id = IDS[scene];
      if (last) slow = mix(slow, (time - last) / 1000, .06);
      // A step of the setup waits for its picture.
      if (!stopped) { since += gap; if (!pinned && !(id === 'customize' && lacks(clock + gap))) clock = Math.min(length(), clock + gap); }
      // Something was saved: her eye is green for a moment.
      if (SAVED[id] && was < SAVED[id] && clock >= SAVED[id]) {
        box.classList.add('saved'); bar.classList.add('saved'); pup.el.classList.add('saved');
        clearTimeout(eye);
        eye = setTimeout(unsave, 2200);
      }
      if (going && clock >= length() && scene > 0) {
        if (scene === LAST) { going = false; label(); }
        else if (!flow.busy) flow.go(scene + 1, true);
      }
      paint(true);
      if (running() || going || (!stopped && since < 1.2)) { wake(); last = time; }
    }

    const unsave = () => { box.classList.remove('saved'); bar.classList.remove('saved'); pup.el.classList.remove('saved'); };
    // own: the tour goes on by itself. Any other way into a scene plays it once and ends the tour.
    function enter(i, from, own = false) {
      going = own; note();
      root.classList.toggle('touring', i <= LAST);
      if (i > LAST) { label(); opening.near(false); return; }
      // The film knows only now where its window stands.
      if (!scene) { measure(); shown = wish('top', 0); }
      kept = shown; came = from > LAST ? i : scene; waned = +pointer.style.opacity;
      ahead = speaking && i !== scene && !posing ? GOING : 0; chosen = null;
      if (IDS[i] === 'customize') pile = [];
      if (IDS[i] === 'enjoy') pile = [0, 1, 2, 3, 4, 5, 6];
      scene = i; since = redrawn = 0; stopped = pinned = false; clock = 0; spots = {}; sprung = done; turned = trick = null; jump = own && i === from + 1;
      if (IDS[i] === 'screenshot') snap();
      prepare();
      // A window that nobody saw doesn't have to come from anywhere.
      if (kept && i > 1) Object.assign(kept, { formed: 1, rim: 0, rime: 0 });
      if (kept && kept.alpha < .05) for (const key of PLACE) kept[key] = wish(IDS[i], 0)[key];
      unsave();
      if (!posing) { box.classList.add('leaving'); clearTimeout(leaving); leaving = setTimeout(() => box.classList.remove('leaving'), 300); }
      wake();
    }
    // What the next scenes need: the ice for the key, and the pictures of the setup.
    function prepare() {
      if (scene < IDS.indexOf('views') || scene > LAST) return;
      if (posing) { frozenAt(1); frozenAt(3); }
      sketch().then(() => { if (!posing) fetchSetup(); });
    }
    // All of the tour is here. What is on the stage begins to move, at the same second and from the place where it stands.
    function run() {
      const c = Math.min(pose(IDS[scene]), length());
      posing = false; root.classList.replace('posing', 'runs');
      hold(Math.max(clock, c), chosen, { going, stopped, pinned }); came = scene;
      prepare();
    }
    // The address names the scene, so a reload and a copied link lead back to it.
    let noted = 0;
    function note() {
      clearTimeout(noted);
      noted = setTimeout(() => {
        const hash = scene && flow.goal <= LAST ? '#' + IDS[scene] : place(location.hash) < 0 ? location.hash : '';
        if (hash !== location.hash) try { history.replaceState(history.state, '', hash || location.pathname + location.search); } catch { /* A browser may limit how often. */ }
      }, 400);
    }
    // A click on something in a scene: that's what the visitor wants to see now.
    function hold(at, step = null, how = { going: false, stopped: false, pinned: true }) {
      ({ going, stopped, pinned } = how); kept = shown; waned = +pointer.style.opacity; since = redrawn = ahead = 0; clock = at; chosen = step; sprung = done;
      if (step !== null) for (const image of all('img', steps[step])) if (posing) small(image); else large(image);
      wake();
    }

    function label() {
      // The frost ends under the name of the scene, so a scene that's over never looks as if the next one had begun.
      const [from, until] = names[scene - 1] || [0, 0];
      done = mix(sprung, mix(from, until, share()), smooth(0, .4, since));
      line.style.setProperty('--done', done.toFixed(4));
      lead();
      const word = going ? 'Pause' : 'Play';
      winter.set(!going && scene > 0);
      if (said === word) return;
      said = one('.onward span').textContent = word;
      onward.dataset.is = word.toLowerCase();
    }
    // Start and stop: the button Play and the Space key
    function toggle() {
      if (going) { going = false; stopped = true; }
      else if (!scene) return flow.go(1, true);
      else if (!stopped && !pinned && clock >= playing(IDS[scene])) return flow.go(scene === LAST ? 1 : scene + 1, true);
      else { going = true; stopped = pinned = false; chosen = null; }
      wake(); label();
    }
    onward.addEventListener('click', toggle);
    // A swipe from the top starts the tour, as a scroll does. Any other one shows its scene, and the tour rests there.
    const beside = (way, own) => { const to = flow.goal + way; if (flow.goal <= LAST && to >= 0 && to <= LAST) flow.go(to, own); };
    step = way => beside(way, !flow.goal);
    step.ends = px => flow.goal === (px > 0 ? 0 : LAST);
    addEventListener('keydown', event => {
      if (flow.goal > LAST) return;
      const way = arrow(event);
      if (way) {
        event.preventDefault();
        if (!event.repeat) beside(way);
      } else if (event.key === ' ' && plain(event) && !event.target.closest?.('a[href],button,input,select,textarea,summary')) {
        event.preventDefault();
        if (!event.repeat) toggle();
      }
    }, true);
    // A mouse leaves no focus behind, or the next Space would press the same thing again. The menu and Play may keep it.
    take.addEventListener('click', event => { if (event.detail && !event.composedPath().some(el => el.matches?.('.cm,.cub,.onward'))) setTimeout(() => { if (take.contains(document.activeElement)) document.activeElement.blur(); }); });
    // The tour doesn't go on under a text that is being selected.
    document.addEventListener('selectionchange', () => { const text = getSelection(); if (going && !text.isCollapsed && take.contains(text.anchorNode)) { going = false; label(); } });
    addEventListener('gotop', event => { event.preventDefault(); flow.home(); });
    // At the end of the line stand Top and Down. Down skips the rest of the tour, Top does what the button in the corner does (top.js).
    // That one doesn't move with the page, so it only comes when the line has left the lowest part of the window, and then the words go.
    const word = (className, textContent, title) => Object.assign(document.createElement('button'), { type: 'button', className, textContent, title });
    const top = word('to-up', 'Top', 'To the first screen'), down = word('to-down', 'Down', 'Skip the tour'), next = one('#more h2');
    const past = (place, head) => event => { if (event.metaKey || event.ctrlKey || event.shiftKey) return; event.preventDefault(); flow.skip(place); head.tabIndex = -1; head.focus({ preventScroll: true }); };
    down.addEventListener('click', past(one('#more'), next));
    for (const link of all('.bar a[href="#support"]')) link.addEventListener('click', past(one('#support'), one('#support')));
    top.addEventListener('click', () => one('.to-top').click());
    line.append(top, down);
    new IntersectionObserver(news => root.classList.toggle('lined', news.at(-1).isIntersecting), { rootMargin: '-86% 0px 0px' }).observe(line);
    one('.brand').addEventListener('click', event => { event.preventDefault(); flow.home(); });

    addEventListener('resize', () => { measure(); flow.stay(); paint(false); });

    const flow = CFFlow({ last: LAST, place: i => rests[i], enter, touched() { going = false; label(); } });
    const start = event => {
      const byKey = event.currentTarget.matches(':focus-visible');
      event.preventDefault();
      flow.go(1, true);
      if (byKey) onward.focus({ preventScroll: true });
    };
    one('.tour').addEventListener('click', start);
    for (const link of links) link.addEventListener('click', event => {
      event.preventDefault();
      const i = place(link.hash);
      i === flow.goal ? enter(i, i) : flow.go(i);
    });
    // The names of the views and of the steps lead to their moment in the scene.
    for (const [id, place] of [['views', i => VIEW_AT[i] + (i === 3 ? 2 : 1)], ['customize', i => STEP_AT[i]]]) all(`#${id} .pick b`).forEach((text, i) => {
      const button = Object.assign(document.createElement('button'), { type: 'button', textContent: text.textContent });
      text.replaceWith(button);
      button.addEventListener('click', () => hold(place(i), id === 'customize' ? i : null));
    });
    // The words follow the switch, whoever turned it.
    const who = one('#paste .who'), whoOn = who.innerHTML;
    let flipped = null;
    function flip(on) {
      if (on === flipped) return;
      flipped = pasting.checked = on;
      one('#paste h2').textContent = on ? 'Pick it. It’s pasted.' : 'Pick it. It’s copied.';
      who.innerHTML = on ? whoOn : 'Off, CopyFrost only copies it. You press <kbd>⌘V</kbd> yourself.';
    }
    // The visitor turns it, and the scene shows at once what that means.
    pasting.addEventListener('change', () => {
      turned = pasting.checked;
      going = stopped = pinned = false; kept = shown; waned = +pointer.style.opacity; since = redrawn = ahead = 0; clock = FLIP + .1; sprung = done; drawn = '';
      wake();
    });
    // Whoever comes with the Tab key gets the scene the focus is in, and it stays.
    take.addEventListener('focusin', event => {
      const i = scenes.indexOf(event.target.closest('.scene'));
      if (i < 0 || !event.target.matches(':focus-visible')) return;
      going = false;
      if (i !== scene) flow.go(i);
      label();
    });

    measure();
    root.classList.add('touring');
    // The still picture that was here until now fades over the first slide.
    const still = one('.here>.still'), faded = () => still.classList.remove('last');
    root.classList.replace('early', 'posing');
    if (still) { still.classList.add('last'); still.animate([{ opacity: 1 }, { opacity: 0 }], 420).finished.then(faded, faded); }
    // It begins with the scene as it is: its words are there already.
    if (flow.begin(plays)) {
      since = 9;
      // Of the seven steps only the first one has been seen. The others follow, or wait for a press on Play.
      if (over && IDS[scene] === 'customize') { clock = pose('customize'); pinned = halted; } else if (over) clock = length();
    }
    addEventListener('hashchange', () => { const i = place(location.hash); if (i < 0) flow.free(); else if (i !== flow.goal) flow.go(i); });
    document.fonts?.ready.then(() => { measure(); flow.stay(); wake(); });
    paint(false); wake();
    addEventListener('icelost', () => {
      // A canvas that WebGL has copied into can still take a still picture.
      ready.ice = false; wet = ''; wake();
    });
    const flat = () => { ready.sky = false; box.classList.add('flat'); }, frozen = is => { ready.ice = is; wet = ''; wake(); };
    return {
      run, seen: () => scene > 0 && flow.goal <= LAST,
      frost() { winter = CFRime(onward, FERNS); label(); },
      fox: whelp,
      night: () => Sky.start(sky, window.NIGHT).then(() => { ready.sky = true; beat = 1; box.classList.add('night'); sky.addEventListener('webglcontextlost', flat); wake(); }, flat),
      ice: () => Ice.start().then(() => frozen(true), () => frozen(false)),
      setup: fetchSetup,
    };
  }
})();
