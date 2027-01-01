// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
window.CFLater = (() => {
  'use strict';
  const known = {}, { dataset: worn } = document.documentElement;
  const script = src => new Promise((done, failed) => document.body.append(Object.assign(document.createElement('script'), { src, async: false, onload: done, onerror: failed })));
  return {
    scripts: group => known[group] ||= Promise.all([...document.querySelectorAll(`script[data-for=${group}]`)].filter(({ dataset: { only } }) => !only || only.split(' ').some(name => name === worn.style || group !== 'style' && name === worn.line)).map(({ dataset }) => script(dataset.src))),
    picture(image, priority = 'auto') {
      if (!image.getAttribute('src')) { image.fetchPriority = priority; image.src = image.dataset.src; }
      return image.decode().catch(() => {}).then(() => { image.dataset.here = 'yes'; });
    },
  };
})();
