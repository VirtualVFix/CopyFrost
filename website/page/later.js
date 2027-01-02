// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// What the page can do without for a moment stands in it without being loaded: scripts of the type text/plain and pictures, with
// their address in data-src. take.js decides when each of them comes. Script tags are used, because a page that is opened from
// the disk may not ask for files in another way.
window.CFLater = (() => {
  'use strict';
  const known = {};
  // One that got lost on the way is asked for again the next time.
  // loose: it runs as soon as it's here, and no later one waits for it.
  const script = (src, loose) => known[src] ||= new Promise((done, failed) => document.body.append(Object.assign(document.createElement('script'), { src, async: loose, onload: done, onerror() { this.remove(); delete known[src]; failed(new Error(src)); } })));
  return {
    // The scripts of a group (data-for) load together and run in the order of the page, without those for other styles or lines (data-only).
    // The large ones of night and ice need no order, so a season that somebody turns to in the meantime doesn't wait for them.
    // What the buttons wear, the group style, belongs to the style alone. worn: what the page wears, or will wear in a moment (seasons.js).
    scripts: (group, worn = document.documentElement.dataset) => Promise.all([...document.querySelectorAll(`script[data-for=${group}]`)].filter(({ dataset: { only } }) => !only || only.split(' ').some(name => name === worn.style || group !== 'style' && name === worn.line)).map(({ dataset }) => script(dataset.src, /^(night|ice)$/.test(group)))),
    // Ends when the picture can be shown, or when it's sure that it never comes.
    picture(image, priority = 'auto') {
      if (!image.getAttribute('src')) { image.fetchPriority = priority; image.src = image.dataset.src; }
      return image.decode().catch(() => {}).then(() => { image.dataset.here = 'yes'; });
    },
  };
})();
