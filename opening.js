// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
window.CFOpening = stills => {
  'use strict';
  const one = selector => document.querySelector(selector), calm = matchMedia('(prefers-reduced-motion: reduce)');
  const upright = matchMedia('(max-aspect-ratio: 1079/1000)'), compact = matchMedia('(max-width: 759px), (max-height: 500px)');
  const box = one('.loop'), pause = one('.pause'), videos = [...box.querySelectorAll('video')];
  const parts = [...box.querySelectorAll('.slides picture')].map(still => ({ still, image: still.querySelector('img'), films: {}, played: 0, posed: 0, lost: 0, rest: 0, missed: 0, gone: 0 }));
  const STILL = 3.6, PATIENCE = 3, SOON = 2.5, FADE = .75, LATE = 3.5, SILENCE = 10, LOST = 15, RETRY = 20, LOOK = .25;
  const WIDE = 2600, LEAST = 220;
  let quiet = calm.matches, near = true, turns = false, may = false, goes = false, last = false, waiting = [], frost = null;
  let at = 0, stood = 0, video = null, next = -1, past = [0], starts = 0, kept = 0;
  let loading = null, slow = false, plain = location.protocol === 'file:', fails = 0, rest = 0, heard = 0;

  function speed() {
    const files = performance.getEntriesByType('resource').filter(file => file.transferSize > 2000 && file.responseEnd);
    if (!files.length) return navigator.connection?.downlink * 1000 || Infinity;
    const from = Math.min(...files.map(file => file.requestStart || file.startTime)), to = Math.max(...files.map(file => file.responseEnd));
    const large = files.filter(file => file.transferSize > 30000 && file.responseStart).map(file => file.transferSize * 8 / Math.max(1, file.responseEnd - file.responseStart));
    return Math.max(files.reduce((sum, file) => sum + file.transferSize * 8, 0) / Math.max(1, to - from), ...large);
  }

  const film = ({ films }) => upright.matches ? films.tall : films.large || films.small;
  const state = only => { const now = performance.now(); return parts.map(part => ({ here: !!film(part), gone: !film(part) && (only ? !part.still.dataset.here : now < part.gone), rests: now < part.rest, played: part.played, posed: part.posed })); };
  const later = (first, times, most = RETRY) => performance.now() + 1000 * Math.min(most, first * 2 ** times);
  const ago = time => (performance.now() - time) / 1000;
  const busy = () => goes && near && !quiet && !fails && !(loading && ago(loading.fed) > SILENCE) && (!parts.some(film) || CFOpening.wants(state(), next, 1) >= 0);
  function first() { if (!may) return; goes = !stills && (last || speed() >= LEAST); again(); load(); }
  function again() { fails = rest = 0; for (const part of parts) part.lost = part.rest = part.missed = part.gone = 0; }
  addEventListener('online', () => { if (loading && ago(loading.fed) > 1) drop(); again(); load(); });
  async function load() {
    if (loading || !goes || quiet || !near && !last || performance.now() < rest) return;
    const part = parts[CFOpening.wants(state(), next)]; if (!part) return;
    slow ||= speed() < WIDE;
    const cut = upright.matches ? 'tall' : slow || compact.matches ? 'small' : 'large', address = part.still.dataset[cut], stop = new AbortController();
    const mine = loading = { cut, stop, from: 0, fed: performance.now(), got: 0, whole: 0 };
    try {
      if (location.protocol !== 'file:') {
        const answer = await fetch(address, { signal: stop.signal }); if (!answer.ok) throw answer.status;
        const all = [], pieces = answer.body.getReader(); mine.from = performance.now(); mine.whole = +answer.headers.get('content-length');
        for (let piece; !(piece = await pieces.read()).done;) { all.push(piece.value); mine.got += piece.value.length; mine.fed = heard = performance.now(); }
        part.films[cut] = plain ? address : URL.createObjectURL(new Blob(all, { type: 'video/mp4' }));
      } else part.films[cut] = address;
      fails = 0;
      if (next >= 0 && !film(parts[next])) next = -1;
    } catch (error) {
      if (!stop.signal.aborted || stop.signal.reason === 'lost') { rest = later(1, fails++); part.rest = later(5, part.lost++, error > 0 ? 600 : RETRY); }
    }
    loading = null; load();
  }
  const drop = why => loading?.stop.abort(why);

  function show(i, now = null) {
    if (i !== at && !parts[at].played && !parts[at].posed) parts[at].posed++;
    if (i === at && now && !video && parts[i].posed) parts[i].posed--;
    const seen = ({ played, posed }) => played + posed / 2; if (seen(parts[i]) - Math.min(...parts.map(seen)) < 2) parts[i][now ? 'played' : 'posed']++;
    if (i !== at) past = [...past, i].slice(-4);
    video?.pause(); video = now; at = i; next = -1; stood = kept = 0;
    for (const film of videos) film.classList.toggle('on', film === now);
    parts.forEach(({ still }, k) => still.classList.toggle('on', !now && k === i));
    box.classList.toggle('rolls', !!now); box.dataset.part = parts[i].still.dataset.small.match(/(\w+)-small/)[1];
  }
  const spare = () => videos.find(film => film !== video);
  function ready(i) {
    const free = spare(), address = film(parts[i]);
    if (free.dataset.of !== address) { free.dataset.of = free.src = address; free.preload = 'auto'; } else if (free.currentTime) free.currentTime = 0;
    return free;
  }
  function play(i) {
    if (starts) { if (performance.now() - starts > 4000) spoilt(); return; }
    const free = ready(i), mine = starts = performance.now();
    free.play().then(() => { if (starts !== mine) return; starts = 0; if (quiet || !near) free.pause(); else show(i, free); }, error => { if (starts === mine) starts = 0; refused(error); });
  }
  function refused(error) { if (error.name === 'NotAllowedError') { quiet = true; drop(); label(); } }
  function spoilt() { starts = 0; if (video) show(parts[at].still.dataset.here ? at : 0); if (plain) goes = false; plain = true; for (const part of parts) part.films = {}; for (const film of videos) film.dataset.of = ''; }
  for (const film of videos) { film.addEventListener('ended', () => step()); film.addEventListener('error', () => { if (film.dataset.of) spoilt(); }); }

  function step() {
    if (quiet || !near || !turns || document.hidden) return;
    if (video?.paused && !video.ended) video.play().catch(refused);
    if (!video && film(parts[at]) && (stood > FADE || !past[1])) return play(at);
    if (stood < FADE) return;
    if (next < 0) next = CFOpening.next(state(), past, !video);
    if (next < 0) return;
    const part = parts[next], left = video ? video.ended ? Math.min(0, video.duration - stood) : video.duration - video.currentTime : (past[1] || goes ? STILL : PATIENCE) - stood;
    if (film(part)) { if (left > 0) ready(next); else play(next); return; }
    if (left < (video ? SOON : SOON / 2)) picture(part);
    if (left > 0) return;
    if (part.still.dataset.here) return show(next);
    const silent = Math.min(ago(heard), ago(part.asked)) > (goes ? SILENCE / 2 : SILENCE);
    if (left > -(video || silent ? PATIENCE : SILENCE)) return;
    if (!silent) next = CFOpening.next(state(true), past, true); else for (const other of parts) if (!film(other) && !other.still.dataset.here) leave(other);
  }
  function leave(part) { part.asked = null; part.gone = later(5, part.missed++); next = -1; }
  function picture(part) {
    const { still, image } = part; if (part.asked || still.dataset.here) return;
    const mine = part.asked = performance.now();
    for (const source of still.querySelectorAll('source')) source.srcset = source.dataset.srcset;
    image.src = image.dataset.src;
    image.decode().then(() => { still.dataset.here = 'yes'; heard = performance.now(); part.gone = part.missed = 0; }, () => { if (part.asked === mine) { image.removeAttribute('src'); leave(part); } });
  }
  setInterval(() => {
    if (waiting.length && !busy()) for (const go of waiting.splice(0)) go();
    if (loading?.cut === 'large' && loading.from && ago(loading.from) > 1 && ago(loading.from) * loading.whole / loading.got > LATE) { slow = true; drop(); }
    if (loading && ago(loading.fed) > LOST) drop('lost');
    load();
    if (!quiet && near && !document.hidden) stood += LOOK;
    if (video?.paused && !video.ended && Math.abs(video.currentTime - kept) > 2 * LOOK) video.currentTime = kept; else if (video) kept = video.currentTime;
    step();
  }, LOOK * 1000);

  upright.addEventListener('change', () => { drop(); if (video) show(parts[at].still.dataset.here ? at : 0); next = -1; });

  function label() { one('.pause span').textContent = quiet ? 'Play motion' : 'Pause motion'; pause.dataset.is = quiet ? 'play' : 'pause'; frost?.set(quiet); }
  pause.hidden = false; label();
  pause.addEventListener('click', () => {
    quiet = !quiet; label(); pause.classList.toggle('thaws', !quiet);
    if (quiet) { video?.pause(); return drop(); }
    turns = may = true; goes = !stills; again(); load(); step();
  });

  return {
    turn() { if (navigator.connection?.saveData) { quiet = true; label(); } turns = true; },
    load() { may = true; first(); },
    free: () => new Promise(go => { if (busy()) waiting.push(go); else go(); }),
    last() { last = true; may = true; first(); },
    near(is) {
      if (is === near) return;
      near = is;
      if (is) { first(); step(); } else { video?.pause(); if (!last) drop(); }
    },
    get far() { const { back = '', at: second } = parts[at].still.dataset, [from, until] = back.split(',').map(Number), now = video ? video.currentTime : +second; return now > from && now < until; },
    rime(it) { frost = it; frost.set(quiet); },
  };
};
window.CFOpening.next = (parts, past, still, random = Math.random) => {
  const seen = i => parts[i].played + parts[i].posed / 2, last = past.at(-1), able = [...parts.keys()].filter(i => !parts[i].gone), rested = able.filter(i => i !== last && (!past.slice(-3).includes(i) || parts[i].here && !parts[i].played));
  const draw = from => {
    const least = Math.min(...from.map(seen)), chances = from.map(i => seen(i) - least > 1 ? 0 : 4 ** (least - seen(i)));
    let left = random() * chances.reduce((sum, chance) => sum + chance);
    return from.find((_, k) => (left -= chances[k]) < 0) ?? from[0];
  };
  if (!rested.length) { const oldest = from => from.sort((a, b) => past.lastIndexOf(a) - past.lastIndexOf(b))[0], rest = able.filter(i => i !== last); return oldest(rest.filter(i => parts[i].here)) ?? oldest(rest) ?? (parts[last].here ? last : -1); }
  const fresh = able.find(i => i !== last && !seen(i)) ?? -1, next = fresh < 0 ? draw(rested) : fresh, films = rested.filter(i => parts[i].here);
  return still && !parts[next].here && films.length ? draw(films) : next;
};
window.CFOpening.wants = (parts, coming, ahead = 3) => {
  const all = [...parts.keys()], fresh = all.filter(i => !parts[i].played && !parts[i].posed), missing = i => i >= 0 && !parts[i].here && !parts[i].rests;
  return [coming, ...fresh.slice(0, ahead), ...ahead > 1 ? all.filter(i => !fresh.includes(i)) : []].find(missing) ?? -1;
};
