// SPDX-License-Identifier: GPL-3.0-or-later
// Rows of the History list as text and shapes, after the real pictures. See rows.css.
'use strict';
const ROW_GLYPH = {
  // A slab letter and a pair of braces of our own, in the places where the app shows its type icons.
  text: '<svg width="30" height="30" viewBox="0 0 30 30"><path fill="#fff" d="M5 5h20v6.4h-1.7l-.9-3.9h-5.2v15.300l2.900.6V25H9.900v-1.600l2.900-.6V7.500H7.600l-.9 3.900H5z"/></svg>',
  data: '<svg width="32" height="32" viewBox="0 0 32 32" fill="none" stroke="#fff" stroke-width="2.9" stroke-linecap="round" stroke-linejoin="round"><path d="M12.500 5.500c-3 0-4.300 1.400-4.300 4v2.900c0 2-1 3.200-3 3.600 2 .4 3 1.600 3 3.600v2.900c0 2.600 1.300 4 4.300 4M19.500 5.500c3 0 4.300 1.400 4.300 4v2.900c0 2 1 3.200 3 3.600-2 .4-3 1.600-3 3.600v2.900c0 2.600-1.300 4-4.300 4"/></svg>',
  pin: '<svg width="27" height="27" viewBox="0 0 24 24"><path fill="currentColor" d="m14.300 2.700 7 7c-1.200 1.200-2.600 1.300-3.700.8l-3.300 3.300c.6 2 .2 4-1.300 5.500l-8.300-8.300c1.500-1.500 3.500-1.900 5.500-1.300l3.300-3.300c-.5-1.100-.4-2.500.8-3.700z"/><path stroke="currentColor" stroke-width="2.200" stroke-linecap="round" d="M8.700 15.300l-5.200 5.200"/></svg>',
};

/** o: n, tile ('text', 'data', 'image'), thumb (CSS background for an image tile), title (HTML), mono, one,
 *  meta, size, pin, sel, h (148 with two lines of title, 118 with one). */
function drawnRow(o) {
  const e = document.createElement('div');
  e.className = `row h${o.h || 148}${o.sel ? ' sel' : ''}`;
  const tile = o.tile === 'image'
    ? `<div class="tile image" style="background-image:${o.thumb || 'none'}"></div>`
    : `<div class="tile ${o.tile}">${ROW_GLYPH[o.tile]}</div>`;
  e.innerHTML = `<div class="num">${o.n == null ? '' : o.n}</div>${tile}`
    + `<div class="body"><div class="title${o.mono ? ' mono' : ''}${o.one ? ' one' : ''}">${o.title}</div><div class="meta">${o.meta}</div></div>`
    + (o.pin ? `<div class="pin">${ROW_GLYPH.pin}</div>` : '')
    + (o.size ? `<div class="size">${o.size}</div>` : '');
  return e;
}
