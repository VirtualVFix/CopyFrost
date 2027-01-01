// SPDX-License-Identifier: GPL-3.0-or-later
// The controls of ../website.html. Each stage is a page of its own (stage.html), so every style has its own scripts.
{
  const stage = q => `website/stage.html?${new URLSearchParams(q)}`, el = (tag, more, ...inside) => { const it = Object.assign(document.createElement(tag), more); it.append(...inside); return it; };
  const one = (id, s = '') => document.querySelector(`#${id} ${s}`), press = (all, it) => { for (const b of all) b.setAttribute('aria-pressed', b === it); }, ask = (frame, act) => frame.contentWindow.postMessage({ act }, '*');
  // Each stage says how high it is, and what can be done there.
  addEventListener('message', ({ source, data }) => { const frame = [...document.querySelectorAll('.stage')].find(f => f.contentWindow === source); if (!frame || !data?.stage) return; if (data.high) frame.style.height = data.high + 'px'; if (data.stage === 'ready') frame.dispatchEvent(new CustomEvent('ready', { detail: data.acts })); });

  // What the fox does, in groups. The names are the ones of pup.js, perch.js, dust.js and water.js.
  const ACTS = {
    'On her way': { walk: 'Walk', run: 'Run and slide', twirl: 'Turn around as she brakes', leap: 'Leap', slip: 'Slip as she lands', dive: 'Dive at the end of the tour', stroll: 'Walk here and there', romp: 'Run to and fro', hops: 'Hop along', vault: 'One long leap', climb: 'Jump down and climb up again', slips: 'Slip at the edge, then get up', fall: 'Lose her hold and fall', loose: 'A paw slips', hop: 'Hop', bounce: 'Jump on the spot' },
    'With you': { follow: 'Run to your pointer', pounce: 'Stalk your pointer and pounce', greet: 'Greet', joy: 'Be happy', seek: 'Look for you', glance: 'Glance around', heed: 'Look up', listen: 'Listen' },
    'By herself': { sniff: 'Sniff', stretch: 'Stretch', shake: 'Shake', spin: 'Chase her tail', tap: 'Tap with a paw', lick: 'Lick the ice', peer: 'Peek into the ice', mirror: 'Look at herself in the ice', yawn: 'Yawn', howl: 'Howl', nap: 'Close her eyes', sleep: 'Sleep', wake: 'Wake up', flinch: 'Start with fright' },
    'Cold and warm': { shiver: 'Shiver', chill: 'Cold paws', warm: 'Warm the button', bask: 'Enjoy the warmth', knead: 'Knead', roll: 'Roll over', toast: 'Sit in the warmth' },
    'In light snow': { catch: 'Catch a flake', sneeze: 'Sneeze', sweep: 'Sweep with her tail', dust: 'Shake the snow off' },
    'In the water': { paddle: 'Splash with a paw', plop: 'Jump into the puddle', drink: 'Drink', fuss: 'Shake her paws dry', dry: 'Shake her coat dry' },
  };
  // On the line these belong to other things she does: they end the dive, or the visitor's pointer starts them.
  const PARTS = /^(climb|slips|drop|caught)$/;
  // These take longer than the others.
  const LONG = { dive: 7000, pounce: 7500, follow: 6500, climb: 5200, slips: 6500, fall: 8500 };
  {
    const frame = one('fox', '.stage'), acts = one('fox', '.acts'), grounds = [...document.querySelectorAll('#fox [data-style]')], places = [...document.querySelectorAll('#fox [data-show]')], all = one('fox', '[data-all]');
    let style = 'ice', show = 'fox', round = 0, on = false;
    const chips = () => [...acts.querySelectorAll('button')], play = chip => { press(chips(), chip); ask(frame, chip.dataset.act); };
    const stop = () => { clearTimeout(round); on = false; all.textContent = 'Play them all'; };
    const open = () => { stop(); press(grounds, grounds.find(b => b.dataset.style === style)); press(places, places.find(b => b.dataset.show === show)); frame.src = stage({ show, style }); };
    frame.addEventListener('ready', ({ detail }) => acts.replaceChildren(...Object.entries(ACTS).map(([title, names]) => {
      const mine = Object.entries(names).filter(([name]) => detail.includes(name) && !(show === 'fox' && PARTS.test(name))); if (!mine.length) return '';
      return el('div', { className: 'group' }, el('h3', { textContent: title }), ...mine.map(([name, text]) => { const b = el('button', { type: 'button', textContent: text, onclick() { stop(); play(b); } }); b.dataset.act = name; b.setAttribute('aria-pressed', 'false'); return b; }));
    }).filter(Boolean)));
    for (const b of grounds) b.onclick = () => { ({ style } = b.dataset); open(); };
    for (const b of places) b.onclick = () => { ({ show } = b.dataset); open(); };
    all.onclick = () => { if (on) return stop(); on = true; all.textContent = 'Stop'; let i = 0; const next = () => { const list = chips().filter(b => b.dataset.act !== 'sleep'); if (!list[i]) return stop(); const { act } = list[i].dataset; play(list[i++]); round = setTimeout(next, LONG[act] || 3900); }; next(); };
    open();
  }
  {
    const warm = one('buttons', '[data-warm]'), frames = document.querySelectorAll('#buttons .stage'); let on = false;
    warm.onclick = () => { on = !on; warm.textContent = on ? 'Let them get cold again' : 'Warm them all'; for (const frame of frames) ask(frame, on ? 'warm' : 'freeze'); };
  }

  // All kinds of ice: the one of the page (now), the pale ones that weren't chosen (pale.js), and the dark ones from before, each in its file in old/. Each can wear each style.
  const ICE = [
    ['On the page now', 'now', [['ice', 'Pale blue ice', 'The chosen one, with fine cracks and dark words. The younger a row, the more it has broken.']]],
    ['Other pale ice', 'pale', [['ages', 'From fog to blue', 'The color tells the age, as in a glacier: young ice is foggy, then it\u2019s white, and after a hundred years it\u2019s deep blue.'], ['fog', 'Foggy ice', 'White clouds in every block, and a clear rim.'], ['white', 'White ice', 'Full of fine bubbles, with blue cracks.'], ['deep', 'Blue ice', 'Clear and strong, with white cracks.']]],
    ['In the glass of the buttons', 'clear', [['ice', 'Clear ice with fine cracks', 'On the page until 1 January 2027.', 'fine'], ['clear', 'Clear ice', 'No crack at all.'], ['fine', 'Fine cracks, first try', 'The same cracks in every row.'], ['lake', 'Strong cracks', 'White cracks deep in it.'], ['bubbles', 'Bubbles', 'Air that froze on its way up.'], ['pond', 'Bubbles and fine cracks', 'Both together.'], ['wet', 'Wet ice', 'Beads of water on its front.'], ['frost', 'Frosted ice', 'With the ferns of the buttons.', 'frosted']]],
    ['Melting ice', 'melting', [['melt', 'Melting ice', 'Round, with small icicles.'], ['thaw', 'Melting away', 'Long icicles, and the first row is nearly gone.'], ['wet', 'Wet ice', 'Beads and puddles.'], ['smooth', 'Smooth ice', 'Polished, without a crack.'], ['clear', 'Clear ice', 'Only its edges are bright.'], ['lake', 'Clear ice with cracks', 'White cracks in clear ice.'], ['cracked', 'Cracked ice', 'Round outside, broken inside.'], ['cloudy', 'Cloudy ice', 'White in the middle, as from a tray.'], ['blue', 'Deep blue ice', 'From the inside of a glacier.']]],
    ['The first five', 'first', [['floe', 'Broken from a lake', 'Straight pieces and sharp corners.'], ['glacier', 'Glacier', 'Rough, with the layers of many winters.'], ['melt', 'Melting ice, first try', 'Left in the sun for a while.'], ['plates', 'Cracked plates', 'Black ice, one plate for each scene.'], ['rime', 'Frosted ice, first try', 'Covered with frost.']]],
  ];
  {
    const frame = one('ice', '.stage'), says = one('ice', '.says'), kinds = one('ice', '.kinds'), styles = [...document.querySelectorAll('#ice [data-style]')]; let style = 'ice', ice = 'now-ice';
    const open = () => { press(styles, styles.find(b => b.dataset.style === style)); frame.src = stage({ show: 'both', style, ice }); };
    for (const b of styles) b.onclick = () => { ({ style } = b.dataset); open(); };
    kinds.append(...ICE.map(([title, file, all]) => el('div', { className: 'group' }, el('h3', { textContent: title }), ...all.map(([kind, name, text, other = file]) => {
      const b = el('button', { type: 'button', className: 'kind', onclick() { press(kinds.querySelectorAll('button'), b); ice = `${other}-${kind}`; open(); says.replaceChildren(el('b', { textContent: name + '. ' }), text); } }, el('img', { src: `website/ice/${other}-${kind}.webp`, alt: '', width: 360, height: 146, loading: 'lazy' }), name); return b;
    }))));
    press(kinds.querySelectorAll('button'), kinds.querySelector('button'));
  }
  {
    const frame = one('lines', '.stage'), all = [...document.querySelectorAll('#lines [data-query]')], says = one('lines', '.says');
    for (const b of all) b.onclick = () => { press(all, b); frame.src = `website/stage.html?${b.dataset.query}`; says.textContent = b.dataset.says; };
  }
}
