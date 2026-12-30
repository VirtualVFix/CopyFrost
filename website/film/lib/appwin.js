// SPDX-License-Identifier: GPL-3.0-or-later
// The History window of the films, put together from the real pictures in shared/app. Nothing is painted
// into a picture: a state is a real picture, or a real picture with whole parts of other real pictures laid
// into it (a row, the preview, the footer). The numbers below are pixels of the pictures, 1440 x 1120.
// Run `node tools/rowlines.mjs ../shared/app/NAME.webp` when a picture is taken anew and compare.
'use strict';
const APPWIN = (() => {
  const W = 1440, H = 1120;
  const GROUND = 'rgb(31,34,42)';                       // the ground of a row that isn't selected
  const LIST = { x: 0, y: 202, w: 648, h: 848 };        // the list. Left of x 648, between the filters and the footer
  const PANE = { x: 648, y: 202, w: 792, h: 848 };      // the preview with its buttons
  const FOOT = { y: 1050, h: 70 };
  /* A row owns the 2 px line under it: the row at `top` with the height h fills top .. top + h. The line
     above a selected row is a little bluer, so a selected row is always cut together with the 2 px above it. */
  const load = src => { const i = new Image(); i.src = src; return i.decode().then(() => i); };
  const cv = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
  /** A copy of `base` with parts laid into it. A part: [picture, sx, sy, w, h, dx, dy]. */
  function compose(base, parts, w = W, h = H) {
    const c = cv(w, h), g = c.getContext('2d');
    if (base) g.drawImage(base, 0, 0);
    for (const [img, sx, sy, pw, ph, dx, dy] of parts) { g.clearRect(dx, dy, pw, ph); g.drawImage(img, sx, sy, pw, ph, dx, dy, pw, ph); }
    return c;
  }
  const cut = (img, x, y, w, h) => compose(null, [[img, x, y, w, h, 0, 0]], w, h);
  /** The mean colour of a part of a picture. */
  function mean(img, x, y, w, h) {
    const d = cut(img, x, y, w, h).getContext('2d').getImageData(0, 0, w, h).data, m = [0, 0, 0];
    for (let i = 0; i < d.length; i += 4) for (let c = 0; c < 3; c++) m[c] += d[i + c];
    return m.map(v => v / (w * h));
  }
  /** The ink of a label alone, for a ground of another colour. How much ink a pixel has (a) is read from where it
      lies between the ground it stood on and the ink of the label, which is the mean of the pixels farthest
      from that ground. What is kept of a pixel is its own colour less the ground's share of it, so a pixel that
      is all ink stays as it is in the picture. The left column and the last three have to be free of letters. */
  function inkOf(img, x, y, w, h) {
    const d = cut(img, x, y, w, h).getContext('2d').getImageData(0, 0, w, h).data, L = mean(img, x, y, 1, h), R = mean(img, x + w - 3, y, 3, h);
    const n = w * h, off = new Float32Array(n * 3), far = new Float32Array(n);
    for (let i = 0; i < n; i++) {
      const u = (i % w) / (w - 1);
      for (let c = 0; c < 3; c++) { const v = d[4 * i + c] - (L[c] + (R[c] - L[c]) * u); off[3 * i + c] = v; far[i] += v * v; }
    }
    const top = far.reduce((m, v) => Math.max(m, v), 0), dir = [0, 0, 0]; let k = 0;
    for (let i = 0; i < n; i++) if (far[i] >= 0.72 * top) { k++; for (let c = 0; c < 3; c++) dir[c] += off[3 * i + c]; }
    const len = dir.reduce((m, v) => m + (v / k) * (v / k), 0) || 1, a = new Float32Array(n), ink = new Float32Array(n * 3);
    for (let i = 0; i < n; i++) {
      const u = (i % w) / (w - 1);
      a[i] = Math.max(0, Math.min(1, ((off[3 * i] * dir[0] + off[3 * i + 1] * dir[1] + off[3 * i + 2] * dir[2]) / k / len - 0.03) / 0.97));
      for (let c = 0; c < 3; c++) ink[3 * i + c] = a[i] ? d[4 * i + c] - (1 - a[i]) * (L[c] + (R[c] - L[c]) * u) : 0;
    }
    return { w, h, a, ink };
  }
  /** Lays such ink on what is drawn in g, at dx, dy. */
  function lay(g, key, dx, dy) {
    const im = g.getImageData(dx, dy, key.w, key.h), d = im.data;
    for (let i = 0; i < key.w * key.h; i++) for (let c = 0; c < 3; c++) d[4 * i + c] = Math.round(key.ink[3 * i + c] + (1 - key.a[i]) * d[4 * i + c]);
    g.putImageData(im, dx, dy);
  }
  /** Takes a label away: each column of the box runs from the ground above the box to the ground below it.
      The two rows above and the two rows below have to be free of letters. */
  function erase(g, x, y, w, h) {
    const im = g.getImageData(x, y - 2, w, h + 4), d = im.data, at = (px, py, c) => d[4 * (py * w + px) + c];
    for (let px = 0; px < w; px++) for (let c = 0; c < 3; c++) {
      let top = 0, bot = 0, n = 0;
      for (let k = Math.max(0, px - 2); k <= Math.min(w - 1, px + 2); k++) { top += at(k, 0, c) + at(k, 1, c); bot += at(k, h + 2, c) + at(k, h + 3, c); n += 2; }
      for (let py = 0; py < h; py++) d[4 * ((py + 2) * w + px) + c] = Math.round(top / n + (bot - top) / n * (py + 0.5) / h);
    }
    g.putImageData(im, x, y - 2);
  }

  /* The long list of the pictures video, pdf, music and markdown-preview: one list at three scroll positions.
     v counts from the top of the row "Sunset sail.mp4". MV0 px of the row before it come first. */
  const MV0 = 11, MLEN = 1210;
  const M = { sunset: 0, casey: 118, harbor: 236, brief: 354, color: 472, key: 590, notes: 708, code: 856, proof: 974, tide: 1092, rowH: 118,
    atPdf: -11, atMusic: 362 };                         // v at the top of the list in pdf-dark and in music-dark

  /* Where the numbers of the rows 3 to 7 of history-dark stand: top of the row, middle of its number. */
  const NUMS = [[468, 518.5], [586, 636.5], [734, 783.5], [856, 906.5], [974, 1023.5]];
  /* The four counts that change when one item is added: text, font, ink, x and baseline, then the box that is
     covered with the ground beside it (x, y, w, h) and the column the ground is taken from. */
  const COUNTS = {
    all: ['18', '500 24px system-ui', '#48a6fa', 253, 162.5, 250, 142, 31, 25, 246],
    proxies: ['2', '400 24px system-ui', '#b2b5be', 410.5, 162.5, 408, 142, 16, 25, 404],
    images: ['2', '400 24px system-ui', '#b2b5be', 784.5, 162.5, 782, 142, 16, 25, 778],
    items: ['18', '400 23px system-ui', '#9a9da7', 1196.5, 1093.5, 1193, 1074, 33, 24, 1189],
  };

  async function build(path) {
    const names = ['photo', 'history', 'history-search', 'code-json', 'set-docs', 'video', 'pdf', 'music', 'markdown-preview', 'link', 'history-expiry'];
    const P = {}; await Promise.all(names.map(async n => { P[n] = await load(`${path}${n}-dark.webp`); }));
    await Promise.all([['light', 'history-light'], ['photoLight', 'photo-light']].map(async ([k, n]) => { P[k] = await load(`${path}${n}.webp`); }));
    const S = { P, missing: [] };
    // The pictures with the item replaced by the tidy JSON. One that isn't there yet is replaced by the picture
    // with the old item, and its name is put into S.missing, so nobody takes such a frame for final.
    const later = async (key, name, instead) => { P[key] = await load(`${path}${name}.webp`).catch(() => { S.missing.push(name); return instead; }); };
    await Promise.all([later('jsonTidy', 'json-tidy-dark', P['code-json']), later('tidy', 'tidy-history-dark', P.history)]);
    // At rest: the photo is selected. The row of filters and the list from row 5 down come from history-dark,
    // which is the newer picture of the same list (it has "Proxies" and the badge of "Harbor cut.mp4").
    S.base = compose(P.photo, [[P.history, 0, 120, W, 78, 0, 120], [P.history, 0, 734, 648, 316, 0, 734]]);
    // The same in Light, put together the same way from the two light pictures.
    S.baseLight = compose(P.photoLight, [[P.light, 0, 120, W, 78, 0, 120], [P.light, 0, 734, 648, 316, 0, 734]]);
    S.hist = cut(P.history, 0, 0, W, H);
    S.search = cut(P['history-search'], 0, 0, W, H);
    S.docs = cut(P['set-docs'], 0, 0, W, H);
    // The JSON of row 3 selected: row 2 not selected (history-dark) under a plain line, row 3 as the selected
    // JSON row of code-json-dark under the line that stands above a selected row, and its preview and footer.
    const jsonOf = J => compose(S.base, [
      [P.history, 0, 350, 648, 118, 0, 350], [P.history, 0, 584, 648, 2, 0, 348],
      [P.pdf, 0, 565, 648, 2, 0, 466], [J, 0, 202, 648, 118, 0, 468],
      [J, PANE.x, PANE.y, PANE.w, PANE.h, PANE.x, PANE.y],
      [J, 0, FOOT.y, W, FOOT.h, 0, FOOT.y], [S.base, 1100, 1052, 200, 68, 1100, 1052],
    ]);
    S.json = jsonOf(P['code-json']);
    // The same after "Replace stored item": the row and the preview show the tidy JSON (json-tidy-dark), and
    // the list as it stands from then on, with the tidy item in row 3 (tidy-history-dark).
    S.jsonT = jsonOf(P.jsonTidy);
    S.histT = cut(P.tidy, 0, 0, W, H);
    // The long list, no row selected.
    const k = v => v + MV0;
    S.mlist = compose(null, [
      [P.pdf, 0, 202, 648, 365, 0, 0],                                   // the end of the row before, "Sunset sail.mp4", "Casey Rivers", "Harbor.jpg"
      [P.video, 0, 919, 648, 120, 0, k(M.brief - 2)],                     // "Brief.pdf", not selected
      [P.music, 0, 312, 648, 620, 0, k(M.color)],                         // the color, the key, the notes, the code, "Print proof.pdf"
      [P['markdown-preview'], 0, 934, 648, 116, 0, k(M.tide - 2)],        // "Low Tide.wav", not selected: 114 px of it are in the picture
      [P['markdown-preview'], 0, 932, 648, 4, 0, k(M.tide + 114)],        // its last 4 px are those of the row above it
    ], 648, MV0 + MLEN);
    S.selSunset = cut(P.video, 0, 565, 648, 120);                         // lies at v = M.sunset - 2
    S.selTide = cut(P.music, 0, 930, 648, 120);                           // lies at v = M.tide - 2
    S.paneVideo = cut(P.video, PANE.x, PANE.y, PANE.w, PANE.h);
    S.paneSound = cut(P.music, PANE.x, PANE.y, PANE.w, PANE.h);
    S.selNotes = cut(P['markdown-preview'], 0, 550, 648, 150);            // lies at v = M.notes - 2
    S.paneNote = cut(P['markdown-preview'], PANE.x, PANE.y, PANE.w, PANE.h);
    S.footM = compose(null, [[P.video, 0, FOOT.y, W, FOOT.h, 0, 0], [P.history, 1100, 1052, 200, 68, 1100, 2]], W, FOOT.h);
    /* The key as the selected row, with the preview of a protected item. Both come from history-expiry-dark, where
       a key is selected (row 4, with the 2 px above it, and the preview beside it). Three things are set anew, so
       that it is the key of the long list: the number of the row is covered with the ground beside it (the long
       list has none), the title is the "...nly" of the key's own row, and the label is the one the key has at
       that moment. A selected row shows the label alone, without "Protected", as row 4 does.
       S.selKey[i] lies at v = M.key - 2. i 0: left 7 min, 1: left 2 min, 2: left 36 sec. */
    const E = P['history-expiry'], kt = 312 + M.key - M.color;             // the top of the key's row in music-dark
    const title = inkOf(P.music, 144, kt + 22, 220, 36);
    const labels = [inkOf(P.music, 279, kt + 64, 166, 34), inkOf(E, 279, 738, 166, 34), inkOf(E, 279, 856, 166, 34)];
    S.selKey = labels.map(label => {
      const c = cut(E, 0, 554, 648, 120), g = c.getContext('2d');
      g.drawImage(E, 56, 594, 2, 26, 28, 40, 26, 26);
      erase(g, 144, 24, 220, 36); lay(g, title, 144, 24);
      erase(g, 144, 64, 170, 36); lay(g, label, 145, 66);
      return c;
    });
    S.paneKey = labels.map(label => {
      const c = cut(E, PANE.x, PANE.y, PANE.w, PANE.h), g = c.getContext('2d');
      erase(g, 380, 66, 172, 29); lay(g, label, 383, 66);
      return c;
    });
    // The filters when no secret is left: "Secrets" is gone and "Personal" stands in its place, as in link-dark.
    S.chipsAfter = cut(P.link, 1050, 120, 247, 78);
    // The rows 3 to 7 with the numbers 4 to 8, for the list that has one new row above them.
    const rowsNew = src => {
      const c = cut(src, 0, 468, 648, 582), x = c.getContext('2d'); x.font = '500 23px system-ui'; x.textAlign = 'center'; x.textBaseline = 'alphabetic';
      NUMS.forEach(([, mid], i) => { const cy = mid - 468; x.drawImage(src, 21, mid - 17, 2, 34, 24, cy - 17, 34, 34); x.fillStyle = '#a3a6b0'; x.fillText(String(i + 4), 41, cy + 8.5); });
      return c;
    };
    S.rowsNew = rowsNew(P.history); S.rowsNewT = rowsNew(P.tidy);
    return S;
  }
  /* The states only the film uses. `S` comes from build(). */
  async function buildFilm(path, S) {
    const P = S.P;
    P['edit-markdown'] = await load(`${path}edit-markdown-dark.webp`);
    // In the film the item is replaced before any of these views comes, so each is the picture with the tidy JSON.
    // One that isn't there yet is replaced by the picture with the old item, and its name is put into S.missing.
    const tidy = async name => cut(await load(`${path}tidy-${name}.webp`).catch(() => { S.missing.push(`tidy-${name}`); return load(`${path}${name}.webp`); }), 0, 0, W, H);
    [S.data, S.light, S.de, S.ja] = await Promise.all(['set-data-dark', 'history-light', 'history-de-dark', 'history-ja-dark'].map(tidy));
    S.selBrief = cut(P.pdf, 0, 565, 648, 120);                            // lies at v = M.brief - 2
    S.panePdf = cut(P.pdf, PANE.x, PANE.y, PANE.w, PANE.h);
    S.paneEdit = cut(P['edit-markdown'], PANE.x, PANE.y, PANE.w, PANE.h);
    S.footEdit = cut(P['edit-markdown'], 0, FOOT.y, W, FOOT.h);
    S.topEdit = cut(P['edit-markdown'], 1200, 30, 150, 54);                // while a note is edited the search field has no "⌘F" and the options are pale
    return S;
  }
  /* The title of the note "Studio notes" in its three places, for an edit that writes one word of it anew: in the
     editor, in the preview and in the selected row. x and base are pixels of the pictures, found with
     tools/fitline.mjs. box is the room of the letters that are taken away: x, y, w, h. */
  const TITLE = {
    editor: { font: '400 27px system-ui', sp: '0.6px', lead: '# ', x: 677.5, base: 469.5, ink: 'rgb(244,246,250)', box: [699, 446, 164, 30] },
    preview: { font: '600 39.5px system-ui', sp: '0.6px', lead: '', x: 682, base: 485.5, ink: 'rgb(246,248,250)', box: [680, 454, 238, 36] },
    row: { font: '400 27px system-ui', sp: '0.6px', lead: '# ', x: 147.5, base: 599.5, ink: 'rgb(243,249,254)', box: [169, 576, 184, 30] },
  };
  const SAVE = [1200, 970, 216, 60], UNDO = [686, 352, 34, 34];
  /** Writes the text after the lead of a title of TITLE into g, whose left top corner is at ox, oy of the picture.
      Returns where the text begins, and a function for where a part of it ends. */
  function writeTitle(g, place, text, ox, oy) {
    const F = TITLE[place], set = act => { g.save(); g.font = F.font; g.letterSpacing = F.sp; g.textBaseline = 'alphabetic'; g.fillStyle = F.ink; const r = act(); g.restore(); return r; };
    const wide = part => set(() => g.measureText(part).width), x = F.x - ox + wide(F.lead);
    set(() => g.fillText(text, x, F.base - oy));
    return { x, end: part => x + wide(part) };
  }
  /** The states of the note while its title is edited. now: the title after it. S comes from build(). */
  async function buildEdit(path, S, now) {
    const E = await load(`${path}edit-markdown-dark.webp`), N = S.P['markdown-preview'];
    const bare = (img, x, y, w, h, place) => { const c = cut(img, x, y, w, h), [bx, by, bw, bh] = TITLE[place].box; erase(c.getContext('2d'), bx - x, by - y, bw, bh); return c; };
    S.paneEdit = cut(E, PANE.x, PANE.y, PANE.w, PANE.h);
    S.paneWrite = bare(E, PANE.x, PANE.y, PANE.w, PANE.h, 'editor');       // the same without the title
    S.footEdit = cut(E, 0, FOOT.y, W, FOOT.h);
    S.topEdit = cut(E, 1200, 30, 150, 54);                                // while a note is edited the search field has no "⌘F" and the options are pale
    // Save changes and Undo are pale until something is written. Pale is half of the control over its ground, so
    // the full one is the pixel with twice its distance from the ground.
    const full = ([x, y, w, h], k) => {
      const c = cut(E, x, y, w, h), g = c.getContext('2d'), im = g.getImageData(0, 0, w, h), d = im.data;
      for (let i = 0; i < d.length; i += 4) { const row = 4 * w * Math.floor(i / 4 / w); for (let n = 0; n < 3; n++) if (i > row) d[i + n] = d[row + n] + k * (d[i + n] - d[row + n]); }
      g.putImageData(im, 0, 0); return { c, x: x - PANE.x, y: y - PANE.y };
    };
    S.ready = [full(SAVE, 2), full(UNDO, 2.4)];
    S.paneNoteNew = bare(N, PANE.x, PANE.y, PANE.w, PANE.h, 'preview'); writeTitle(S.paneNoteNew.getContext('2d'), 'preview', now, PANE.x, PANE.y);
    S.selNotesNew = bare(N, 0, 550, 648, 150, 'row'); writeTitle(S.selNotesNew.getContext('2d'), 'row', now + ' A', 0, 550);
    return S;
  }
  /** Writes one of the counts of COUNTS over the old number. src is the picture the ground comes from. */
  function count(g, src, name, alpha = 1) {
    if (alpha <= 0.001) return;
    const [text, font, ink, tx, ty, rx, ry, rw, rh, sx] = COUNTS[name];
    g.save(); g.globalAlpha = alpha; g.drawImage(src, sx, ry, 2, rh, rx, ry, rw, rh);
    g.font = font; g.fillStyle = ink; g.textAlign = 'left'; g.textBaseline = 'alphabetic'; g.letterSpacing = '0.4px'; g.fillText(text, tx, ty); g.restore();
  }
  /** Lays a state over what is drawn in g, from the left edge up to a leaning line of light. e runs from 0 to 1
      while the line crosses the window. This is how the window changes between Light and Dark. */
  function sweep(g, img, e) {
    if (e <= 0) return;
    const px = -200 + (W + 400) * e, lean = 150;
    g.save(); g.beginPath(); g.moveTo(-10, 0); g.lineTo(px + lean, 0); g.lineTo(px - lean, H); g.lineTo(-10, H); g.closePath(); g.clip(); g.drawImage(img, 0, 0); g.restore();
    if (e >= 1) return;
    g.save(); g.globalCompositeOperation = 'source-atop'; g.transform(1, 0, -2 * lean / H, 1, lean, 0);
    const gr = g.createLinearGradient(px - 12, 0, px + 70, 0);
    gr.addColorStop(0, 'rgba(255,255,255,0)'); gr.addColorStop(0.14, 'rgba(255,255,255,.9)'); gr.addColorStop(0.2, 'rgba(200,230,255,.5)'); gr.addColorStop(1, 'rgba(200,230,255,0)');
    g.fillStyle = gr; g.fillRect(px - 12, 0, 82, H); g.restore();
  }
  return { W, H, GROUND, LIST, PANE, FOOT, M, MV0, MLEN, NUMS, build, buildFilm, buildEdit, writeTitle, compose, cut, cv, load, count, sweep };
})();
