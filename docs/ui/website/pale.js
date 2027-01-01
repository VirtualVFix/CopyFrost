// SPDX-License-Identifier: GPL-3.0-or-later
// Pale ice, to choose from: the shape, the cracks and the ages of the ice on the webpage (website/page/ice-looks.js), in the light blue
// of the rows at Christmas, with dark words. stage.js loads it instead of ice-looks.js when the address says ice=pale-NAME.
const CFLooks = (() => {
  const { clamp, ease, rnd, wave, sheet, paw } = CFSnow, FAR = 5.6, NEAR = 6.5, TAU = 7;
  /* Each tone when it has nearly melted, as it is, and after a hundred years. top: the side she walks on, face: the front from its upper
     to its lower edge. fog: how much white cloud is in it. air: how many bubbles. crack: how much of a crack is white, the rest is blue. */
  const KINDS = {
    blue: { top: [[206, 226, 251, .92], [209, 229, 254, 1], [200, 224, 254, 1]], face: [[[196, 219, 250, .9], [201, 221, 251, 1], [188, 214, 250, 1]], [[168, 199, 240, .86], [160, 192, 237, 1], [140, 181, 236, 1]], [[132, 180, 232, .84], [111, 170, 226, 1], [84, 150, 222, 1]], [[186, 226, 255, .95], [168, 220, 255, 1], [146, 208, 255, 1]]], fog: 0, air: 0, crack: .9 },
    fog: { top: [[206, 221, 242, .84], [212, 226, 245, .95], [216, 230, 248, 1]], face: [[[192, 212, 240, .8], [186, 207, 236, .92], [188, 210, 239, .97]], [[172, 197, 231, .74], [160, 188, 225, .9], [162, 190, 228, .96]], [[138, 170, 214, .7], [126, 162, 210, .88], [128, 165, 214, .95]], [[206, 228, 252, .9], [200, 226, 252, .96], [200, 226, 253, 1]]], fog: 1, air: 0, crack: .75 },
    white: { top: [[238, 246, 255, .94], [246, 250, 255, 1], [251, 253, 255, 1]], face: [[[232, 242, 253, .9], [240, 247, 255, 1], [246, 250, 255, 1]], [[214, 230, 249, .88], [226, 238, 253, 1], [234, 243, 254, 1]], [[186, 210, 241, .86], [200, 219, 246, 1], [210, 227, 249, 1]], [[226, 242, 255, .95], [232, 245, 255, 1], [238, 248, 255, 1]]], fog: .35, air: 1, crack: .15 },
    deep: { top: [[152, 203, 255, .92], [150, 203, 255, 1], [138, 196, 255, 1]], face: [[[150, 204, 255, .92], [142, 197, 254, 1], [124, 186, 254, 1]], [[120, 180, 250, .9], [104, 168, 246, 1], [88, 156, 244, 1]], [[92, 156, 238, .88], [74, 141, 232, 1], [60, 128, 226, 1]], [[150, 216, 255, .95], [126, 208, 255, 1], [110, 199, 255, 1]]], fog: 0, air: .25, crack: 1 },
  };
  // From air to age, as in a glacier: young ice is foggy, then it's white, and after a hundred years its own weight has pressed all air out of it, and it's blue.
  const { fog, white, deep } = KINDS, mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t), part = pick => [pick(fog)[0], pick(white)[1], pick(deep)[2]];
  KINDS.ages = { top: part(k => k.top), face: [0, 1, 2, 3].map(i => part(k => k.face[i])), fog: 1, air: 1, crack: .7, aged: true };
  const KIND = KINDS[document.documentElement.dataset.tone] || KINDS.blue;

  const across = (c, y0, y1, tones) => { const g = c.createLinearGradient(0, y0, 0, y1); tones.forEach((tone, i) => g.addColorStop(i / (tones.length - 1), tone)); return g; };
  const path = (c, points) => { c.beginPath(); points.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y)); };
  const area = (c, points, tone) => { path(c, points); c.closePath(); c.fillStyle = tone; c.fill(); };
  const line = (c, points, tone, wide) => { path(c, points); c.strokeStyle = tone; c.lineWidth = wide; c.stroke(); };
  const dot = (c, x, y, w, h = w) => { c.beginPath(); c.ellipse(x, y, w, h, 0, 0, TAU); c.fill(); };
  const light = a => `rgb(255 255 255/${a})`, shade = a => `rgb(24 82 164/${a})`;
  const aged = (stages, age) => { const [r, g, b, o] = age < .5 ? mix(stages[0], stages[1], age * 2) : mix(stages[1], stages[2], age * 2 - 1); return `rgb(${r} ${g} ${b}/${o})`; };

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

  // A crack in pale ice is a blue line with a white one beside it, where the light catches its edge.
  const both = (c, points, a, wide, much) => { line(c, points, shade(a * (1.1 - much * .55)), wide * .9); line(c, points.map(([x, y]) => [x - wide * .85, y - .2]), light(a * (.35 + much * .65)), wide); };
  function crack(c, r, x, at, angle, long, n, wide, a, splits = .5) {
    const points = [[x, at]];
    for (let k = 1; k <= 4; k++) { angle += (r(n + k * .37) - .5) * .75; x += Math.cos(angle) * long / 4; at += Math.sin(angle) * long / 4; points.push([x, at]); if (wide > .4 && r(n + k * .71) > splits) crack(c, r, x, at, angle + (r(n + k) > .5 ? .75 : -.75), long * .45, n + k * 3.3, wide * .5, a * .8); }
    both(c, points, a, wide, KIND.crack); return points;
  }
  // The warmer the ice, the more it has broken. After a hundred years most cracks have healed.
  const cracks = (c, { r, x0, e, edge, low, up, lip, free, big }, melted, old) => {
    const warm = melted ** .7, a = .62 + warm * .3 - old * .2, apart = (big ? 1 : .8) * (1 - warm * .62 + old * 1.9);
    for (let x = x0 + (16 + r(61) * 22) * Math.min(1, apart), i = 0; x < e - 9; x += (30 + r(++i + 62) * 62) * apart) {
      const long = (low - edge) * (.75 + r(i + 63) * 1.5), way = 1.57 + (r(i + 64) > .5 ? 1 : -1) * (.12 + clamp(long / (low - edge) - 1) * .75), much = a * (free(x, 12) && free(x + Math.cos(way) * long, 12) ? 1 : .2 + warm * .16);
      const points = crack(c, r, x, lip(x), way, long, i * 7.7 + 65, .55 + a * .5, much, .5 - warm * .34), [tx, ty] = points.at(-1), to = (r(i + 66) - .5) * 46, g = c.createLinearGradient(x, 0, x + to, 0);
      g.addColorStop(0, light(much * .5)); g.addColorStop(.35, light(much * .2)); g.addColorStop(1, light(0)); path(c, points); c.quadraticCurveTo(tx + to * .9, ty - 2, x + to, lip(x) + 1); c.closePath(); c.fillStyle = g; c.fill();
      const w = (r(i + 69) - .5) * 26, y0 = lip(x), y1 = up(x + w), high = y1 - y0; line(c, [[x, y0], [x + w * .3, y0 + high * .4], [x + w * .5 + 3, y0 + high * .55], [x + w, y1]], shade(.2 + warm * .16), .6);
    }
  };

  // The sky in it: broad slanted lights
  const mirror = (c, { r, x0, e, edge, low, free }) => {
    for (let x = x0 + 22 + r(41) * 30, i = 0; x < e - 20; x += 54 + r(++i + 42) * 100) { const wide = 7 + r(i + 43) * 14, a = free(x + wide / 2, wide / 2 + 9) ? .4 : .14; for (const [from, to, k] of [[0, wide, 1], [wide + 3, wide + 4.4, 1.4]]) area(c, [[x + from + 9, edge], [x + to + 9, edge], [x + to - 9, low], [x + from - 9, low]], across(c, edge, low, [light(a * k), light(a * k * .1)])); }
  };

  // Fog that froze: white clouds in the middle of the block. Its rim stays clear.
  const clouds = (c, { r, x0, e, edge, low, big }, much) => {
    const mid = (edge + low) / 2, high = low - edge;
    for (let x = x0 + 8, i = 0; x < e - 4; x += 7 + r(++i + 141) * 13) {
      const far = high * (.34 + r(i + 142) * .42) * (big ? 1 : 1.3), y = mid + (r(i + 143) - .56) * high * .42, a = much * (.2 + r(i + 144) * .34), g = c.createRadialGradient(0, 0, 0, 0, 0, far);
      g.addColorStop(0, light(a)); g.addColorStop(.5, light(a * .55)); g.addColorStop(1, light(0)); c.save(); c.translate(x, y); c.scale(1.9, 1); c.fillStyle = g; c.fillRect(-far, -far, 2 * far, 2 * far); c.restore();
    }
  };
  // Air that froze on its way up: fine bubbles, in white ice many of them
  const bubbles = (c, { r, x0, e, edge, low, free, big }, much) => {
    for (let i = 0; i < (e - x0) / (big ? 2.6 : 5) * much; i++) {
      const x = x0 + 5 + r(i + 151.3) * (e - x0 - 10), y = edge + 3 + r(i + 152.7) ** .8 * (low - edge - 6), s = .35 + r(i + 153.1) ** 4 * 1.5; if (s > .7 && !free(x, 3)) continue;
      c.fillStyle = shade(.3); dot(c, x, y, s); c.fillStyle = light(.95); dot(c, x - s * .22, y - s * .28, s * .72);
    }
  };

  // Water: beads on the front, some of them run down, and puddles where she walks. Real water has puddles of its own (water.js).
  function water(c, { r, x0, e, y, edge, low, free, big }, much, pools) {
    const bead = (x, y, s) => { c.fillStyle = shade(.42); dot(c, x + s * .1, y + s * .34, s, s * 1.06); c.fillStyle = across(c, y - s, y + s, ['#5f97d8', '#a5cbf3', '#f3faff']); dot(c, x, y, s * .92, s); c.fillStyle = '#fff'; dot(c, x - s * .32, y - s * .42, s * .24, s * .2); };
    for (let i = 0; i < (e - x0) / (big ? 5 : 11) * much; i++) { const s = (big ? .7 : .5) + r(i + .23) ** 3 * (big ? 2.5 : 1), x = x0 + 7 + r(i + .13) * (e - x0 - 14), at = edge + 2.6 + s + r(i + .47) * (low - edge - 5 - 2 * s); if (free(x, 3 + s)) bead(x, at, s); }
    for (let x = x0 + 20 + r(96) * 30, i = 0; x < e - 24; x += (34 + r(++i + 97) * 62) / clamp(much, .4)) { const wide = 7 + r(i + 98) * 11, at = y - 1.6 + (r(i + 99) - .5) * 3; if (pools) { pools.push([x, wide]); continue; } c.fillStyle = shade(.3); dot(c, x, at, wide, 1.9); c.strokeStyle = light(.9); c.lineWidth = .7; c.beginPath(); c.ellipse(x, at, wide, 1.9, 0, .2, 2.7); c.stroke(); }
    if (big) for (let x = x0 + 18 + r(91) * 30, i = 0; x < e - 10; x += (26 + r(++i + 92) * 52) / much) if (free(x, 7)) { const to = edge + (low - edge) * (.45 + r(i + 93) * .5); line(c, [[x, edge + 1], [x + (r(i + 94) - .5) * 1.4, (edge + to) / 2], [x, to]], across(c, edge, to, [light(.1), light(.6)]), 1.8); bead(x, to, 2 + r(i + 95) * .9); }
  }

  // Winters on winters. The older the ice, the more layers it has.
  const layers = (c, { r, x0, e, edge, low, free }, old) => {
    const many = Math.round(old * 6), levels = Array.from({ length: many }, (_, k) => { const at = edge + (low - edge) * ((k + 1 + (r(k + 132) - .5) * .5) / (many + 1)), points = []; for (let x = x0; x <= e; x += 4) points.push([x, at + (wave(x / 74 + k * 1.7) - .5) * 3.4]); return points; });
    for (let k = 0; k < many; k += 2) area(c, [...levels[k], ...(levels[k + 1] || [[x0, low + 6], [e, low + 6]]).slice().reverse()], light(.13));
    levels.forEach((points, k) => { for (let i = 0; i < points.length - 1;) { const long = 14 + Math.round(r(i + k * 31 + 131) * 30), part = points.slice(i, i + long + 1), [from] = part[0], [to] = part.at(-1), a = (.3 + r(i + k * 17 + 133) * .4) * (free((from + to) / 2, (to - from) / 2) ? 1 : .35), g = c.createLinearGradient(from, 0, to, 0); g.addColorStop(0, light(0)); g.addColorStop(.5, light(a)); g.addColorStop(1, light(0)); line(c, part, g, .6 + r(i + k + 134) * .7); i += Math.ceil(long * .6); } });
  };

  // Returns its upper edges, behind her and in front of her, and the ends of its icicles, as ice-looks.js does.
  function draw(c, block) {
    const { x0, x1, y, down, open, wet, age = .5, words = [], pools } = block, tips = [], at = x0 * 1.7 + y * 3.1, r = i => rnd(i + at), big = down > 20, melted = clamp(1 - age * 2), old = clamp(age * 2 - 1);
    // In the style wet all ice has melted a little (water.js), but it keeps the color of its age.
    const years = pools ? clamp((age - .06) / .38) : age;
    const sway = 1 + melted * 1.1 - old * .75, round = 1 + melted * .9 - old * .5, long = big ? 5 + melted * 10 - old * 5 : down < 10 ? 1.6 : 4, gap = big ? 58 - melted * 38 + old * 40 : 46;
    const low = y + down - (big ? 1.5 : 2.6), e = open ? x1 + 12 : x1, edge = y + NEAR, free = (x, room = 5) => words.every(([a, b]) => x < a - room || x > b + room);
    const soft = (x, a, b) => { const from = clamp((x - x0) / a), to = clamp((e - x) / b); return 2 - Math.sqrt(1 - (1 - from) ** 2) - Math.sqrt(1 - (1 - to) ** 2); }, p = (7 + r(1) * 7) * round, q = (6 + r(2) * 9) * round;
    const up = x => y - FAR + 1.1 - (wave((x + y) / 24) * 2 + wave((x + y) / 7) * .5) * sway + soft(x, p, q) * (7 + r(3) * 1.6), lip = x => edge - .8 + wave((x + y) / 17 + 9) * 2.2 * sway - soft(x, 5 * round, 6 * round) * 3;
    const bottom = drips(r, x0 + 1.5, e - 1.5, low, long, gap, sway * (1 + melted)).map(([x, at]) => [x, at - soft(x, 8 * round, 9 * round) * down * .3 * Math.min(1.25, round)]);
    const xs = []; for (let x = x0; x <= e; x += .8) xs.push(x);
    const back = xs.map(x => [x, up(x)]), ledge = xs.map(x => [x, lip(x)]), whole = [...back, ...bottom.slice().reverse()], it = { r, free, x0, e, y, edge, low, up, lip, big };
    // Where ice gets blue with its age, the fog goes first and then the air.
    const foggy = KIND.fog * (KIND.aged ? clamp(1 - years * 2.4) : 1 - old * .45), airy = KIND.air * (KIND.aged ? clamp(1 - Math.abs(years - .42) * 2.4) : 1);
    c.save(); path(c, whole); c.closePath(); c.clip();
    area(c, [...ledge, ...bottom.slice().reverse()], across(c, edge, low + 5, KIND.face.map(stages => aged(stages, years))));
    area(c, [...back, ...ledge.slice().reverse()], across(c, y - FAR - 2, edge, [light(1), aged(KIND.top, years), aged(KIND.top, years)]));
    if (old && big) layers(c, it, old);
    if (foggy) clouds(c, it, foggy); if (airy) bubbles(c, it, airy);
    mirror(c, it); cracks(c, it, melted, old);
    if (melted) water(c, it, melted, pools);
    // The lip is bright, and the ice is a little darker below it. So is its foot, where the blue gathers.
    line(c, ledge.map(([x, at]) => [x, at + 1.7]), shade(.26), 1.8); for (const [wide, a] of [[3, .3], [1.1, .95]]) line(c, ledge, light(a), wide);
    line(c, bottom, shade(.2), 6); for (const [wide, a] of [[4.4, .3], [1.6, .9]]) line(c, whole.concat([whole[0]]), light(a), wide);
    c.restore();
    c.fillStyle = 'rgb(214 236 255/.95)'; if (long > 2) bottom.forEach(([x, at], i) => { if (i > 2 && at > low + (big ? 5.4 : 3.4) && at >= bottom[i - 1][1] && at > (bottom[i + 1]?.[1] ?? 0)) { tips.push([x, at]); dot(c, x, at - 1.2, 1); if (wet && !pools) dot(c, x, at + 4.6, 1.05, 1.5); } });
    return { up, lip, tips, e };
  }

  /* On pale ice a step of light wouldn't be seen, so hers have melted in: deep blue, with a light rim below. A fresh one still glows,
     and each one shines through the edge into the front. */
  CFIce.lamps = (big, sharp) => {
    const done = {}, R = 10 * big, step = (hot, to) => sheet(2 * R, 2 * R, sharp, c => {
      const g = c.createRadialGradient(R, R, 0, R, R, 8.6 * big); g.addColorStop(0, `rgb(20 104 255/${hot ? .62 : .24})`); g.addColorStop(1, 'rgb(20 104 255/0)'); c.fillStyle = g; c.fillRect(0, 0, 2 * R, 2 * R);
      c.fillStyle = '#fff'; paw(c, R, R + .8, big * 1.24, to); c.fill(); c.fillStyle = hot ? '#0a49d8' : '#1c4a8e'; paw(c, R, R, big * 1.16, to); c.fill();
    });
    return (c, x, y, t, a, to = 1, edge) => {
      const [hot, cold] = done[to] ||= [step(true, to), step(false, to)], put = (one, a, y, high) => { c.globalAlpha = a; c.drawImage(one, x - R, y, 2 * R, high); };
      put(cold, a * .3, edge + 3 - R / 2, R); put(cold, a, y - R, 2 * R); if (t < 2.8) put(hot, a * (1 - ease(t / 2.8)), y - R, 2 * R); c.globalAlpha = 1;
    };
  };
  // Her scratches are white with a blue edge, and the dust of the ice is white.
  const { marks } = CFIce;
  CFIce.marks = ends => { const mine = marks(ends), { draw } = mine; mine.draw = c => { for (const { a, b, y, hard, t } of mine.lines) { c.globalAlpha = hard * (1 - t) ** 1.6 * .7; c.fillStyle = '#1c56a8'; for (const at of [1.4, 5.6]) c.fillRect(Math.min(a, b), y + at, Math.abs(b - a), .9); } c.globalAlpha = 1; draw(c); }; return mine; };
  // Dark words, as in the rows at Christmas, as soon as the pale ice is drawn below them (stairs.js)
  document.head.append(Object.assign(document.createElement('style'), { textContent: '.ice.bare>div{color:#051a42!important;text-shadow:0 1px 0 rgb(255 255 255/.5)!important}' }));
  return { draw, dusk: KIND.dusk || 'rgb(28 78 158/.62)' };
})();
