// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Draws the History window for the stage, after the real one, with made-up items. draw(state) always
// ends in a complete picture. What moves on the way there is decoration and can be cut off at any time.
window.CFWindow = (() => {
  'use strict';
  const icon = name => `<svg viewBox="0 0 24 24" aria-hidden="true"><use href="#i-${name}"/></svg>`;
  const escape = text => String(text).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

  const TEAM = 'Hey team. Pushed the fix for the rate-limiter retry storm.\n\nThe pull request is ready for review.\nhttps://example.org/review/42\n\nTODO: Send notes before EOD.';
  const ITEMS = {
    team: { type: 'text', title: 'Text snippet', app: 'Slack', age: 2, size: '156 B', pinned: true, text: TEAM },
    sail: { type: 'image', name: 'Evening sail.jpg', app: 'Preview', age: 4, size: '89 KB', kind: 'JPEG', note: '960 × 540 px', pinned: true, picture: 'img/evening-sail.webp' },
    shot: { type: 'image', name: 'Screenshot 2026-12-27 at 21.14.08.png', app: 'Screenshot watcher', age: -2, size: '214 KB', kind: 'PNG', note: '1144 × 736 px', keep: '23 hours', proxy: true, picture: 'img/aurora.svg' },
    key: { type: 'secret', app: '', text: 'api_key=EXAMPLE-NOT-A-REAL-KEY-456' },
    json: { type: 'data', title: 'JSON data', app: 'Xcode', age: 7, size: '82 B', text: '{"region":"west","timeout":30,"retry":{"limit":5,"delay":2},"enabled":true}' },
    prompt: { type: 'text', title: 'Text snippet', app: 'Notes', age: 9, size: '142 B', text: 'Prompt: Turn these field notes into a short release summary.\n\n## Context\n- Fix the retry loop\n- Add a status indicator\n\n## Format\nThree short lines' },
    harbor: { type: 'video', name: 'Harbor cut.mp4', app: 'Finder', age: 11, size: '323 KB', proxy: true, picture: 'img/evening-sail.webp' },
    clip: { type: 'code', title: 'Swift code', app: 'Xcode', age: 12, size: '117 B', text: 'struct Clip {\n    let title: String\n    let pinned: Bool\n}\n\nlet favorites = clips.filter { $0.pinned }' },
    paper: { type: 'link', title: 'Web link', app: 'Safari', age: 16, size: '58 B', text: 'https://example.org/paper%20study?utm_source=notes&v=4' },
    build: { type: 'text', title: 'Text snippet', app: 'Terminal', age: 18, size: '140 B', text: 'Build notes\n- Compiling the editor\n- Linking CopyFrost\n- Done, ready for review' },
    tide: { type: 'audio', name: 'Low Tide.wav', app: 'Music', age: 20, size: '1.5 MB' },
    coast: { type: 'file', name: 'Coastlines.pdf', app: 'Preview', age: 22, size: '264 KB', kind: 'PDF', pages: '2 pages', keep: '29 days', picture: 'img/brief-page.webp' },
    blue: { type: 'color', app: 'Figma', age: 24, size: '7 B', text: '#0A84FF' },
    launch: { type: 'file', name: 'Launch brief.key', app: 'Finder', age: 27, size: '18 MB' },
    lines: { type: 'text', app: 'Final Cut Pro', age: 30, size: '116 B', text: '1 00:00:02,400 --> 00:00:06,100 Welcome to the harbor' },
    place: { type: 'data', app: 'Numbers', age: 32, size: '43 B', text: 'Place Clips Harbor 14 Shore 9' },
    visit: { type: 'personal', app: 'Notes', age: 35, size: '41 B', text: 'Alex Winter, 14 Pier Road' },
    check: { type: 'text', app: 'ChatGPT', age: 38, size: '118 B', text: '# Review checklist A small helper for **pinned** clips. ~~~swift let' },
    fern: { type: 'image', name: 'Winter fern.jpg', app: 'Photos', age: 41, size: '212 KB', kind: 'JPEG', picture: 'img/winter-fern.webp' },
    lights: { type: 'image', name: 'Northern lights.jpg', app: 'Photos', age: 44, size: '186 KB', kind: 'JPEG', picture: 'img/northern-lights.webp' },
  };
  const BASE = ['team', 'sail', 'json', 'prompt', 'harbor', 'clip', 'paper', 'build', 'tide', 'coast', 'blue', 'key', 'launch', 'lines', 'place', 'visit', 'check', 'fern', 'lights'];
  // The filters of each set, in the order of the app. A filter with nothing to show is hidden.
  const type = name => key => ITEMS[key].type === name, among = (...keys) => key => keys.includes(key);
  const SETS = {
    Basic: { Proxies: key => ITEMS[key].proxy, Text: type('text'), Links: type('link'), Images: type('image'), Code: type('code'), Data: type('data'), Secrets: type('secret'),
      Personal: type('personal'), Files: type('file'), Colors: type('color'), Video: type('video'), Music: type('audio') },
    Code: { Code: type('code'), JSON: among('json'), Data: type('data'), Terminal: among('build'), 'Errors & traces': among('build'), Links: type('link') },
    Documents: { Documents: among('coast', 'launch', 'place'), PDFs: among('coast'), Presentations: among('launch'), Spreadsheets: among('place'), Markdown: among('prompt', 'check'), Files: type('file') },
  };
  // The menus of the Mac: [name, picture] or a line between them
  const MENUS = {
    sets: [['Basic', 'check'], ['Custom', 'sliders'], ['Code', 'code'], ['AI & prompts', 'star'], ['Documents', 'page'], ['Writing', 'pencil'], ['Data', 'braces'], ['Design', 'palette'], ['Video', 'camera'], ['Audio', 'notes'], ['Media', 'play'], null, ['All filters', '', true], ['Manage filters…', '']],
    transforms: ['Restore terminal layout', 'Color format…', 'Trim & collapse whitespace', 'Strip rich text (plain text)', 'Smart → straight quotes', 'JSON pretty-print', 'JSON minify', 'Base64 encode', 'Base64 decode', 'URL decode', null, ['All transforms…', undefined, true], 'Edit pinned transforms…', ['Switch set…', undefined, true]],
  };
  const PRETTY = ['{', '  "enabled": true,', '  "region": "west",', '  "retry": {', '    "delay": 2,', '    "limit": 5', '  },', '  "timeout": 30', '}'];

  const JSON_INK = /("(?:\\.|[^"\\])*")(?=\s*:)|("(?:\\.|[^"\\])*")|(-?\b\d+(?:\.\d+)?\b)|\b(true|false|null)\b|([[\]{}:,])/g;
  const CODE_INK = /(\/\/[^\n]*)|("(?:\\.|[^"\\])*")|\b(let|var|func|return|if|else|struct|for|in|true|false)\b|\b([A-Z]\w*)|\b([a-z]\w*)(?=\()|\b(\d+)\b|([[\]{}():.,=])/g;
  function ink(text, code) {
    const names = code ? ['c', 's', 'w', 'l', 'f', 'n', 'p'] : ['k', 's', 'n', 'l', 'p'];
    let out = '', end = 0;
    for (const m of text.matchAll(code ? CODE_INK : JSON_INK)) {
      out += escape(text.slice(end, m.index)) + `<span class="cf-${names[m.slice(1).findIndex(Boolean)]}">${escape(m[0])}</span>`;
      end = m.index + m[0].length;
    }
    return out + escape(text.slice(end));
  }

  const act = (picture, extra = '') => `<span class="cf-act ${extra}">${icon(picture)}</span>`;
  const button = (kind, inside) => `<span class="cf-btn" data-do="${kind}">${inside}</span>`;
  // With Paste into active app on, the app says Paste where it says Copy otherwise.
  const copy = paste => `<span class="cf-btn main" data-do="copy">${paste ? icon('return') + 'Paste' : icon('copy') + 'Copy'}</span>`, plain = paste => button('plain', paste ? 'Paste as text' : 'Copy as text');
  const WAND = `<span class="cf-btn wand" data-do="transform">${icon('wand')}Transform${icon('down')}</span>`;

  class Pane {
    constructor(root, layer) {
      root.classList.add('cf');
      layer.classList.add('cf-layer');
      this.layer = layer;
      root.innerHTML = '<div class="cf-top"></div><div class="cf-main"><div class="cf-list"></div><section class="cf-view"></section></div><div class="cf-foot"></div><div class="cf-strip"></div>';
      const q = name => root.querySelector('.cf-' + name);
      Object.assign(this, { root, top: q('top'), main: q('main'), list: q('list'), view: q('view'), foot: q('foot'), strip: q('strip'), rows: new Map(), was: {} });
      // A new row shines once. Left on, the light comes back each time the list does.
      for (const end of ['animationend', 'animationcancel']) this.list.addEventListener(end, e => { if (e.animationName === 'fresh') e.target.classList.remove('fresh'); });
      this.peek = document.createElement('div');
      this.peek.className = 'cf-peek';
      layer.innerHTML = '<div class="cf-menu" hidden></div><div class="cf-sheet" hidden></div>';
      [this.menu, this.sheet] = layer.children;
    }
    // Where a thing in the window is, so that the pointer finds it: the middle of it, in points of the window. right: how far to
    // the right in a button, a filter or an item of a menu.
    spot(name, right = .5) {
      const [kind, text] = name.split(':'), has = (root, selector) => [...root.querySelectorAll(selector)].find(el => !text || el.firstChild.textContent.trim() === text || el.dataset.name === text);
      const el = kind === 'row' ? this.rows.get(text) : kind === 'item' ? has(this.menu, '.cf-item') : kind === 'sheet' ? has(this.sheet, '.cf-btn') : kind === 'chip' ? has(this.top, '.cf-chip') : has(this.root, kind);
      if (!el?.offsetWidth) return null;
      const [x, y] = this.middle(el);
      return [x + (el.matches('.cf-btn,.cf-item,.cf-chip,.cf-set') ? (right - .5) * el.offsetWidth : 0), y];
    }
    middle(el) {
      let x = el.offsetWidth / 2, y = el.offsetHeight / 2;
      for (let at = el; at && at !== this.root && at !== this.layer; at = at.offsetParent) { x += at.offsetLeft; y += at.offsetTop; if (at.offsetParent) { x -= at.offsetParent.scrollLeft; y -= at.offsetParent.scrollTop; } }
      return [x, y];
    }
    // The thing under the pointer lights up, and it's pressed while the button is down. Menus and sheets cover the rest.
    // restless: the window is changing, so everything is measured again.
    touch(x, y, down, restless) {
      const top = [this.sheet, this.menu].find(el => !el.hidden) || this.root;
      if (!x) this.boxes = null;
      else if (restless || this.boxes?.top !== top) this.boxes = { top, all: [...top.querySelectorAll('.cf-row,.cf-set,.cf-chip,.cf-tool,.cf-act,.cf-btn,.cf-item')].map(el => [el, el.offsetWidth / 2, el.offsetHeight / 2, ...(el.offsetWidth ? this.middle(el) : [])]) };
      const hit = this.boxes?.all.findLast(([, w, h, mx, my]) => Math.abs(x - mx) < w && Math.abs(y - my) < h)?.[0];
      if (hit !== this.hot) this.hot?.classList.remove('over', 'down');
      this.hot = hit || null;
      this.hot?.classList.add('over');
      this.hot?.classList.toggle('down', down);
    }

    mark(html) {
      const word = this.state.query;
      return word ? html.replace(new RegExp(`(${escape(word)})(?![^<]*>)`, 'gi'), '<mark>$1</mark>') : html;
    }
    // Which items the search finds, and which of them the filter leaves
    found() {
      const { query, items } = this.state, word = query.toLowerCase();
      return items.filter(key => {
        const item = ITEMS[key], where = item.type === 'secret' ? item.app : [item.name, item.text, item.app].join(' ');
        return where.toLowerCase().includes(word);
      });
    }
    // An item as it is now, because two of them change on the way: one is edited, one is replaced by its transform.
    item(key) {
      const { edited, tidy } = this.state;
      return edited && key === 'team' ? { ...ITEMS.team, text: edited, size: '160 B' } : tidy && key === 'json' ? { ...ITEMS.json, text: PRETTY.join('\n'), size: '107 B' } : ITEMS[key];
    }
    left(tone = 'soon') { return `<span class="cf-left ${tone}">${icon('timer')}left ${this.state.left}</span>`; }

    tile(item) {
      const pictures = { code: 'code', link: 'link', secret: 'lock', personal: 'person', file: 'doc', audio: 'note' };
      const inner = item.type === 'text' ? 'T' : item.type === 'data' ? '{}' : item.type === 'video' ? icon('play') : !item.picture && pictures[item.type] ? icon(pictures[item.type]) : '';
      return `<span class="cf-tile ${item.type}${item.picture && item.type === 'file' ? ' pdf' : ''}"${item.picture ? ` style="background-image:url(${item.picture})"` : ''}>${inner}</span>`;
    }
    title(item, long = 160) {
      const mono = item.type === 'code' || item.type === 'data', hidden = item.type === 'secret';
      const text = hidden ? '•••••••••••••456' : (item.name || item.text).replace(/\s+/g, ' ').slice(0, mono ? 90 : long);
      const html = mono ? ink(text, item.type === 'code') : escape(text);
      return `<div class="cf-title${mono || item.name || hidden ? ' one' : ''}${mono ? ' mono' : ''}${item.type === 'link' ? ' url' : ''}${hidden ? ' dots' : ''}">${hidden ? html : this.mark(html)}</div>`;
    }
    // Minutes go by while the page scrolls, so every label grows older with the clock in the menu bar.
    minutes(item) { return Math.max(0, item.age + this.state.later); }
    age(item) { const m = this.minutes(item); return m ? m + ' min ago' : 'now'; }

    row(key, number) {
      const item = this.item(key), { sel, view, glow, paste } = this.state, on = key === sel, narrow = view !== 'side', secret = item.type === 'secret';
      const pin = item.pinned ? act('pin-on', 'pinned' + (glow ? ' lit' : '')) : act('pin');
      const acts = on ? `<span class="cf-acts">${act(secret ? 'eye' : 'shield')}${act(paste ? 'return' : 'copy')}${pin}${act('trash')}${narrow ? act('more') : ''}</span>`
        : item.pinned ? `<span class="cf-acts">${pin}</span>` : `<span class="cf-size">${secret ? '' : item.size}</span>`;
      const meta = secret ? `${on && !narrow ? 'Protect…' : 'Protected'}&ensp;·&ensp;${this.left(this.state.tone)}`
        : `${item.proxy ? `<span class="cf-proxy">${icon('folder')}Proxy</span>` : ''}<span class="cf-from">${this.mark(escape(item.app))}</span><span>&nbsp;·&nbsp;${this.age(item)}</span>`;
      return `<span class="cf-num">${number || ''}</span>${this.tile(item)}<div class="cf-text">${this.title(item)}<div class="cf-meta">${meta}</div></div>${acts}`;
    }

    body(item) {
      if (item.kind === 'PDF') return `<div class="cf-pdf"><div><img src="${item.picture}" alt=""></div><p>${icon('left')}<span>1 of 2</span>${icon('right')}<i></i>${icon('minus')}${icon('frame')}${icon('plus')}</p></div>`;
      if (item.type === 'data' || item.type === 'code') return `<pre class="cf-code">${this.mark(ink(item.text, item.type === 'code'))}</pre>`;
      if (item.type === 'link') return `<div class="cf-box">${escape(item.text)}</div>`;
      if (item.picture) return `<img class="cf-photo" src="${item.picture}" alt="">${item.note ? `<p class="cf-note">${item.note}</p>` : ''}`;
      return `<p class="cf-prose">${this.mark(escape(item.text).replace(/https?:\/\/[^\s<]+/g, '<u>$&</u>'))}</p>`;
    }

    // Writes only what is different, so a step costs little.
    put(place, html) { if (this.was[place] !== html) { this.was[place] = html; this[place].innerHTML = html; } }

    draw(state, moves) {
      this.state = state;
      const { view, query, items, set, filter, width, edit } = state, found = this.found(), rules = SETS[set], seen = filter ? found.filter(rules[filter]) : found;
      const item = this.item(state.sel), side = view === 'side', strip = view === 'strip';
      this.root.classList.toggle('wide0', !side);
      this.root.classList.toggle('narrow', width < 500);
      this.root.classList.toggle('editing', !!edit);
      this.main.hidden = this.top.hidden = this.foot.hidden = strip;
      this.strip.hidden = !strip;
      if (strip) { this.put('strip', this.cards(items)); return this.above(state); }

      const chip = (name, count, on) => `<span class="cf-chip"${on ? ' aria-pressed="true"' : ''}>${name} <i>${count}</i></span>`;
      const chips = chip('All', found.length, !filter) + Object.entries(rules).filter(([name]) => !query || name !== 'Proxies').map(([name, rule]) => [name, found.filter(rule).length]).filter(([, count]) => count).map(([name, count]) => chip(name.replace('&', '&amp;'), count, name === filter)).join('');
      this.put('top', `<div class="cf-bar"><div class="cf-search">${icon('search')}<span class="cf-ask">${query ? `<b>${escape(query)}</b>` : ''}${state.typing ? '<i class="cf-caret"></i>' : ''}${query ? '' : 'Search history…'}</span>${query ? `<span class="cf-tool cf-clear">${icon('x')}</span>` : edit ? '' : '<kbd>⌘F</kbd>'}</div>
          <span class="cf-tool">${icon('sliders')}</span><span class="cf-tool">${icon('x')}</span></div>
        <div class="cf-filters"><span class="cf-set">${icon('layers')}${set}${icon('down')}</span><div class="cf-chips">${chips}</div>${query ? '' : `<span class="cf-next">${icon('right')}</span>`}<span class="cf-tool">${icon('sliders')}</span></div>`);
      // In a narrow window the row of filters moves until the wanted one is seen.
      if (state.reach !== undefined) { const row = this.top.querySelector('.cf-chips'), at = [...row.children].find(el => el.firstChild.textContent.trim() === state.reach); row.scrollLeft = at ? at.offsetLeft - 60 : 0; }

      this.place(seen, items, moves);
      // The height that the list will have, because the window may still be growing.
      const room = state.height - 136;
      this.peek.hidden = view !== 'peek';
      if (view === 'peek' && item) {
        this.put('peek', `${this.body(item)}<div class="cf-do">${copy(state.paste)}${item.type === 'image' || item.type === 'file' || state.wand ? '' : plain(state.paste)}${width < 500 && item.type !== 'image' && !state.wand ? '' : WAND}${width < 500 ? '' : button('more', icon('more') + 'More')}</div>`);
        const row = this.rows.get(state.sel);
        row?.after(this.peek);
        // In a low window the list moves up until the opened item is seen, as in the app.
        this.list.scrollTop = row ? Math.max(0, Math.min(row.offsetTop - 26, this.peek.offsetTop + this.peek.offsetHeight - room)) : 0;
      }
      else {
        // In a low window the list moves until the selected row is seen, or the one that the pointer is about to click.
        const row = this.rows.get(state.bring || state.sel);
        this.list.scrollTop = row ? Math.max(0, Math.min(row.offsetTop, row.offsetTop + row.offsetHeight - room)) : 0;
      }
      this.view.hidden = !side;
      if (side && item) {
        const tool = picture => `<span class="cf-tool cf-${picture}">${icon(picture)}</span>`, secret = item.type === 'secret';
        const name = `${this.tile(item.kind === 'PDF' ? { type: 'file' } : item)}<div><b>${secret ? 'Protected item' : escape(item.name || item.title)}</b><small><span>${secret ? 'Detected automatically' : 'from ' + escape(item.app)}</span><span>·</span><span>${secret ? this.left(state.tone) : this.age(item)}</span></small></div>`;
        if (edit) this.put('view', this.editor(name, edit));
        else this.put('view', `<div class="cf-head">${name}${item.text && !secret ? tool('pencil') : ''}${tool('save')}${tool('info')}${tool('more')}</div>
          <div class="cf-body">${this.body(item)}</div><div class="cf-facts">${item.kind || 'Text'}<span>·</span>${item.size}<span>·</span>${item.pages ? item.pages + '<span>·</span>' : ''}${item.pinned ? 'Pinned' : `<span class="cf-left">${icon('timer')}left ${item.keep || '6 days'}</span>`}</div>
          <div class="cf-do">${copy(state.paste)}${item.text ? plain(state.paste) : ''}${WAND}</div>`);
      }
      // A menu hangs on its button, so it comes after everything else.
      this.above(state);
      const small = width < 500;
      if (edit) return this.put('foot', '<span><kbd>Esc</kbd> Cancel</span><span><kbd>⌘S</kbd> Save changes</span><span><kbd>⌘Z</kbd> Undo</span><span><kbd>⇧⌘Z</kbd> Redo</span>');
      this.put('foot', `<span><kbd>↑</kbd><kbd>↓</kbd> Select</span><span><kbd>↩</kbd> ${state.paste ? 'Paste' : 'Copy'}</span>${small ? '' : item?.text ? '<span><kbd>⌥↩</kbd> As text</span>' : ''}${side ? '' : '<span><kbd>Space</kbd> Peek</span>'}${small ? '' : `<span><kbd>⌘1–9</kbd></span><span><kbd>⌘P</kbd> ${item?.pinned ? 'Unpin' : 'Pin'}</span>`}
        ${side ? '<span><kbd>⌫</kbd> Delete</span>' : ''}<span class="cf-count">${seen.length} ${seen.length === 1 ? 'item' : 'items'}</span>${small ? '' : '<span><kbd>⌘.</kbd> More</span>'}`);
    }

    // The menus of the Mac and the sheet with the result lie above the window, and a menu may hang over its edge.
    above({ menu, sheet, width, height }) {
      const { layer } = this, small = width < 500;
      layer.classList.toggle('narrow', small);
      this.menu.hidden = !menu;
      if (menu) {
        const html = MENUS[menu].map(entry => {
          if (!entry) return '<hr>';
          const [name, picture, more] = typeof entry === 'string' ? [entry] : entry;
          return `<p class="cf-item" data-name="${escape(name)}">${picture === undefined ? '' : `<i>${picture ? icon(picture) : ''}</i>`}<span>${escape(name)}</span>${more ? icon('right') : ''}</p>`;
        }).join('');
        this.put('menu', html);
        const name = menu === 'sets' ? '.cf-set' : '.wand', from = this.root.querySelector(name), at = this.spot(name);
        if (at && this.menu.dataset.of !== menu + width) {
          const [x, y] = at, high = this.menu.offsetHeight;
          this.menu.dataset.of = menu + width;
          Object.assign(this.menu.style, { left: Math.max(8, Math.min(x - from.offsetWidth / 2, width - this.menu.offsetWidth - 8)) + 'px', top: Math.max(8, menu === 'sets' ? y + 15 : Math.min(y - 14, height - high - 9)) + 'px' });
        }
      } else delete this.menu.dataset.of;
      this.sheet.hidden = !sheet;
      this.root.classList.toggle('behind', !!sheet);
      if (!sheet) { this.was.sheet = null; return; }
      if (this.sheet.dataset.of !== String(sheet)) this.sheet.dataset.of = sheet;
      // Replace item… asks in the same window before it changes the item.
      const ask = sheet === 'ask';
      this.put('sheet', `<div class="cf-sheet-head"><i${ask ? ' class="ask"' : ''}>${icon(ask ? 'warn' : 'wand')}</i><b>${ask ? 'Replace stored item?' : 'JSON pretty-print'}</b>${icon('x')}</div>
        <div class="cf-sheet-body"><small>Original · Text</small><pre class="cf-code">${ink(ITEMS.json.text.replace('"retry":', '"retry":\n'), false)}</pre><small>Result · Plain text</small>
        <pre class="cf-code result">${PRETTY.map(line => ink(line, false)).join('\n')}</pre>${ask ? `<p class="cf-warn">${icon('warn')}Replaces the text and removes old text formats. Pin, order and media stay. Newly protected results may expire sooner. Nothing will be pasted.</p>` : '<small class="cf-hint">Paste or copy keeps the original. Choose Replace item to update history.</small>'}</div>
        <div class="cf-sheet-foot">${ask ? '<span class="cf-btn">Back</span><span class="cf-btn cf-red">Replace stored item</span>' : '<u>Other transforms…</u><span class="cf-btn">Cancel</span><span class="cf-btn">Replace item…</span><span class="cf-btn main">Paste result</span>'}</div>`);
    }

    // The editor stands where the preview was. edit: the text, and the word in it (at, end) that is marked or typed anew
    editor(name, { text, at, end, word, marked, changed }) {
      const here = text.slice(0, at), after = text.slice(end), tool = (inside, extra = '') => `<span class="cf-ed ${extra}">${inside}</span>`;
      return `<div class="cf-head">${name}<em>Editing</em></div>
        <div class="cf-tools">${icon('undo').replace('<svg', `<svg class="${changed ? 'on' : ''}"`)}${icon('redo')}<hr>${tool('<b>B</b>')}${tool('<i>I</i>')}${tool(icon('code'))}${tool('H')}${tool(icon('list'))}<span class="cf-raw"><b>Raw</b><span>Preview</span></span></div>
        <div class="cf-field">${escape(here)}<span class="${marked ? 'marked' : 'word'}">${escape(word)}</span>${marked ? '' : '<i class="cf-caret"></i>'}${escape(after)}</div>
        <p class="cf-saving">Saving updates the stored text without pasting. Rich formatting is removed.</p>
        <div class="cf-do"><span class="cf-btn">Cancel</span><span class="cf-btn main save${changed ? '' : ' wait'}">Save changes</span></div>`;
    }

    place(seen, items, moves) {
      const before = new Map([...this.rows].map(([key, el]) => [key, el.offsetTop])), had = before.size;
      const { rows, list } = this;
      for (const [key, el] of rows) if (!seen.includes(key)) {
        el.remove(); rows.delete(key); this.was[key] = null;
        if (moves && key === this.state.fresh && ITEMS[key].type === 'secret') this.melt(el, before.get(key));
      }
      let last = null;
      for (const key of seen) {
        const number = items.indexOf(key) + 1, html = this.row(key, number < 10 ? number : 0);
        let el = rows.get(key);
        if (!el) {
          el = document.createElement('div');
          el.className = 'cf-row';
          rows.set(key, el);
        }
        if (this.was[key] !== html) { this.was[key] = html; el.innerHTML = html; }
        el.setAttribute('aria-selected', key === this.state.sel);
        if (moves && key === this.state.flash && this.flash !== key) { el.classList.remove('fresh'); void el.offsetWidth; el.classList.add('fresh'); }
        if (last ? last.nextSibling !== el : list.firstChild !== el) last ? last.after(el) : list.prepend(el);
        last = el;
      }
      this.flash = this.state.flash;
      if (!moves || !had) return;
      const calm = { duration: 460, easing: 'cubic-bezier(.2,.8,.2,1)' };
      for (const [key, el] of rows) {
        const from = before.get(key), to = el.offsetTop;
        if (from === undefined) {
          if (key === this.state.fresh) { el.classList.remove('fresh'); void el.offsetWidth; el.classList.add('fresh'); }
          el.animate([{ opacity: 0, transform: 'translateY(-14px)' }, { opacity: 1, transform: 'none' }], calm);
        } else if (from !== to && Math.abs(from - to) < 700) el.animate([{ transform: `translateY(${from - to}px)` }, { transform: 'none' }], calm);
      }
    }
    // The row that is over goes like the last of the ice.
    melt(el, top) {
      Object.assign(el.style, { position: 'absolute', left: 0, right: 0, top: top + 'px', zIndex: 2 });
      this.list.append(el);
      el.animate([{ opacity: 1, filter: 'blur(0)', transform: 'none' }, { opacity: 0, filter: 'blur(6px)', transform: 'translateY(26px)' }], { duration: 620, easing: 'ease-in' }).finished.then(() => el.remove(), () => el.remove());
    }

    cards(items) {
      return `<div class="cf-strip-head"><b>Recent clips</b><span>⌘1–9</span><span><kbd>↩</kbd> Paste</span><span><kbd>Space</kbd> Peek</span><span class="end cf-btn">${icon('sliders')}One row</span><span>Full history <kbd>⌥⌘V</kbd></span></div>
        <div class="cf-cards">${items.slice(0, 9).map((key, i) => {
          const item = this.item(key), face = item.type === 'image' || item.type === 'video';
          return `<div class="cf-card${key === this.state.sel ? ' sel' : ''}">${face ? `<div class="cf-face" style="background-image:url(${item.picture})">${item.type === 'video' ? icon('play') : ''}</div>` : this.tile(item) + this.title(item, 60)}
            <span class="n">${i + 1}</span><span class="foot">${this.minutes(item) ? this.minutes(item) + ' min' : 'now'}${item.pinned ? `<span class="on">${icon('pin-on')}</span>` : icon('pin')}</span></div>`;
        }).join('')}</div><span class="cf-on">${icon('right')}</span>`;
    }
  }
  return { Pane, BASE, ITEMS, PRETTY, icon, escape, ink };
})();
