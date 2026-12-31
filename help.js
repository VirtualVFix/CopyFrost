// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
(() => {
  'use strict';
  const box = document.querySelector('.contents'), links = [...box.querySelectorAll('a')];
  const heads = links.map(link => document.getElementById(decodeURIComponent(link.hash.slice(1))));
  for (const head of heads) {
    const found = /^\d+\.\s+/.exec(head.firstChild.data || '');
    if (!found) continue;
    head.firstChild.deleteData(0, found[0].length);
    const number = document.createElement('span');
    number.className = 'number';
    number.textContent = parseInt(found[0], 10) + ' ';
    head.prepend(number);
  }
  let now = -1;
  function mark() {
    const end = scrollY + innerHeight >= document.documentElement.scrollHeight - 2;
    const next = end ? heads.length - 1 : heads.findLastIndex(head => head.getBoundingClientRect().top < innerHeight * .35);
    if (next === now) return;
    links[now]?.removeAttribute('aria-current');
    now = next;
    const link = links[now];
    if (!link) return;
    link.setAttribute('aria-current', 'true');
    if (box.scrollHeight > box.clientHeight) box.scrollTop = link.offsetTop - box.clientHeight / 2;
  }
  addEventListener('scroll', mark, { passive: true });
  addEventListener('resize', mark);
  mark();
})();
