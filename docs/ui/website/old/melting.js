// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Melting ice for the line of the tour and for the rows of "How long a copy stays on ice". All kinds have the same body: a wavy upper
// side on which she walks, a round lip, and a front that hangs down in drops. What differs is in KINDS: its colors, how far it has
// melted, and what is seen in it.
const CFLooks = (() => {
  const { clamp, rnd, wave } = CFSnow, FAR = 5.6, NEAR = 6.5, TAU = 7;
  /* A block: x0, x1: its ends. y: the ground she stands on. down: how far its front reaches below that. words: where words stand on it.
     age: 0 to 1. As on the webpage, the first row has melted most and the last one not at all. wet: there's room below it for falling drops. open: its end isn't seen. */
  const across = (c, y0, y1, tones) => { const g = c.createLinearGradient(0, y0, 0, y1); tones.forEach((tone, i) => Array.isArray(tone) ? g.addColorStop(...tone) : g.addColorStop(i / (tones.length - 1), tone)); return g; };
  const path = (c, points) => { c.beginPath(); points.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y)); };
  const area = (c, points, tone) => { path(c, points); c.closePath(); c.fillStyle = tone; c.fill(); };
  const line = (c, points, tone, wide) => { path(c, points); c.strokeStyle = tone; c.lineWidth = wide; c.stroke(); };
  const within = (c, points, draw) => { c.save(); path(c, points); c.closePath(); c.clip(); draw(); c.restore(); };
  const light = a => `rgb(228 244 255/${a})`;
  const haze = (c, x, y, wide, high, a) => { c.save(); c.translate(x, y); c.scale(wide / high, 1); const g = c.createRadialGradient(0, 0, 0, 0, 0, high); g.addColorStop(0, light(a)); g.addColorStop(.5, light(a * .55)); g.addColorStop(1, light(0)); c.fillStyle = g; c.fillRect(-high, -high, 2 * high, 2 * high); c.restore(); };
  const dot = (c, x, y, w, h = w) => { c.beginPath(); c.ellipse(x, y, w, h, 0, 0, TAU); c.fill(); };

  // The lower edge: it hangs down in drops. long: how far, gap: how often.
  const drips = (r, x0, x1, y, long, gap, sway) => {
    const points = []; let next = x0 + gap * (.35 + r(.21) * .5), high = 0, wide = 0, i = 0;
    for (let x = x0; x <= x1; x += .8) {
      if (x > next + wide) { i++; next = next + gap * (.55 + r(i + .4) * .95); high = 0; }
      if (!high) { high = long * (.3 + r(i + .8) ** 1.6 * .9); wide = 3.2 + high * .34; }
      const off = Math.abs(x - next) / wide, hang = off < 1 ? high * (1 - off) ** 2.1 + (1 - off) * Math.min(1.2, long / 4) : 0;
      points.push([x, y + (wave((x + y) / 13) * 1.6 - .8) * sway + hang * clamp(Math.min(x - x0, x1 - x) / 5)]);
    }
    return points;
  };

  /* top, face: the tones from the back to the lip, and from there down. sway: how wavy it is. round: how round the ends are. long and gap: the drops
     of the lower edge, for the row in the middle, for the first one, and for the line. On a narrow line they're short, because dots stand below it. lip, rim: how bright these edges are. runs: water runs down the
     front. inside: what is seen in the ice, over: what is on it. */
  const MELT = {
    top: ['#c0def8', '#5f98d8', '#3069b2'], face: ['#3f82c8', '#1c4c8e', '#184583', [.7, '#1f5597'], '#9fdcff'],
    sway: 1, round: 1, long: [8, 13, 5], gap: [46, 30, 34], lip: 1, rim: 1, runs: true, bubbles: 1 / 16,
  };
  // Cracks run from the lip into the ice, and over the upper side.
  function crack(c, r, x, at, angle, long, n, wide, a) {
    const points = [[x, at]];
    for (let k = 1; k <= 4; k++) { angle += (r(n + k * .37) - .5) * .75; x += Math.cos(angle) * long / 4; at += Math.sin(angle) * long / 4; points.push([x, at]); if (wide > .8 && r(n + k * .71) > .5) crack(c, r, x, at, angle + (r(n + k) > .5 ? .75 : -.75), long * .45, n + k * 3.3, wide * .55, a * .8); }
    c.globalAlpha = a; line(c, points, '#f2faff', wide); c.globalAlpha = 1; return points;
  }
  function cracks(c, { r, x0, e, edge, low, lip, free, big }) {
    for (let x = x0 + 16 + r(61) * 22, i = 0; x < e - 10; x += (big ? 30 : 30) + r(++i + 62) * (big ? 62 : 46)) {
      // Most of them lean, and a long one crosses the row from its lip to its foot.
      const long = (low - edge) * (.75 + r(i + 63) * 1.5), way = 1.57 + (r(i + 64) > .5 ? 1 : -1) * (.12 + clamp(long / (low - edge) - 1) * .75), clean = free(x, 12) && free(x + Math.cos(way) * long, 12), points = crack(c, r, x, lip(x), way, long, i * 7.7 + 65, clean ? 1.15 : .6, clean ? .92 : .12), [tx, ty] = points.at(-1), to = (r(i + 66) - .5) * 46;
      // A crack is a plane inside the ice: it mirrors the light, most of all next to its edge.
      const g = c.createLinearGradient(x, 0, x + to, 0); g.addColorStop(0, light(clean ? .4 : .05)); g.addColorStop(.35, light(clean ? .16 : .02)); g.addColorStop(1, light(0)); c.beginPath(); points.forEach(([px, py], k) => k ? c.lineTo(px, py) : c.moveTo(px, py)); c.quadraticCurveTo(tx + to * .9, ty - 2, x + to, lip(x) + 1); c.closePath(); c.fillStyle = g; c.fill();
    }
  }
  function cracksAbove(c, { r, x0, e, up, lip, big }) {
    for (let x = x0 + 16 + r(61) * 22, i = 0; x < e - 14; x += (big ? 26 : 30) + r(++i + 62) * (big ? 44 : 46)) { const w = (r(i + 69) - .5) * 26, a = lip(x), b = up(x + w); line(c, [[x, a], [x + w * .3, a + (b - a) * .4], [x + w * .5 + 3, a + (b - a) * .55], [x + w, b]], light(.95), .9); if (r(i + 68) > .4) line(c, [[x + w * .3, a + (b - a) * .4], [x + w * .3 - 7, a + (b - a) * .62], [x + w * .3 - 10, a + (b - a) * .9]], light(.7), .6); area(c, [[x, a], [x + w * .3, a + (b - a) * .4], [x + w * .5 + 3, a + (b - a) * .55], [x + w, b], [x + w + 11, b], [x + 13, a]], light(.2)); }
  }

  const KINDS = {
    // Left in the sun for a while: no straight line is left. Water runs over the edge and has frozen again as small icicles.
    melt: {},

    // Clear as water: the night is seen through it. Only its edges are bright, and the light that it bends.
    clear: {
      top: ['rgb(206 234 255/.62)', 'rgb(120 178 240/.3)', 'rgb(74 134 214/.3)'], face: ['rgb(70 136 214/.42)', 'rgb(20 58 124/.4)', 'rgb(12 42 100/.42)', [.72, 'rgb(34 92 164/.5)'], 'rgb(196 238 255/.95)'],
      long: [6, 11, 4], gap: [74, 34, 60], lip: .8, rim: 1.5, runs: false, bubbles: 1 / 34,
      inside(c, { r, x0, e, edge, low, down, ledge, bottom, free, open }) {
        // The edge at the back is seen through the front.
        line(c, bottom.map(([x, at]) => [x + 5, at - down * .2]), light(.07), .8); line(c, ledge.map(([x, at]) => [x + 3, at + 3.2]), light(.16), 1.2);
        for (const [x, way] of [[x0, 1], ...open ? [] : [[e, -1]]]) { c.beginPath(); c.moveTo(x + way * 5, edge + 2); c.quadraticCurveTo(x + way * 2.2, (edge + low) / 2, x + way * 8, low - 2.6); c.strokeStyle = light(.85); c.lineWidth = 1.3; c.stroke(); c.beginPath(); c.moveTo(x + way * 9, edge + 4); c.quadraticCurveTo(x + way * 6.4, (edge + low) / 2, x + way * 12, low - 5); c.strokeStyle = light(.3); c.lineWidth = 2.4; c.stroke(); }
        // The sky in it: broad slanted lights, each with a narrow one beside it
        for (let x = x0 + 22 + r(41) * 30, i = 0; x < e - 20; x += 44 + r(++i + 42) * 88) { const wide = 7 + r(i + 43) * 13, lean = 9, a = free(x + wide / 2, wide / 2 + 9) ? .3 : .07; for (const [from, to, k] of [[0, wide, 1], [wide + 3, wide + 4.6, 1.5]]) area(c, [[x + from + lean, edge + 1], [x + to + lean, edge + 1], [x + to - lean, low], [x + from - lean, low]], across(c, edge, low, [light(a * k), light(a * k * .16)])); }
      },
    },

    // Polished by the water: no crack, only a round body and the long lights on it.
    smooth: {
      top: ['#d4eaff', '#7db2ea', '#4a86cc'], face: ['#4a86cc', '#255a9f', '#184583', [.74, '#1c4f91'], '#6fb6ea'], sway: .28, round: 1.9, long: [0, 10, 0], gap: [60, 34, 60], lip: .22, rim: .8, runs: false, bubbles: 0,
      over(c, { r, x0, e, y, edge, low, down, free }) {
        const bar = (x, wide, at, high, a) => { const g = c.createLinearGradient(x, 0, x + wide, 0); [0, a, a, 0].forEach((v, i) => g.addColorStop([0, .16, .7, 1][i], light(v))); c.fillStyle = g; c.beginPath(); c.roundRect(x, at, wide, high, high / 2); c.fill(); };
        for (let x = x0 + 9, i = 0; x < e - 20; i++) { const wide = Math.min(e - 10 - x, 46 + r(i + 51) * 120); bar(x, wide, y - 3.8, 2.6, .85); bar(x + 6, wide * .7, y + .4, 1.2, .3); x += wide + 12 + r(i + 52) * 26; }
        for (let x = x0 + 10, i = 0; x < e - 20; i++) { const wide = Math.min(e - 12 - x, 60 + r(i + 53) * 150); bar(x, wide, low - down * .1 - 1.4, 1.5, .55); x += wide + 16 + r(i + 54) * 30; }
        if (down > 20) for (let x = x0 + 16 + r(55) * 20, i = 0; x < e - 30; x += 60 + r(++i + 56) * 130) if (free(x + 12, 16)) { const g = c.createLinearGradient(x, 0, x + 26, 9); [0, .2, 0].forEach((v, k) => g.addColorStop(k / 2, light(v))); c.fillStyle = g; c.fillRect(x - 4, edge + 1, 40, low - edge - 4); }
      },
    },

    // Warm water on cold ice: it's round outside, and inside it has cracked.
    cracked: {
      long: [7, 12, 4], gap: [58, 32, 48], runs: false, bubbles: 1 / 40,
      inside: cracks, over: cracksAbove,
    },

    // The two together: a clear lake in winter, with white cracks deep in it.
    lake: { copy: 'clear', long: [4, 9, 3], gap: [90, 36, 70], inside(c, it) { KINDS.clear.inside(c, it); cracks(c, it); }, over: cracksAbove },

    // Ice from a tray: clear at its edges, and white in the middle, where the air was caught while it froze from outside.
    cloudy: {
      top: ['#d3eafc', '#86b8e6', '#4d88c8'], face: ['#4a8ccb', '#235799', '#1a4a8a', [.72, '#2a659f'], '#b4e6ff'], long: [6, 11, 4], gap: [64, 32, 52], runs: false, bubbles: 0,
      inside(c, { r, x0, e, edge, low, free, big }) {
        const mid = (edge + low) / 2 + .5, high = (low - edge) * .46;
        for (let x = x0 + 12, i = 0; x < e - 10; x += 5) { const a = free(x, 13) ? 1 : .1, thick = high * (.62 + .38 * wave(x / 23 + 3)); i++; haze(c, x, mid + (wave(x / 17) - .5) * 3, 15, thick * 1.25, .13 * a); haze(c, x + r(i + 81) * 4, mid + (r(i + 82) - .5) * high * .7, 5 + r(i + 83) * 6, thick * (.3 + r(i + 84) * .4), .34 * a); }
        // Fine air around it
        c.fillStyle = '#fff'; for (let i = 0; i < (e - x0) * (big ? .9 : .3); i++) { const x = x0 + 7 + r(i + .13) * (e - x0 - 14), off = (r(i + .3) + r(i + .5) - 1) * high * 1.5; if (!free(x, 4)) continue; c.globalAlpha = .2 + r(i + .9) * .5; dot(c, x, mid + off, .25 + r(i + .6) ** 3 * .6); } c.globalAlpha = 1;
      },
      over(c, { r, x0, e, y }) { for (let x = x0 + 14, i = 0; x < e - 12; x += 13 + r(++i + 85) * 17) haze(c, x, y + .4 + r(i + 86) * 2, 12 + r(i + 87) * 14, 3.4, .75 * wave(x / 31 + 9) + .1); },
    },

    // Wet all over: beads of water stand on the front, and some of them have begun to run.
    wet: {
      long: [10, 15, 6], gap: [34, 24, 24], lip: 1.1, bubbles: 0, runs: false, much: age => 1.25 * (1 - age),
      over(c, { r, x0, e, y, edge, low, free, big, pools, much }) {
        if (much < .05) return;
        const bead = (x, y, s) => {
          c.fillStyle = 'rgb(6 26 74/.5)'; dot(c, x + s * .12, y + s * .34, s * 1.02, s * 1.08); const g = c.createLinearGradient(0, y - s, 0, y + s * 1.1); g.addColorStop(0, '#2a62a6'); g.addColorStop(.55, '#5e9fdc'); g.addColorStop(1, '#d9f2ff'); c.fillStyle = g; dot(c, x, y, s * .94, s);
          c.fillStyle = '#fff'; dot(c, x - s * .32, y - s * .42, s * .24, s * .2);
        };
        for (let i = 0; i < (e - x0) / (big ? 4.6 : 9) * much; i++) { const s = (big ? .7 : .5) + r(i + .23) ** 3 * (big ? 2.7 : 1.1), x = x0 + 7 + r(i + .11) * (e - x0 - 14), y = edge + 2.6 + s + r(i + .37) * (low - edge - 5 - 2 * s); if (free(x, 3 + s)) bead(x, y, s); }
        // Puddles on the upper side
        for (let x = x0 + 20 + r(96) * 30, i = 0; x < e - 24; x += (34 + r(++i + 97) * 62) / clamp(much, .4)) { const wide = 7 + r(i + 98) * 12, at = y + (r(i + 99) - .4) * 3.4; if (pools) { pools.push([x, wide]); continue; } c.fillStyle = 'rgb(18 62 132/.55)'; dot(c, x, at, wide, 2.1); c.fillStyle = 'rgb(140 200 250/.55)'; dot(c, x + 1, at + .5, wide * .86, 1.4); c.strokeStyle = light(.9); c.lineWidth = .7; c.beginPath(); c.ellipse(x, at, wide, 2.1, 0, .2, 2.7); c.stroke(); c.fillStyle = '#fff'; dot(c, x - wide * .45, at - .5, wide * .22, .5); }
        // The large ones run down and leave a trace.
        if (big) for (let x = x0 + 18 + r(91) * 30, i = 0; x < e - 10; x += (26 + r(++i + 92) * 52) / much) if (free(x, 7)) { const to = edge + (low - edge) * (.45 + r(i + 93) * .5); line(c, [[x, edge + 1], [x + (r(i + 94) - .5) * 1.4, (edge + to) / 2], [x, to]], across(c, edge, to, [light(.1), light(.5)]), 2.2); bead(x, to, 2.3 + r(i + 95) * .9); }
      },
    },

    // Nearly gone: it sags, its edges are washed away, and water runs down everywhere.
    thaw: { top: ['#d2ecff', '#79b4ea', '#3c7cc4'], face: ['#4a90d0', '#1d5298', '#184583', [.66, '#2466a8'], '#bdeaff'], sway: 2, round: 1.7, long: [13, 17, 7], gap: [27, 21, 19], rim: 1.2 },

    // Old ice, pressed until no air was left in it. It lets only the blue through, and where it's thin it glows.
    blue: {
      top: ['#c4f1ff', '#4cb2e2', '#1585c4'], face: ['#1f9ad6', '#0b63a8', '#08508f', [.68, '#0a69ae'], '#8df0ff'], long: [9, 14, 5], gap: [40, 28, 32], rim: 1.3, bubbles: 1 / 22,
      inside(c, { r, x0, e, edge, low, down, free }) { for (let x = x0 + 20 + r(111) * 40, i = 0; x < e; x += 50 + r(++i + 112) * 90) { const a = free(x, 24) ? .5 : .12, wide = 26 + r(i + 113) * 30, g = c.createRadialGradient(x, low, 0, x, low, wide); g.addColorStop(0, `rgb(96 232 255/${a})`); g.addColorStop(1, 'rgb(96 232 255/0)'); c.fillStyle = g; c.fillRect(x - wide, edge, 2 * wide, down); } },
    },
  };

  function draw(name, c, block) {
    const how = { ...MELT, ...KINDS[KINDS[name].copy], ...KINDS[name] }, { x0, x1, y, down, open, wet, age = .5, words = [], pools } = block, at = x0 * 1.7 + y * 3.1, r = i => rnd(i + at), big = down > 20, melted = clamp(1 - age * 2), old = clamp(age * 2 - 1);
    const [mid, first, thin] = how.long, [wide, close, rare] = how.gap, long = big ? (mid + (first * 1.15 - mid) * melted) * (1 - old) : thin * (down < 10 ? .4 : 1), gap = big ? wide + (close * .85 - wide) * melted + wide * old : rare;
    const sway = Math.min(3, how.sway * (1 + melted * .9 - old * .75)), round = Math.min(2.4, how.round * (1 + melted * .6 - old * .5));
    const low = y + down - (big ? 1.5 : 2.6), e = open ? x1 + 12 : x1, edge = y + NEAR, free = (x, room = 5) => words.every(([a, b]) => x < a - room || x > b + room);
    const soft = (x, a, b) => { const from = clamp((x - x0) / a), to = clamp((e - x) / b); return 2 - Math.sqrt(1 - (1 - from) ** 2) - Math.sqrt(1 - (1 - to) ** 2); }, p = (7 + r(1) * 7) * round, q = (6 + r(2) * 9) * round;
    const up = x => y - FAR + 1.1 - (wave((x + y) / 24) * 2 + wave((x + y) / 7) * .5) * sway + soft(x, p, q) * (7 + r(3) * 1.6), lip = x => edge - .8 + wave((x + y) / 17 + 9) * 2.2 * sway - soft(x, 5 * round, 6 * round) * 3;
    const bottom = drips(r, x0 + 1.5, e - 1.5, low, long, gap, sway).map(([x, at]) => [x, at - soft(x, 8 * round, 9 * round) * down * .3 * Math.min(1.25, round)]);
    const xs = []; for (let x = x0; x <= e; x += .8) xs.push(x);
    const back = xs.map(x => [x, up(x)]), ledge = xs.map(x => [x, lip(x)]), whole = [...back, ...bottom.slice().reverse()], it = { r, free, x0, e, y, edge, low, down, up, lip, ledge, bottom, big, open, pools, much: how.much?.(age) ?? melted * .8 };
    area(c, whole, across(c, y + 2, low + 9, how.face));
    within(c, whole, () => {
      how.inside?.(c, it);
      area(c, [...back, ...ledge.slice().reverse()], across(c, y - FAR, edge, how.top));
      for (let x = x0 + 8, i = 0; x < e - 40; x += 70 + rnd(++i + x0) * 120) { const g = c.createLinearGradient(x, y - FAR, x + 24, y - FAR + 13); [0, .34, 0].forEach((a, k) => g.addColorStop(k / 2, `rgb(255 255 255/${a})`)); c.fillStyle = g; c.fillRect(x - 9, y - FAR, 60, 13); }
      // The lip is round, so it has no line: a broad light, and a dark one below it.
      for (const [wide, a] of [[3.4, .22], [2.3, .5], [1.2, .9]]) line(c, ledge, `rgb(236 248 255/${Math.min(1, a * how.lip)})`, wide); line(c, ledge.map(([x, at]) => [x, at + 2.4]), 'rgb(10 40 96/.35)', 2);
      if (how.runs && old < .9) for (let x = x0 + 12 + r(5) * 20, i = 0; x < e - 8; x += (13 + r(++i + 60) * 32) * (1 + old * 3)) { const to = (down - NEAR) * (.3 + r(i + 70) * .7), a = free(x) ? .5 : .16; line(c, [[x, lip(x)], [x + (r(i + 80) - .5) * 2, lip(x) + to]], across(c, lip(x), lip(x) + to, [light(a), light(0)]), 1 + r(i + 90) * 1.6); }
      for (const [wide, a] of [[5, .2], [3, .4], [1.4, .7]]) line(c, bottom, `rgb(170 226 255/${Math.min(1, a * how.rim)})`, wide);
      for (const [x, way] of [[x0, 1], ...open ? [] : [[e, -1]]]) { const g = c.createLinearGradient(x, 0, x + way * 9, 0); g.addColorStop(0, 'rgb(190 232 255/.7)'); g.addColorStop(1, 'rgb(190 232 255/0)'); c.fillStyle = g; c.fillRect(Math.min(x, x + way * 9), y - FAR, 9, down + 9); }
      how.over?.(c, it); if (name !== 'wet') KINDS.wet.over(c, it);
    });
    line(c, back, 'rgb(240 250 255/.75)', .7);
    c.fillStyle = '#d9eeff'; for (let i = 0; i < (e - x0) * how.bubbles; i++) { const x = x0 + 9 + r(i + .11) * (e - x0 - 18); if (!free(x, 7)) continue; c.globalAlpha = .25 + r(i) * .4; dot(c, x, edge + 4 + r(i + .37) * (low - edge - 7), .35 + r(i + .59) ** 4 * 1.1); } c.globalAlpha = 1;
    // The drop at the end of a long icicle
    c.fillStyle = '#c9ecff'; if (long) bottom.forEach(([x, at], i) => { if (i > 2 && at > low + (big ? 5.4 : 3.4) && at >= bottom[i - 1][1] && at > (bottom[i + 1]?.[1] ?? 0)) { dot(c, x, at - 1.2, 1.15); if (wet) dot(c, x, at + 4.6, 1.1, 1.6); } });
  }
  return { has: name => Object.hasOwn(KINDS, name), draw };
})();
