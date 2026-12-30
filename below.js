// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// "What else it does": the groups open one at a time, their choices are tabs, and one window shows what is chosen.
// The list, the sentences and the pictures are in the page. Nothing changes until the visitor picks something.
(() => {
  'use strict';
  const show = document.querySelector('.show');
  if (!show) return;
  const make = (tag, props = {}, ...inside) => { const node = Object.assign(document.createElement(tag), props); node.append(...inside); return node; };
  const groups = [...show.querySelectorAll('.group')].map(box => ({ box, list: box.querySelector('ul'), now: 0 }));

  // The window, made from the first picture
  const first = groups[0].box.querySelector('figure'), caption = first.querySelector('figcaption');
  const pane = make('div', { className: 'pane' }, first.querySelector('img'));
  const view = make('figure', { className: 'view', id: 'window' });
  view.setAttribute('role', 'tabpanel');
  view.append(pane, caption);
  first.remove();
  show.append(view);
  let front = pane.firstChild, open = groups[0], turn = 0;
  front.className = 'on';
  const live = CFPlaying(pane);

  const near = item => { if (item) Object.assign(new Image(), { onerror: () => drop(item), src: item.dataset.src }); };

  // The part a phone shows: what data-cut says, or the preview of the History window. A dialog stays whole.
  function dress(image, item) {
    const cut = item.dataset.cut || item.parentNode.dataset.cut;
    if (!cut && (image.naturalWidth || 1440) !== 1440) image.dataset.whole = '';
    const [x, y, w] = (cut || '.45 .165 .55').split(' ');
    image.alt = item.dataset.alt;
    for (const [key, value] of Object.entries({ x, y, w })) image.style.setProperty('--' + key, value);
  }

  function draw() {
    const item = open.items[open.now], mine = ++turn, { src } = item.dataset;
    caption.textContent = item.dataset.say || open.list.dataset.say;
    view.setAttribute('aria-labelledby', open.tabs[open.now].id);
    if (front.getAttribute('src') === src) return;
    near(open.items[open.now + 1]);
    live();
    const next = make('img', { decoding: 'async', src });
    // The old picture stays until the new one can be shown.
    next.decode().catch(() => drop(item)).then(() => {
      if (mine !== turn) return;
      dress(next, item);
      const old = front, sweep = item.parentNode.dataset.sweep !== undefined && old.dataset.list === open.list.id;
      front = next;
      next.dataset.list = open.list.id;
      pane.append(next);
      next.getBoundingClientRect();
      // Light and Dark: the new look comes over the old one behind a line of light, as in the opening.
      pane.classList.toggle('sweep', sweep);
      next.className = 'on'; old.alt = '';
      if (!sweep) old.className = '';
      live(item.dataset.live, next);
      setTimeout(() => { if (mine === turn) { pane.classList.remove('sweep'); for (const image of [...pane.querySelectorAll('img')]) if (image !== front) image.remove(); } }, sweep ? 850 : 500);
    });
  }

  function pick(group, i, focus) {
    group.now = i;
    group.tabs.forEach((tab, at) => { tab.setAttribute('aria-selected', at === i); tab.tabIndex = at === i ? 0 : -1; });
    if (focus) group.tabs[i].focus();
    if (group !== open) return;
    draw();
  }

  // A choice whose picture isn't there goes, and with the last one its group.
  function drop(item) {
    const group = groups.find(one => one.items.includes(item));
    if (!group || !navigator.onLine || groups.length < 2) return;
    const i = group.items.indexOf(item);
    group.items.splice(i, 1); group.tabs.splice(i, 1); item.remove();
    if (group.items.length >= (group.list.dataset.least || 1)) return pick(group, Math.min(group.now - (i < group.now), group.items.length - 1));
    group.box.remove();
    groups.splice(groups.indexOf(group), 1);
    if (group === open) unfold(groups[0]);
  }

  function unfold(group) {
    open = group;
    for (const other of groups) {
      const is = other === group;
      other.head.setAttribute('aria-expanded', is);
      other.head.setAttribute('aria-disabled', is);
      other.box.querySelector('.choices').hidden = !is;
    }
    pick(group, group.now);
  }

  groups.forEach((group, at) => {
    const title = group.box.querySelector('h3'), id = 'more-' + (at + 1);
    group.items = [...group.list.children];
    group.head = make('button', { type: 'button', textContent: title.textContent });
    group.head.setAttribute('aria-controls', id);
    title.replaceChildren(group.head);
    group.list.id = id;
    // One picture needs no choice.
    group.list.hidden = group.items.length < 2;
    group.list.setAttribute('role', 'tablist');
    group.list.setAttribute('aria-label', group.head.textContent);
    group.tabs = group.items.map((item, i) => {
      const tab = make('button', { type: 'button', id: `${id}-${i + 1}`, textContent: item.textContent });
      tab.setAttribute('role', 'tab');
      tab.setAttribute('aria-controls', 'window');
      item.setAttribute('role', 'presentation');
      item.replaceChildren(tab);
      tab.addEventListener('click', () => pick(group, group.tabs.indexOf(tab)));
      for (const kind of ['pointerenter', 'focus']) tab.addEventListener(kind, () => near(item));
      return tab;
    });
    group.head.addEventListener('click', () => { if (group !== open) unfold(group); });
    for (const kind of ['pointerenter', 'focus']) group.head.addEventListener(kind, () => near(group.items[group.now]));
    group.list.addEventListener('keydown', event => {
      const last = group.tabs.length - 1, to = { ArrowRight: group.now === last ? 0 : group.now + 1, ArrowLeft: group.now ? group.now - 1 : last, Home: 0, End: last }[event.key];
      if (to === undefined || event.metaKey || event.ctrlKey || event.altKey) return;
      event.preventDefault();
      pick(group, to, true);
    });
  });
  dress(front, groups[0].items[0]);
  for (const group of groups) { pick(group, 0); CFFrost(group.tabs); }
  unfold(groups[0]);
  // data-new: a picture that may not be there yet. The page asks for it before the visitor arrives.
  new IntersectionObserver((seen, watch) => {
    if (!seen.some(one => one.isIntersecting)) return;
    watch.disconnect();
    show.querySelectorAll('[data-new]').forEach(near);
  }, { rootMargin: '150%' }).observe(show);
})();
