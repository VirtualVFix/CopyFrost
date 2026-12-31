// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The look of the small fox: a drawing with joints. data-j names a joint, data-at is its place on the
// joint before it. .side is the head as it goes, .front the head that looks at the visitor, .curl the sleeping fox.
{
  // Round and soft: limbs are lines with round ends. a: a filled shape, l: a line with its width.
  const a = (tone, d) => `<path class="fur fur${tone}" d="${d}"/>`, l = (tone, w, d) => `<path class="fur fur${tone} limb" style="--w:${w}" d="${d}"/>`, o = (tone, x, y, w, h) => `<ellipse class="fur fur${tone}" cx="${x}" cy="${y}" rx="${w}" ry="${h}"/>`;
  const j = (id, at, inside) => `<g data-j="${id}" data-at="${at}">${inside}</g>`;
  const hind = (n, at, t) => j(n, at, l(t, 58, 'M2 2L10 50') + j(n + '2', '10 52', l(t, 34, 'M0 0L-24 45') + j(n + '3', '-24 45', l(t, 30, 'M0 0L-2 32') + j(n + 'p', '-2 36', l(t, 24, 'M0 0L15 0')))));
  const fore = (n, at, t) => j(n, at, l(t, 40, 'M0 0L2 62') + j(n + '2', '2 62', l(t, 32, 'M0 0L0 50') + j(n + 'p', '0 54', l(t, 24, 'M0 0L15 0'))));
  const eye = (x, y) => `<ellipse class="ink" cx="${x}" cy="${y}" rx="9" ry="12"/><circle class="glint" cx="${x + 3}" cy="${y - 5}" r="3.500"/>`;
  const ear = (out, inn) => a(1, out) + a(4, inn);
  const sideHead = `<g class="side"><g transform="translate(-6 -4) scale(1.32)">${j('jaw', '44 28', a(2, 'M-14 -4Q30 -6 62 2Q30 18 -6 16Z') + '<path class="tongue" display="none" d="M30 0Q62 -4 76 14Q84 34 72 40Q60 40 58 24Q50 14 30 14Z"/>')}${j('earf', '30 -26', a(3, 'M-20 10Q-14 -56 6 -66Q24 -44 24 10Z'))}${j('earn', '-4 -22', ear('M-34 18Q-34 -66 -10 -80Q20 -56 32 6Z', 'M-18 4Q-20 -46 -8 -56Q10 -38 16 0Z'))}
    ${o(0, 16, 14, 60, 48)}${a(0, 'M30 -20C70 -14 104 6 118 18C124 28 116 36 100 38C70 46 40 52 20 50Z')}${o(2, 4, 40, 40, 20)}<ellipse class="ink" cx="116" cy="20" rx="10" ry="8.500"/><g class="eye">${eye(56, 4)}</g><path class="lid" d="M46 6Q56 14 66 6"/></g></g>`;
  const frontHead = `<g class="front" display="none"><g transform="scale(1.300)">${ear('M-58 -8Q-70 -84 -48 -98Q-16 -82 -8 -42Z', 'M-47 -28Q-54 -72 -43 -78Q-26 -66 -20 -44Z')}${ear('M58 -8Q70 -84 48 -98Q16 -82 8 -42Z', 'M47 -28Q54 -72 43 -78Q26 -66 20 -44Z')}
    ${a(0, 'M0 -50C44 -50 66 -26 66 0C80 18 72 36 48 42C32 54 16 58 0 58C-16 58 -32 54 -48 42C-72 36 -80 18 -66 0C-66 -26 -44 -50 0 -50Z')}${o(1, 0, 34, 30, 20)}<ellipse class="ink" cx="0" cy="24" rx="10" ry="8"/><path class="smile" d="M-12 40Q-6 46 0 38Q6 46 12 40"/><path class="tongue" display="none" d="M-10 42Q0 37 10 42V56Q0 72 -10 56Z"/>
    <g class="eye"><g class="pupil">${eye(-30, 2)}</g><g class="pupil">${eye(30, 2)}</g></g><path class="lid" d="M-41 4Q-30 12 -19 4M41 4Q30 12 19 4"/></g></g>`;
  const rig = j('root', '0 -152', j('hips', '0 0', hind('hf', '-70 8', 3) + j('tail', '-108 -18', a(1, 'M18 -26C-30 -62 -84 -50 -104 -16C-92 26 -30 38 14 24Z') + j('tail2', '-82 -8', a(1, 'M26 -38C-30 -70 -104 -44 -140 6C-100 54 -22 54 34 28Z') + a(4, 'M-74 -34C-102 -28 -124 -12 -140 6C-124 26 -102 38 -78 42C-88 18 -86 -10 -74 -34Z'))) + o(1, -58, 2, 78, 60) + hind('hn', '-78 6', 1))
    + j('chest', '0 0', fore('ff', '70 22', 3) + o(1, 0, 2, 80, 54) + o(0, 44, 2, 78, 62) + fore('fn', '56 24', 0) + j('neck', '72 -28', l(0, 88, 'M-14 16L20 -40') + j('head', '30 -62', sideHead + frontHead))));
  const curled = o(1, -14, -72, 146, 74) + a(2, 'M-150 -60C-120 -10 -40 0 40 0L-110 0C-146 -8 -160 -34 -150 -60Z') + `<g transform="translate(66 -78) rotate(12) scale(1.150)">${ear('M-46 -8Q-60 -70 -34 -84Q-8 -64 0 -30Z', 'M-36 -22Q-42 -58 -32 -64Q-16 -50 -12 -30Z')}${a(3, 'M14 -30Q22 -70 44 -72Q56 -48 44 -12Z')}${o(0, 0, 6, 60, 46)}<ellipse class="ink" cx="54" cy="22" rx="9" ry="7.500"/><path class="nap" d="M6 6Q17 15 28 6"/></g>`
    + a(0, 'M-158 -30C-90 10 70 16 168 -8C180 -34 140 -56 84 -44C10 -28 -60 -50 -112 -58C-150 -58 -166 -46 -158 -30Z') + a(4, 'M168 -8C180 -34 140 -56 92 -46C112 -34 118 -16 110 2C132 2 152 -2 168 -8Z');
  CFPup.look = { rig, curl: curled };
}
