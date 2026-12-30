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
  // Kilobits per second. Below WIDE the smaller file is good enough for a large screen. Below LEAST the film comes only when the
  // visitor asks for it, and it stays with the slides.
  const WIDE = 2600, LEAST = 220;
  // The large file has TRIAL seconds to come at a PACE of so many seconds of film per second. If it's slower, the smaller one comes.
  const TRIAL = 1.5, PACE = 1.2;
  // quiet: no motion is wanted. near: the first screen is seen. turns: the slides may change. may: the page is ready for the film.
  let quiet = calm.matches, near = true, turns = false, may = false, loading = false, shown = false, begun = 0, known = Infinity, hangs = 0, stopped = false, slow = false, chosen = null, at = 0, waited = 0, frost = null, then = null;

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
  // Seconds of film that come in a second. known: how many it were before the film was dropped. What came until then is in the
  // cache now, so it says nothing about the line.
  const pace = () => Math.min(known, here() / (performance.now() - begun) * 1000);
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

  function load() {
    if (loading || !may || !near || quiet) return;
    slow ||= speed() < WIDE;
    chosen = sources.find(source => (!source.media || matchMedia(source.media).matches) && !('slow' in source.dataset)) || sources.at(-1);
    const small = sources.find(source => 'slow' in source.dataset);
    if (!upright.matches && (slow || matchMedia(small.media).matches)) chosen = small;
    loading = true; begun = performance.now(); film.preload = 'auto'; film.src = chosen.dataset.src;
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
    if (performance.now() - begun > 1000) known = pace();
    loading = stopped = false; film.removeAttribute('src'); film.load();
  }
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
      if (loading && large() && performance.now() - begun > TRIAL * 1000 && pace() < PACE) return less();
      if ((waited += LOOK) > (at || slides[1]?.dataset.here ? SLIDE : PATIENCE)) next();
      return;
    }
    if (then && (whole() || film.networkState === 1 || pace() > 4)) done();
    hangs = film.readyState < 3 ? hangs + LOOK : 0;
    if (hangs > STALL) { stopped = true; slide(nearest(film.currentTime)); hide(); if (large()) less(); }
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
  film.addEventListener('error', () => { if (loading) done(); });

  // The button freezes while the film rests, like the button Play of the tour.
  function label() { one('.pause span').textContent = quiet ? 'Play motion' : 'Pause motion'; pause.dataset.is = quiet ? 'play' : 'pause'; frost?.set(quiet); }
  pause.hidden = false; label();
  pause.addEventListener('click', () => {
    quiet = !quiet; label(); pause.classList.toggle('thaws', !quiet);
    may ||= !quiet;
    if (!quiet) return loading ? start() : load();
    // Whoever stops the motion before the film is here doesn't want it now, so the line is free for the rest of the page.
    if (shown) film.pause(); else drop();
    done();
  });

  return {
    // The first screen is here, so the slides may begin to change. Whoever saves data gets one picture.
    turn() { if (navigator.connection?.saveData) { quiet = true; label(); } turns = true; },
    // The film may come, too. rest: loads everything else. It's called once the line is free.
    load(rest) {
      then = rest;
      if (quiet || speed() < LEAST) return done();
      may = true;
      if (near) load(); else done();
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
// Does a film play to its end when it starts now? weights: data-weight, the thousandths of the file that are needed up to the end of
// each second. now: the second it starts at. end: the second up to which it's here, as the browser says. pace: seconds of film per second.
window.CFOpening.lasts = (weights, duration, now, end, pace) => {
  // AHEAD: so many seconds are here before they are seen. TRUST: the line may get a little slower.
  const AHEAD = 1.5, TRUST = .8, need = second => {
    const i = Math.min(Math.floor(second), weights.length - 1), from = weights[i - 1] || 0;
    return (from + (weights[i] - from) * Math.min(1, second - i)) / 1000;
  };
  // Chrome only counts bytes, as if every second weighed the same. The others tell the real second.
  const share = Math.min(end / duration, need(end)), more = share / end * pace * TRUST;
  if (!(end > now)) return false;
  for (let second = now; second < duration; second += .25) if (share + more * (second - now) < need(second + AHEAD)) return false;
  return true;
};
