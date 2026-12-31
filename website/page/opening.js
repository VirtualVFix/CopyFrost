// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The motion behind the first words. It has ten short parts that begin and end with the same picture, so any of them may follow any
// other. A film plays only when all of it is here. Until then its part is a still picture, so a slow line never freezes the motion.
// stills: no film ever loads (?style=simplify), also not after a press on Play motion.
window.CFOpening = stills => {
  'use strict';
  const one = selector => document.querySelector(selector), calm = matchMedia('(prefers-reduced-motion: reduce)');
  // A phone that is held upright has a cut of its own. A small screen doesn't need the large one.
  const upright = matchMedia('(max-aspect-ratio: 1079/1000)'), compact = matchMedia('(max-width: 759px), (max-height: 500px)');
  const box = one('.loop'), pause = one('.pause'), videos = [...box.querySelectorAll('video')];
  // films: the address of each cut that is here. played, posed: how often the part was seen as a film and as a still.
  const parts = [...box.querySelectorAll('.slides picture')].map(still => ({ still, image: still.querySelector('img'), films: {}, played: 0, posed: 0, lost: 0, rest: 0, missed: 0, gone: 0 }));
  // Seconds. PATIENCE: how long the first still waits for its film. SOON: so long before a part ends the next still is fetched.
  // FADE: the time in take.css, and a little more. LATE: a large film that takes longer is too large for this line. SILENCE: when
  // nothing comes for so long, nobody waits for the film any more, and after LOST it's given up. RETRY: what was lost is asked for
  // again after a while that grows to this.
  const STILL = 3.6, PATIENCE = 3, SOON = 2.5, FADE = .75, LATE = 3.5, SILENCE = 10, LOST = 15, RETRY = 20, LOOK = .25;
  // Kilobits per second. Below WIDE a large screen gets the small films. Below LEAST the films come after all the rest.
  const WIDE = 2600, LEAST = 220;
  // quiet: no motion is wanted. near: the first screen is seen. turns: the stills may change. goes: films may load. last: all the
  // rest is here. waiting: parts of the page that come when the films don't need the line.
  let quiet = calm.matches, near = true, turns = false, may = false, goes = false, last = false, waiting = [], frost = null;
  // at: the part that is seen, for `stood` seconds. video: its film, or null for the still. next: the part that follows, once it's chosen.
  // kept: the second its film has reached.
  let at = 0, stood = 0, video = null, next = -1, past = [0], starts = 0, kept = 0;
  // plain: this browser doesn't play a film from memory, so it gets the address of the file.
  // heard: when the last piece of a film or a picture came.
  let loading = null, slow = false, plain = location.protocol === 'file:', fails = 0, rest = 0, heard = 0;

  // How fast the line was for what the page has loaded already. A file from the cache says nothing, but some browsers know the line.
  function speed() {
    const files = performance.getEntriesByType('resource').filter(file => file.transferSize > 2000 && file.responseEnd);
    if (!files.length) return navigator.connection?.downlink * 1000 || Infinity;
    const from = Math.min(...files.map(file => file.requestStart || file.startTime)), to = Math.max(...files.map(file => file.responseEnd));
    // A few small files mostly wait for the server, so a large one says more about the line.
    const large = files.filter(file => file.transferSize > 30000 && file.responseStart).map(file => file.transferSize * 8 / Math.max(1, file.responseEnd - file.responseStart));
    return Math.max(files.reduce((sum, file) => sum + file.transferSize * 8, 0) / Math.max(1, to - from), ...large);
  }

  const film = ({ films }) => upright.matches ? films.tall : films.large || films.small;
  // gone: the part has nothing to show, because its film isn't here and its picture was lost a moment ago, or isn't here yet (`only`).
  const state = only => { const now = performance.now(); return parts.map(part => ({ here: !!film(part), gone: !film(part) && (only ? !part.still.dataset.here : now < part.gone), rests: now < part.rest, played: part.played, posed: part.posed })); };
  const later = (first, times, most = RETRY) => performance.now() + 1000 * Math.min(most, first * 2 ** times);
  const ago = time => (performance.now() - time) / 1000;
  // The motion needs the line while the film that comes next isn't here. Then the rest of the page has its turn, one part of it.
  const busy = () => goes && near && !quiet && !fails && !(loading && ago(loading.fed) > SILENCE) && (!parts.some(film) || CFOpening.wants(state(), next, 1) >= 0);
  function first() { if (!may) return; goes = !stills && (last || speed() >= LEAST); again(); load(); }
  // What was lost on the way is asked for again.
  function again() { fails = rest = 0; for (const part of parts) part.lost = part.rest = part.missed = part.gone = 0; }
  addEventListener('online', () => { if (loading && ago(loading.fed) > 1) drop(); again(); load(); });
  async function load() {
    if (loading || !goes || quiet || !near && !last || performance.now() < rest) return;
    const part = parts[CFOpening.wants(state(), next)]; if (!part) return;
    slow ||= speed() < WIDE;
    const cut = upright.matches ? 'tall' : slow || compact.matches ? 'small' : 'large', address = part.still.dataset[cut], stop = new AbortController();
    // from: when the first of it came. fed: when the last of it came. got and whole: bytes.
    const mine = loading = { cut, stop, from: 0, fed: performance.now(), got: 0, whole: 0 };
    try {
      if (location.protocol !== 'file:') {
        const answer = await fetch(address, { signal: stop.signal }); if (!answer.ok) throw answer.status;
        const all = [], pieces = answer.body.getReader(); mine.from = performance.now(); mine.whole = +answer.headers.get('content-length');
        for (let piece; !(piece = await pieces.read()).done;) { all.push(piece.value); mine.got += piece.value.length; mine.fed = heard = performance.now(); }
        part.films[cut] = plain ? address : URL.createObjectURL(new Blob(all, { type: 'video/mp4' }));
      } else part.films[cut] = address;
      fails = 0;
      // With one more film the choice may be a better one.
      if (next >= 0 && !film(parts[next])) next = -1;
    } catch (error) {
      // Each time the line, and this part, rest twice as long. A file that the server doesn't have (a number) rests longest.
      if (!stop.signal.aborted || stop.signal.reason === 'lost') { rest = later(1, fails++); part.rest = later(5, part.lost++, error > 0 ? 600 : RETRY); }
    }
    loading = null; load();
  }
  const drop = why => loading?.stop.abort(why);

  // Every part stands in the same place, and the one that is seen lies on top of the one before.
  function show(i, now = null) {
    // The first still is seen from the start, but it only counts when it goes without its film.
    if (i !== at && !parts[at].played && !parts[at].posed) parts[at].posed++;
    // A still that gives way to its own film was no turn of its own.
    if (i === at && now && !video && parts[i].posed) parts[i].posed--;
    // The few that are here while the line is gone aren't counted for all of it, or they'd stay away for long afterwards.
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
  // The film comes when its first picture is there.
  function play(i) {
    if (starts) { if (performance.now() - starts > 4000) spoilt(); return; }
    const free = ready(i), mine = starts = performance.now();
    free.play().then(() => { if (starts !== mine) return; starts = 0; if (quiet || !near) free.pause(); else show(i, free); }, error => { if (starts === mine) starts = 0; refused(error); });
  }
  // Low Power Mode refuses even a silent film. The still picture stays, and the button starts it.
  function refused(error) { if (error.name === 'NotAllowedError') { quiet = true; drop(); label(); } }
  // A film that is here doesn't play. The first time it may be because it comes from memory.
  function spoilt() { starts = 0; if (video) show(parts[at].still.dataset.here ? at : 0); if (plain) goes = false; plain = true; for (const part of parts) part.films = {}; for (const film of videos) film.dataset.of = ''; }
  for (const film of videos) { film.addEventListener('ended', () => step()); film.addEventListener('error', () => { if (film.dataset.of) spoilt(); }); }

  function step() {
    if (quiet || !near || !turns || document.hidden) return;
    // The browser has stopped it, as when the visitor was in another window.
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
    // A film that has ended stands still, so it waits for a short time. A still may stand longer. When nothing comes at all, what isn't
    // here has to rest and the others go on. When it only comes slowly, one of the others goes first, and then this part has its turn.
    const silent = Math.min(ago(heard), ago(part.asked)) > (goes ? SILENCE / 2 : SILENCE);
    if (left > -(video || silent ? PATIENCE : SILENCE)) return;
    if (!silent) next = CFOpening.next(state(true), past, true); else for (const other of parts) if (!film(other) && !other.still.dataset.here) leave(other);
  }
  // Without a film and without a picture the part is left out for a while.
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
    // Safari takes a film that rests back to its beginning when it comes into view again.
    if (video?.paused && !video.ended && Math.abs(video.currentTime - kept) > 2 * LOOK) video.currentTime = kept; else if (video) kept = video.currentTime;
    step();
  }, LOOK * 1000);

  // When the phone is turned, the films have to come again in the other shape.
  upright.addEventListener('change', () => { drop(); if (video) show(parts[at].still.dataset.here ? at : 0); next = -1; });

  // The button freezes while the motion rests, like the button Play of the tour.
  function label() { one('.pause span').textContent = quiet ? 'Play motion' : 'Pause motion'; pause.dataset.is = quiet ? 'play' : 'pause'; frost?.set(quiet); }
  pause.hidden = false; label();
  pause.addEventListener('click', () => {
    quiet = !quiet; label(); pause.classList.toggle('thaws', !quiet);
    // Whoever stops the motion doesn't want more of it now, so the line is free for the rest of the page.
    if (quiet) { video?.pause(); return drop(); }
    turns = may = true; goes = !stills; again(); load(); step();
  });

  return {
    // The first screen is here, so the stills may begin to change. Whoever saves data gets one picture.
    turn() { if (navigator.connection?.saveData) { quiet = true; label(); } turns = true; },
    // The films may come, too.
    load() { may = true; first(); },
    // Ends when the films don't need the line. Each part of the page asks before it loads.
    free: () => new Promise(go => { if (busy()) waiting.push(go); else go(); }),
    // Everything else is here, so the next films may load while nobody sees them.
    last() { last = true; may = true; first(); },
    near(is) {
      if (is === near) return;
      near = is;
      if (is) { first(); step(); } else { video?.pause(); if (!last) drop(); }
    },
    // If the camera stands one step back in what is seen now. data-back says from when to when.
    get far() { const { back = '', at: second } = parts[at].still.dataset, [from, until] = back.split(',').map(Number), now = video ? video.currentTime : +second; return now > from && now < until; },
    rime(it) { frost = it; frost.set(quiet); },
  };
};
// Which part comes next: a number in `parts` ({ here: its film has loaded, gone: it has nothing to show, played, posed }), or -1. past: the last ones, the newest at the
// end. still: the one that is seen is a still picture.
// The first round has the order of the page. After it chance decides, and a part that was seen less often has more of it. No part
// comes back before three others were seen, unless only its still was. Two stills never follow each other when there's a film to show.
// When the line is gone and so little is here that this can't be, the one that was seen longest ago comes, a film if there is one.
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
// Which film is fetched now, or -1. rests: it was lost a moment ago. coming: the part that is next. A visitor may leave soon, so in the first round only the films of
// the next `ahead` parts are fetched.
window.CFOpening.wants = (parts, coming, ahead = 3) => {
  const all = [...parts.keys()], fresh = all.filter(i => !parts[i].played && !parts[i].posed), missing = i => i >= 0 && !parts[i].here && !parts[i].rests;
  return [coming, ...fresh.slice(0, ahead), ...ahead > 1 ? all.filter(i => !fresh.includes(i)) : []].find(missing) ?? -1;
};
