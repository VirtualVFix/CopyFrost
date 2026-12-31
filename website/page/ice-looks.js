// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Ice for the line of the tour and for the rows of "How long a copy stays on ice". It's the glass of the buttons: their dark blue, one
// thin edge of light, and their frost. KINDS says what is in the ice. How old a block is says how much of it is left: a young one has
// nearly melted, and after a hundred years it's hard, in layers, and covered with frost.
const CFLooks = (() => {
  const { clamp, rnd, wave, sheet } = CFSnow, FAR = 5.6, NEAR = 6.5, TAU = 7, art = new Image(), from = new URL('../shared/art/ice-bloom-dark.webp', document.currentScript.src); let ferns = null;
  /* A block: x0, x1: its ends. y: the ground she stands on. down: how far its front reaches below that. words: where words stand on it.
     age: 0 to 1, from melted to a hundred years. wet: there's room below it for falling drops. open: its end isn't seen. */
  const across = (c, y0, y1, tones) => { const g = c.createLinearGradient(0, y0, 0, y1); tones.forEach((tone, i) => g.addColorStop(i / (tones.length - 1), tone)); return g; };
  const path = (c, points) => { c.beginPath(); points.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y)); };
  const area = (c, points, tone) => { path(c, points); c.closePath(); c.fillStyle = tone; c.fill(); };
  const line = (c, points, tone, wide) => { path(c, points); c.strokeStyle = tone; c.lineWidth = wide; c.stroke(); };
  const light = a => `rgb(214 232 255/${a})`;
  const dot = (c, x, y, w, h = w) => { c.beginPath(); c.ellipse(x, y, w, h, 0, 0, TAU); c.fill(); };

  // Each tone when it has nearly melted, as it is, and after a hundred years. The middle one is the glass of the buttons (.store in take.css).
  const TOP = [[[176, 206, 240, .42], [134, 166, 212, .62], [158, 188, 228, .82]], [[78, 116, 172, .3], [46, 80, 136, .8], [58, 94, 150, .95]], [[52, 88, 144, .3], [30, 58, 108, .88], [34, 64, 116, 1]]];
  const FACE = [[[66, 106, 162, .34], [37, 69, 122, .88], [40, 74, 130, 1]], [[36, 70, 126, .26], [25, 52, 100, .88], [27, 56, 106, 1]], [[30, 62, 116, .28], [20, 44, 88, .88], [19, 43, 88, 1]], [[150, 190, 236, .6], [84, 120, 176, .85], [86, 124, 180, .95]]];
  const aged = (stages, age) => { const [a, b, t] = age < .5 ? [stages[0], stages[1], age * 2] : [stages[1], stages[2], age * 2 - 1], [r, g, b_, o] = a.map((v, i) => v + (b[i] - v) * t); return `rgb(${r} ${g} ${b_}/${o})`; };

  // The lower edge: it hangs down in drops. long: how far, gap: how often.
  const drips = (r, x0, x1, y, long, gap, sway) => {
    const points = []; let next = x0 + gap * (.35 + r(.21) * .5), high = 0, wide = 0, i = 0;
    for (let x = x0; x <= x1; x += .8) {
      if (x > next + wide) { i++; next = next + gap * (.55 + r(i + .4) * .95); high = 0; }
      if (!high) { high = long * (.3 + r(i + .8) ** 1.6 * .9); wide = 3 + high * .32; }
      const off = Math.abs(x - next) / wide, hang = off < 1 ? high * (1 - off) ** 2.1 + (1 - off) * Math.min(1.2, long / 4) : 0;
      points.push([x, y + (wave((x + y) / 13) * 1.6 - .8) * sway + hang * clamp(Math.min(x - x0, x1 - x) / 5)]);
    }
    return points;
  };

  // Cracks run from the lip into the ice, and over the upper side. a: how clear they are.
  function crack(c, r, x, at, angle, long, n, wide, a) {
    const points = [[x, at]];
    for (let k = 1; k <= 4; k++) { angle += (r(n + k * .37) - .5) * .75; x += Math.cos(angle) * long / 4; at += Math.sin(angle) * long / 4; points.push([x, at]); if (wide > .4 && r(n + k * .71) > .5) crack(c, r, x, at, angle + (r(n + k) > .5 ? .75 : -.75), long * .45, n + k * 3.3, wide * .38, a * .8); }
    c.globalAlpha = a; line(c, points, '#e6f1ff', wide); c.globalAlpha = 1; return points;
  }
  const cracks = a => (c, { r, x0, e, edge, low, up, lip, free, big }) => {
    for (let x = x0 + 16 + r(61) * 22, i = 0; x < e - 12; x += 30 + r(++i + 62) * (big ? 62 : 46)) {
      // Most of them lean, and a long one crosses the row from its lip to its foot. It's a plane inside the ice, so one side of it mirrors the light.
      const long = (low - edge) * (.75 + r(i + 63) * 1.5), way = 1.57 + (r(i + 64) > .5 ? 1 : -1) * (.12 + clamp(long / (low - edge) - 1) * .75), much = a * (free(x, 12) && free(x + Math.cos(way) * long, 12) ? 1 : .14);
      const points = crack(c, r, x, lip(x), way, long, i * 7.7 + 65, .55 + a * .55, much), [tx, ty] = points.at(-1), to = (r(i + 66) - .5) * 46, g = c.createLinearGradient(x, 0, x + to, 0);
      g.addColorStop(0, light(much * .36)); g.addColorStop(.35, light(much * .13)); g.addColorStop(1, light(0)); path(c, points); c.quadraticCurveTo(tx + to * .9, ty - 2, x + to, lip(x) + 1); c.closePath(); c.fillStyle = g; c.fill();
      // Where she walks they're thin, so they don't look like steps.
      const w = (r(i + 69) - .5) * 26, y0 = lip(x), y1 = up(x + w); c.globalAlpha = .3 + a * .3; line(c, [[x, y0], [x + w * .3, y0 + (y1 - y0) * .4], [x + w * .5 + 3, y0 + (y1 - y0) * .55], [x + w, y1]], light(a), .6); c.globalAlpha = 1;
    }
  };

  // Air that froze on its way up: flat bubbles one above the other, as in a lake in winter, and small round ones between them.
  const bubbles = many => (c, { r, x0, e, edge, low, free, big }) => {
    const high = low - edge;
    for (let x = x0 + 12 + r(71) * 14, i = 0; x < e - 10; x += (big ? 11 : 16) / many * (.5 + r(++i + 72) * 1.6)) {
      const clean = free(x, 9), wide = (big ? 2.2 : 1.6) + r(i + 73) ** 2 * (big ? 5 : 3), from = low - 3 - r(i + 74) * high * .35; if (!clean) continue;
      for (let k = 0, at = from; k < 6 && at > edge + 2.5 + r(i + 75) * high * .5; k++) { const w = wide * (1 - k * .13) * (.75 + r(i + k * .3) * .4), h = Math.max(.6, w * .3); c.fillStyle = light(.13 + r(i + k * .7) * .2); dot(c, x + (r(i + k * .9) - .5) * 1.6, at, w, h); c.strokeStyle = light(.62); c.lineWidth = .55; c.beginPath(); c.ellipse(x + (r(i + k * .9) - .5) * 1.6, at, w, h, 0, 3.3, 6.1); c.stroke(); at -= h * 2 + 1.1 + r(i + k * .5) * 1.8; }
    }
    for (let i = 0; i < (e - x0) / (big ? 5 : 9) * many; i++) { const x = x0 + 8 + r(i + .11) * (e - x0 - 16), s = .4 + r(i + .59) ** 3 * 1.5, y = edge + 3 + r(i + .37) * (high - 6); if (!free(x, 4)) continue; c.fillStyle = light(.2); dot(c, x, y, s); c.strokeStyle = light(.6); c.lineWidth = .4; c.beginPath(); c.arc(x, y, s, 3, 6); c.stroke(); }
  };

  // The night behind it: broad slanted lights, as on the ground of the page
  const mirror = (c, { r, x0, e, edge, low, free }) => {
    for (let x = x0 + 22 + r(41) * 30, i = 0; x < e - 20; x += 54 + r(++i + 42) * 100) { const wide = 7 + r(i + 43) * 14, a = free(x + wide / 2, wide / 2 + 9) ? .17 : .04; for (const [from, to, k] of [[0, wide, 1], [wide + 3, wide + 4.4, 1.4]]) area(c, [[x + from + 9, edge], [x + to + 9, edge], [x + to - 9, low], [x + from - 9, low]], across(c, edge, low, [light(a * k), light(a * k * .1)])); }
  };

  // Water: beads on the front, some of them run down, and puddles where she walks
  function water(c, { r, x0, e, y, edge, low, free, big }, much) {
    const bead = (x, y, s) => { c.fillStyle = 'rgb(2 12 40/.45)'; dot(c, x + s * .1, y + s * .32, s, s * 1.06); c.fillStyle = across(c, y - s, y + s, ['#24467c', '#4d79b4', '#c4dcf6']); dot(c, x, y, s * .92, s); c.fillStyle = '#fff'; dot(c, x - s * .32, y - s * .42, s * .22, s * .18); };
    for (let i = 0; i < (e - x0) / (big ? 5 : 11) * much; i++) { const s = (big ? .7 : .5) + r(i + .23) ** 3 * (big ? 2.5 : 1), x = x0 + 7 + r(i + .13) * (e - x0 - 14), at = edge + 2.6 + s + r(i + .47) * (low - edge - 5 - 2 * s); if (free(x, 3 + s)) bead(x, at, s); }
    for (let x = x0 + 20 + r(96) * 30, i = 0; x < e - 24; x += (34 + r(++i + 97) * 62) / clamp(much, .4)) { const wide = 7 + r(i + 98) * 11, at = y - 1.6 + (r(i + 99) - .5) * 3; c.fillStyle = 'rgb(4 20 58/.5)'; dot(c, x, at, wide, 1.9); c.strokeStyle = light(.6); c.lineWidth = .6; c.beginPath(); c.ellipse(x, at, wide, 1.9, 0, .2, 2.7); c.stroke(); }
    if (big) for (let x = x0 + 18 + r(91) * 30, i = 0; x < e - 10; x += (26 + r(++i + 92) * 52) / much) if (free(x, 7)) { const to = edge + (low - edge) * (.45 + r(i + 93) * .5); line(c, [[x, edge + 1], [x + (r(i + 94) - .5) * 1.4, (edge + to) / 2], [x, to]], across(c, edge, to, [light(.06), light(.4)]), 1.8); bead(x, to, 2 + r(i + 95) * .9); }
  }

  // The two ferns of the buttons (rime.js) without the dark ground of their picture
  function pick() {
    const all = [[0, 0, 690, 366], [830, 592, 755, 400]].map(([x, y, w, h]) => {
      const fern = Object.assign(document.createElement('canvas'), { width: w, height: h }), c = fern.getContext('2d'); c.drawImage(art, x, y, w, h, 0, 0, w, h);
      const pixels = c.getImageData(0, 0, w, h), d = pixels.data;
      for (let i = 0; i < d.length; i += 4) { const t = clamp((d[i + 1] - 48) / 157), much = t * t * (3 - 2 * t); d[i] = 150 + 98 * much; d[i + 1] = 196 + 55 * much; d[i + 2] = 244 + 11 * much; d[i + 3] = 235 * much; }
      c.putImageData(pixels, 0, 0); return fern;
    });
    // In the middle of a block they have no edge to grow from, so their root fades.
    ferns = all.concat(all.map((fern, i) => sheet(fern.width, fern.height, 1, c => { c.drawImage(fern, 0, 0); const root = i * fern.width, g = c.createLinearGradient(root, 0, root + (i ? -1 : 1) * fern.width * .4, 0); g.addColorStop(0, 'rgb(0 0 0/0)'); g.addColorStop(1, '#000'); c.globalCompositeOperation = 'destination-in'; c.fillStyle = g; c.fillRect(0, 0, fern.width, fern.height); })));
  }

  // The frost of the buttons, with the same two ferns (rime.js): it creeps in from the ends, and much of it covers the whole block. Under words it's thin.
  function frost(c, { r, x0, e, y, low, words, open, big }, much) {
    if (!ferns || much <= 0) return;
    const W = e - x0, top = y - FAR - 1, H = low - top + 2, one = big ? 150 : 84;
    const pic = sheet(W, H, 3, s => {
      const fern = (x, wide, upper, a, inside) => { const high = wide * .53; s.globalAlpha = a; s.drawImage(ferns[(upper ? 0 : 1) + (inside ? 2 : 0)], x, upper ? 0 : H - high, wide, high); };
      fern(0, one * (.8 + much * .5), true, 1); if (!open) fern(W - one * (.8 + much * .5), one * (.8 + much * .5), false, 1);
      for (let x = one * .5, i = 0; x < W - one * .4; x += one * (.3 + r(++i + 121) * .5)) if (r(i + 122) < much * 1.1) fern(x, one * (.6 + r(i + 123) * .6), r(i + 124) > .5, .35 + much * .55, true);
      // It fades around the words, and where she walks, so her steps stay clear.
      s.globalCompositeOperation = 'destination-out'; s.globalAlpha = 1;
      if (big) { s.fillStyle = 'rgb(0 0 0/.6)'; s.fillRect(0, 0, W, NEAR + FAR + 1); }
      for (const [a, b] of words) { const from = a - x0 - 38, wide = b - a + 76, g = s.createLinearGradient(from, 0, from + wide, 0); for (const [at, tone] of [[0, 0], [14, .25], [32, .93]]) { g.addColorStop(at / wide, `rgb(0 0 0/${tone})`); g.addColorStop(1 - at / wide, `rgb(0 0 0/${tone})`); } s.fillStyle = g; s.fillRect(from, NEAR + FAR + 2, wide, H); }
    });
    c.globalAlpha = .5 + much * .4; c.drawImage(pic, x0, top, W, H); c.globalAlpha = 1;
  }

  // Winters on winters: thin layers, a little wavy
  const layers = (c, { r, x0, e, edge, low, free }, much) => {
    for (let k = 1; k < 6; k++) for (let x = x0 - 4, i = k * 31; x < e; i++) { const long = 40 + r(i + 131) * 130, at = edge + (low - edge) * (k / 6 + (r(k + 132) - .5) * .09), points = []; for (let q = 0; q <= long; q += 5) points.push([x + q, at + (wave((x + q) / 60 + k * 5) - .5) * 2.6]); const g = c.createLinearGradient(x, 0, x + long, 0), a = much * (.12 + r(i + 133) * .3) * (free(x + long / 2, long / 2) ? 1 : .35); g.addColorStop(0, light(0)); g.addColorStop(.5, light(a)); g.addColorStop(1, light(0)); line(c, points, g, .5 + r(i + 134) * 1.2); x += long * .7; }
  };

  // in: what is in the ice. wet, frost: how much of it a block in the middle has, more than its age gives it.
  const KINDS = {
    clear: { in: [mirror] },
    fine: { in: [mirror, cracks(.34)] },
    lake: { in: [mirror, cracks(.95)] },
    bubbles: { in: [mirror, bubbles(1)] },
    pond: { in: [mirror, cracks(.34), bubbles(.7)] },
    wet: { in: [mirror], wet: .8 },
    frost: { in: [mirror, cracks(.25)], frost: .5 },
  };

  function draw(name, c, block) {
    const how = KINDS[name], { x0, x1, y, down, open, wet, age = .5, words = [] } = block, at = x0 * 1.7 + y * 3.1, r = i => rnd(i + at), big = down > 20, melted = clamp(1 - age * 2), old = clamp(age * 2 - 1);
    const sway = 1 + melted * 1.1 - old * .75, round = 1 + melted * .9 - old * .5, long = big ? 5 + melted * 10 - old * 5 : down < 10 ? 1.6 : 4, gap = big ? 58 - melted * 38 + old * 40 : 46;
    const low = y + down - (big ? 1.5 : 2.6), e = open ? x1 + 12 : x1, edge = y + NEAR, free = (x, room = 5) => words.every(([a, b]) => x < a - room || x > b + room);
    const soft = (x, a, b) => { const from = clamp((x - x0) / a), to = clamp((e - x) / b); return 2 - Math.sqrt(1 - (1 - from) ** 2) - Math.sqrt(1 - (1 - to) ** 2); }, p = (7 + r(1) * 7) * round, q = (6 + r(2) * 9) * round;
    const up = x => y - FAR + 1.1 - (wave((x + y) / 24) * 2 + wave((x + y) / 7) * .5) * sway + soft(x, p, q) * (7 + r(3) * 1.6), lip = x => edge - .8 + wave((x + y) / 17 + 9) * 2.2 * sway - soft(x, 5 * round, 6 * round) * 3;
    const bottom = drips(r, x0 + 1.5, e - 1.5, low, long, gap, sway * (1 + melted)).map(([x, at]) => [x, at - soft(x, 8 * round, 9 * round) * down * .3 * Math.min(1.25, round)]);
    const xs = []; for (let x = x0; x <= e; x += .8) xs.push(x);
    const back = xs.map(x => [x, up(x)]), ledge = xs.map(x => [x, lip(x)]), whole = [...back, ...bottom.slice().reverse()], it = { r, free, x0, e, y, edge, low, up, lip, big, open, words }, tones = all => all.map(stages => aged(stages, age));
    c.save(); path(c, whole); c.closePath(); c.clip();
    area(c, [...ledge, ...bottom.slice().reverse()], across(c, edge, low + 5, tones(FACE))); area(c, [...back, ...ledge.slice().reverse()], across(c, y - FAR, edge, tones(TOP)));
    if (old && big) layers(c, it, old);
    for (const part of how.in) part(c, it);
    frost(c, it, Math.max(old * .9, (how.frost || 0) * (1 - melted)));
    const drops = Math.max(melted, (how.wet || 0) * (1 - old)); if (drops) water(c, it, drops);
    // One thin edge of light, like the border of the buttons, and a soft one around it
    for (const [wide, a] of [[3, .12], [1, .62]]) line(c, ledge, light(a), wide); line(c, ledge.map(([x, at]) => [x, at + 1.8]), 'rgb(2 12 40/.3)', 1.6);
    for (const [wide, a] of [[5, .12], [1.8, .6]]) line(c, whole.concat([whole[0]]), light(a), wide);
    c.restore();
    // The drop at the end of a long icicle
    c.fillStyle = light(.85); if (long > 2) bottom.forEach(([x, at], i) => { if (i > 2 && at > low + (big ? 5.4 : 3.4) && at >= bottom[i - 1][1] && at > (bottom[i + 1]?.[1] ?? 0)) { dot(c, x, at - 1.2, 1); if (wet) dot(c, x, at + 4.6, 1.05, 1.5); } });
  }
  return {
    has: name => Object.hasOwn(KINDS, name), draw,
    // The frost needs its picture. then() comes when it's here, so the ice is drawn once more. A page opened from the disk may not read it and stays without frost.
    ready(then) {
      if (ferns) return true;
      art.addEventListener('load', () => { try { if (!ferns) pick(); } catch { return; } then(); }, { once: true }); if (!art.src) art.src = from;
    },
  };
})();
