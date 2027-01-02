// SPDX-License-Identifier: GPL-3.0-or-later
// Does the pointer of the tour hit what it presses? Plays the tour from scene to scene with a clock of its own and stops at
// every press, a moment before it ends. The tip of the pointer has to lie on the control that the scene names (HANDS in take.js),
// the control has to be seen, and it has to show that it's pressed.
//   node tools/press.cjs OUT [SIZES] [SCENES]      node tools/press.cjs out/press 390x664t,844x390t transform,edit
// OUT gets one picture for each press, cut around the pointer. t after a size means a touch screen.
const { chromium } = require('playwright-core'), { exe, gpu, steady } = require('./browser.cjs'), { readFileSync, mkdirSync } = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const [out, sizes = '1440x900,1280x640,1024x1366t,820x1180t,768x1024t,1180x820t,430x932t,390x664t,375x667t,360x640t,320x568t,844x390t,667x375t,568x320t', only = ''] = process.argv.slice(2);
if (!out) { console.error('usage: node tools/press.cjs OUT [SIZES] [SCENES]'); process.exit(2); }
const address = process.env.ADDRESS || 'http://127.0.0.1:8791/page/';
mkdirSync(out, { recursive: true });

// The plan of the pointer, read from the page
const text = readFileSync(path.join(__dirname, '../page/take.js'), 'utf8'), whole = name => { const at = text.indexOf(`const ${name} = {`); return text.slice(at, text.indexOf('\n    };', at) + 7); };
const line = start => text.split('\n').find(row => row.trim().startsWith(start));
const plan = vm.runInNewContext([line('const TIME ='), line('const ASK ='), line('const STEP_AT ='), line('const FINISH ='), line('const pasting =').replace(/pasting = [^,]+, /, ''), whole('HANDS'), '({ TIME, HANDS })'].join('\n'));
const presses = [];
for (const [id, hands] of Object.entries(plan.HANDS)) for (const { way, press } of [hands, hands.then].filter(Boolean)) for (const at of press) {
  const next = way.findIndex(([t]) => t >= at);
  presses.push({ id, at, name: way[next < 0 ? way.length - 1 : next][1], from: way[Math.max(0, next - 1)][1] });
}

// What the page shows at a press: the place of the tip, the control, and what is in the way
function look({ id, name }) {
  const q = selector => document.querySelector(selector), pointer = q('.pointer'), a = pointer.getBoundingClientRect(), k = a.width / 30, tip = [a.left + 5 * k, a.top + 2 * k];
  const named = (list, text) => [...document.querySelectorAll(list)].find(el => el.dataset.name === text || el.firstChild?.textContent.trim() === text);
  const [kind, what] = name.split(':'), menu = text => [...document.querySelectorAll('.cm button')].find(el => el.textContent.trim().startsWith(text));
  const target = kind === 'item' ? named('.cf-menu .cf-item', what) : kind === 'sheet' ? named('.cf-sheet .cf-btn', what) : kind === 'chip' ? named('.face .cf-chip', what) : kind === 'row' ? q('.face .cf-row.over') || q('.face .cf-row[aria-selected=true]')
    : id === 'paste' ? q('.flip i') : id === 'menu' ? (name === 'fox' ? q('.paw') : name === 'pause' ? menu('Pause') || menu('Resume') : q('.cm-card button') || q('.cm-card')) : ['tile', 'next', 'switch'].includes(name) ? q('.hot') : q('.face ' + kind);
  const said = [], seen = el => el && el.getClientRects().length > 0;
  if (+getComputedStyle(pointer).opacity < .9) said.push('no pointer');
  if (!seen(target)) said.push('the control is not there');
  else {
    const b = target.getBoundingClientRect(), dx = Math.max(b.left - tip[0], tip[0] - b.right, 0), dy = Math.max(b.top - tip[1], tip[1] - b.bottom, 0);
    if (dx || dy) said.push(`misses by ${Math.round(dx)}, ${Math.round(dy)} px`);
    // Not in the window: the part that is cut off by the window, by the screen or by the words
    const list = target.closest('.cf-list,.cf-chips')?.getBoundingClientRect(), room = q('.room'), mask = getComputedStyle(room).maskImage || getComputedStyle(room).webkitMaskImage, inWindow = target.closest('.win'), glass = q('.glass').getBoundingClientRect(), base = q('.stage').getBoundingClientRect();
    let [top, foot] = [0, innerHeight], [left, right] = [0, innerWidth];
    if (inWindow && !target.closest('.layer')) [top, foot, left, right] = [Math.max(top, glass.top), Math.min(foot, glass.bottom), Math.max(left, glass.left), Math.min(right, glass.right)];
    if (list) [top, foot, left, right] = [Math.max(top, list.top), Math.min(foot, list.bottom), Math.max(left, list.left), Math.min(right, list.right)];
    const cuts = inWindow ? [...mask.matchAll(/linear-gradient\((180deg|90deg)?,? ?[^#]*?rgba\(0, 0, 0, 0\) ([-\d.]+)px.*?rgba\(0, 0, 0, 0\) ([-\d.]+)px\)/g)] : [];
    for (const [, way, from, until] of cuts) if (way === '90deg') { left = Math.max(left, base.left + +from); right = Math.min(right, base.left + +until); } else { top = Math.max(top, base.top + +from); foot = Math.min(foot, base.top + +until); }
    const share = Math.max(0, Math.min(b.right, right) - Math.max(b.left, left)) * Math.max(0, Math.min(b.bottom, foot) - Math.max(b.top, top)) / (b.width * b.height);
    if (share < .9) said.push(`only ${Math.round(share * 100)} % of the control is seen`);
    if (tip[0] < left || tip[0] > right || tip[1] < top || tip[1] > foot) said.push('the pointer is outside');
  }
  const pressed = target && (target.matches('.down') || target.closest('.down') || id === 'paste' && q('.flip.down') || id === 'menu' && name === 'fox' && q('.paw.down'));
  // A word in a text is no button. It gets selected after the second click.
  if (!pressed && name !== '.word') { const other = q('.face .down,.layer .down,.cm .down,.hot.down,.paw.down'); said.push(other ? `presses "${other.textContent.trim().slice(0, 24) || other.className}" instead` : 'nothing is pressed'); }
  const b = target?.getBoundingClientRect();
  return { said, tip, size: b ? [Math.round(b.width), Math.round(b.height)] : [0, 0] };
}

async function run(browser, size) {
  const touch = size.endsWith('t'), [width, height] = size.replace('t', '').split('x').map(Number), faults = [];
  const context = await steady(await browser.newContext({ viewport: { width, height }, hasTouch: touch, isMobile: touch, deviceScaleFactor: 1.5 })), page = await context.newPage();
  page.on('pageerror', error => faults.push('ERROR ' + error.message));
  await page.addInitScript({ path: path.join(__dirname, '../film/tour-film/clock.js') });
  await page.goto(address);
  // Everything has to be here, or the scenes are still pictures.
  const whole = await page.evaluate(async () => { for (let i = 0; i < 600 && !document.documentElement.classList.contains('loaded'); i++) { tourClock.advance(.04); await tourClock.wait(30); } return document.documentElement.classList.contains('loaded'); });
  if (!whole) faults.push('the page never got everything');
  let count = 0;
  const go = by => page.evaluate(by => { if (by > 0) tourClock.advance(by); return tourClock.drawn(); }, by), scenes = await page.evaluate(() => [...document.querySelectorAll('.line a')].map(a => a.hash.slice(1)));
  for (const id of scenes) {
    if (only && !only.split(',').includes(id)) continue;
    await page.evaluate(async id => { document.querySelector(`.line a[href="#${id}"]`).click(); await tourClock.drawn(); }, id);
    let now = 0;
    for (const { at, name } of presses.filter(press => press.id === id).sort((a, b) => a.at - b.at)) {
      await go(at - .03 - now); now = at - .03;
      const { said, tip, size: [w, h] } = await page.evaluate(look, { id, name }); count++;
      const wide = Math.min(width, 260), high = Math.min(height, 180), file = `${size}-${id}-${String(Math.round(at * 100)).padStart(4, '0')}`;
      await page.screenshot({ path: `${out}/${file}.png`, clip: { x: Math.max(0, Math.min(width - wide, tip[0] - wide / 2)), y: Math.max(0, Math.min(height - high, tip[1] - high / 2)), width: wide, height: high } }).catch(() => {});
      if (said.length) faults.push(`${id} ${at.toFixed(2)} s, ${name} (${w}x${h}): ${said.join(', ')}`);
    }
    // To its end, so the next scene begins as it does in the tour.
    await go(plan.TIME[id][0] - now);
  }
  await context.close();
  console.log(`${size}: ${count} presses, ${faults.length ? faults.length + ' faults' : 'no faults'}`);
  for (const row of faults) console.log('  ' + row);
  return faults.length;
}

(async () => {
  const browser = await chromium.launch({ executablePath: exe, args: gpu }), list = sizes.split(',');
  let bad = 0;
  await Promise.all([0, 1, 2].map(async n => { for (let i = n; i < list.length; i += 3) bad += await run(browser, list[i]); }));
  await browser.close(); process.exitCode = bad ? 1 : 0;
})().catch(error => { console.error(error.message); process.exitCode = 1; });
