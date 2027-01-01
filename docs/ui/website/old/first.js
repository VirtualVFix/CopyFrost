// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Five kinds of ice for the line of the tour and for the rows of "How long a copy stays on ice". What they share: the ground she
// stands on (y), how deep the block is, and the steps and scratches of trail.js. What differs is how the ice breaks at its edges.
const CFLooks = (() => {
  const { clamp, rnd, wave } = CFSnow, FAR = 5.6, NEAR = 6.5, TAU = 7;
  // The ferns of the frosted ice are the ones on the buttons.
  const art = new Image();
  /* A block: x0, x1: its ends. y: the ground she stands on. down: how far its front reaches below that. words: where words stand on it.
     cuts: where it may be cut through. age: 0 to 1. As on the webpage, the first row has melted most and the last one not at all.
     wet: there's room below it for falling drops. open: its end isn't seen. */
  const across = (c, y0, y1, ...tones) => { const g = c.createLinearGradient(0, y0, 0, y1); tones.forEach((tone, i) => Array.isArray(tone) ? g.addColorStop(...tone) : g.addColorStop(i / (tones.length - 1), tone)); return g; };
  const shape = (c, points) => { c.beginPath(); points.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y)); c.closePath(); };
  const area = (c, points, tone) => { shape(c, points); c.fillStyle = tone; c.fill(); };
  const line = (c, points, tone, wide) => { c.beginPath(); points.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y)); c.strokeStyle = tone; c.lineWidth = wide; c.stroke(); };
  const within = (c, points, draw) => { c.save(); shape(c, points); c.clip(); draw(); c.restore(); };
  // An edge that breaks in straight pieces: long ones, and short ones between them.
  const broken = (x0, x1, y, long, rough, r, from) => {
    const points = [[x0, y + (r(from) - .5) * rough]];
    for (let x = x0, i = 1; ; i++) { x += long * (r(from + i) > .62 ? .22 + r(from + i + .3) * .3 : .7 + r(from + i + .3) * .9); if (x > x1 - long * .3) break; points.push([x, y + (r(from + i + .6) - .5) * rough]); }
    return [...points, [x1, y + (r(from + .77) - .5) * rough]];
  };
  // A rim of crushed ice along an edge: a white line that is thick in some places and hardly there in others.
  const rim = (c, points, wide, r, a = 1) => {
    const under = []; let long = 0;
    points.forEach(([x, y], i) => { if (i) long += Math.hypot(x - points[i - 1][0], y - points[i - 1][1]); under.push([x, y + wide * (.35 + 1.1 * r(i + 3.3))]); });
    c.globalAlpha = a; area(c, [...points, ...under.reverse()], '#f2f9ff'); c.globalAlpha = 1;
  };
  const dots = (c, many, draw) => { for (let i = 0; i < many; i++) draw(i); c.globalAlpha = 1; };
  const bubbles = (c, r, x0, x1, y0, y1, many, free) => { c.fillStyle = '#d9eeff'; dots(c, many, i => { const x = x0 + r(i + .11) * (x1 - x0); if (!free(x)) return; c.globalAlpha = .25 + r(i) * .4; c.beginPath(); c.arc(x, y0 + r(i + .37) * (y1 - y0), .35 + r(i + .59) ** 4 * 1.1, 0, TAU); c.fill(); }); };
  const glare = (c, x0, x1, y) => { for (let x = x0, i = 0; x < x1 - 40; x += 70 + rnd(++i + x0) * 120) { const g = c.createLinearGradient(x, y, x + 24, y + 13); [0, .34, 0].forEach((a, k) => g.addColorStop(k / 2, `rgb(255 255 255/${a})`)); c.fillStyle = g; c.fillRect(x - 9, y, 60, 13); } };
  const start = ({ x0, y, down, age = .5, words = [] }) => { const at = x0 * 1.7 + y * 3.1, big = down > 20; return { melted: big ? clamp(1 - age * 2) : 0, old: big ? clamp(age * 2 - 1) : 0, r: i => rnd(i + at), free: (x, room = 7) => words.every(([a, b]) => x < a - room || x > b + room) }; };

  // The bottom of a block that melts: it hangs down in drops.
  const drips = (r, x0, x1, y, long, gap) => {
    const points = []; let next = x0 + gap * (.35 + r(.21) * .5), high = 0, wide = 0, i = 0;
    for (let x = x0; x <= x1; x += .8) {
      if (x > next + wide) { i++; next = next + gap * (.55 + r(i + .4) * .95); high = 0; }
      if (!high) { high = long * (.3 + r(i + .8) ** 1.6 * .9); wide = 3.2 + high * .34; }
      const off = Math.abs(x - next) / wide, hang = off < 1 ? high * (1 - off) ** 2.1 + (1 - off) * Math.min(1.2, long / 4) : 0;
      points.push([x, y + wave((x + y) / 13) * 1.6 - .8 + hang * clamp(Math.min(x - x0, x1 - x) / 5)]);
    }
    return points;
  };

  // What a row that melts has: icicles below it, beads on its front, some of them run down, and puddles on its upper side (real water brings its own, water.js).
  function water(c, block, e, low, much) {
    const { x0, y, pools } = block, { r, free } = start(block), edge = y + NEAR, dot = (x, at, w, h = w) => { c.beginPath(); c.ellipse(x, at, w, h, 0, 0, TAU); c.fill(); };
    const bead = (x, at, s) => { c.fillStyle = 'rgb(6 26 74/.5)'; dot(x + s * .1, at + s * .34, s, s * 1.06); c.fillStyle = across(c, at - s, at + s, '#2a62a6', '#5e9fdc', '#d9f2ff'); dot(x, at, s * .92, s); c.fillStyle = '#fff'; dot(x - s * .32, at - s * .42, s * .24, s * .2); };
    for (let i = 0; i < (e - x0) / 5 * much; i++) { const s = .7 + r(i + .23) ** 3 * 2.5, x = x0 + 7 + r(i + .13) * (e - x0 - 14), at = edge + 2.6 + s + r(i + .47) * (low - edge - 5 - 2 * s); if (free(x, 3 + s)) bead(x, at, s); }
    for (let x = x0 + 20 + r(96) * 30, i = 0; x < e - 24; x += (34 + r(++i + 97) * 62) / clamp(much, .4)) { const wide = 7 + r(i + 98) * 11, at = y - 1.2 + (r(i + 99) - .5) * 3; if (pools) { pools.push([x, wide]); continue; } c.fillStyle = 'rgb(18 62 132/.55)'; dot(x, at, wide, 2); c.strokeStyle = 'rgb(228 244 255/.9)'; c.lineWidth = .7; c.beginPath(); c.ellipse(x, at, wide, 2, 0, .2, 2.7); c.stroke(); }
    for (let x = x0 + 18 + r(91) * 30, i = 0; x < e - 10; x += (26 + r(++i + 92) * 52) / much) if (free(x, 7)) { const to = edge + (low - edge) * (.45 + r(i + 93) * .5); line(c, [[x, edge + 1], [x + (r(i + 94) - .5) * 1.4, (edge + to) / 2], [x, to]], across(c, edge, to, 'rgb(228 244 255/.1)', 'rgb(228 244 255/.5)'), 1.8); bead(x, to, 2 + r(i + 95) * .9); }
  }
  const thaw = (c, block, x0, x1, low, tone) => { const { r, melted } = start(block); if (!melted) return; water(c, block, x1, low, melted); const drop = drips(r, x0, x1, low, 5 + melted * 9, 54 - melted * 30); area(c, [...drop, [x1, low - 1.6], [x0, low - 1.6]], across(c, low - 2, low + 11, tone, '#a9e0ff')); drop.forEach(([x, at], i) => { if (i > 2 && at > low + 7 && at >= drop[i - 1][1] && at > (drop[i + 1]?.[1] ?? 0)) { c.fillStyle = '#c9ecff'; c.beginPath(); c.ellipse(x, at + 4, 1.2, 1.8, 0, 0, TAU); c.fill(); } }); };

  const looks = {
    // Broken by hand from a frozen lake: straight pieces and sharp corners everywhere, and facets like in broken glass.
    floe(c, block) {
      const { x0, x1, y, down, open } = block, { r, free, melted } = start(block), long = down > 20 ? 46 : 38, low = y + down, right = open ? x1 : x1 - 3 - r(.4) * 5;
      const back = broken(x0 + 5 + r(.1) * 6, open ? x1 : x1 - 7 - r(.2) * 7, y - FAR, 60, 1.5, r, 10), front = broken(x0 + 4 + r(.3) * 5, right, y + NEAR, long, 2.6, r, 40);
      const west = [[x0 + 1 + r(.5) * 2, y - 2.4], [x0, y + 1.6 + r(.6) * 2]], east = open ? [] : [[x1 - 1 - r(.7) * 2, y - 2.8 + r(.75) * 2], [x1, y + 2.4 + r(.8) * 1.6]];
      const under = front.map(([x], i) => [clamp(x + (r(i + 70) - .5) * 15, x0 + 5, right - (open ? 0 : 3)), low + (r(i + 80) - .5) * (down > 20 ? 4.4 : 1.8) + (i % 2 ? 3 : 0) * melted]);
      under[0][0] = x0 + 8 + r(.9) * 6; if (!open) under[under.length - 1][0] = right - 5 - r(.95) * 7; under[0][1] -= 2; under[under.length - 1][1] -= 2.4;
      const top = [...back, ...east, ...front.slice().reverse(), ...west.slice().reverse()], face = [...front, ...under.slice().reverse()];
      // The two broken ends, seen from the side: a facet that catches the light, and one that doesn't.
      area(c, [west[1], front[0], under[0], [x0 + 4, low - down * .36]], across(c, y, low, '#a9d6fa', '#3f7fc4', '#234f92'));
      if (!open) area(c, [east.at(-1), front.at(-1), under.at(-1), [x1 - 3, low - down * .42]], across(c, y, low, '#5b97d6', '#1d4584', '#123067'));
      area(c, face, across(c, y + NEAR, low, '#2f6bb0', '#1c4a8c', '#163c78', '#3f8fd0'));
      within(c, face, () => {
        for (let i = 0; i < front.length - 1; i++) {
          const tone = r(i + 120), [a, b, d, e] = [front[i], front[i + 1], under[i + 1], under[i]];
          area(c, [a, b, d, e], tone > .5 ? `rgb(150 214 255/${(tone - .5) * .3})` : `rgb(2 14 48/${(.5 - tone) * .5})`);
          if (i) { c.globalAlpha = free(a[0], 3) ? .7 : .25; line(c, [a, e], across(c, y + NEAR, low, 'rgb(214 240 255/.9)', 'rgb(160 214 255/.15)', 'rgb(214 240 255/.55)'), .7); c.globalAlpha = 1; }
          // A crack inside the ice runs across a facet.
          if (tone > .3 && b[0] - a[0] > 20) { const k = r(i + 130); area(c, [[a[0] + k * 8, a[1]], [b[0] - k * 10, a[1] + down * .2], [a[0] + (b[0] - a[0]) * k, low]], `rgb(190 230 255/${.05 + k * .07})`); }
        }
        c.globalCompositeOperation = 'lighter'; line(c, under, 'rgb(120 205 255/.75)', 1.6); c.globalCompositeOperation = 'source-over';
      });
      area(c, top, across(c, y - FAR, y + NEAR, '#a8cdf2', '#4c82c4', '#2a5a9e'));
      within(c, top, () => {
        glare(c, x0 + 12, x1, y - FAR);
        for (let i = 1; i < front.length - 1; i++) if (r(i + 150) > .3) { const [x, at] = front[i], s = 5 + r(i + 160) * 9; area(c, [[x - s, at + 1], [x + s * .7, at + 1], [x + s * .3, at - .8 - r(i + 180) * 1.2], [x - s * .4, at - 1.3 - r(i + 185) * 1.6]], `rgb(208 235 255/${.22 + r(i + 190) * .3})`); }
        for (const ends of [[x0, 1], ...open ? [] : [[x1, -1]]]) area(c, [[ends[0], y - 6], [ends[0] + ends[1] * (9 + r(ends[1] + 5) * 5), y - 7], [ends[0] + ends[1] * (5 + r(ends[1] + 6) * 4), y + NEAR + 2], [ends[0], y + NEAR]], 'rgb(224 242 255/.36)');
      });
      line(c, [west[1], west[0], ...back, ...east], 'rgb(232 245 255/.8)', .7); rim(c, [west[1], ...front, ...east.slice(-1)], 1.5, r);
      thaw(c, block, x0 + 12, (open ? x1 : right) - 12, low - 1, '#3f8fd0');
    },

    // Torn off a glacier: rough all around, with crumbs of white along the break, the layers of many winters and a few deep cracks.
    glacier(c, block) {
      const { x0, x1, y, down, open } = block, { r, free, melted } = start(block), big = down > 20, low = y + down, edge = y + NEAR, e = open ? x1 + 12 : x1, k = big ? 1 : .5;
      // A torn edge: short steps, and every now and then a larger piece is missing.
      const torn = (from, to, y0, rough, n, bite, way) => { const points = []; for (let x = from, i = n; x < to; x += 2.2 + r(++i) * 5.4) { const hole = bite * Math.max(0, wave(x / 15 + n) - .62) * 2.6; points.push([x, y0 + (r(i + .5) - .5) * rough - way * hole]); } return [...points, [to, y0]]; };
      const side = (x, way, n) => { const points = [], stepped = [0, .16, .3, .46, .6, .74, .88, 1]; for (const [i, t] of stepped.entries()) points.push([x + way * (r(n + i) * 4.2 + (t > .5 ? (t - .5) * 9 * r(n + 9) : t < .2 ? (.2 - t) * 16 * r(n + 10) : 0)) * (big ? 1 : .8), y - FAR + 1.2 + (down + FAR - 2) * t]); return points; };
      const west = side(x0, 1, 20), east = open ? [[e, y], [e, low]] : side(e, -1, 40), back = torn(west[0][0] + 2, east[0][0] - 2, y - FAR, 1.5, 60, .8, -1), under = torn(west.at(-1)[0] + 3, east.at(-1)[0] - 3, low, 3.4 * k * (1 - melted * .6), 500, 5 * k * (1 - melted * .8), 1), lip = torn(x0, e, edge, 1.5, 900, 0, 1);
      const whole = [...back, ...east, ...under.slice().reverse(), ...west.slice().reverse()];
      area(c, whole, across(c, edge, low, '#3a8dc6', '#18549a', [.62, '#123f7c'], [.84, '#174c8c'], '#3fa6da'));
      within(c, whole, () => {
        // Layers: they lie a little aslant and follow each other.
        for (let i = 0, at = edge + 2; at < low; i++) { const thick = (1.2 + r(i + 70) * 3.6) * (big ? 1 : .6), h = x => at + wave(x / 58 + i * .23) * 5 * k - 2.5 * k + (x - x0) * .004, line1 = [], line2 = []; for (let x = x0; x <= e; x += 4) { line1.push([x, h(x)]); line2.push([x, h(x) + thick * (.5 + wave(x / 31 + i) * .8)]); } area(c, [...line1, ...line2.reverse()], i % 2 ? 'rgb(6 38 92/.26)' : 'rgb(156 226 255/.13)'); at += thick + 1.4 * k + r(i + 80) * 2.4 * k; }
        // Deep cracks, open at the edge and narrow inside
        for (let x = x0 + 30 + r(5) * 40, i = 0; x < e - 12; x += 38 + r(++i + 90) * 84) { const up = r(i + 91) > .5, long = (down - NEAR) * (.45 + r(i + 92) * .45), w = 1 + r(i + 93) * 1.6, lean = (r(i + 94) - .5) * 12, from = up ? edge : low + 1, to = up ? edge + long : low - long; if (big && !free(x, 6)) continue; area(c, [[x - w, from], [x + w, from], [x + lean * .5 + .5, (from + to) / 2], [x + lean, to], [x + lean * .5 - .7, (from + to) / 2]], 'rgb(3 24 66/.62)'); line(c, [[x + w, from], [x + lean * .5 + .5, (from + to) / 2], [x + lean, to]], 'rgb(196 240 255/.75)', .6); }
        const top = [[x0 - 1, y - FAR - 3], [e + 1, y - FAR - 3], ...lip.slice().reverse()]; area(c, top, across(c, y - FAR, edge, '#b9dcf4', '#5c9fd6', '#2c6cb0'));
        within(c, top, () => { glare(c, x0 + 14, e, y - FAR); c.fillStyle = '#eef8ff'; dots(c, (e - x0) * .5, i => { c.globalAlpha = .1 + r(i + .13) * .3; c.fillRect(x0 + r(i) * (e - x0), y - FAR + r(i + .41) ** 2 * (FAR + NEAR), .5 + r(i + .7), .6); }); });
        // The break is lighter than the rest: a soft white band inside the outline, and crumbs on it.
        for (const [points, tones] of [[west, .5], ...open ? [] : [[east, .34]], [under, .4]]) for (const [wide, a] of [[7 * k + 1, .1], [4 * k + .8, .22], [1.6, .75]]) line(c, points, `rgb(200 240 255/${a * tones * 2})`, wide);
      });
      within(c, whole, () => rim(c, lip, 1.3, r, .95)); line(c, back, 'rgb(238 249 255/.9)', .8);
      // Crumbs of ice that hang on the edges
      c.fillStyle = '#f3fbff'; for (const points of [west, ...open ? [] : [east], under, back]) points.forEach(([x, at], i) => { if (r(x + at) > .42) { const s = .5 + r(x + i) ** 2 * 1.5; c.globalAlpha = .55 + r(at + i) * .45; c.beginPath(); c.moveTo(x - s, at); c.lineTo(x + s * .2, at - s); c.lineTo(x + s, at + s * .3); c.lineTo(x, at + s); c.fill(); } }); c.globalAlpha = 1;
      thaw(c, block, x0 + 9, e - 9, low - 1.4, '#3fa6da');
    },

    // Left in the sun for a while: no straight line is left. Water runs over the edge and has frozen again as small icicles.
    melt(c, block) {
      const { x0, x1, y, down, open, wet } = block, { r, free, melted, old } = start(block), big = down > 20, low = y + down - (big ? 1.5 : 2.6), e = open ? x1 + 12 : x1;
      const soft = (x, a, b) => { const from = clamp((x - x0) / a), to = clamp((e - x) / b); return [1 - Math.sqrt(1 - (1 - from) ** 2), 1 - Math.sqrt(1 - (1 - to) ** 2)]; }, sway = 1 + melted * 1.1 - old * .75, round = 1 + melted * .9 - old * .5, [p, q] = [(7 + r(1) * 7) * round, (6 + r(2) * 9) * round];
      const up = x => { const [a, b] = soft(x, p, q); return y - FAR + 1.1 - (wave((x + y) / 24) * 2 + wave((x + y) / 7) * .5) * sway + (a + b) * (7 + r(3) * 1.6); }, lip = x => { const [a, b] = soft(x, 5 * round, 6 * round); return y + NEAR - .8 + wave((x + y) / 17 + 9) * 2.2 * sway - (a + b) * 3; };
      const bottom = drips(r, x0 + 1.5, e - 1.5, low, big ? (8 + melted * 6) * (1 - old) : 5.4, big ? 46 - melted * 20 + old * 40 : 34).map(([x, at]) => { const [a, b] = soft(x, 8 * round, 9 * round); return [x, at - (a + b) * down * .3 * Math.min(1.25, round)]; });
      const xs = []; for (let x = x0; x <= e; x += .8) xs.push(x);
      const whole = [...xs.map(x => [x, up(x)]), ...bottom.slice().reverse()], ledge = xs.map(x => [x, lip(x)]);
      area(c, whole, across(c, y + 2, low + 9, '#3f82c8', '#1c4c8e', '#184583', [.7, '#1f5597'], '#9fdcff'));
      within(c, whole, () => {
        area(c, [...xs.map(x => [x, up(x)]), ...ledge.slice().reverse()], across(c, y - FAR, y + NEAR, '#c0def8', '#5f98d8', '#3069b2'));
        glare(c, x0 + 8, e, y - FAR);
        // The lip is round, so it has no line: a broad light, and a dark one below it.
        for (const [wide, a] of [[3.4, .22], [2.3, .5], [1.2, .9]]) line(c, ledge, `rgb(236 248 255/${a})`, wide); line(c, ledge.map(([x, at]) => [x, at + 2.4]), 'rgb(10 40 96/.35)', 2);
        // Water runs down the front.
        if (old < .9) for (let x = x0 + 12 + r(5) * 20, i = 0; x < e - 8; x += (13 + r(++i + 60) * 32) * (1 + old * 3)) { const long = (down - NEAR) * (.3 + r(i + 70) * .7), a = free(x, 5) ? .5 : .16, g = across(c, lip(x), lip(x) + long, `rgb(214 240 255/${a})`, 'rgb(214 240 255/0)'); line(c, [[x, lip(x)], [x + (r(i + 80) - .5) * 2, lip(x) + long]], g, 1 + r(i + 90) * 1.6); }
        for (const [wide, a] of [[5, .2], [3, .4], [1.4, .7]]) line(c, bottom, `rgb(170 226 255/${a})`, wide);
        for (const [x, way] of [[x0, 1], ...open ? [] : [[e, -1]]]) { const g = c.createLinearGradient(x, 0, x + way * 9, 0); g.addColorStop(0, 'rgb(190 232 255/.7)'); g.addColorStop(1, 'rgb(190 232 255/0)'); c.fillStyle = g; c.fillRect(Math.min(x, x + way * 9), y - FAR, 9, down + 9); }
        if (melted) water(c, block, e, low, melted * .8);
      });
      line(c, xs.map(x => [x, up(x)]), 'rgb(240 250 255/.75)', .7); bubbles(c, r, x0 + 9, e - 9, y + NEAR + 4, low - 3, (e - x0) / 16, free);
      // The drop at the end of a long icicle
      c.fillStyle = '#c9ecff'; bottom.forEach(([x, at], i) => { if (i > 2 && at > low + (big ? 5.4 : 3.4) && at >= bottom[i - 1][1] && at > (bottom[i + 1]?.[1] ?? 0)) { c.beginPath(); c.arc(x, at - 1.2, 1.15, 0, TAU); c.fill(); if (wet) { c.beginPath(); c.ellipse(x, at + 4.6, 1.1, 1.6, 0, 0, TAU); c.fill(); } } });
    },

    // Black ice of a lake that has cracked into plates. They still fit together. On the line of the tour each scene has its own plate.
    plates(c, block) {
      const { x0, x1, y, down, open } = block, { r, free, melted } = start(block), big = down > 20, low = y + down, cuts = block.cuts || [];
      if (!block.cuts) for (let x = x0 + 58 + r(1) * 46, i = 0; x < x1 - 34; x += 66 + r(++i) * 96) { let at = x; while (!free(at, 9) && at < x1 - 34) at += 6; if (at < x1 - 34 && at - (cuts.at(-1) ?? x0) > 44) cuts.push(at); x = Math.max(x, at); }
      // One crack runs over the top and down the front. Both of its plates have the same line. The plates of a phone are small, so there a crack leans less.
      const tight = clamp((x1 - x0) / (cuts.length + 1) / 60, .3), half = .7 + .6 * tight, crack = (x, i) => { const lean = (r(i + 30) - .5) * 15 * tight; return [[x + lean, y - FAR], [x + lean * .2 + (r(i + 31) - .5) * 7 * tight, y - 1.6 + r(i + 32) * 2], [x, y + NEAR], [x + (r(i + 33) - .5) * 5 * tight, y + NEAR + (down - NEAR) * .45], [x + (r(i + 34) - .5) * 7 * tight, low]]; };
      const end = (x, way, i) => [[x + way * (5 + r(i) * 6), y - FAR], [x + way * r(i + 1) * 2, y - 1 + r(i + 2) * 2], [x + way * (2 + r(i + 3) * 4), y + NEAR], [x + way * (1 + r(i + 4) * 3), y + NEAR + (down - NEAR) * .5], [x + way * (6 + r(i + 5) * 5), low - 1]];
      const lines = [end(x0, 1, 50), ...cuts.map(crack), open ? [0, 0, 0, 0, 0].map((_, k) => [x1 + 6, [y - FAR, y, y + NEAR, y + down / 2, low][k]]) : end(x1, -1, 57)];
      for (let i = 0; i < lines.length - 1; i++) {
        // A plate has sunk a little, or it stands a little higher.
        const gap = [i ? half : 0, i < lines.length - 2 ? -half : 0], lift = big ? (r(i + 90) - .5) * 2.2 : (r(i + 90) - .5) * 1.2, [a, b] = [0, 1].map(k => lines[i + k].map(([x, at], j) => [x + gap[k] * (j === 1 ? 1.25 : 1), at + (j ? lift : lift * .6)])), tone = r(i + 95);
        const mid = [(a[4][0] + b[4][0]) / 2 + (r(i + 96) - .5) * 30, low + lift + (r(i + 97) - .3) * (big ? 3 : 1.4) + 3 * melted], top = [a[0], b[0], b[1], b[2], a[2], a[1]], face = [a[2], b[2], b[3], b[4], mid, a[4], a[3]];
        area(c, face, across(c, y + NEAR, low, `hsl(214 ${66 - tone * 8}% ${26 + tone * 7}%)`, '#0f2f66', '#0c2857', '#2f78b8'));
        within(c, face, () => {
          const s = r(i + 98), wide = b[2][0] - a[2][0]; area(c, [[a[2][0] + wide * s * .6, y], [a[2][0] + wide * (s * .6 + .22), y], [a[4][0] + wide * (s * .5 + .4), low + 4], [a[4][0] + wide * s * .5, low + 4]], 'rgb(150 210 255/.09)');
          for (const [side, way] of [[a, 1], [b, -1]]) area(c, [side[2], side[3], side[4], [side[4][0] + way * 3.4, side[4][1]], [side[3][0] + way * 4.6, side[3][1]], [side[2][0] + way * 2.6, side[2][1]]], 'rgb(158 218 255/.42)');
          line(c, [a[4], mid, b[4]], 'rgb(130 208 255/.9)', 1.8);
        });
        area(c, top, across(c, y - FAR, y + NEAR, `hsl(212 72% ${73 + tone * 6}%)`, `hsl(214 52% ${46 + tone * 7}%)`, `hsl(215 58% ${32 + tone * 6}%)`));
        within(c, top, () => {
          glare(c, a[2][0] + 9 + tone * 20, b[2][0], y - FAR + lift);
          // White cracks that haven't gone through
          for (let k = 0, x = a[2][0] + 12 + r(i + 40) * 24; x < b[2][0] - 9; x += 24 + r(i * 7 + ++k) * 48) { const w = (r(i * 5 + k + .4) - .5) * 26; c.globalAlpha = .4; line(c, [[x, y + NEAR + 1], [x + w * .5, y + 1], [x + w * .4 + 4, y - 2], [x + w, y - FAR]], '#f0f9ff', .55); line(c, [[x + w * .5, y + 1], [x + w * .5 + 9, y - 2.4]], '#f0f9ff', .4); c.globalAlpha = 1; }
          for (const side of [a, b]) line(c, [side[0], side[1], side[2]], 'rgb(240 249 255/.95)', 1.7);
        });
        line(c, [a[0], b[0]], 'rgb(230 244 255/.75)', .7); rim(c, [a[2], [(a[2][0] + b[2][0]) / 2, (a[2][1] + b[2][1]) / 2 + (r(i + 99) - .5) * 1.4], b[2]], 1.2, j => r(j + i));
      }
      thaw(c, block, x0 + 11, x1 - 11, low - 1, '#2f78b8');
    },

    // Frost has grown over the edges, as on the buttons: ferns creep in from the ends, and hoar stands on every edge.
    rime(c, block) {
      const { x0, x1, y, down, open } = block, { r, melted } = start(block), big = down > 20, low = y + down, edge = y + NEAR, e = open ? x1 + 12 : x1, words = block.words || [];
      const back = broken(x0 + 2, e - 2, y - FAR, 9, 1.2, r, 10), under = broken(x0 + 3, e - 3, low, 9, big ? 1.7 : 1, r, 400), whole = [[x0, y - 1], ...back, [e, y - 1], [e, low - 3], ...under.slice().reverse(), [x0, low - 3]];
      area(c, whole, across(c, y - FAR, low, [0, '#94bdeb'], [(FAR + NEAR) / (down + FAR) * .98, '#30639f'], [(FAR + NEAR) / (down + FAR), '#2c62a6'], [.62, '#163c76'], [1, '#2f70b2']));
      const haze = (x, at, size, a, flat = 1) => { c.save(); c.translate(x, at); c.scale(1, flat); const g = c.createRadialGradient(0, 0, 0, 0, 0, size); g.addColorStop(0, `rgb(226 241 255/${a})`); g.addColorStop(1, 'rgb(226 241 255/0)'); c.fillStyle = g; c.fillRect(-size, -size, 2 * size, 2 * size); c.restore(); };
      within(c, whole, () => {
        glare(c, x0 + 16, e, y - FAR); c.fillStyle = 'rgb(238 248 255/.6)'; c.fillRect(x0, edge - .4, e - x0, .8);
        // The ferns of the page's own picture, from both ends and now and then from below. Behind the words they are thin, and on the top, too.
        if (art.naturalWidth) {
          const high = down + FAR, part = big ? 128 : 74, tall = part * .53, sheet = CFSnow.sheet(e - x0, high, 2, f => {
            f.globalCompositeOperation = 'lighten';
            f.drawImage(art, 0, 190, 470, 249, 0, high - tall * .94, part, tall); f.drawImage(art, 0, 0, 690, 366, -8, -6, part * 1.1, tall * 1.1);
            for (let x = part * .8 + r(61) * 60, i = 0; x < e - x0 - part * .7; x += 90 + r(++i + 62) * 150) { const s = part * (.55 + r(i + 63) * .4); f.save(); f.translate(x, high); if (r(i + 64) > .5) f.scale(-1, 1); f.drawImage(art, 830, 592, 755, 400, -s / 2, -s * .53, s, s * .53); f.restore(); }
            if (!open) { f.drawImage(art, 830, 592, 755, 400, e - x0 - part, high - tall, part, tall); f.drawImage(art, 1130, 140, 455, 241, e - x0 - part * .8, -2, part * .8, tall * .8); }
            // The dark ground of the picture has to go, or its corners would be seen.
            f.globalCompositeOperation = 'destination-over'; f.fillStyle = '#071f44'; f.fillRect(0, 0, e - x0, high); f.globalCompositeOperation = 'difference'; f.fillRect(0, 0, e - x0, high);
            f.globalCompositeOperation = 'multiply'; f.drawImage(f.canvas, 0, 0, e - x0, high); f.globalCompositeOperation = 'lighter'; f.drawImage(f.canvas, 0, 0, e - x0, high);
            f.globalCompositeOperation = 'source-over'; f.fillStyle = 'rgb(0 0 0/.3)'; f.fillRect(0, 0, e - x0, FAR + NEAR);
            f.fillStyle = 'rgb(0 0 0/.3)'; for (const [a, b] of words) for (let k = 0; k < 5; k++) f.fillRect(a - x0 - k * 2, FAR + NEAR + 5 - k, b - a + k * 4, down - NEAR - 14 + 2 * k);
          });
          c.globalCompositeOperation = 'screen'; c.globalAlpha = 1 - melted * .7; c.drawImage(sheet, x0, y - FAR, e - x0, high); c.globalAlpha = 1; c.globalCompositeOperation = 'source-over';
        }
        for (let x = x0, i = 0; x < e; x += 7 + r(++i) * 8) { haze(x, low + 1, 7 + r(i + .3) * 7, .3, big ? .8 : .4); haze(x, y - FAR, 6 + r(i + .4) * 6, .32, .5); }
        for (const [x, on] of [[x0, 1], [e, !open]]) if (on) { haze(x, y, big ? 15 : 12, .55); haze(x, low, big ? 18 : 9, .5); haze(x, (y + low) / 2, big ? 12 : 7, .35, 1.8); }
      });
      /* Hoar: short fine needles, close together. Where it melts there's little of it. Here and there a tuft is longer, most of all at the corners, and there the needles spread out
         like the rays of a star. */
      const needle = (x, at, angle, long, a) => { c.globalAlpha = a * (1 - melted * .85); line(c, [[x, at], [x + Math.cos(angle) * long, at + Math.sin(angle) * long]], '#e4f1ff', .34); c.globalAlpha = 1; };
      const hoar = (points, out, first) => {
        for (let i = 1, n = first, left = 0; i < points.length; i++) { const [a, b] = [points[i - 1], points[i]], long = Math.hypot(b[0] - a[0], b[1] - a[1]); for (let k = left; k < long; k += .6 + r(++n) * .5) { const x = a[0] + (b[0] - a[0]) * k / long, at = a[1] + (b[1] - a[1]) * k / long, tuft = wave(x / 6.3 + first) ** 3, end = open ? x - x0 : Math.min(x - x0, e - x), near = clamp(1 - end / 26); needle(x, at, out + (r(n + .3) - .5) * 1.5 + near * (x - x0 < e - x ? -1 : 1) * (out < 0 ? .55 : -.55), (.5 + r(n + .6) * 1 + tuft * 2.6 + near * 1.3) * (big ? 1 : .8), .4 + r(n + .8) * .5); } }
      };
      hoar(back, -1.57, 500); hoar(under, 1.57, 900);
      for (const [x, way, on] of [[x0, Math.PI, 1], [e, 0, !open]]) if (on) for (let at = y - FAR + 1, n = way + 1300; at < low - 1; at += .5 + r(++n) * .4) { const k = (at - y + FAR) / (down + FAR), corner = Math.abs(k - .5) * 2; needle(x, at, way + (way ? -1 : 1) * (k - .5) * 1.7 + (r(n + .2) - .5) * 1.1, (.6 + r(n + .5) * 1.3 + corner ** 3 * 2 + (r(n + .7) > .9 ? 1.6 : 0)) * (big ? 1 : .85), .5 + r(n + .9) * .5); }
      thaw(c, block, x0 + 9, e - 9, low - .8, '#5a9fd6');
    },
  };
  return {
    has: name => Object.hasOwn(looks, name),
    draw: (name, c, block) => looks[name](c, block),
    // The frost needs its picture.
    async ready(name) { if (name === 'rime') { art.src = 'ice-bloom-dark.webp'; await art.decode(); } },
  };
})();
