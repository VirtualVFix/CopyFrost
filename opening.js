// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
window.CFOpening = () => {
  'use strict';
  const one = selector => document.querySelector(selector), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const box = one('.loop'), film = one('#loop'), pause = one('.pause'), sources = [...film.querySelectorAll('source')], slides = [...box.querySelectorAll('.slides picture')];
  const SLIDE = 3.6, PATIENCE = 3, STALL = .5, LOOK = .25;
  const WIDE = 2600, LEAST = 220;
  const TRIAL = 1.5, PACE = 1.2;
  const SILENCE = 10, WHILE = 60;
  let quiet = calm.matches, near = true, turns = false, may = false, last = false, waiting = [], loading = false, shown = false, begun = 0, known = Infinity, came = 0, mark = null, hangs = 0, stopped = false, slow = false, rich = false, most = 0, fed = 0, chosen = null, at = 0, waited = 0, frost = null;

  function speed() {
    const files = performance.getEntriesByType('resource').filter(file => file.transferSize > 2000 && file.responseEnd);
    if (!files.length) return navigator.connection?.downlink * 1000 || Infinity;
    const from = Math.min(...files.map(file => file.requestStart || file.startTime)), to = Math.max(...files.map(file => file.responseEnd));
    const large = files.filter(file => file.transferSize > 30000 && file.responseStart).map(file => file.transferSize * 8 / Math.max(1, file.responseEnd - file.responseStart));
    return Math.max(files.reduce((sum, file) => sum + file.transferSize * 8, 0) / Math.max(1, to - from), ...large);
  }
  function here() {
    const { buffered, currentTime: now } = film;
    for (let i = 0; i < buffered.length; i++) if (buffered.start(i) <= now + .1 && buffered.end(i) > now) return buffered.end(i);
    return now;
  }
  const whole = () => here() > film.duration - .5, large = () => chosen === sources.at(-1);
  function pace() {
    if (!film.duration) return 0;
    const now = performance.now(), weights = chosen.dataset.weight.split(' ').map(Number);
    return now - mark?.at > 1000 ? CFOpening.pace(weights, film.duration, mark.here, here(), (now - mark.at) / 1000) : Math.min(known, CFOpening.pace(weights, film.duration, 0, here(), (now - begun) / 1000));
  }
  function enough() {
    const { duration, currentTime: now } = film, end = here();
    if (!duration || film.readyState < 3) return false;
    if (whole()) return true;
    if (film.networkState === 1 && end - now > (film.readyState > 3 ? 4 : 8)) return true;
    return !stopped && CFOpening.lasts(chosen.dataset.weight.split(' ').map(Number), duration, now, end, pace());
  }

  function busy() {
    const now = performance.now(), end = here();
    if (end > most) { most = end; fed = now; }
    rich ||= shown && (whole() || film.networkState === 1 || pace() > 4);
    return loading && near && !quiet && !rich && now - Math.max(fed, begun) < SILENCE * 1000 && now - begun < WHILE * 1000;
  }
  function first() { if (last || speed() >= LEAST) load(); }
  function load() {
    if (loading || !may || quiet || !near && !last) return;
    slow ||= speed() < WIDE;
    chosen = sources.find(source => (!source.media || matchMedia(source.media).matches) && !('slow' in source.dataset)) || sources.at(-1);
    const small = sources.find(source => 'slow' in source.dataset);
    if (!upright.matches && (slow || matchMedia(small.media).matches)) chosen = small;
    loading = true; rich = false; most = 0; begun = performance.now(); came = 0; mark = null; film.preload = 'auto'; film.src = chosen.dataset.src;
    start();
  }
  function less() { slow = true; known = Infinity; loading = false; load(); }
  function start() { film.play()?.then(() => { if (!shown) film.pause(); }, refused); }
  function drop() {
    hide();
    if (!loading) return;
    if (performance.now() - mark?.at > 1000) known = pace();
    loading = stopped = false; film.removeAttribute('src'); film.load();
  }
  function refused(error) { if (error.name === 'NotAllowedError') { quiet = true; label(); } }
  function show() {
    shown = true; hangs = 0;
    const go = () => { if (shown) { box.classList.add('rolls'); if (!quiet && near) film.play()?.catch(refused); } };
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
      if (near && large() && !whole() && now - begun > TRIAL * 1000 && pace() < PACE) return less();
    }
    if (!near) return;
    if (!shown) { if ((waited += LOOK) > (at || slides[1]?.dataset.here ? SLIDE : PATIENCE)) next(); return; }
    hangs = film.readyState < 3 ? hangs + LOOK : 0;
    if (hangs > STALL) { stopped = true; back(); if (large()) less(); }
  }, LOOK * 1000);

  const second = i => +slides[i].dataset.at || 0;
  const nearest = time => slides.reduce((best, slide, i) => (!i || slide.dataset.here) && Math.abs(second(i) - time) < Math.abs(second(best) - time) ? i : best, 0);
  function slide(i) { at = i; waited = 0; slides.forEach((slide, k) => slide.classList.toggle('on', k === i)); }
  function next() {
    const i = (at + 1) % slides.length, picture = slides[i], image = picture.querySelector('img');
    if (!i || picture.dataset.here) return slide(i);
    waited = 0;
    if (!turns || image.src) return;
    for (const source of picture.querySelectorAll('source')) source.srcset = source.dataset.srcset;
    image.src = image.dataset.src;
    image.decode().then(() => { picture.dataset.here = 'yes'; if (!shown && !quiet && at === i - 1) slide(i); }, () => {});
  }

  const upright = matchMedia(sources[0].media);
  upright.addEventListener('change', () => { if (loading) { drop(); load(); } });
  film.addEventListener('error', () => { if (!loading) return; if (shown) back(); loading = false; });

  function label() { one('.pause span').textContent = quiet ? 'Play motion' : 'Pause motion'; pause.dataset.is = quiet ? 'play' : 'pause'; frost?.set(quiet); }
  pause.hidden = false; label();
  pause.addEventListener('click', () => {
    quiet = !quiet; label(); pause.classList.toggle('thaws', !quiet);
    may ||= !quiet;
    if (!quiet) return loading ? start() : load();
    if (shown) film.pause(); else drop();
  });

  return {
    turn() { if (navigator.connection?.saveData) { quiet = true; label(); } turns = true; },
    load() { may = true; first(); },
    free: () => new Promise(go => { if (busy()) waiting.push(go); else go(); }),
    last() { last = true; load(); },
    near(is) {
      if (is === near) return;
      near = is;
      if (is) { if (shown && !quiet) film.play()?.catch(refused); else first(); return; }
      if (last || shown && (whole() || film.networkState === 1)) film.pause(); else drop();
    },
    get time() { return shown ? film.currentTime : second(at); },
    rime(it) { frost = it; frost.set(quiet); },
  };
};
window.CFOpening.need = (weights, second) => {
  const i = Math.min(Math.floor(second), weights.length - 1), from = weights[i - 1] || 0;
  return (from + (weights[i] - from) * Math.min(1, second - i)) / 1000;
};
window.CFOpening.part = (weights, duration, from, to) => Math.min((to - from) / duration, CFOpening.need(weights, to) - CFOpening.need(weights, from));
window.CFOpening.pace = (weights, duration, from, to, seconds) => CFOpening.part(weights, duration, from, to) * duration / seconds;
window.CFOpening.lasts = (weights, duration, now, end, pace) => {
  const AHEAD = 1.5, TRUST = .8, share = CFOpening.part(weights, duration, 0, end), more = pace / duration * TRUST;
  if (!(end > now)) return false;
  for (let second = now; second < duration; second += .25) if (share + more * (second - now) < CFOpening.need(weights, second + AHEAD)) return false;
  return true;
};
