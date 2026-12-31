// SPDX-License-Identifier: GPL-3.0-or-later
// The motion behind the first words (page/opening.js) on a page, a line and a clock of its own. tools/test.cjs runs this, too.
const test = require('node:test'), assert = require('node:assert/strict'), { readFileSync } = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const code = readFileSync(path.join(__dirname, '../page/opening.js'), 'utf8');
const SECONDS = { freeze: 5.5, find: 4.7, themes: 4.4, transform: 9.2, filter: 4.5, menu: 7, screenshot: 8, media: 7.05, secret: 6.4, edit: 6.2 }, NAMES = Object.keys(SECONDS), long = src => SECONDS[/(\w+?)(?:-\w+)?\.mp4$/.exec(src)?.[1]] || 0, KILOBYTES = { large: 860, small: 270, tall: 350, still: 60 };

// kbit and wait: the line, in kbit/s and seconds until the server answers. lost: files that are missing. dead: files that never answer. page: kbit/s that the page has seen before.
function open({ kbit = 40000, wait = .05, page: known = kbit, upright = false, compact = false, calm = false, save = false, file = false, lowPower = false, stills, lost = () => false, dead = () => false } = {}) {
  let now = 0, id = 0, timers = [], requests = [];
  const seen = [], asked = [], unbroken = [], fault = name => Object.assign(new Error(name), { name });
  const set = (...names) => { const all = new Set(names); return { all, contains: name => all.has(name), add: name => all.add(name), remove: name => all.delete(name), toggle: (name, on = !all.has(name)) => (on ? all.add(name) : all.delete(name), on) }; };
  const listens = () => { const calls = {}; return { addEventListener: (name, call) => (calls[name] ||= []).push(call), emit: name => (calls[name] || []).forEach(call => call({})) }; };
  const media = (query, matches) => ({ ...listens(), media: query, matches });
  const queries = { upright: media('u', upright), compact: media('c', compact), calm: media('m', calm) };
  // One line for everything: what's on its way shares it.
  const get = (address, size, signal) => new Promise((yes, no) => {
    const request = { address, left: size * 8, from: dead(address) ? Infinity : now + wait, yes: () => lost(address) ? no(fault('lost')) : yes(), since: now }; asked.push(address); requests.push(request);
    signal?.addEventListener('abort', () => { requests = requests.filter(one => one !== request); no(fault('AbortError')); });
  });
  const picture = (name, i) => {
    const image = { dataset: { src: name + '.webp' }, src: i ? '' : name + '.webp', removeAttribute() { this.src = ''; }, decode() { return get(this.src, KILOBYTES.still); } };
    const back = { menu: '0.4,5.6', screenshot: '0.4,6.6' }[name];
    return { name, classList: set(...i ? [] : ['on']), dataset: { at: '3', ...i ? {} : { here: 'yes' }, ...back ? { back } : {}, large: name + '.mp4', small: name + '-small.mp4', tall: name + '-tall.mp4' }, querySelector: () => image, querySelectorAll: () => [] };
  };
  const video = () => {
    let src = '', time = 0;
    const it = { ...listens(), classList: set(), dataset: {}, preload: 'none', paused: true, ended: false, removeAttribute() { src = ''; }, load() {},
      play() { if (lowPower) return Promise.reject(fault('NotAllowedError')); if (it.ended) { it.ended = false; time = 0; } it.paused = false; return Promise.resolve(); }, pause() { it.paused = true; } };
    Object.defineProperties(it, { duration: { get: () => long(src) }, src: { get: () => src, set: to => { src = to; time = 0; it.ended = false; it.paused = true; } }, currentTime: { get: () => time, set: to => { time = to; it.ended = false; } } });
    return it;
  };
  const slides = NAMES.map(picture), films = [video(), video()], box = { classList: set(), dataset: {}, querySelectorAll: selector => selector === 'video' ? films : slides };
  const span = { textContent: '' }, button = { ...listens(), dataset: {}, classList: set(), hidden: true };
  const world = {
    Math, Number, Promise, AbortController, location: { protocol: file ? 'file:' : 'https:' }, navigator: { connection: { saveData: save } },
    URL: { createObjectURL: ([[piece]]) => 'blob:' + piece.address }, Blob: Array, document: { hidden: false, addEventListener() {}, querySelector: selector => selector === '.loop' ? box : selector === '.pause' ? button : span },
    matchMedia: query => query.includes('reduced') ? queries.calm : query.includes('aspect') ? queries.upright : queries.compact,
    performance: { now: () => now * 1000, getEntriesByType: () => [{ transferSize: 50000, requestStart: 0, startTime: 0, responseStart: 0, responseEnd: 400 / known * 1000 }] },
    setInterval: (call, ms) => timers.push({ id: ++id, every: ms / 1000, at: now + ms / 1000, call }), setTimeout: (call, ms = 0) => { timers.push({ id: ++id, at: now + ms / 1000, call }); return id; }, clearTimeout: gone => { timers = timers.filter(timer => timer.id !== gone); },
    // The film comes in pieces, as many as the line brings.
    fetch: async (address, { signal } = {}) => {
      if (file) throw fault('TypeError');
      const kilobytes = KILOBYTES[/-(small|tall)/.exec(address)?.[1] || 'large'], whole = get(address, kilobytes, signal), request = requests.at(-1); let given = 0, over = false; whole.then(() => { over = true; }, () => {});
      await new Promise((yes, no) => { request.answer = yes; whole.catch(no); });
      const read = async () => { for (;;) { const here = over ? kilobytes * 1024 : kilobytes * 1024 - Math.max(0, request.left) * 128; if (here - given >= 1) { const value = { length: here - given, address }; given = here; return { done: false, value }; } if (over) return { done: true }; await Promise.race([whole, new Promise(done => { request.more = done; })]); } };
      return { ok: true, headers: { get: () => String(kilobytes * 1024) }, body: { getReader: () => ({ read }) } };
    },
  };
  const outside = listens(); world.addEventListener = outside.addEventListener;
  world.window = world; vm.createContext(world); vm.runInContext(code, world);
  const it = world.CFOpening(stills), STEP = .05, settle = () => new Promise(setImmediate);
  const on = () => { const film = films.filter(film => film.classList.contains('on')), still = slides.filter(slide => slide.classList.contains('on')); assert.equal(film.length + still.length, 1, `${film.length} films and ${still.length} stills are shown`); return film.length ? /(\w+?)(?:-\w+)?\.mp4$/.exec(film[0].src)[1] : still[0].name + ' still'; };
  async function run(seconds) {
    for (const until = now + seconds; now < until;) {
      now += STEP;
      const going = requests.filter(one => one.from <= now); for (const one of going) { one.left -= kbit * STEP / going.length; if (!lost(one.address)) one.answer?.(); one.more?.(); }
      for (const one of going.filter(one => one.left <= 0)) { requests = requests.filter(other => other !== one); one.yes(); }
      for (const film of films) if (!film.paused && !film.ended) { film.currentTime += STEP; if (film.currentTime >= film.duration) { film.ended = true; film.paused = true; film.emit('ended'); } }
      await settle();
      for (const timer of [...timers]) if (timer.at <= now) { if (timer.every) timer.at += timer.every; else timers = timers.filter(other => other !== timer); timer.call(); }
      await settle();
      if (on() !== seen.at(-1)?.[1]) seen.push([+now.toFixed(2), on()]);
      const front = films.find(film => film.classList.contains('on')); unbroken.push(!front || !front.paused || front.ended);
    }
  }
  return { it, run, seen, asked, outside, line: (...is) => { [kbit, wait] = is; }, films, queries, button, on, names: () => seen.map(([, name]) => name), loads: () => requests.filter(({ from }) => from < Infinity).map(({ address }) => address).filter(name => name.endsWith('.mp4')), moves: () => films.some(film => film.classList.contains('on') && !film.paused), whole: () => unbroken.every(Boolean),
    also: get, async starts(seconds) { this.it.turn(); this.it.load(); await run(seconds); return this; } };
}
const films = names => names.filter(name => !name.endsWith('still')), first = names => [...new Set(names.map(name => name.split(' ')[0]))];

test('the parts come in their order first', async () => { const { seen, names } = await open().starts(67); assert.deepEqual(names().filter((name, i) => i || !name.endsWith('still')).slice(0, 10), NAMES); assert.ok(seen.find(([, name]) => name === 'freeze')[0] < 1); });
test('then the order changes, no part comes twice within four, and none is left behind', async () => {
  const { names } = await open().starts(67 * 12), all = films(names()), rounds = []; assert.ok(all.length > 110);
  for (let i = 0; i < all.length; i++) assert.ok(!all.slice(Math.max(0, i - 3), i).includes(all[i]), `${all[i]} comes again after ${all.slice(i - 3, i)}`);
  for (let i = 10; i <= all.length; i++) { const counts = NAMES.map(name => all.slice(0, i).filter(one => one === name).length); assert.ok(Math.max(...counts) - Math.min(...counts) <= 3, `after ${i} parts they were shown ${counts} times`); }
  for (let i = 10; i + 10 <= all.length; i += 10) rounds.push(all.slice(i, i + 10).join()); assert.ok(new Set(rounds).size > rounds.length - 2, 'the rounds are the same');
  for (const name of NAMES) assert.ok(new Set(all.filter((_, i) => all[i - 1] === name)).size > 3, `after ${name} always comes the same`);
});
test('on a slow line still pictures stand among the films that are here, and no film stops', async () => {
  for (const [kbit, wait, share] of [[400, .4, .6], [400, 2, .5], [250, .4, .3], [750, .2, .8], [1440, .56, .9]]) {
    const { names, seen, whole } = await open({ kbit, wait }).starts(110), all = names(), moving = films(all).length / all.length, line = `${kbit} kbit/s: ${all}`;
    assert.ok(moving >= share, `${moving.toFixed(2)} of the parts move, ${line}`); assert.deepEqual(first(all).slice(0, 4), NAMES.slice(0, 4), line); assert.ok(whole(), line);
    const from = all.findIndex(name => !name.endsWith('still')); for (let i = from + 2; i < all.length; i++) assert.ok(all.slice(i - 2, i + 1).some(name => !name.endsWith('still')), `three stills in a row, ${line}`);
    assert.equal(new Set(NAMES.filter(name => first(all).includes(name))).size, 10, `not all parts were seen, ${line}`); assert.ok(seen.every(([at], i) => !i || at - seen[i - 1][0] < 13), line);
  }
});
test('a still gives way to its film as soon as that is here', async () => { const { names } = await open({ kbit: 400, wait: 2 }).starts(40), all = names(); assert.ok(all.some((name, i) => all[i + 1] && name === all[i + 1] + ' still'), all.join()); });
test('the line decides which file comes', async () => {
  assert.ok((await open().starts(3)).asked[0] === 'freeze.mp4'); assert.ok((await open({ kbit: 1500 }).starts(3)).asked.includes('freeze-small.mp4'));
  const only = async (given, kind) => { const asked = (await open(given).starts(4)).asked.filter(name => name.endsWith('.mp4')); assert.ok(asked.length > 1 && asked.every(name => name.includes(kind)), asked.join()); };
  await only({ compact: true }, '-small'); await only({ upright: true }, '-tall'); await only({ upright: true, kbit: 1500 }, '-tall');
});
test('a large film that takes too long gives way to a small one', async () => { const { asked } = await open({ kbit: 900, page: 9000 }).starts(12), kinds = asked.filter(name => name.endsWith('.mp4')); assert.equal(kinds[0], 'freeze.mp4'); assert.ok(kinds.length > 2 && kinds.slice(1).every(name => name.includes('-small')), kinds.join()); });
test('only the films of the next parts are fetched ahead', async () => { const { asked } = await open().starts(4); assert.deepEqual(asked, ['freeze.mp4', 'find.mp4', 'themes.mp4', 'transform.mp4']); });
test('the rest of the page gets the line while the next film is here', async () => {
  const page = open({ kbit: 400 }), free = []; page.it.turn(); page.it.load(); const ask = () => page.it.free().then(() => { free.push(page.names().at(-1)); }); await page.run(.3); ask(); await page.run(4); assert.deepEqual(free, []); await page.run(14); assert.equal(free.length, 1); assert.ok(!free[0].endsWith('still'), free[0]);
  // Then somebody takes half of the line, again and again. The films still come.
  const shared = open({ kbit: 400 }); let taken = 0; shared.it.turn(); shared.it.load(); (async () => { for (let i = 0; i < 8; i++) { await shared.it.free(); taken++; await shared.also(`rest-${i}.js`, 150); } })(); await shared.run(100); assert.equal(taken, 8); assert.ok(films(shared.names()).length > 6, shared.names().join());
});
test('who leaves takes the line along, and finds the motion again', async () => {
  const page = await open({ kbit: 400 }).starts(3); let free = false; page.it.free().then(() => { free = true; }); page.it.near(false); await page.run(.5); assert.ok(free); assert.deepEqual(page.loads(), []);
  await page.run(20); assert.deepEqual(page.loads(), []); page.it.near(true); await page.run(12); assert.ok(page.moves(), page.names().join());
  page.it.near(false); await page.run(1); assert.ok(!page.moves()); const { length } = page.seen; await page.run(30); assert.equal(page.seen.length, length); page.it.near(true); await page.run(.5); assert.ok(page.moves());
});
test('when all the rest is here the next films load although nobody sees them', async () => { const page = await open({ kbit: 1500 }).starts(.2); page.it.near(false); await page.run(3); page.it.last(); await page.run(12); assert.deepEqual(new Set(page.asked), new Set(['freeze-small.mp4', 'find-small.mp4', 'themes-small.mp4'])); page.it.near(true); await page.run(.6); assert.ok(page.moves()); });
test('Pause motion holds everything, and Play motion goes on', async () => {
  const page = await open().starts(9); page.button.emit('click'); await page.run(1); const at = page.on(), { length } = page.asked, time = page.films.find(film => film.classList.contains('on')).currentTime; await page.run(20); assert.ok(!page.moves()); assert.equal(page.on(), at); assert.equal(page.asked.length, length);
  page.button.emit('click'); await page.run(.2); assert.ok(page.moves()); assert.equal(page.on(), at); assert.ok(page.films.find(film => film.classList.contains('on')).currentTime - time < .4);
  const still = await open({ kbit: 400 }).starts(2); still.button.emit('click'); await still.run(8); assert.deepEqual(still.loads(), []); assert.equal(still.seen.length, 1);
});
test('reduced motion, saved data and Low Power Mode keep one still picture', async () => {
  for (const kind of ['calm', 'save', 'lowPower']) { const page = await open({ [kind]: true }).starts(15); assert.deepEqual(page.names(), ['freeze still'], kind); if (kind !== 'lowPower') assert.deepEqual(page.asked, [], kind); }
  const page = await open({ calm: true }).starts(2); page.button.emit('click'); await page.run(3); assert.ok(page.moves());
});
// ?style=simplify. take.js lets the stills turn and tells if the first screen is seen, but never says that films may come.
test('the simplified page never asks for a film, also after two presses on Pause motion', async () => {
  const page = open({ stills: true }); page.it.turn(); await page.run(15); page.button.emit('click'); await page.run(1); page.button.emit('click'); const { length } = page.seen; page.it.near(false); await page.run(1); page.it.near(true); await page.run(44);
  assert.deepEqual(page.asked.filter(name => name.endsWith('.mp4')), []); assert.ok(page.seen.length - length > 5, `the stills stand still: ${page.names()}`);
});
test('with stills no call brings a film', async () => { const page = open({ stills: true }); page.it.turn(); page.it.load(); await page.run(5); page.it.last(); await page.run(10); assert.deepEqual(page.asked.filter(name => name.endsWith('.mp4')), []); });
test('a line that is almost dead shows stills, and the films come last', async () => { const page = await open({ kbit: 150 }).starts(20); assert.ok(page.asked.every(name => name.endsWith('.webp')), page.asked.join()); page.it.last(); await page.run(40); assert.ok(films(page.names()).length); });
test('on a line that is almost dead, Pause motion and Play motion bring the films', async () => {
  const page = await open({ kbit: 150 }).starts(5); page.button.emit('click'); await page.run(1); page.button.emit('click'); await page.run(30); assert.ok(page.asked.some(name => name.endsWith('.mp4')), page.asked.join());
});
test('a film that never comes is a still, and it is not asked for all the time', async () => {
  const page = await open({ lost: name => name === 'themes.mp4' }).starts(67), all = page.names(); assert.ok(all.includes('themes still') && all.includes('edit'), all.join()); assert.ok(page.asked.filter(name => name === 'themes.mp4').length < 9);
  const none = await open({ lost: name => /mp4|find/.test(name) }).starts(80); assert.ok(first(none.names()).length > 6 && !none.moves(), none.names().join()); assert.ok(none.asked.length < 40, `${none.asked.length} requests`); let free = false; none.it.free().then(() => { free = true; }); await none.run(.5); assert.ok(free, 'the rest of the page waits for films that never come');
});
test('a server that stops answering holds back neither the page nor the other parts', async () => {
  const page = open({ dead: name => name === 'freeze.mp4' || name === 'freeze-small.mp4' }); let free = 0; page.it.turn(); page.it.load(); page.it.free().then(() => { free = page.seen.at(-1)[0]; }); await page.run(14); assert.ok(free, 'the page waits'); await page.run(90); assert.ok(films(page.names()).length > 4, page.names().join());
});
test('a line that breaks holds the motion up neither while it is gone nor after', async () => {
  for (const from of [4, 8, 20]) for (const kind of ['lost', 'dead']) for (const told of [true, false]) {
    let off = false; const page = open({ kbit: 1440, wait: .5, compact: true, [kind]: () => off }), when = `gone from ${from}, ${kind}, ${told ? 'the browser says when it is back' : 'nobody says that it is back'}`;
    page.it.turn(); page.it.load(); await page.run(from); off = true; const before = page.asked.length; let still = 0;
    for (let i = 0; i < 300; i++) { await page.run(1); still = page.moves() ? 0 : still + 1; assert.ok(still < 9, `nothing moves for ${still} s, ${when}: ${page.names().slice(-6)}`); }
    assert.ok(page.asked.length - before < 130, `${page.asked.length - before} requests, ${when}`);
    off = false; if (told) page.outside.emit('online'); const { length } = page.asked, shown = page.seen.length; let wait = 0; while (wait < 99 && !page.loads().length && !page.asked.slice(length).some(name => name.endsWith('.mp4'))) { await page.run(.5); wait += .5; } assert.ok(wait <= (told ? 1 : 31), `the first film is asked for after ${wait} s, ${when}`);
    await page.run(260); const names = page.names().slice(shown), late = films(names).slice(2); assert.equal(new Set(films(names)).size, 10, `${when}: ${names}`); for (let i = 3; i < late.length; i++) assert.ok(!late.slice(i - 3, i).includes(late[i]), `${late[i]} comes again too soon, ${when}: ${names}`);
  }
});
test('on a very slow line that works all parts come in their order, and no still comes twice before that', async () => {
  for (const kbit of [70, 100, 150, 200, 300, 400]) {
    const { names, seen } = await open({ kbit, wait: 2 }).starts(130), line = `${kbit} kbit/s: ${seen.map(one => one.join(' '))}`, all = names(), last = all.findIndex(name => name.startsWith(NAMES[9]));
    assert.deepEqual(first(all), NAMES, line); assert.ok(seen[last][0] < 110, line); assert.equal(new Set(all.slice(0, last)).size, last, `one came twice, ${line}`);
    assert.ok(seen.every(([at], i) => !i || !seen[i - 1][1].endsWith('still') || at - seen[i - 1][0] < 12), `a still stands too long, ${line}`);
  }
});
test('a line that turns very slow brings one new part after the other', async () => {
  for (const [from, to, compact] of [[5, 70, false], [5, 100, true], [5, 150, false], [5, 250, true], [12, 70, true], [12, 150, false]]) {
    const page = open({ kbit: 900, wait: .3, page: 5000, compact }); page.it.turn(); page.it.load(); await page.run(from); page.line(to, 2); await page.run(130);
    const line = `${to} kbit/s from ${from}: ${page.seen.map(one => one.join(' '))}`, all = page.names(), order = first(all), turns = all.map(name => name.split(' ')[0]).filter((name, i, all) => name !== all[i - 1]), fresh = turns.map((name, i) => turns.indexOf(name) === i), last = fresh.lastIndexOf(true);
    assert.deepEqual(order, NAMES.slice(0, order.length), line); assert.ok(order.length >= (to < 100 ? 6 : 8), `only ${order.length} parts, ${line}`);
    for (let i = 3; i < last; i++) assert.ok(fresh.slice(i - 3, i + 1).some(Boolean), `four old parts in a row before all were seen, ${line}`);
    assert.ok(page.seen.every(([at], i) => !i || at - page.seen[i - 1][0] < 15), `one stands too long, ${line}`);
  }
});
test('the only film that is here plays again', async () => { const page = await open({ lost: name => !/freeze/.test(name) }).starts(60); let moving = 0; for (let i = 0; i < 60; i++) { await page.run(1); moving += page.moves(); } assert.ok(moving > 45, `it moves for ${moving} of 60 s`); });
test('a picture that is lost counts for nothing', async () => { let off = true; const page = await open({ lost: name => off && !/freeze/.test(name) }).starts(120); off = false; page.outside.emit('online'); const { length } = page.seen; await page.run(75); assert.deepEqual(films(page.names().slice(length)).filter(name => name !== 'freeze').slice(0, 9), NAMES.slice(1)); });
test('a paused film stays where it is, also when the browser takes it back to its beginning', async () => {
  const page = await open().starts(9), front = () => page.films.find(film => film.classList.contains('on')); page.button.emit('click'); await page.run(1); const at = front().currentTime; assert.ok(at > 1); page.it.near(false); await page.run(1); page.it.near(true); front().currentTime = 0; await page.run(.6); assert.ok(Math.abs(front().currentTime - at) < .4, `${front().currentTime} and not ${at}`); assert.ok(!page.moves());
});
test('a phone that is turned gets the other cut', async () => { const page = await open({ upright: true }).starts(8); page.queries.upright.matches = false; page.queries.upright.emit('change'); await page.run(.1); assert.ok(!page.moves()); await page.run(4); assert.ok(page.moves()); assert.ok(!page.films.find(film => film.classList.contains('on')).src.includes('-tall')); });
test('a page that is opened from a file plays its films', async () => { const page = await open({ file: true }).starts(14); assert.deepEqual(page.names().slice(-3), NAMES.slice(0, 3)); });
test('the tour knows when the camera stands one step back', async () => { const page = await open().starts(1); for (let i = 0; i < 650; i++) { await page.run(.1); const name = page.on(), time = page.films.find(film => film.classList.contains('on')).currentTime; assert.equal(page.it.far, ['menu', 'screenshot'].includes(name) && time > .4 && time < (name === 'menu' ? 5.6 : 6.6), `${name} ${time}`); } assert.ok(page.names().includes('edit')); });
