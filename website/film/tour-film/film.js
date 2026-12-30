// SPDX-License-Identifier: GPL-3.0-or-later
// The part of the film look that needs a script. capture.mjs puts it into the page with film.css.
// It breaks the headlines into two lines, adds the small second lines, and draws the last card.
(() => {
  'use strict';
  const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
  let words = {}, plan = null, card = null, parts = [], frost = '', light = null, shine = null;
  // The page writes a headline as one line, and the scene Paste writes it again when its switch turns.
  function lines(head, wanted) {
    if (!head || head.textContent === head.dataset.film) return;
    const flat = head.textContent.replace(/\s+/g, ' ').trim();
    const text = wanted && (head.dataset.film === undefined || wanted.replace(/\n/g, ' ') === flat) ? wanted : flat.replace(/^(.*?[.!?]) /, '$1\n');
    head.textContent = '';
    text.split('\n').forEach((line, i) => { if (i) head.append(document.createElement('br')); head.append(line); });
    head.dataset.film = head.textContent;
  }
  const heads = () => { for (const [id, text] of Object.entries(words)) if (id !== 'look') lines(document.querySelector(id === 'top' ? '#top h1 span' : `#${id} h2`), text); };

  // Light or Dark: a copy of the window in the colours of Light lies over it, up to a leaning line of light.
  // It's a copy of what the page shows at that moment, so both have the same rows at the same places.
  function look(sec) {
    const real = document.querySelector('.face'), glass = document.querySelector('.glass'), { sweep } = plan.look;
    const over = at => smooth(at - sweep / 2, at + sweep / 2, sec), on = over(plan.look.light), off = over(plan.look.dark);
    if (on <= 0 || off >= 1) { light?.remove(); shine?.remove(); light = shine = null; return; }
    if (!light) {
      light = real.cloneNode(true); light.classList.add('film-light');
      real.after(light);
      for (const part of ['.cf-list', '.cf-chips']) light.querySelector(part).scrollTop = real.querySelector(part).scrollTop;
      shine = Object.assign(document.createElement('i'), { className: 'film-shine' });
      glass.append(shine);
    }
    // The line leans to the right at the top. Light grows behind the first one and gives way behind the second.
    const at = -14 + 128 * (off > 0 ? off : on), top = at + 9, foot = at - 9;
    light.style.clipPath = off > 0 ? `polygon(${top}% 0, 130% 0, 130% 100%, ${foot}% 100%)` : `polygon(-30% 0, ${top}% 0, ${foot}% 100%, -30% 100%)`;
    shine.style.opacity = (on < 1 || off > 0) ? 1 : 0;
    shine.style.left = at + '%';
  }

  window.tourFilm = {
    setup(given) {
      plan = given; words = plan.words;
      heads();
      for (const [id, text] of Object.entries(plan.notes)) {
        const note = Object.assign(document.createElement('p'), { className: 'film-note', textContent: text });
        document.querySelector(`#${id} h2`).after(note);
      }
      card = Object.assign(document.createElement('div'), { id: 'film-card' });
      parts = ['icon', 'name', 'words', 'credit'].map(name => {
        const part = Object.assign(document.createElement('div'), { className: name, textContent: { name: plan.card.name, words: plan.card.line, credit: plan.card.credit }[name] || '' });
        card.append(part);
        return part;
      });
      document.body.append(card);
      // The page measures its words to place the window, the keys and the ice.
      dispatchEvent(new Event('resize'));
    },
    // The words that stand on the screen now, lines parted by a line break: the headline and its small line, or the last card.
    words(id, end) {
      const read = part => [...part.childNodes].map(node => node.nodeName === 'BR' ? '\n' : node.textContent).join('').trim();
      if (end >= 0) return +parts[1].style.opacity > 0.5 ? plan.card.name + '\n' + plan.card.line : '';
      const say = document.querySelector(`#${id === 'look' ? plan.look.scene : id} .say`);
      if (!say || getComputedStyle(say).opacity < 0.5) return '';
      const head = say.querySelector(id === 'top' ? 'h1 span' : 'h2'), note = say.querySelector('.film-note');
      return read(head) + (note ? '\n(' + note.textContent + ')' : '');
    },
    // id: the scene. end: seconds since the last card began, below 0 before it.
    frame(id, end, sec = 0, last = 9) {
      document.documentElement.dataset.film = id;
      heads();
      if (light || id === 'look') look(id === 'look' ? sec : 99);
      // The scene Four ways is filmed twice. Its words go at the end, and the second time others come.
      const scene = id === 'look' ? plan.look.scene : id, say = document.querySelector(`#${scene} .say`);
      if (id === 'look' && !say.dataset.look) {
        const head = say.querySelector('h2');
        say.dataset.look = 'on'; head.innerHTML = words.look.replace('\n', '<br>'); head.dataset.film = head.textContent;
      }
      const seen = id === 'look' ? smooth(plan.look.words, plan.look.words + 0.3, sec) * smooth(0, 0.2, last) : id === plan.look.scene ? smooth(0, 0.3, last) : 1;
      // From then on the page's own fade has no say in it, or the words would come twice.
      const theirs = document.querySelector(`#${plan.look.scene} .say`);
      if (theirs.dataset.look && id !== 'look') theirs.style.setProperty('opacity', '0', 'important');
      // The frost that sweeps over the window when the view changes is an animation, and the film clock holds it.
      // Chromium doesn't always draw what a held animation says, so its value is set as plain style, which it draws.
      const rime = document.querySelector('.win .rime');
      if (rime.style.getPropertyPriority('opacity')) rime.style.opacity = frost; else frost = rime.style.opacity;
      if (rime.getAnimations().length) rime.style.setProperty('opacity', getComputedStyle(rime).opacity, 'important');
      // The scene leaves, the night and the fox stay.
      // The words go first and without the page's own fade, so they are gone before the name comes.
      [[document.querySelector('.live'), 0.4], [document.querySelector('.mast'), 0.4], [say, 0.3]].forEach(([part, over]) => {
        const out = end < 0 ? 0 : smooth(0, over, end);
        part.style.transition = end < 0 ? '' : 'none';
        if (part === say && (seen < 1 || id === 'look')) { part.style.transition = 'none'; part.style.opacity = seen.toFixed(3); return; }
        part.style.opacity = out ? (1 - out).toFixed(3) : '';
      });
      const [icon, name, line, credit] = parts, grow = smooth(0.1, 0.9, end);
      icon.style.opacity = smooth(0.1, 0.6, end).toFixed(3);
      icon.style.transform = `scale(${(0.75 * (0.9 + 0.1 * (1 - (1 - grow) ** 2))).toFixed(4)})`;
      [[name, 0.35], [line, 0.5], [credit, 0.65]].forEach(([part, from]) => {
        const a = smooth(from, from + 0.35, end);
        part.style.opacity = a.toFixed(3); part.style.transform = `translateY(${(10 * (1 - a)).toFixed(2)}px)`;
      });
    },
  };
})();
