// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The menu of CopyFrost, drawn after the real one in its real size of 380 points, with made-up items. The take plays
// with it first, then it belongs to the visitor. Nothing here touches the clipboard of the visitor.
'use strict';
window.CFMenu = class {
  static WIDTH = 380;
  constructor(root, { say, changed }) {
    Object.assign(this, { root, say, changed });
    this.reset();
    root.addEventListener('click', event => {
      const hit = event.target.closest('[data-do]');
      if (hit) this.act(hit.dataset.do, hit.closest('[data-key]')?.dataset.key);
    });
    root.addEventListener('keydown', event => { if (event.key === 'Escape') { this.set({ open: false }); this.changed(true); } });
  }
  reset() {
    const { BASE, ITEMS } = CFWindow;
    this.state = { open: false, paused: false, locked: false, media: true, sel: 'team' };
    this.items = [...BASE]; this.pins = new Set(BASE.filter(key => ITEMS[key].pinned)); this.safe = new Set(BASE.filter(key => ITEMS[key].type === 'secret'));
    this.drawn = ''; this.told = '';
    this.draw();
  }
  set(change) { Object.assign(this.state, change); this.draw(); }

  // What a click does here is what it does in the app, or an honest word about it.
  act(what, key) {
    const { state } = this, tell = text => this.say(text), close = text => { this.set({ open: false }); this.changed(true); tell(text); };
    const toggle = set => set.has(key) ? set.delete(key) : set.add(key);
    if (key && what !== 'delete') state.sel = key;
    if (what === 'row') return this.draw();
    if (what === 'paste') return close('In the app, this pastes it where you were typing.');
    if (what === 'pin') { toggle(this.pins); this.draw(); return tell(this.pins.has(key) ? 'Pinned. It stays on top until you unpin it.' : 'Unpinned. It’s back among the others.'); }
    if (what === 'protect') { this.safe.add(key); this.draw(); return tell('Protected. The app asks you first.'); }
    if (what === 'delete') {
      this.items = this.items.filter(other => other !== key); this.pins.delete(key);
      if (state.sel === key) state.sel = this.five()[0];
      this.draw(); return tell('Deleted. The app asks you first.');
    }
    if (what === 'pause') { state.paused = !state.paused; return close(state.paused ? 'Paused. New copies aren’t saved until you press Resume.' : 'CopyFrost saves new copies again.'); }
    if (what === 'lock') { state.locked = true; return close('Locked. The history is hidden, and nothing is saved.'); }
    if (what === 'unlock') { state.locked = false; this.draw(); return tell('Unlocked. In the app, Touch ID or your Mac password does it.'); }
    if (what === 'media') { state.media = !state.media; this.draw(); return tell(state.media ? 'Images, videos and audio are saved again.' : 'Images, videos and audio aren’t saved now.'); }
    tell({
      wand: 'In the app, this changes the text before you paste it.', link: 'In the app, this finds the full file again.', settings: 'In the app, this opens Settings.', history: 'In the app, this opens History.',
      news: 'In the app, this shows what’s new.', setup: 'In the app, this opens the seven steps.', about: 'In the app, this shows the version.', quit: 'In the app, this quits CopyFrost.',
    }[what]);
  }

  five() { return [...this.items.filter(key => this.pins.has(key)), ...this.items.filter(key => !this.pins.has(key))].slice(0, 5); }

  row(key, i) {
    const { ITEMS, icon, escape, ink } = CFWindow, item = ITEMS[key], safe = this.safe.has(key), on = key === this.state.sel, pinned = this.pins.has(key);
    const pictures = { code: 'code', link: 'link', personal: 'person', file: 'doc', audio: 'note' }, name = safe ? 'protected item' : item.name || item.title || item.text;
    const text = safe ? '•••••••••••••' : escape((item.name || item.text).replace(/\s+/g, ' ').slice(0, 60));
    const tile = safe ? `<span class="cf-tile secret">${icon('lock')}</span>`
      : `<span class="cf-tile ${item.type}"${item.picture && item.type !== 'file' ? ` style="background-image:url(${item.picture})"` : ''}>${item.type === 'text' ? 'T' : item.type === 'data' ? '{}' : item.type === 'video' ? icon('play') : pictures[item.type] ? icon(pictures[item.type]) : ''}</span>`;
    // Only the selected row is on the way of the Tab key, so nobody has to pass 25 buttons.
    const act = (what, picture, label, extra = '') => `<button type="button" class="${extra}" data-do="${what}" aria-label="${label}: ${escape(name)}"${on ? '' : ' tabindex="-1"'}>${icon(picture)}</button>`;
    return `<li class="cm-row" data-key="${key}"${on ? ' aria-current="true"' : ''}><button type="button" class="cm-pick" data-do="row"><span class="cm-num">${i + 1}</span>${tile}<span class="cm-text"><span class="${!safe && item.type === 'data' ? 'mono' : ''}">${!safe && item.type === 'data' ? ink(item.text.slice(0, 40), false) : text}</span>
      <small>${item.proxy && !safe ? `<i class="cf-proxy">${icon('folder')}Proxy</i>` : ''}${safe ? 'Protected' : escape(item.app)} · ${item.age} min ago</small></span></button>
      <span class="cm-acts">${item.proxy && !safe ? act('link', 'folder', 'Find the full file', 'blue') : item.type === 'image' || item.type === 'color' || safe ? '' : act('wand', 'wand', 'Transform')}${safe ? '' : act('protect', 'shield', 'Protect')}${act('paste', 'return', 'Paste')}${act('pin', pinned ? 'pin-on' : 'pin', pinned ? 'Unpin' : 'Pin', pinned ? 'pinned' : '')}${act('delete', 'trash', 'Delete')}</span></li>`;
  }

  draw() {
    const { icon } = CFWindow, { open, paused, locked, media } = this.state;
    this.root.hidden = !open;
    this.changed();
    const line = (what, picture, text, key = '') => `<button type="button" class="cm-line" data-do="${what}">${icon(picture)}${text}${key ? `<kbd>${key}</kbd>` : ''}</button>`;
    const quick = (what, picture, text) => `<button type="button" data-do="${what}">${icon(picture)}${text}</button>`;
    const card = (picture, title, text, what, button) => `<div class="cm-card for-${what}">${icon(picture)}<p><b>${title}</b>${text}</p><button type="button" data-do="${what}">${button}</button></div>`;
    const state = locked ? 'Locked' : paused ? 'Paused' : this.items.length + ' items';
    const html = locked
      ? card('lock', 'History is locked', 'Nothing is saved while locked.', 'unlock', 'Unlock…') + `<hr><div class="cm-quick">${quick('settings', 'gear', 'Settings')}${quick('about', 'info', 'About')}</div><hr>
        <p class="cm-state">CopyFrost · ${state}<span>On this Mac</span></p><hr>${line('news', 'star', 'What’s New')}${line('setup', 'sliders', 'Set Up CopyFrost…')}${line('quit', 'power', 'Quit CopyFrost', '⌘Q')}`
      : (paused ? card('pause', 'Capture paused', 'New copies aren’t saved.', 'pause', 'Resume') : '') + `<ul>${this.five().map((key, i) => this.row(key, i)).join('')}</ul><hr>
        <div class="cm-quick">${paused ? quick('pause', 'play', 'Resume') : quick('pause', 'pause', 'Pause')}${quick('lock', 'lock', 'Lock')}${quick('settings', 'gear', 'Settings')}</div><hr>
        <button type="button" class="cm-media" role="switch" aria-checked="${media}" data-do="media">${icon('photo')}<span>Capture media<small>Images · Videos · Audio</small></span><i></i></button><hr>
        <p class="cm-state">CopyFrost · ${state}<span>On this Mac</span></p>${line('history', 'clock', 'Open history…', '⌥⌘V')}<hr>
        ${line('news', 'star', 'What’s New')}${line('setup', 'sliders', 'Set Up CopyFrost…')}${line('about', 'info', 'About CopyFrost')}${line('quit', 'power', 'Quit CopyFrost', '⌘Q')}`;
    if (html === this.drawn) return;
    // The button that was just used keeps the focus, although the menu is written anew.
    const had = this.root.contains(document.activeElement) && document.activeElement, spot = had && [had.dataset.do, had.closest('[data-key]')?.dataset.key];
    this.root.innerHTML = this.drawn = html;
    if (!spot) return;
    const same = [...this.root.querySelectorAll('[data-do]')].filter(el => el.dataset.do === spot[0]);
    (same.find(el => el.closest('[data-key]')?.dataset.key === spot[1]) || this.root.querySelector('[aria-current] .cm-pick') || this.root.querySelector('button')).focus({ preventScroll: true });
  }
};
