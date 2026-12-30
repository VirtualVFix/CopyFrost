// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The opening behind the first words. The page begins with a still picture of it. The film loads behind that picture and takes
// its place softly, once so much of it is here that it plays to its end without a stop. Until then more still pictures come one
// after the other, so on a slow line it's slides. If the line gets too slow on the way, the slides come back. It never freezes.
window.CFOpening = () => {
  'use strict';
  const one = selector => document.querySelector(selector), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const box = one('.loop'), film = one('#loop'), pause = one('.pause'), sources = [...film.querySelectorAll('source')], slides = [...box.querySelectorAll('.slides picture')];
  // Seconds. SLIDE: how long a slide stays. PATIENCE: how long the film may take before the second slide is fetched. STALL: how
  // long it may hang. LOOK: how often all of this is asked.
  const SLIDE = 3.6, PATIENCE = 3, STALL = .5, LOOK = .25;
  // Kilobits per second. Below WIDE the smaller file is good enough for a large screen. Below LEAST the film comes only when the
  // visitor asks for it.
  const WIDE = 2600, LEAST = 220;
  // quiet: no motion is wanted. near: the first screen is seen. may: the page is ready for the film.
  let quiet = calm.matches, near = true, may = false, loading = false, shown = false, begun = 0, rate = 0, hangs = 0, stopped = false, at = 0, waited = 0, frost = null, then = null;

  // How fast the line was for what the page has loaded already. A file from the cache says nothing.
  function speed() {
    const files = performance.getEntriesByType('resource').filter(file => file.transferSize > 2000 && file.responseEnd);
    if (!files.length) return Infinity;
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
  const whole = () => here() > film.duration - .5;
  // Can it play to the end? What still has to come arrives as fast as what came until now. rate: seconds of film per second.
  function enough() {
    const { duration, currentTime: now } = film, end = here(), left = duration - now;
    if (!duration || film.readyState < 3) return false;
    if (whole()) return true;
    // The browser stops by itself when it holds as much as it wants to.
    if (film.networkState === 1 && (film.readyState > 3 || end - now > 4)) return true;
    // It stopped once on this line, so next time it waits for the last second.
    if (stopped) return false;
    rate = end / (performance.now() - begun) * 1000;
    return end - now > 3 && end - now > left * (1 - rate) * 1.2 + 2;
  }

  function load() {
    if (loading || !may || !near || quiet) return;
    const small = sources.find(source => 'slow' in source.dataset);
    if (small && !upright.matches && speed() < WIDE) film.src = small.src;
    loading = true; stopped = false; begun = performance.now(); film.preload = 'auto'; film.load();
    start();
  }
  // Some phones load nothing before they are asked to play. Until the film is shown it rests again at once.
  function start() { film.play()?.then(() => { if (!shown) film.pause(); }, refused); }
  // Nothing more is loaded, so the line is free for what the visitor looks at.
  function drop() { hide(); if (loading) { loading = false; film.removeAttribute('src'); film.preload = 'none'; film.load(); } }
  // Low Power Mode refuses even a silent film. The still picture stays, and the button starts it.
  function refused(error) { if (error.name === 'NotAllowedError') { quiet = true; label(); done(); } }
  function show() {
    shown = true; hangs = 0;
    const go = () => { if (shown) { box.classList.add('rolls'); if (!quiet && near) film.play()?.catch(refused); } };
    // What played unseen while it loaded is shown again.
    if (!box.dataset.seen && film.currentTime > .05) { film.addEventListener('seeked', go, { once: true }); film.currentTime = 0; } else go();
    box.dataset.seen = 'yes';
  }
  function hide() { shown = false; box.classList.remove('rolls'); film.pause(); }
  // The rest of the page may load now: the film is here, or it doesn't need the line any more.
  function done() { then?.(); then = null; }

  setInterval(() => {
    if (!near || quiet) return;
    if (!shown) {
      if (loading && enough()) return show();
      if ((waited += LOOK) > (at || slides[1]?.dataset.here ? SLIDE : PATIENCE)) next();
      return;
    }
    if (then && (whole() || film.networkState === 1 || (enough(), rate > 4))) done();
    hangs = film.readyState < 3 ? hangs + LOOK : 0;
    if (hangs > STALL) { stopped = true; slide(nearest(film.currentTime)); hide(); }
  }, LOOK * 1000);

  const second = i => +slides[i].dataset.at || 0;
  const nearest = time => slides.reduce((best, slide, i) => (!i || slide.dataset.here) && Math.abs(second(i) - time) < Math.abs(second(best) - time) ? i : best, 0);
  function slide(i) { at = i; waited = 0; slides.forEach((slide, k) => slide.classList.toggle('on', k === i)); }
  // The next slide is fetched when its turn has come, and it's shown when it's here.
  function next() {
    const i = (at + 1) % slides.length, picture = slides[i], image = picture.querySelector('img');
    if (!i || picture.dataset.here) return slide(i);
    waited = 0;
    if (!may || image.src) return;
    for (const source of picture.querySelectorAll('source')) source.srcset = source.dataset.srcset;
    image.src = image.dataset.src;
    image.decode().then(() => { picture.dataset.here = 'yes'; if (!shown && !quiet && at === i - 1) slide(i); }, () => {});
  }

  // A phone that is held upright has a cut of its own. When it's turned, the browser has to choose again.
  const upright = matchMedia(sources[0].media);
  upright.addEventListener('change', () => { if (loading) { drop(); load(); } });
  film.addEventListener('error', () => { if (loading) done(); });
  sources.at(-1).addEventListener('error', done);

  // The button freezes while the film rests, like the button Play of the tour.
  function label() { one('.pause span').textContent = quiet ? 'Play motion' : 'Pause motion'; pause.dataset.is = quiet ? 'play' : 'pause'; frost?.set(quiet); }
  pause.hidden = false; label();
  pause.addEventListener('click', () => {
    quiet = !quiet; label(); pause.classList.toggle('thaws', !quiet);
    may ||= !quiet;
    if (quiet) film.pause(); else if (loading) start(); else load();
  });

  return {
    // The first pictures of the page are here. rest: loads everything else. It's called once the line is free.
    load(rest) {
      then = rest;
      if (navigator.connection?.saveData || speed() < LEAST) { quiet = true; label(); return done(); }
      may = true;
      if (quiet || !near) done(); else load();
    },
    near(is) {
      if (is === near) return;
      near = is;
      if (is) { if (shown && !quiet) film.play()?.catch(refused); else load(); return; }
      if (shown && (whole() || film.networkState === 1)) film.pause(); else drop();
      done();
    },
    // The second of the film that is seen now, of the film itself or of a slide
    get time() { return shown ? film.currentTime : second(at); },
    rime(it) { frost = it; frost.set(quiet); },
  };
};
