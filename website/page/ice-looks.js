// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Ice for the line of the tour and for the rows of "How long a copy stays on ice": pale blue ice with fine cracks, and dark words on it.
// How old a block is says how much of it is left: a young one has nearly melted, it's wet and full of cracks, and after a hundred years
// it's hard, straight and in layers.
const CFLooks = (() => {
  const { clamp, rnd, wave } = CFSnow, FAR = 5.6, NEAR = 6.5, TAU = 7;
  /* A block: x0, x1: its ends. y: the ground she stands on. down: how far its front reaches below that. words: where words stand on it.
     age: 0 to 1, from melted to a hundred years. years: the same, for its color alone. In the style wet all ice has melted a little, but it
     keeps its color (water.js). wet: there's room below it for falling drops. open: its end isn't seen. */
  const across = (c, y0, y1, tones) => { const g = c.createLinearGradient(0, y0, 0, y1); tones.forEach((tone, i) => g.addColorStop(i / (tones.length - 1), tone)); return g; };
  const path = (c, points) => { c.beginPath(); points.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y)); };
  const area = (c, points, tone) => { path(c, points); c.closePath(); c.fillStyle = tone; c.fill(); };
  const line = (c, points, tone, wide) => { path(c, points); c.strokeStyle = tone; c.lineWidth = wide; c.stroke(); };
  const dot = (c, x, y, w, h = w) => { c.beginPath(); c.ellipse(x, y, w, h, 0, 0, TAU); c.fill(); };
  const light = a => `rgb(255 255 255/${a})`, shade = a => `rgb(24 82 164/${a})`;

  // Each tone when it has nearly melted, as it is, and after a hundred years. TOP: the side she walks on. FACE: the front, from its upper to its lower edge.
  // The plain rows in below.css have the same ones.
  const TOP = [[206, 226, 251, .92], [209, 229, 254, 1], [200, 224, 254, 1]];
  const FACE = [[[196, 219, 250, .9], [201, 221, 251, 1], [188, 214, 250, 1]], [[168, 199, 240, .86], [160, 192, 237, 1], [140, 181, 236, 1]], [[132, 180, 232, .84], [111, 170, 226, 1], [84, 150, 222, 1]], [[186, 226, 255, .95], [168, 220, 255, 1], [146, 208, 255, 1]]];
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

  // A crack in pale ice is a blue line with a white one beside it, where the light catches its edge. a: how clear it is, blue: the same, for its
  // blue line alone.
  const both = (c, points, a, wide, blue) => { c.globalAlpha = blue * .6; line(c, points, '#1852a4', wide * .9); c.globalAlpha = a * .93; line(c, points.map(([x, y]) => [x - wide * .85, y - .2]), '#fff', wide); c.globalAlpha = 1; };
  function crack(c, r, x, at, angle, long, n, wide, a, splits = .5, blue = a) {
    const points = [[x, at]];
    for (let k = 1; k <= 4; k++) { angle += (r(n + k * .37) - .5) * .75; x += Math.cos(angle) * long / 4; at += Math.sin(angle) * long / 4; points.push([x, at]); if (wide > .4 && r(n + k * .71) > splits) crack(c, r, x, at, angle + (r(n + k) > .5 ? .75 : -.75), long * .45, n + k * 3.3, wide * .5, a * .8, .5, blue * .8); }
    both(c, points, a, wide, blue); return points;
  }
  // Warm ice breaks: what has nearly melted is full of cracks, and they split again and again. After a hundred years most of them have healed.
  const cracks = (c, { r, x0, e, edge, low, up, lip, free, big }, melted, old) => {
    const warm = melted ** .7, a = .62 + warm * .3 - old * .2, apart = (big ? 1 : .8) * (1 - warm * .62 + old * 1.9);
    for (let x = x0 + (16 + r(61) * 22) * Math.min(1, apart), i = 0; x < e - 9; x += (30 + r(++i + 62) * 62) * apart) {
      // Most of them lean, and a long one crosses the row from its lip to its foot. It's a plane inside the ice, so one side of it mirrors the light.
      // Behind words they're faint. Words cover nearly all of the youngest ice, so its cracks stay clear there, but only in white: a blue line makes dark words hard to read.
      const long = (low - edge) * (.75 + r(i + 63) * 1.5), way = 1.57 + (r(i + 64) > .5 ? 1 : -1) * (.12 + clamp(long / (low - edge) - 1) * .75), open = free(x, 12) && free(x + Math.cos(way) * long, 12), much = a * (open ? 1 : .2 + warm ** 3 * .6), blue = a * (open ? 1 : .2 + warm * .16);
      const points = crack(c, r, x, lip(x), way, long, i * 7.7 + 65, .55 + a * .5, much, .5 - warm * .34, blue), [tx, ty] = points.at(-1), to = (r(i + 66) - .5) * 46, g = c.createLinearGradient(x, 0, x + to, 0);
      g.addColorStop(0, light(much * .5)); g.addColorStop(.35, light(much * .2)); g.addColorStop(1, light(0)); path(c, points); c.quadraticCurveTo(tx + to * .9, ty - 2, x + to, lip(x) + 1); c.closePath(); c.fillStyle = g; c.fill();
      // Where she walks they're thin, so they don't look like steps.
      const w = (r(i + 69) - .5) * 26, y0 = lip(x), y1 = up(x + w), high = y1 - y0; line(c, [[x, y0], [x + w * .3, y0 + high * .4], [x + w * .5 + 3, y0 + high * .55], [x + w, y1]], shade(.2 + warm * .16), .6);
    }
  };

  // The sky in it: broad slanted lights
  const mirror = (c, { r, x0, e, edge, low, free }) => {
    for (let x = x0 + 22 + r(41) * 30, i = 0; x < e - 20; x += 54 + r(++i + 42) * 100) { const wide = 7 + r(i + 43) * 14, a = free(x + wide / 2, wide / 2 + 9) ? .4 : .14; for (const [from, to, k] of [[0, wide, 1], [wide + 3, wide + 4.4, 1.4]]) area(c, [[x + from + 9, edge], [x + to + 9, edge], [x + to - 9, low], [x + from - 9, low]], across(c, edge, low, [light(a * k), light(a * k * .1)])); }
  };

  // Water: beads on the front, some of them run down, and puddles where she walks. Real water has puddles of its own (water.js).
  function water(c, { r, x0, e, y, edge, low, free, big }, much, pools) {
    const bead = (x, y, s) => { c.fillStyle = shade(.42); dot(c, x + s * .1, y + s * .34, s, s * 1.06); c.fillStyle = across(c, y - s, y + s, ['#5f97d8', '#a5cbf3', '#f3faff']); dot(c, x, y, s * .92, s); c.fillStyle = '#fff'; dot(c, x - s * .32, y - s * .42, s * .24, s * .2); };
    for (let i = 0; i < (e - x0) / (big ? 5 : 11) * much; i++) { const s = (big ? .7 : .5) + r(i + .23) ** 3 * (big ? 2.5 : 1), x = x0 + 7 + r(i + .13) * (e - x0 - 14), at = edge + 2.6 + s + r(i + .47) * (low - edge - 5 - 2 * s); if (free(x, 3 + s)) bead(x, at, s); }
    for (let x = x0 + 20 + r(96) * 30, i = 0; x < e - 24; x += (34 + r(++i + 97) * 62) / clamp(much, .4)) { const wide = 7 + r(i + 98) * 11, at = y - 1.6 + (r(i + 99) - .5) * 3; if (pools) { pools.push([x, wide]); continue; } c.fillStyle = shade(.3); dot(c, x, at, wide, 1.9); c.strokeStyle = light(.9); c.lineWidth = .7; c.beginPath(); c.ellipse(x, at, wide, 1.9, 0, .2, 2.7); c.stroke(); }
    if (big) for (let x = x0 + 18 + r(91) * 30, i = 0; x < e - 10; x += (26 + r(++i + 92) * 52) / much) if (free(x, 7)) { const to = edge + (low - edge) * (.45 + r(i + 93) * .5); line(c, [[x, edge + 1], [x + (r(i + 94) - .5) * 1.4, (edge + to) / 2], [x, to]], across(c, edge, to, [light(.1), light(.6)]), 1.8); bead(x, to, 2 + r(i + 95) * .9); }
  }

  // Winters on winters: each one left a layer, a little wavy, and every second one is lighter. The older the ice, the more there are.
  const layers = (c, { r, x0, e, edge, low, free }, old) => {
    const many = Math.round(old * 6), levels = Array.from({ length: many }, (_, k) => { const at = edge + (low - edge) * ((k + 1 + (r(k + 132) - .5) * .5) / (many + 1)), points = []; for (let x = x0; x <= e; x += 4) points.push([x, at + (wave(x / 74 + k * 1.7) - .5) * 3.4]); return points; });
    for (let k = 0; k < many; k += 2) area(c, [...levels[k], ...(levels[k + 1] || [[x0, low + 6], [e, low + 6]]).slice().reverse()], light(.13));
    levels.forEach((points, k) => { for (let i = 0; i < points.length - 1;) { const long = 14 + Math.round(r(i + k * 31 + 131) * 30), part = points.slice(i, i + long + 1), [from] = part[0], [to] = part.at(-1), a = (.3 + r(i + k * 17 + 133) * .4) * (free((from + to) / 2, (to - from) / 2) ? 1 : .35), g = c.createLinearGradient(from, 0, to, 0); g.addColorStop(0, light(0)); g.addColorStop(.5, light(a)); g.addColorStop(1, light(0)); line(c, part, g, .6 + r(i + k + 134) * .7); i += Math.ceil(long * .6); } });
  };

  // Returns its upper edges, behind her and in front of her, and the ends of its icicles.
  function draw(c, block) {
    const { x0, x1, y, down, open, wet, age = .5, years = age, words = [], pools } = block, tips = [], at = x0 * 1.7 + y * 3.1, r = i => rnd(i + at), big = down > 20, melted = clamp(1 - age * 2), old = clamp(age * 2 - 1);
    const sway = 1 + melted * 1.1 - old * .75, round = 1 + melted * .9 - old * .5, long = big ? 5 + melted * 10 - old * 5 : down < 10 ? 1.6 : 4, gap = big ? 58 - melted * 38 + old * 40 : 46;
    const low = y + down - (big ? 1.5 : 2.6), e = open ? x1 + 12 : x1, edge = y + NEAR, free = (x, room = 5) => words.every(([a, b]) => x < a - room || x > b + room);
    const soft = (x, a, b) => { const from = clamp((x - x0) / a), to = clamp((e - x) / b); return 2 - Math.sqrt(1 - (1 - from) ** 2) - Math.sqrt(1 - (1 - to) ** 2); }, p = (7 + r(1) * 7) * round, q = (6 + r(2) * 9) * round;
    const up = x => y - FAR + 1.1 - (wave((x + y) / 24) * 2 + wave((x + y) / 7) * .5) * sway + soft(x, p, q) * (7 + r(3) * 1.6), lip = x => edge - .8 + wave((x + y) / 17 + 9) * 2.2 * sway - soft(x, 5 * round, 6 * round) * 3;
    const bottom = drips(r, x0 + 1.5, e - 1.5, low, long, gap, sway * (1 + melted)).map(([x, at]) => [x, at - soft(x, 8 * round, 9 * round) * down * .3 * Math.min(1.25, round)]);
    const xs = []; for (let x = x0; x <= e; x += .8) xs.push(x);
    const back = xs.map(x => [x, up(x)]), ledge = xs.map(x => [x, lip(x)]), whole = [...back, ...bottom.slice().reverse()], it = { r, free, x0, e, y, edge, low, up, lip, big };
    c.save(); path(c, whole); c.closePath(); c.clip();
    area(c, [...ledge, ...bottom.slice().reverse()], across(c, edge, low + 5, FACE.map(stages => aged(stages, years))));
    area(c, [...back, ...ledge.slice().reverse()], across(c, y - FAR - 2, edge, [light(1), aged(TOP, years), aged(TOP, years)]));
    if (old && big) layers(c, it, old);
    mirror(c, it); cracks(c, it, melted, old);
    if (melted) water(c, it, melted, pools);
    // The lip is bright, and the ice is a little darker below it. So is its foot, where the blue gathers.
    line(c, ledge.map(([x, at]) => [x, at + 1.7]), shade(.26), 1.8); for (const [wide, a] of [[3, .3], [1.1, .95]]) line(c, ledge, light(a), wide);
    line(c, bottom, shade(.2), 6); for (const [wide, a] of [[4.4, .3], [1.6, .9]]) line(c, whole.concat([whole[0]]), light(a), wide);
    c.restore();
    // The drop at the end of a long icicle
    c.fillStyle = 'rgb(214 236 255/.95)'; if (long > 2) bottom.forEach(([x, at], i) => { if (i > 2 && at > low + (big ? 5.4 : 3.4) && at >= bottom[i - 1][1] && at > (bottom[i + 1]?.[1] ?? 0)) { tips.push([x, at]); dot(c, x, at - 1.2, 1); if (wet && !pools) dot(c, x, at + 4.6, 1.05, 1.5); } });
    return { up, lip, tips, e };
  }
  // dusk: lies over the ice of the line where she hasn't been yet
  return { draw, dusk: 'rgb(21 61 129/.7)' };
})();
