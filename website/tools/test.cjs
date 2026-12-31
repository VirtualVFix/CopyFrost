// SPDX-License-Identifier: GPL-3.0-or-later
// node tools/test.cjs     tests that need no browser: the scrolling of the tour, the start of the opening, and if the films follow the page
const test = require('node:test'), assert = require('node:assert/strict'), { readFileSync, existsSync } = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const read = file => readFileSync(path.join(__dirname, '..', file), 'utf8');

// flow.js with a clock of its own. A move is [ms, px], or [ms, px, true] for a notch of a wheel, or 'down', 'two' (a second finger, a zoom) and 'up' for fingers.
const SCENE = 480, LAST = 12;
function scroll(moves, { start = 0, first } = {}) {
  let now = 1e5, y = start, timers = [], count = 0, going = false;
  const listeners = {}, emit = (name, event) => (listeners[name] || []).forEach(call => call(event));
  const page = {
    innerHeight: 800, Math, Number, performance: { now: () => now },
    setTimeout: (call, wait) => (timers.push({ id: ++count, at: now + wait, call }), count),
    clearTimeout: id => { timers = timers.filter(timer => timer.id !== id); },
    addEventListener: (name, call) => (listeners[name] ||= []).push(call),
    scrollTo: ({ top }) => { const to = Math.round(top); if (to !== y) { y = to; emit('scroll', {}); } },
  };
  Object.defineProperty(page, 'scrollY', { get: () => y });
  page.window = page; vm.createContext(page); vm.runInContext(read('page/flow.js'), page);
  const flow = page.CFFlow({ last: LAST, place: i => i > LAST ? LAST * SCENE + 900 : i * SCENE, enter: (i, from, own = false) => { going = own; }, touched() { going = false; } });
  const until = time => {
    for (let next; (next = timers.filter(timer => timer.at <= time).sort((a, b) => a.at - b.at)[0]);) { timers = timers.filter(timer => timer !== next); now = next.at; next.call(); }
    now = time;
  };
  const begin = now;
  if (first) first(flow);
  for (const [ms, move, notch] of moves) {
    until(begin + ms);
    if (move === 'down' || move === 'two') emit('touchstart', { touches: move === 'two' ? [1, 1] : [1] }); else if (move === 'up') emit('touchend', { touches: [] }); else if (move === 'next') flow.go(flow.goal + 1, true);
    else { emit('wheel', { deltaY: notch ? move + .5 : move, deltaMode: 0 }); y = Math.max(0, y + move); emit('scroll', {}); }
  }
  until(begin + 1e4 + moves.at(-1)[0]);
  return [flow.goal, going ? 'plays on' : 'stays'];
}
const swipe = (at, way = 1) => [40, 90, 120, 90, 60, 40, 25, 15, 8, 5, 3, 2, 1, 1].map((px, i) => [at + i * 16, px * way]);
const finger = (at, px = [60, 80, 80]) => [[at, 'down'], ...px.map((move, i) => [at + 16 * (i + 1), move]), [at + 400, 'up']];
const steps = (count, px) => Array.from({ length: count }, (_, i) => [i * 16, px]);
for (const [name, moves, ...wanted] of [
  ['one swipe from the top', swipe(0), 1, 'plays on'],
  ['one notch of 4 px from the top', [[0, 4, true]], 1, 'plays on'],
  ['one notch of 100 px from the top', [[0, 100, true]], 1, 'plays on'],
  ['a swipe with a tail of 4 px', [...swipe(0), [700, 4], [720, 4]], 1, 'plays on'],
  ['a tremble of 4 px after 3 s', [...swipe(0), [3000, 4], [3020, 4]], 1, 'plays on'],
  ['two notches, 300 ms apart', [[0, 100, true], [300, 100, true]], 2, 'plays on'],
  ['two notches, 2 s apart', [[0, 100, true], [2000, 100, true]], 2, 'stays'],
  ['a second swipe after 3 s', [...swipe(0), ...swipe(3000)], 2, 'stays'],
  ['a swipe back up after 3 s', [...swipe(0), ...swipe(3000, -1)], 0, 'stays'],
  ['up to the top, then down again', [...swipe(0), ...swipe(3000, -1), ...swipe(6000)], 1, 'plays on'],
  ['half a scene and back', [...swipe(0), [3000, 60], [3100, -60]], 1, 'stays'],
  ['a long scroll from the top', steps(24, 100), 5, 'plays on'],
  ['a finger from the top', finger(0), 1, 'plays on'],
  ['a finger again after 3 s', [...finger(0), ...finger(3000, [90, 90, 90])], 2, 'stays'],
  ['two fingers zoom in a scene', [...swipe(0), [3000, 'down'], [3030, 'two'], [3050, 150], [3066, 150], [3082, 150], [3400, 'up']], 1, 'plays on'],
  ['a swipe after a zoom', [...swipe(0), [3000, 'two'], [3050, 150], [3066, 150], [3082, 150], [3400, 'up'], ...swipe(5000)], 2, 'stays'],
  ['from the top past the tour', steps(60, 130), 13, 'stays'],
  ['the tour goes on by itself', [...swipe(0), [3000, 'next'], [6000, 'next']], 3, 'plays on'],
  ['the tour goes on by itself, then a swipe', [...swipe(0), [3000, 'next'], [6000, 'next'], ...swipe(9000)], 4, 'stays'],
]) test(name, () => assert.deepEqual(scroll(moves), wanted));
test('from below up into the tour', () => assert.equal(scroll(swipe(0, -1), { start: LAST * SCENE + 1000, first: flow => flow.free() })[1], 'stays'));

const { behind } = require('../film/tour-film/follow.cjs'), tour = read('page/take.js'), page = read('page/index.html');
const change = (text, from, to) => { assert.ok(text.includes(from), from); return text.replace(from, to); };
test('the films follow the page', () => assert.deepEqual(behind(), []));
test('a longer rest of a scene leaves the films alone', () => assert.deepEqual(behind({ tour: change(tour, 'paste: [7, 1.5]', 'paste: [7, 2]') }), []));
test('a moment that moved is found', () => {
  assert.deepEqual(behind({ tour: change(tour, 'paste: [7, 1.5]', 'paste: [7.5, 1.5]') }), ['TIME in take.js']);
  assert.deepEqual(behind({ tour: change(tour, 'FLIP = 3.3', 'FLIP = 3.4') }), ['FLIP in take.js']);
});
test('a new headline is found', () => assert.deepEqual(behind({ page: change(page, 'Click the fox.', 'Meet the fox.') }), ['the headline of menu: the films say "Click the fox."']));

// The opening starts when it plays to its end. A line of so many kbit/s brings the real file, and the page asks every quarter of a second.
const { pictures, weight } = require('../film/tools/weight.cjs'), { lasts, pace } = (() => { const page = {}; page.window = page; vm.createContext(page); vm.runInContext(read('page/opening.js'), page); return page.CFOpening; })();
const FILMS = ['opening', 'opening-small', 'opening-tall'], file = name => path.join(__dirname, '../shared/video', name + '.mp4');
// A second after the first of it has come, the page measures the line from there.
function play(name, kbit, told = true, late = .3) {
  const film = pictures(file(name)), weights = weight(file(name)).split(' ').map(Number), bytes = s => Math.max(0, Math.min(film.bytes, (s - late) * kbit * 125));
  // Chrome tells how many bytes are here as if every second weighed the same. Safari and Firefox tell the real second.
  const here = s => told ? bytes(s) / film.bytes * film.seconds : (film.pictures.findLast(([, end]) => end <= bytes(s)) || [0])[0];
  let start = .25, came = 0, mark = 0;
  const speed = () => { const from = start - mark > 1 ? mark : 0; return pace(weights, film.seconds, from && here(from), here(start), start - from); };
  while (!lasts(weights, film.seconds, 0, here(start), speed()) && start < 1000) { start += .25; if (here(start) > .1) came ||= start; if (came && start - came > 1) mark ||= start; }
  return { start, short: film.pictures.filter(([at, end]) => bytes(start + at) < end).length };
}
for (const name of FILMS) test(`${name} never stops, however slow the line is`, () => {
  for (const kbit of [230, 300, 400, 500, 600, 750, 900, 1000, 1300, 1600, 2000, 2700, 3500, 5000, 9000, 12000]) for (const told of [true, false]) for (const late of [.3, 2.5]) assert.deepEqual([kbit, told, late, play(name, kbit, told, late).short], [kbit, told, late, 0]);
});
test('a fast line starts the opening at once', () => { for (const [name, kbit, most] of [['opening', 9000, 1.6], ['opening-small', 1600, 2.6], ['opening-tall', 1600, 3], ['opening-tall', 9000, 1]]) assert.ok(play(name, kbit).start <= most, `${name} at ${kbit}: ${play(name, kbit).start} s`); });
test('a server that takes long to answer keeps the opening back only for that time', () => { for (const [name, kbit, most] of [['opening-small', 400, 14], ['opening-small', 1440, 6], ['opening-tall', 1440, 8]]) assert.ok(play(name, kbit, true, 2.5).start <= most, `${name} at ${kbit}: ${play(name, kbit, true, 2.5).start} s`); });
for (const name of FILMS) test(`the page knows the weight of ${name}`, () => assert.ok(read('page/index.html').includes(`${name}.mp4" data-weight="${weight(file(name))}"`)));

// What a slow line sees first (?simple) has to follow the tour, too.
test('the slides end where their scene ends, and the page knows the place of each scene', () => {
  const text = read('page/take.js'), html = read('page/index.html'), line = start => text.split('\n').find(row => row.trim().startsWith(start)), from = text.indexOf('const SLIDES = {');
  const { TIME, SLIDES, IDS } = vm.runInNewContext([line('const IDS =').replace(/, LAST.*/, ';'), line('const TIME ='), line('const VIEWS ='), line('const ASK ='), line('const STEP_AT ='), line('const pasting =').replace(/pasting = [^,]+, /, ''), text.slice(from, text.indexOf('\n    };', from) + 7), '({ TIME, SLIDES, IDS })'].join('\n'));
  for (const id of IDS) {
    const slides = SLIDES[id]; assert.equal(slides.at(-1)[1], TIME[id][0], `the last slide of ${id}`); assert.equal(slides[0][0], 0, `the first slide of ${id}`);
    slides.forEach(([at, second], i) => { if (i) assert.ok(at > slides[i - 1][0] && second > slides[i - 1][1], `slide ${i + 1} of ${id}`); });
  }
  assert.deepEqual([...html.matchAll(/<section class="scene[^"]*" id="(\w+)" style="--i:(\d+)"/g)].map(([, id, i]) => `${id} ${i}`), IDS.slice(1).map((id, i) => `${id} ${i + 1}`).join().split(','));
  for (const [, name] of html.matchAll(/data-small="img\/still\/([^"]+)"/g)) assert.ok(existsSync(path.join(__dirname, '../page/img/still', name)), name);
});
// A slow line gets the first view first. What stands below it or adds to the page waits.
test('nothing below the first view loads with it', () => {
  const html = read('page/index.html'), FIRST = ['img/icon.webp', '../shared/video/opening-poster.webp', 'img/aurora.svg'], groups = new Set([...html.matchAll(/data-for="(\w+)"/g)].map(([, group]) => group));
  for (const [tag, src] of html.matchAll(/<img\b[^>]*?\ssrc="([^"]+)"[^>]*>/g)) assert.ok(FIRST.includes(src) || /loading="lazy"/.test(tag) && /width="\d+" height="\d+"/.test(tag), `${src} needs loading="lazy", width and height`);
  for (const [tag, src] of html.matchAll(/<script\b[^>]*?\ssrc="([^"]+)"[^>]*>/g)) assert.match(tag, /\sdefer\b/, src);
  for (const [tag] of html.matchAll(/<video\b[^>]*>/g)) assert.match(tag, /preload="none"/);
  for (const group of groups) assert.ok(read('page/take.js').includes(`part('${group}'`), `the scripts of ${group} don't wait for the opening: load them with part() in take.js`);
});
test('each scene has a still picture for a slow line', () => {
  for (const [, id, inside] of read('page/index.html').matchAll(/<section class="scene[^"]*" id="(\w+)"[^>]*>([\s\S]*?)<\/section>/g)) if (id !== 'top') assert.match(inside, /<figure class="still[\s\S]*<img src="[^"]+" data-small="img\/still\/[^"]+"[^>]* alt="[^"]{20,}"/, id);
});
test('the small pictures for a slow line are made of those in the page', () => {
  const { execFileSync } = require('node:child_process'), { mkdtempSync, readdirSync, rmSync } = require('node:fs'), out = mkdtempSync(path.join(require('node:os').tmpdir(), 'stills-')), now = path.join(__dirname, '../page/img/still');
  try {
    execFileSync('bash', [path.join(__dirname, 'stills.sh'), out]);
    assert.deepEqual(readdirSync(now), readdirSync(out), 'run tools/stills.sh');
    for (const name of readdirSync(out)) assert.ok(readFileSync(path.join(out, name)).equals(readFileSync(path.join(now, name))), `${name} is old: run tools/stills.sh`);
  } finally { rmSync(out, { recursive: true }); }
});
