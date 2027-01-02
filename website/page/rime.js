// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Frost on the buttons, as on a window in winter. It creeps in from two corners, and it melts first where the pointer or the finger is.
// The ferns are the ones that grow along the line of scenes. CFRime is the frost of one button: Play and Pause motion
// freeze while the tour or the loop rests. CFFrost freezes all other buttons, each when the visitor can see it.
// In the style wet nothing freezes: the buttons mist over (dew.js). They still get cold and warm, and the fox feels it. When that season
// comes, the frost melts, and after it, it grows again.
const CFRime = (button, source) => {
  const canvas = document.createElement('canvas'), ctx = canvas.getContext('2d', { willReadFrequently: true }), art = new Image();
  const GROW = 2.6, MELT = 1.25, SOFT = .16, calm = matchMedia('(prefers-reduced-motion: reduce)');
  // after: ms. One button freezes after the other, because the first ferns of each are much work, and the picture of them comes for all at once.
  const wet = () => document.documentElement.dataset.style === 'wet', after = calm.matches ? 0 : 60 * ((CFRime.many = (CFRime.many || 0) + 1) % 8);
  // frozen: the button is cold. icy: so there's frost on it, or it's just coming.
  let icy = false, w = 0, h = 0, size = 0, thick, grows, holds, melts, touch = null, warmth = null, now, picture, frozen = false, from = 0, frame = 0;
  const soft = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
  const grain = (x, y) => { const n = Math.sin(x * 12.99 + y * 78.23) * 43758.55; return n - Math.floor(n); };

  function make() {
    const sharp = Math.min(2, devicePixelRatio || 1), wide = Math.round(button.offsetWidth * sharp), high = Math.round(button.offsetHeight * sharp);
    // On a slow line the size of the picture is known long before its ferns are here. A half picture would stay on the button.
    if (!wide || !art.complete || !art.naturalWidth) return false;
    if (wide === w && high === h) return true;
    canvas.width = w = wide; canvas.height = h = high; size = w * h;
    // One fern from the upper left of the picture, one from the lower right. They meet behind the word.
    const part = Math.max(w * .6, h / .53), tall = part * .53;
    ctx.globalCompositeOperation = 'lighten';
    ctx.drawImage(art, 0, 0, 690, 366, 0, 0, part, tall);
    ctx.drawImage(art, 830, 592, 755, 400, w - part, h - tall, part, tall);
    let pixels;
    // opened from the disk: the button stays clear
    try { pixels = ctx.getImageData(0, 0, w, h).data; } catch { w = 0; return false; }
    ctx.globalCompositeOperation = 'source-over';
    [thick, grows, holds, melts] = [0, 0, 0, 0].map(() => new Float32Array(size));
    now = new Float32Array(size).fill(now && icy ? 1 : 0); picture = ctx.createImageData(w, h);
    for (let y = 0, i = 0; y < h; y++) for (let x = 0; x < w; x++, i++) {
      const u = x / w, v = y / h, fern = soft(48, 205, pixels[i * 4 + 1]), some = grain(x, y);
      const edge = Math.min(x, y, w - x, h - y) / h, middle = Math.hypot((u - .5) * 2, (v - .5) * .9);
      // The word stays easy to read: the frost behind it is thin.
      thick[i] = (fern * .95 + (1 - fern) * (.1 + .34 * soft(.34, 0, edge)) * (.75 + some * .5)) * (.3 + .7 * soft(.45, .95, middle)) * (1 - .2 * soft(.44, .24, Math.abs(v - .5)));
      grows[i] = Math.min(Math.hypot(u, v * .3), Math.hypot(1 - u, (1 - v) * .3)) * 1.3 + (1 - fern) * .2 + some * .05;
      holds[i] = fern * .16 + some * .07;
    }
    spread();
    return true;
  }
  // When each point melts: the further away from the warmth, the later. Thick frost holds longer.
  function spread() {
    const sharp = w / button.offsetWidth, [x0, y0] = warmth ? warmth.map(at => at * sharp) : [w / 2, h / 2], far = Math.hypot(Math.max(x0, w - x0), Math.max(y0, h - y0));
    for (let y = 0, i = 0; y < h; y++) for (let x = 0; x < w; x++, i++) melts[i] = Math.hypot(x - x0, y - y0) / far * .72 + holds[i];
  }
  function draw(time) {
    frame = 0;
    if (!make()) return;
    from ||= time;
    const t = calm.matches ? 1 : (time - from) / 1000 / (icy ? GROW : MELT), reach = t * (1 + SOFT), data = picture.data;
    for (let i = 0, k = 0; i < size; i++, k += 4) {
      const there = icy ? Math.max(now[i], soft(0, SOFT, reach - grows[i])) : Math.min(now[i], 1 - soft(0, SOFT, reach - melts[i]));
      now[i] = there;
      // Where it melts, the edge is wet and catches the light.
      const drips = icy ? 0 : there * (1 - there) * 1.1, a = Math.min(1, thick[i] * there + drips * .5), white = Math.min(1, thick[i] + drips);
      data[k] = 150 + 98 * white; data[k + 1] = 196 + 55 * white; data[k + 2] = 244 + 11 * white; data[k + 3] = 255 * a;
    }
    ctx.putImageData(picture, 0, 0);
    if (t < 1) frame = requestAnimationFrame(draw);
  }
  const go = () => { from = 0; if (!frame && art.onload) frame = requestAnimationFrame(draw); };
  const turn = () => { const is = frozen && !wet(); if (is !== icy) { icy = is; go(); } };
  const ferns = () => { if (art.onload || wet()) return; art.onload = () => { if (icy) setTimeout(go, after); }; art.src = source; button.prepend(canvas); };
  button.classList.add('rimed'); ferns();
  addEventListener('resize', go);
  document.addEventListener('season', () => { ferns(); if (wet() && icy) { warmth = null; if (w) spread(); } setTimeout(turn, after); });
  // Before the others hear of it, so the frost knows where the warmth is when it has to go. The keyboard has no place: it melts from the middle.
  for (const name of ['pointerenter', 'pointerdown', 'click']) button.addEventListener(name, event => { if (name === 'click' && !event.detail) return; const box = button.getBoundingClientRect(); touch = [event.clientX - box.left, event.clientY - box.top]; }, true);
  button.addEventListener('pointerleave', () => { touch = null; });
  return {
    // The small fox feels it (perch.js).
    set(on) {
      if (on === frozen) return;
      frozen = on;
      // The glow comes from there, too (.thaws in take.css).
      if (!on) { warmth = touch || [button.offsetWidth / 2, button.offsetHeight / 2]; if (w) spread(); button.style.setProperty('--warmth', warmth.map(at => at + 'px').join(' ')); }
      touch = null; turn(); button.dispatchEvent(new CustomEvent('rime', { bubbles: true, detail: on }));
    },
    // Clear at once, for a button that is out of sight. The next time it comes into view, it freezes again.
    clear() { frozen = icy = false; now?.fill(0); ctx.clearRect(0, 0, w, h); },
  };
};

// Buttons that stand together freeze one after the other. The pointer, a finger or the focus thaws one, and it freezes
// again some time after. The chosen tab stays clear. Whether a button can be seen is asked of the browser, not worked out,
// so it's the same on every screen: the whole button, with some of the page below it. The first one of the page and Top may stand at the
// lower end of the screen. Only the tour hides a button in place: the first screen stays behind the other scenes, and take.js gives a scene
// the class here while its words show.
const CFFrost = (() => {
  const FIRST = 650, NEXT = 80, AGAIN = 1700, FADE = 200, source = '../shared/art/ice-bloom-dark.webp', known = new Map();
  const hides = button => document.documentElement.classList.contains('moves') && button.closest('.scene:not(.here)');
  // Says if the button has just come into view.
  function see(button, after = FIRST) {
    const it = known.get(button), seen = it.whole && !hides(button);
    if (seen === it.seen) return false;
    it.seen = seen;
    clearTimeout(it.wait);
    if (seen) it.look(after); else it.wait = setTimeout(() => { it.rime.clear(); button.classList.remove('thaws'); }, FADE);
    return seen;
  }
  const watch = below => new IntersectionObserver(all => {
    let turn = 0;
    for (const { target, intersectionRatio: part } of all) { known.get(target).whole = part > .97; if (see(target, FIRST + NEXT * turn)) turn++; }
  }, { threshold: [0, .98], rootMargin: `0px 0px ${below} 0px` });
  const sight = watch('-7%'), corner = watch('0px');
  return buttons => buttons.forEach(button => {
    if (known.has(button)) return;
    const it = { whole: false, seen: false, warm: false, wait: 0, rime: CFRime(button, source), look(after) {
      if (!it.seen) return;
      clearTimeout(it.wait);
      if (it.warm || button.getAttribute('aria-selected') === 'true') { it.rime.set(false); button.classList.add('thaws'); return; }
      it.wait = setTimeout(() => { it.rime.set(true); button.classList.remove('thaws'); }, after);
    } };
    known.set(button, it);
    // The same as in snow-caps.js: only when the pointer and the focus of the keyboard are both gone, it freezes again.
    let over = false; const heat = on => event => { if (event.type.startsWith('pointer')) over = on; it.warm = over || button.matches(':focus-visible'); it.look(AGAIN); };
    for (const name of ['pointerenter', 'pointerdown', 'focus']) button.addEventListener(name, heat(true));
    for (const name of ['pointerleave', 'pointercancel', 'blur']) button.addEventListener(name, heat(false));
    new MutationObserver(() => it.look(AGAIN)).observe(button, { attributeFilter: ['aria-selected'] });
    const scene = button.closest('.scene');
    if (scene) new MutationObserver(() => see(button)).observe(scene, { attributeFilter: ['class'] });
    (button.matches('.to-top,.hero .store') ? corner : sight).observe(button);
  });
})();
CFFrost(document.querySelectorAll('.store,.go,.to-top,.show [role=tab]'));
