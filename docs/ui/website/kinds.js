// SPDX-License-Identifier: GPL-3.0-or-later
// A kind of ice from before (old/) for the line, the rows and the fox of today, so it can wear each style. Those files only draw, so
// where the ice begins and ends, and where water can drip from it, is read from the picture. And for deep snow, which has no ice of
// its own to draw (trail.js, stairs.js): the chosen ice, drawn below it.
const CFKinds = (() => {
  const { sheet, rnd } = CFSnow, NEAR = 6.5;

  // looks: what a file of old/ says. Afterwards it has what ice-looks.js has: draw(c, block) and dusk. glass: the night is seen through
  // this ice, so its faint points belong to it, too. The others melt so easily that in the style wet, where all rows melt a little
  // (water.js), their lower ones would drip as much as the first.
  function wrap(looks, kind, dusk, glass) {
    const paint = looks.draw, least = glass ? 12 : 90;
    looks.dusk = `rgb(4 18 56/${dusk})`;
    looks.draw = (c, block) => {
      const { x0, x1, y, down, open, pools } = block, age = pools && block.words && !glass ? block.age * 2 - .06 : block.age, e = open ? x1 + 12 : x1, left = x0 - 8, top = y - 14, wide = e + 8 - left, high = 14 + down + 22, fine = Math.max(1, c.getTransform().a);
      // On the line of the tour the plates are as wide as the scenes.
      const cells = [...document.querySelectorAll('.way li')], cuts = block.words ? undefined : cells.slice(1).map((li, i) => (li.offsetLeft + cells[i].offsetLeft + cells[i].offsetWidth) / 2 + x0 + 10);
      const pic = sheet(wide, high, fine, g => { g.translate(-left, -top); paint(kind, g, { ...block, age, cuts }); }), g = pic.getContext('2d'), { width, height, data } = g.getImageData(0, 0, pic.width, pic.height);
      const solid = (px, py) => data[(py * width + px) * 4 + 3] > least, mid = Math.round((y + NEAR + 2 - top) * fine), ups = [], lows = []; g.setTransform(1, 0, 0, 1, 0, 0);
      for (let px = 0; px < width; px++) {
        let a = mid, b = mid; if (!solid(px, mid)) { ups.push(y + 2); lows.push(y + NEAR + 2); continue; }
        while (a > 0 && solid(px, a - 1)) a--; while (b < height - 1 && solid(px, b + 1)) b++;
        ups.push(top + a / fine); lows.push(top + b / fine);
        // The drop that falls from an icicle was painted. Real water brings its own.
        if (pools) g.clearRect(px, b + 2, 1, height);
      }
      c.drawImage(pic, left, top, pic.width / fine, pic.height / fine);
      const at = (list, x) => list[Math.min(width - 1, Math.max(0, Math.round((x - left) * fine)))], up = x => at(ups, x), lip = x => Math.max(up(x) + 2, Math.min(y + NEAR, at(lows, x) - 1)), tips = [];
      for (let x = x0 + 3; x < e - 3; x++) { const own = at(lows, x); if (own > y + down + (down > 20 ? 3 : .6) && own > at(lows, x - 1) && own >= at(lows, x + 1) && !(tips.at(-1)?.[0] > x - 4)) tips.push([x, own]); }
      // A kind without puddles gets some.
      if (pools && !pools[0]) { const r = i => rnd(i + x0 * 1.7 + y * 3.1); for (let x = x0 + 20 + r(96) * 30, i = 0; x < e - 24; x += 42 + r(++i + 97) * 76) pools.push([x, 7 + r(i + 98) * 11]); }
      return { up, lip, tips, e };
    };
  }

  // The ice below deep snow. Both are drawn again when the size changes, as what lies on them.
  function under(way, list) {
    const bed = (box, name, put, first) => {
      const canvas = Object.assign(document.createElement('canvas'), { className: name }), sharp = Math.min(3, devicePixelRatio || 1); box[first ? 'prepend' : 'append'](canvas);
      new ResizeObserver(() => put((left, top, w, h) => { Object.assign(canvas.style, { left: -left + 'px', top: -top + 'px', width: w + 'px', height: h + 'px' }); canvas.width = Math.ceil(w * sharp); canvas.height = Math.ceil(h * sharp); const c = canvas.getContext('2d'); c.setTransform(sharp, 0, 0, sharp, left * sharp, top * sharp); return c; })).observe(box);
    };
    if (way) bed(way, 'trail', size => { const w = way.clientWidth; CFLooks.draw(size(18, 34, w + 36, 54), { x0: -10, x1: w + 7, y: 0, down: w > 484 ? 13.4 : 9.4 }); }, true);
    if (list) {
      list.classList.add('bare');
      bed(list, 'bed', size => {
        const screen = document.documentElement.clientWidth - list.getBoundingClientRect().left, rows = [...list.querySelectorAll(':scope>div')];
        const blocks = rows.map((box, i) => ({ x0: box.offsetLeft, x1: Math.min(box.offsetLeft + box.offsetWidth, screen + 20), y: box.offsetTop + box.clientTop, down: box.offsetHeight - box.clientTop - (i ? 0 : 16), wet: !i, open: box.offsetLeft + box.offsetWidth > screen, age: i / (rows.length - 1), words: [...box.children].map(word => [word.offsetLeft, word.offsetLeft + word.offsetWidth]) }));
        const c = size(8, 16, Math.max(...blocks.map(b => b.x1)) + 14, list.clientHeight + 24); for (const block of blocks) CFLooks.draw(c, block);
      });
    }
  }
  return { wrap, under };
})();
