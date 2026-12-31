// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The opening behind the first words. The page begins with a still picture of it. The film loads behind that picture and takes
// its place softly, once so much of it is here that it plays to its end without a stop. Until then more still pictures come one
// after the other, so on a slow line it's slides, as the tour is (take.js). If the line gets too slow on the way, the slides come
// back. It never freezes.
window.CFOpening = () => {
  'use strict';
  const one = selector => document.querySelector(selector), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const box = one('.loop'), film = one('#loop'), pause = one('.pause'), sources = [...film.querySelectorAll('source')], slides = [...box.querySelectorAll('.slides picture')];
  // Seconds. SLIDE: how long a slide stays. PATIENCE: how long the film may take before the second slide is fetched. STALL: how
  // long it may hang. LOOK: how often all of this is asked.
  const SLIDE = 3.6, PATIENCE = 3, STALL = .5, LOOK = .25;
  // Kilobits per second. Below WIDE the smaller file is good enough for a large screen. Below LEAST the film doesn't go first: it
  // comes when all the rest is here, or when the visitor asks for it.
  const WIDE = 2600, LEAST = 220;
  // The large file has TRIAL seconds to come at a PACE of so many seconds of film per second. If it's slower, the smaller one comes.
  const TRIAL = 1.5, PACE = 1.2;
  // quiet: no motion is wanted. near: the first screen is seen. turns: the slides may change. may: the page is ready for the film.
  // last: all the rest is here. waiting: parts of the page that come when the film doesn't need the line.
  let quiet = calm.matches, near = true, turns = false, may = false, last = false, waiting = [], loading = false, shown = false, begun = 0, known = Infinity, came = 0, mark = null, hangs = 0, stopped = false, slow = false, chosen = null, at = 0, waited = 0, frost = null;

  // How fast the line was for what the page has loaded already. A file from the cache says nothing, but some browsers know the line.
  function speed() {
    const files = performance.getEntriesByType('resource').filter(file => file.transferSize > 2000 && file.responseEnd);
    if (!files.length) return navigator.connection?.downlink * 1000 || Infinity;
    const from = Math.min(...files.map(file => file.requestStart || file.startTime)), to = Math.max(...files.map(file => file.responseEnd));
    // A few small files mostly wait for the server, so a large one says more about the line.
    const large = files.filter(file => file.transferSize > 30000 && file.responseStart).map(file => file.transferSize * 8 / Math.max(1, file.responseEnd - file.responseStart));
    return Math.max(files.reduce((sum, file) => sum + file.transferSize * 8, 0) / Math.max(1, to - from), ...large);
  }
  // The second up to which the film is here
  function here() {
    const { buffered, currentTime: now } = film;
    for (let i = 0; i < buffered.length; i++) if (buffered.start(i) <= now + .1 && buffered.end(i) > now) return buffered.end(i);
    return now;
  }
  const whole = () => here() > film.duration - .5, large = () => chosen === sources.at(-1);
  // Seconds of film that come in a second. mark: a second after the first of it has come. What comes from there on tells the speed
  // of the line, without the time that the server takes to answer and without what lay in the cache. known: the speed before the
  // film was dropped, for as long as there's no mark.
  function pace() {
    if (!film.duration) return 0;
    const now = performance.now(), weights = chosen.dataset.weight.split(' ').map(Number);
    return now - mark?.at > 1000 ? CFOpening.pace(weights, film.duration, mark.here, here(), (now - mark.at) / 1000) : Math.min(known, CFOpening.pace(weights, film.duration, 0, here(), (now - begun) / 1000));
  }
  // Can it play to the end? What still has to come arrives as fast as what came until now.
  function enough() {
    const { duration, currentTime: now } = film, end = here();
    if (!duration || film.readyState < 3) return false;
    if (whole()) return true;
    // The browser stops by itself when it holds as much as it wants to.
    if (film.networkState === 1 && end - now > (film.readyState > 3 ? 4 : 8)) return true;
    // It stopped once on this line, so next time it waits for the last second.
    return !stopped && CFOpening.lasts(chosen.dataset.weight.split(' ').map(Number), duration, now, end, pace());
  }

  // Does the film need the line for itself? Not while nobody sees it, and not when it plays and has more than enough.
  const busy = () => loading && near && !quiet && !(shown && (whole() || film.networkState === 1 || pace() > 4));
  function first() { if (last || speed() >= LEAST) load(); }
  function load() {
    if (loading || !may || quiet || !near && !last) return;
    slow ||= speed() < WIDE;
    chosen = sources.find(source => (!source.media || matchMedia(source.media).matches) && !('slow' in source.dataset)) || sources.at(-1);
    const small = sources.find(source => 'slow' in source.dataset);
    if (!upright.matches && (slow || matchMedia(small.media).matches)) chosen = small;
    loading = true; begun = performance.now(); came = 0; mark = null; film.preload = 'auto'; film.src = chosen.dataset.src;
    start();
  }
  // The large file is too slow for this line.
  function less() { slow = true; known = Infinity; loading = false; load(); }
  // Some phones load nothing before they are asked to play. Until the film is shown it rests again at once.
  function start() { film.play()?.then(() => { if (!shown) film.pause(); }, refused); }
  // Nothing more is loaded, so the line is free for what the visitor looks at.
  function drop() {
    hide();
    if (!loading) return;
    if (performance.now() - mark?.at > 1000) known = pace();
    loading = stopped = false; film.removeAttribute('src'); film.load();
  }
  // Low Power Mode refuses even a silent film. The still picture stays, and the button starts it.
  function refused(error) { if (error.name === 'NotAllowedError') { quiet = true; label(); } }
  function show() {
    shown = true; hangs = 0;
    const go = () => { if (shown) { box.classList.add('rolls'); if (!quiet && near) film.play()?.catch(refused); } };
    // What played unseen while it loaded is shown again.
    if (!box.dataset.seen && film.currentTime > .05) { film.addEventListener('seeked', go, { once: true }); film.currentTime = 0; } else go();
    box.dataset.seen = 'yes';
  }
  function hide() { shown = false; box.classList.remove('rolls'); film.pause(); }
  function back() { slide(nearest(film.currentTime)); hide(); }

  setInterval(() => {
    const now = performance.now();
    if (waiting.length && !busy()) for (const go of waiting.splice(0)) go();
    if (loading && !mark && here() > .1 && now - (came ||= now) > 1000) mark = { at: now, here: here() };
    if (quiet) return;
    if (loading && !shown) {
      if (near && enough()) return show();
      if (large() && !whole() && now - begun > TRIAL * 1000 && pace() < PACE) return less();
    }
    if (!near) return;
    if (!shown) { if ((waited += LOOK) > (at || slides[1]?.dataset.here ? SLIDE : PATIENCE)) next(); return; }
    hangs = film.readyState < 3 ? hangs + LOOK : 0;
    if (hangs > STALL) { stopped = true; back(); if (large()) less(); }
  }, LOOK * 1000);

  const second = i => +slides[i].dataset.at || 0;
  const nearest = time => slides.reduce((best, slide, i) => (!i || slide.dataset.here) && Math.abs(second(i) - time) < Math.abs(second(best) - time) ? i : best, 0);
  function slide(i) { at = i; waited = 0; slides.forEach((slide, k) => slide.classList.toggle('on', k === i)); }
  // The next slide is fetched when its turn has come, and it's shown when it's here.
  function next() {
    const i = (at + 1) % slides.length, picture = slides[i], image = picture.querySelector('img');
    if (!i || picture.dataset.here) return slide(i);
    waited = 0;
    if (!turns || image.src) return;
    for (const source of picture.querySelectorAll('source')) source.srcset = source.dataset.srcset;
    image.src = image.dataset.src;
    image.decode().then(() => { picture.dataset.here = 'yes'; if (!shown && !quiet && at === i - 1) slide(i); }, () => {});
  }

  // A phone that is held upright has a cut of its own. When it's turned, the browser has to choose again.
  const upright = matchMedia(sources[0].media);
  upright.addEventListener('change', () => { if (loading) { drop(); load(); } });
  // The film is lost. It's asked for again when the visitor comes back.
  film.addEventListener('error', () => { if (!loading) return; if (shown) back(); loading = false; });

  // The button freezes while the film rests, like the button Play of the tour.
  function label() { one('.pause span').textContent = quiet ? 'Play motion' : 'Pause motion'; pause.dataset.is = quiet ? 'play' : 'pause'; frost?.set(quiet); }
  pause.hidden = false; label();
  pause.addEventListener('click', () => {
    quiet = !quiet; label(); pause.classList.toggle('thaws', !quiet);
    may ||= !quiet;
    if (!quiet) return loading ? start() : load();
    // Whoever stops the motion before the film is here doesn't want it now, so the line is free for the rest of the page.
    if (shown) film.pause(); else drop();
  });

  return {
    // The first screen is here, so the slides may begin to change. Whoever saves data gets one picture.
    turn() { if (navigator.connection?.saveData) { quiet = true; label(); } turns = true; },
    // The film may come, too.
    load() { may = true; first(); },
    // Ends when the film doesn't need the line. Each part of the page asks before it loads.
    free: () => new Promise(go => { if (busy()) waiting.push(go); else go(); }),
    // Everything else is here, so the film may load while nobody sees it. Whoever comes back finds it.
    last() { last = true; load(); },
    near(is) {
      if (is === near) return;
      near = is;
      if (is) { if (shown && !quiet) film.play()?.catch(refused); else first(); return; }
      if (last || shown && (whole() || film.networkState === 1)) film.pause(); else drop();
    },
    // The second of the film that is seen now, of the film itself or of a slide
    get time() { return shown ? film.currentTime : second(at); },
    rime(it) { frost = it; frost.set(quiet); },
  };
};
// weights: data-weight, the thousandths of the file that are needed up to the end of each second.
window.CFOpening.need = (weights, second) => {
  const i = Math.min(Math.floor(second), weights.length - 1), from = weights[i - 1] || 0;
  return (from + (weights[i] - from) * Math.min(1, second - i)) / 1000;
};
// How much of the file lies between two seconds. Chrome only counts bytes, as if every second weighed the same. The others tell the
// real second. The smaller part is safe for both.
window.CFOpening.part = (weights, duration, from, to) => Math.min((to - from) / duration, CFOpening.need(weights, to) - CFOpening.need(weights, from));
// Seconds of film that come in a second, when it took so many seconds to get from one second of the film to the other
window.CFOpening.pace = (weights, duration, from, to, seconds) => CFOpening.part(weights, duration, from, to) * duration / seconds;
// Does a film play to its end when it starts now? now: the second it starts at. end: the second up to which it's here, as the browser says.
window.CFOpening.lasts = (weights, duration, now, end, pace) => {
  // AHEAD: so many seconds are here before they are seen. TRUST: the line may get a little slower.
  const AHEAD = 1.5, TRUST = .8, share = CFOpening.part(weights, duration, 0, end), more = pace / duration * TRUST;
  if (!(end > now)) return false;
  for (let second = now; second < duration; second += .25) if (share + more * (second - now) < CFOpening.need(weights, second + AHEAD)) return false;
  return true;
};
