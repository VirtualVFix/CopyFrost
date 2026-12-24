// SPDX-License-Identifier: GPL-3.0-or-later
'use strict';

const folder = 'copyfrost/';
const params = new URLSearchParams(location.search);
const menuSymbols = [['fox','Fox'],['paw','Paws'],['clipboard','Clipboard']];
const $ = selector => document.querySelector(selector);
const symbol = name => '<svg aria-hidden="true"><use href="#i-' + name + '"/></svg>';
const artwork = [
  ['ice-fold','Ice Fold'],
  ['prism-fox','Prism Fox'],
  ['snow-note','Snow Note'],
  ['polar-cut','Polar Cut']
];
const systemPalette = matchMedia('(prefers-color-scheme: dark)');
let selectedIcon = artwork[0];
const backgrounds = document.querySelectorAll('button[data-background]');
let background = Array.from(backgrounds).find(button => button.dataset.background === params.get('background')) || backgrounds[0];

function assetURL(id, tone) {
  return folder + id + '-' + tone + '.png';
}
const fieldNotes = 'We spotted a white fox by the frozen river.\n\nMeet at the trailhead at 6:15. Bring a long lens and a notebook.\n\nFollow the river to the old pine lookout.';
const samples = [
  {kind:'text', source:'Notes', age:'2 min ago', pinned:true, title:'Field notes', text:fieldNotes},
  {kind:'link', source:'Safari', age:'4 min ago', title:'https://example.org/fox-valley'},
  {kind:'photo', source:'Finder', age:'8 min ago', appearance:'light'},
  {kind:'code', source:'Xcode', age:'12 min ago', title:'let sky = Color.cyan', text:'let sky = Color.cyan\nlet ice = Color.white\n\nLinearGradient(\n    colors: [sky, ice],\n    startPoint: .top,\n    endPoint: .bottom\n)'},
  {kind:'text', source:'Mail', age:'19 min ago', title:'The photo proofs are ready.', text:'The photo proofs are ready.\n\nPlease send your two favorites by Friday so we can finish the field guide.'},
  {kind:'lock', source:'Protected', age:'9 min left', title:'••••••••••••••••'},
  {kind:'photo', source:'Finder', age:'25 min ago', appearance:'dark'},
  {kind:'text', source:'Notes', age:'36 min ago', title:'Blue hour · 5:18 PM'}
];
const categories = {all:'All',text:'Text',link:'Links',photo:'Images',code:'Code',lock:'Secrets'};
let current = samples[0];
let filter = 'all';
let empty = false;
let visible = [];
let toastTimer;
function notify(message) {
  clearTimeout(toastTimer);
  $('#toast').textContent = message;
  $('#toast').hidden = false;
  toastTimer = setTimeout(() => $('#toast').hidden = true, 1800);
}
function setBackground(button) {
  background = button;
  const root = document.documentElement;
  const tone = root.dataset.tone;
  for (const option of backgrounds) {
    option.setAttribute('aria-pressed',option === button);
    option.style.setProperty('--swatch','url("' + assetURL(option.dataset.background,tone) + '")');
  }
  const id = button.dataset.background;
  const title = button.textContent + (tone === 'dark' ? ' · Dark' : ' · Light');
  const src = assetURL(id,tone);
  root.style.setProperty('--stage','url("' + src + '")');
  $('#wallpaper').href = src;
  $('#wall-name').textContent = title;
  $('#wall-image').src = src;
  $('#wall-image').alt = title;
  for (const item of samples) {
    if (item.kind !== 'photo') continue;
    item.file = assetURL(id,item.appearance);
    item.title = button.textContent + ' (' + item.appearance + ').png';
  }
}
for (const choice of backgrounds) {
  choice.onclick = () => {
    setBackground(choice);
    renderHistory();
  };
}
function setTone(preference) {
  const systemTone = systemPalette.matches ? 'dark' : 'light';
  const tone = preference === 'system' ? systemTone : preference;
  const root = document.documentElement;
  root.dataset.appearance = preference;
  root.dataset.tone = tone;
  document.querySelectorAll('button[data-tone]').forEach(button => {
    button.setAttribute('aria-pressed', button.dataset.tone === preference);
  });
  setBackground(background);
  $('.brand small').textContent = preference === 'system' ? 'System · ' + (tone === 'dark' ? 'Dark' : 'Light') : 'Design gallery';
  document.querySelectorAll('.icon-choice').forEach(button => {
    button.querySelectorAll('.variant').forEach(variant => {
      variant.classList.toggle('active',variant.dataset.variant === tone);
    });
    const url = button.querySelector('[data-variant="' + tone + '"] img').src;
    button.querySelectorAll('.icon-line img').forEach(image => image.src = url);
  });
  selectIcon(selectedIcon);
}
systemPalette.addEventListener('change', () => {
  if (document.documentElement.dataset.appearance === 'system') setTone('system');
});
document.querySelectorAll('button[data-tone]').forEach(button => {
  button.onclick = () => setTone(button.dataset.tone);
});
function selectIcon(choice) {
  selectedIcon = choice;
  const [id,name] = choice;
  const tone = document.documentElement.dataset.tone;
  document.querySelectorAll('.selected-art').forEach(image => image.src = assetURL(id,tone));
  document.querySelectorAll('.icon-choice').forEach(button => {
    button.setAttribute('aria-pressed', button.dataset.icon === id);
  });
  $('#art-name').textContent = name + (tone === 'dark' ? ' · Dark' : ' · Light');
}
function addIcon(choice,grid) {
  const [id,name] = choice;
  const option = document.createElement('article');
  option.className = 'option';
  const modes = ['light','dark'];
  const pair = modes.map(tone => `<span class="variant" data-variant="${tone}">
      <img class="app-icon" loading="lazy" src="${assetURL(id,tone)}" alt="">
      ${tone === 'light' ? 'Light' : 'Dark'}</span>`).join('');
  const downloads = modes.map(tone => `<a href="${assetURL(id,tone)}"
    download="CopyFrost-${id}-${tone}.png" aria-label="Save ${name} ${tone} PNG">
    ${tone === 'light' ? 'Light' : 'Dark'} PNG ↓</a>`).join('');
  const sizes = [16,32,48].map(size =>
    `<img class="app-icon" loading="lazy" alt="" width="${size}" height="${size}">`).join('');
  option.innerHTML = `<button class="icon-choice" data-icon="${id}" aria-label="Use ${name}">
    <span class="pair">${pair}</span><strong>${name}</strong>
    <span class="icon-line">${sizes}</span></button>
    <div class="downloads">${downloads}</div>`;
  option.querySelector('button').onclick = () => {
    selectIcon(choice);
    pulseArtwork();
  };
  grid.append(option);
}
for (const choice of artwork) addIcon(choice,$('.icons'));
$('#show-wallpaper').onclick = () => $('#wall-viewer').showModal();
$('#enlarge').onclick = () => $('#art-viewer').showModal();

const activities = [
  ['capture','Capture','','A green dot confirms a new capture.'],
  ['paste','Paste','return','The return arrow confirms a paste into another app.'],
  ['copy','Copy','copy','Two sheets indicate a copy to the clipboard.'],
  ['pin','Pin','pin','The pin marks an item kept in History.'],
  ['unpin','Unpin','unpin','The crossed pin lifts as the item is unpinned.'],
  ['delete','Delete','trash','The trash can confirms removal from History.'],
  ['lock','Lock','lock','The lock stays visible while History is locked.'],
  ['unlock','Unlock','unlock','The open lock lifts when History is unlocked.'],
  ['pause','Pause','pause','Pause bars stay visible while capture is paused.'],
  ['resume','Resume','play','The play symbol confirms that capture resumed.'],
  ['warning','Warning','warn','An amber triangle flags a warning.']
];
let menuSymbol = menuSymbols[0][0];
let activeEvent = 'capture';
let resetTimer;
const captureHints = {
  fox: 'The fox dips her head to pick up the new item. Her eye glows green.',
  paw: 'All four toes turn green on capture.'
};
const foxCapture = id => menuSymbol === 'fox' && id === 'capture';
const duration = id => foxCapture(id) ? 560 : id === 'capture' || id === 'copy' ? 350 : 520;
function glyph(id,playing = false) {
  const entry = activities.find(([key]) => key === id);
  const builtInCapture = id === 'capture' && menuSymbol !== 'clipboard';
  const base = symbol(builtInCapture ? menuSymbol + '-capture' : menuSymbol);
  const badge = entry && !builtInCapture ? '<span class="badge">' + (entry[2] ? symbol(entry[2]) : '') + '</span>' : '';
  return `<span class="glyph ${playing ? 'playing' : ''}" aria-hidden="true"
    data-event="${id}" data-symbol="${menuSymbol}" style="--duration:${duration(id)}ms">${base}${badge}</span>`;
}
function pulseArtwork() {
  const images = document.querySelectorAll('.selected-art');
  images.forEach(image => image.classList.remove('pulse'));
  void $('#brand-icon').offsetWidth;
  images.forEach(image => image.classList.add('pulse'));
}
function playEvent(id,playing = true) {
  clearTimeout(resetTimer);
  activeEvent = id;
  const [,title,,hint] = activities.find(([key]) => key === id);
  $('#event-title').textContent = title;
  $('#event-hint').textContent = id === 'capture' ? captureHints[menuSymbol] ?? hint : hint;
  $('#large-glyph').innerHTML = glyph(id,playing);
  document.querySelectorAll('#events button').forEach(button => {
    button.setAttribute('aria-pressed', button.dataset.event === id);
  });
  const small = [$('#actual-glyph'),$('#menu-icon')];
  const resting = id === 'lock' || id === 'pause' ? id : 'idle';
  const rest = () => small.forEach(node => node.innerHTML = glyph(resting));
  if (!playing) return rest();
  if (foxCapture(id)) {
    document.querySelectorAll('.selected-art.pulse').forEach(image => image.classList.remove('pulse'));
  } else pulseArtwork();
  small.forEach(node => node.innerHTML = glyph(id,true));
  resetTimer = setTimeout(rest, duration(id));
}
function setSymbol(id,playing = true) {
  menuSymbol = id;
  document.querySelectorAll('#symbols button').forEach(button => {
    button.setAttribute('aria-pressed',button.dataset.symbol === id);
  });
  $('#events').replaceChildren();
  for (const [key,label] of activities) {
    const button = document.createElement('button');
    button.className = 'action';
    button.dataset.event = key;
    button.innerHTML = glyph(key) + label;
    button.onclick = () => playEvent(key);
    $('#events').append(button);
  }
  playEvent(activeEvent,playing);
}
for (const [id,label] of menuSymbols) {
  const button = document.createElement('button');
  button.dataset.symbol = id;
  button.innerHTML = symbol(id) + label;
  button.onclick = () => setSymbol(id);
  $('#symbols').append(button);
}
$('#replay').onclick = () => playEvent(activeEvent);

function tile(item) {
  if (item.kind === 'photo') return '<img class="tile" alt="" src="' + item.file + '" style="object-fit:cover">';
  return `<span class="tile ${item.kind}">${symbol(item.kind)}</span>`;
}
function renderFilters() {
  $('#filters').replaceChildren();
  for (const [kind, label] of Object.entries(categories)) {
    const count = empty ? 0 : samples.filter(item => kind === 'all' || item.kind === kind).length;
    const button = document.createElement('button');
    button.innerHTML = label + ' <span>' + count + '</span>';
    button.setAttribute('aria-pressed',filter === kind);
    button.disabled = empty;
    button.onclick = () => {
      filter = kind;
      renderFilters();
      renderHistory();
      $('#filters [aria-pressed=true]').focus({preventScroll:true});
    };
    $('#filters').append(button);
  }
}
function togglePin() {
  if (!current) return;
  current.pinned = !current.pinned;
  playEvent(current.pinned ? 'pin' : 'unpin');
  renderHistory();
  $('#pin').focus({preventScroll:true});
}
function simulatePaste() {
  if (!current || current.kind === 'lock') return;
  playEvent('paste');
  notify('Paste simulated');
}
function renderPreview() {
  const pane = $('#preview');
  pane.classList.toggle('idle', !current);
  if (!current) {
    pane.innerHTML = `<div class="empty"><img class="app-icon selected-art" src="${$('#brand-icon').src}" alt="">
      <h2>Preview</h2><p>${empty ? 'Your first saved item will appear here.' : 'Select an item to see it here.'}</p></div>`;
    return;
  }
  const item = current;
  const title = {text:'Text snippet',photo:item.title,link:'Web link',code:'Swift',lock:'Protected item'}[item.kind];
  const plain = ['text','code','link'].includes(item.kind);
  pane.innerHTML = `<header class="details">${tile(item)}
    <div><strong>${title}</strong><small>${item.source} · ${item.age}</small></div>
    <button id="pin" aria-label="${item.pinned?'Unpin':'Pin'}" title="${item.pinned?'Unpin':'Pin'}" class="${item.pinned?'pinned':''}">${symbol('pin')}</button></header>
    <div id="content" class="${item.kind}"></div>
    <div class="metadata">${item.pinned?'Pinned · ':''}${item.kind==='photo'?'PNG':item.kind==='lock'?'Masked':item.kind==='link'?'URL':'Plain text'}</div>
    <div class="actions">${item.kind === 'lock' ? '<button class="action" id="reveal">Reveal…</button>' :
      '<button class="action primary" id="paste">'+symbol('return')+' Paste</button>'}
    ${plain?'<button class="action" id="plain">Paste as text</button><button class="action" id="transform">Transform ▾</button>':''}</div>`;
  $('#pin').onclick = togglePin;
  if (item.kind === 'photo') {
    const photo = document.createElement('img');
    photo.src = item.file;
    photo.alt = item.title;
    $('#content').append(photo);
  } else {
    $('#content').textContent = item.text || item.title;
  }
  if ($('#reveal')) $('#reveal').onclick = () => notify('Authentication required in the app');
  if ($('#paste')) $('#paste').onclick = simulatePaste;
  if (plain) {
    $('#plain').onclick = () => {
      playEvent('paste');
      notify('Plain text paste simulated');
    };
    $('#transform').onclick = () => {
      const content = $('#content');
      const original = item.text || item.title;
      const showing = content.textContent !== original;
      content.textContent = showing ? original : original.toUpperCase();
      $('#transform').textContent = showing ? 'Transform ▾' : 'Show original';
      notify(showing ? 'Original text' : 'Uppercase preview');
    };
  }
}
function renderHistory() {
  const query = $('#query').value.trim().toLowerCase();
  visible = empty ? [] : samples.filter(item =>
    (filter === 'all' || filter === item.kind) &&
    [item.title,item.source,item.text].some(value => value && value.toLowerCase().includes(query))
  ).sort((a,b) => Number(!!b.pinned)-Number(!!a.pinned));
  if (!visible.includes(current)) current = visible[0];
  $('#list').replaceChildren();
  if (!visible.length) {
    $('#list').innerHTML = `<div class="empty">${symbol(empty?'clipboard':'search')}
      <h3>${empty?'No history yet':'No matching items'}</h3>
      ${empty?'<p>Copy something to see it here. Pinned items stay until you unpin them.</p>':'<button class="action" id="clear">Clear search and filters</button>'}</div>`;
    if ($('#clear')) $('#clear').onclick = resetHistory;
  }
  for (const item of visible) {
    const row = document.createElement('button');
    row.className = 'row';
    row.setAttribute('aria-pressed',item === current);
    row.innerHTML = `<span class="index">${samples.indexOf(item)+1}</span>${tile(item)}
      <span class="summary"><b>${item.title}</b><small>${item.source} · ${item.age}</small></span>
      ${item.pinned?'<span class="pinned" aria-label="Pinned">'+symbol('pin')+'</span>':''}`;
    row.onclick = () => {
      current = item;
      renderHistory();
      $('#list [aria-pressed=true]').focus({preventScroll:true});
    };
    $('#list').append(row);
  }
  $('#count').textContent = visible.length + (visible.length===1 ? ' item' : ' items');
  $('.foot').querySelectorAll('span').forEach((hint,index) => hint.hidden = !current || (index === 1 && current.kind === 'lock'));
  renderPreview();
}
function resetHistory() {
  $('#query').value = '';
  $('#query').disabled = empty;
  filter = 'all';
  current = samples[0];
  renderFilters();
  renderHistory();
  $('#list').scrollTop = 0;
}
function showScene() {
  const page = location.hash.slice(1);
  if (page === 'icons' || page === 'animations') {
    if (!$('#filters').childElementCount) resetHistory();
    $('#' + page).scrollIntoView();
    if (page === 'animations') playEvent(activeEvent);
  } else {
    empty = page === 'empty';
    $('#history').hidden = page === 'about';
    $('#about').hidden = page !== 'about';
    if (page !== 'about') resetHistory();
    $('#toast').hidden = true;
    window.scrollTo(0,0);
  }
  document.querySelectorAll('nav a').forEach(a => {
    if (a.hash === (location.hash || '#history')) a.setAttribute('aria-current','page');
    else a.removeAttribute('aria-current');
  });
}
$('#query').oninput = renderHistory;
document.addEventListener('keydown', event => {
  if ($('#history').hidden || empty || $('dialog[open]') || event.target.closest('#icons,#animations,.top,.backgrounds')) return;
  if (event.metaKey && event.key.toLowerCase() === 'f') {
    event.preventDefault();
    $('#query').focus();
  } else if (current && event.metaKey && event.key.toLowerCase() === 'p') {
    event.preventDefault();
    togglePin();
  } else if (current && ['ArrowDown','ArrowUp'].includes(event.key)) {
    event.preventDefault();
    const next = visible.indexOf(current) + (event.key === 'ArrowDown' ? 1 : -1);
    current = visible[next] || current;
    renderHistory();
    $('#list [aria-pressed=true]').focus();
  } else if (event.key === 'Enter' && document.activeElement.matches('.row,#query,body')) {
    event.preventDefault();
    simulatePaste();
  } else if (event.key === 'Escape') resetHistory();
});
window.addEventListener('hashchange',showScene);
const requestedTone = params.get('appearance');
setTone(['light','dark'].includes(requestedTone) ? requestedTone : 'system');
setSymbol(menuSymbol,false);
showScene();
