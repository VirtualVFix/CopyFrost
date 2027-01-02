// SPDX-License-Identifier: GPL-3.0-or-later
// The seasons of the page (page/events.js): their ring, how long each lasts, which one a visitor starts in, what the browser keeps of
// them and what the address may ask for. And the loading of the scripts of a style (page/later.js). tools/test.cjs runs this, too.
const test = require('node:test'), assert = require('node:assert/strict'), { readFileSync, existsSync } = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const PAGE = process.env.PAGE || path.join(__dirname, '../page'), read = file => readFileSync(path.join(PAGE, file), 'utf8');
const KEY = 'copyfrost-seasons', MINUTE = 60000;

// A storage that notes each thing that is asked of it. faults: which calls throw.
function storage(held, faults = '') {
  const kept = new Map(held === undefined ? [] : [[KEY, held]]), calls = [];
  const does = (name, run) => (...its) => { calls.push([name, ...its]); if (faults.includes(name)) throw new Error(`${name} is not allowed`); return run(...its); };
  return {
    kept, calls, getItem: does('getItem', key => kept.has(key) ? kept.get(key) : null), setItem: does('setItem', (key, value) => { kept.set(key, String(value)); }),
    removeItem: does('removeItem', key => { kept.delete(key); }), clear: does('clear', () => kept.clear()), key: does('key', i => [...kept.keys()][i] ?? null), get length() { return kept.size; },
  };
}
// events.js on a page of its own. local: its local storage, or 'blocked', where already the word localStorage throws. chance: what Math.random() gives there.
function load({ local = storage(), chance } = {}) {
  const session = storage(), cookies = [], page = { URLSearchParams, Date, sessionStorage: session, location: { search: '' } };
  page.document = { documentElement: { dataset: {}, classList: { toggle() {}, add() {}, remove() {} } }, querySelector: () => null, querySelectorAll: () => [], set cookie(value) { cookies.push(value); }, get cookie() { return ''; } };
  page.window = page; vm.createContext(page);
  Object.defineProperty(page, 'localStorage', { get() { if (local === 'blocked') throw new Error('SecurityError: localStorage is blocked'); return local; } });
  if (chance !== undefined) vm.runInContext(`Math.random = () => ${chance}`, page);
  vm.runInContext(read('events.js'), page);
  return Object.assign(page.CFEvents, { local, session, cookies });
}

const RING = [['frost', 'Frost', 'ice'], ['first-snow', 'First snow', 'light-snow'], ['winter', 'Winter', 'snow'], ['thaw', 'Thaw', 'wet']], GONE = ['last-snow', 'spring', 'summer', 'autumn'];
const STAYS = { frost: [5, 8], 'first-snow': [2, 3], winter: [2, 3], thaw: [2, 3] };
const IDS = RING.map(([id]) => id), next = id => IDS[(IDS.indexOf(id) + 1) % IDS.length];
const STYLES = { ice: { line: 'ice' }, 'light-snow': { line: 'ice', over: 'snow' }, wet: { line: 'ice', over: 'water' }, snow: { line: 'snow' } };
const day = (year, month, date, hour = 12, minute = 0) => new Date(year, month - 1, date, hour, minute);
const july = day(2026, 7, 1), christmas = day(2026, 12, 25);
// The page's objects are of another world than the test's, so they're copied before they're compared. until may be Infinity, which a copy loses.
const copy = value => JSON.parse(JSON.stringify(value));
const dress = ({ season, style, line, over }) => copy({ season, style, line, over });
const dressed = id => { const [, , style] = RING.find(([one]) => one === id); return { season: id, style, ...STYLES[style] }; };
const CF = load();
const look = (address, date = july, luck = 0, past = []) => CF.look(address, date, luck, past);
const season = (...its) => look(...its).season, lasts = one => one.until - one.from;
// The looks of all four seasons, reached one after the other from the first one of July.
const round = luck => { const all = [look('', july, luck)]; while (all.length < 4) all.push(CF.after(all.at(-1), july, luck)); return all; };
// A look that begins now, and goes by itself in 2 to 8 minutes.
const fresh = (one, now, wanted, when) => {
  assert.equal(one.season, wanted, `${when}: the season`); assert.equal(one.from, now.getTime(), `${when}: it begins now`);
  assert.ok(lasts(one) >= 2 * MINUTE && lasts(one) <= 8 * MINUTE, `${when}: it lasts ${lasts(one)} ms`); assert.equal(one.stays, false, `${when}: stays`);
};
// check runs with these events alone, so that a day of the real ones can't get in the way.
function withEvents(events, check) {
  const real = CF.EVENTS.splice(0, CF.EVENTS.length, ...events);
  try { check(); } finally { CF.EVENTS.splice(0, CF.EVENTS.length, ...real); }
}
const event = (from, to, one = 'winter') => ({ name: `${from} to ${to}`, from, to, season: one });
const starts = cases => { for (const [date, wanted] of cases) assert.equal(season('', date), wanted, `${date.toDateString()} at ${date.toTimeString().slice(0, 5)}`); };
const on = (...days) => days.map(([wanted, ...date]) => [day(...date), wanted]);
const inZone = (zone, check) => { const was = process.env.TZ; process.env.TZ = zone; try { check(); } finally { if (was === undefined) delete process.env.TZ; else process.env.TZ = was; } };

// Point 1: the ring
test('the ring has four seasons in a fixed order, each with its name and its style', () => {
  assert.deepEqual(copy(CF.SEASONS ?? []).map(({ id, name, style }) => [id, name, style]), RING);
});
test('the four styles say what the small fox walks on and what lies on the ice, and have no names any more', () => {
  assert.deepEqual(copy(CF.STYLES), STYLES);
});
test('the usual season is frost, the storage has one key, and the chances by luck are gone', () => {
  assert.deepEqual([CF.USUAL, CF.KEY, CF.CHANCES], ['frost', KEY, undefined]);
});
test('each season of the ring is shown with the line and the cover of its style', () => {
  for (const id of IDS) assert.deepEqual(dress(look(`?season=${id}`)), dressed(id), id);
});
test('after() turns on by exactly one, and after thaw frost comes again', () => {
  let one = look(''); const seen = [one.season];
  for (let i = 0; i < 8; i++) { one = CF.after(one, july, .5); seen.push(one.season); assert.deepEqual(dress(one), dressed(one.season), `step ${i + 1}`); }
  assert.deepEqual(seen, [...IDS, ...IDS, 'frost']);
});
test('after() begins at the date it is given, and keeps stays and own of the season before', () => {
  const now = day(2026, 7, 1, 12, 7), mine = CF.after(look(''), now, .5);
  fresh(mine, now, 'first-snow', 'after the first visit'); assert.equal(mine.own, true);
  const dated = CF.after(look('?date=07-01'), now, .5, '?date=07-01'); assert.deepEqual([dated.own, dated.stays], [false, false], 'after ?date=');
  const held = CF.after(look('?season=winter'), now, .5, '?season=winter');
  assert.deepEqual([held.season, held.from, held.until, held.stays, held.own], ['thaw', now.getTime(), Infinity, true, false]);
});

// Point 2: how long a season lasts
test('frost lasts 5 to 8 minutes and the three others 2 to 3, the shortest with a luck of 0 and the longest with a luck of 1', () => {
  assert.deepEqual(copy(CF.SEASONS.map(({ id, stays }) => [id, stays])), Object.entries(STAYS));
  const short = round(0), middle = round(.5), long = round(1);
  IDS.forEach((id, i) => {
    assert.equal(short[i].season, id);
    assert.deepEqual([lasts(short[i]), lasts(long[i])], STAYS[id].map(minutes => minutes * MINUTE), id);
    assert.equal(lasts(middle[i]), (STAYS[id][0] + STAYS[id][1]) / 2 * MINUTE, `${id} with a luck of .5`);
  });
});
test('without a luck the page draws the time by chance', () => {
  const [short, long] = [0, .999].map(chance => lasts(load({ chance }).look('', july, undefined, [])));
  assert.ok(short < long && short >= 2 * MINUTE && long <= 8 * MINUTE, `${short} and ${long} ms`);
});

// Point 3: the day says which season a visitor starts in
test('the events are Christmas, First snow and Thaw, each with its first and last day and its season', () => {
  assert.deepEqual(copy(CF.EVENTS), [{ name: 'Christmas', from: '12-20', to: '01-07', season: 'winter' }, { name: 'First snow', from: '11-15', to: '12-19', season: 'first-snow' }, { name: 'Thaw', from: '03-01', to: '04-15', season: 'thaw' }]);
});
test('the first and the last day belong to the event, and the days beside them do not', () => {
  starts(on(['frost', 2026, 11, 14], ['first-snow', 2026, 11, 15], ['first-snow', 2026, 12, 19], ['winter', 2026, 12, 20], ['winter', 2027, 1, 7], ['frost', 2027, 1, 8], ['frost', 2027, 2, 28], ['thaw', 2027, 3, 1], ['thaw', 2027, 4, 15], ['frost', 2027, 4, 16], ['frost', 2028, 2, 29], ['thaw', 2028, 3, 1]));
});
test('in every year each day starts in the season of its event, and in frost on all other days', () => {
  const wrong = [];
  for (let date = day(2026, 1, 1); date.getFullYear() < 2041; date = day(date.getFullYear(), date.getMonth() + 1, date.getDate() + 1)) {
    const now = (date.getMonth() + 1) * 100 + date.getDate();
    const wanted = now >= 1220 || now <= 107 ? 'winter' : now >= 1115 && now <= 1219 ? 'first-snow' : now >= 301 && now <= 415 ? 'thaw' : 'frost';
    if (season('', date) !== wanted) wrong.push(`${date.toDateString()} isn't ${wanted}`);
  }
  assert.deepEqual(wrong.slice(0, 5), [], `${wrong.length} days are wrong`);
});
test('the day where the visitor is counts, from its first minute to its last', () => {
  // Far east and far west of Greenwich, where the day of UTC is another one for half of the day.
  for (const there of ['Pacific/Kiritimati', 'Pacific/Pago_Pago']) inZone(there, () => starts(on(['first-snow', 2026, 12, 19, 23, 59], ['winter', 2026, 12, 20, 0, 0], ['winter', 2027, 1, 7, 23, 59], ['frost', 2027, 1, 8, 0, 0])));
});
test('an event over New Year, one with a year, and the first of two that fit', () => {
  withEvents([event('11-30', '02-03')], () => starts(on(['frost', 2026, 11, 29], ['winter', 2026, 11, 30], ['winter', 2027, 2, 3], ['frost', 2027, 2, 4])));
  withEvents([event('2027-03-01', '2027-03-05')], () => starts(on(['frost', 2026, 3, 3], ['winter', 2027, 3, 1], ['winter', 2027, 3, 5], ['frost', 2027, 3, 6], ['frost', 2028, 3, 3])));
  withEvents([event('05-01', '05-10', 'thaw'), event('05-05', '05-15')], () => starts(on(['thaw', 2026, 5, 7], ['winter', 2026, 5, 12])));
  withEvents([event('05-05', '05-15'), event('05-01', '05-10', 'thaw')], () => starts(on(['winter', 2026, 5, 7], ['thaw', 2026, 5, 2])));
});
test('an event with a wrong day or an unknown season is left out, and the next event that fits still comes', () => {
  const name = 'x', from = '07-01', to = '07-03';
  const faulty = {
    'no first day': { name, to, season: 'thaw' }, 'no last day': { name, from, season: 'thaw' }, 'a day of one digit': { name, from: '7-1', to, season: 'thaw' },
    'a day that no calendar has': { name, from: '06-31', to, season: 'thaw' }, 'two forms': { name, from: '2026-07-01', to, season: 'thaw' },
    'no season': { name, from, to }, 'the old form, with chances': { name, from, to, chances: { snow: 1 } }, 'an unknown season': { name, from, to, season: 'monsoon' },
    'the name of something else': { name, from, to, season: 'constructor' }, 'a season that is gone': { name, from, to, season: 'spring' }, 'a style instead of a season': { name, from, to, season: 'snow' },
  };
  for (const [fault, one] of Object.entries(faulty)) {
    withEvents([one], () => assert.equal(season('', july), 'frost', fault));
    withEvents([one, event('07-01', '07-03')], () => assert.equal(season('', july), 'winter', `${fault}: the next event`));
  }
});

// Point 5: a visitor who comes back
const running = (id, now = july, ago = MINUTE, left = 3 * MINUTE) => [id, now.getTime() - ago, now.getTime() + left];
const over = (id, now = july, ago = 5 * MINUTE) => [id, now.getTime() - ago - 5 * MINUTE, now.getTime() - ago];
const goesOn = (one, entry, when) => { assert.deepEqual([one.season, one.from, one.until], entry, when); assert.deepEqual([one.own, one.stays], [true, false], `${when}: own and stays`); };
test('a first visit starts in the season of the day, which belongs in the history of the visitor', () => {
  const one = look('', july, .5); fresh(one, july, 'frost', 'a first visit'); assert.equal(one.own, true);
});
test('a season that is still running goes on with its own end, whatever the luck', () => {
  for (const luck of [0, .5, 1]) for (const id of IDS) goesOn(look('', july, luck, [running(id)]), running(id), id);
  goesOn(look('', july, 0, [running('winter'), running('thaw')]), running('thaw'), 'the newest is the last one of the list');
});
test('when its time is over the next season of the ring begins, also after thaw', () => {
  for (const id of IDS) { const one = look('', july, 0, [over(id)]); fresh(one, july, next(id), `after ${id}`); assert.equal(one.own, true); assert.deepEqual(dress(one), dressed(next(id))); }
  fresh(look('', july, 0, [over('thaw', july, 40 * MINUTE)]), july, 'frost', 'forty minutes later, one step and not four');
});
test('on another day without an event it goes on from where the visitor left', () => {
  const night = day(2026, 7, 2, 0, 1);
  goesOn(look('', night, 0, [running('thaw', night, 2 * MINUTE)]), running('thaw', night, 2 * MINUTE), 'begun yesterday and still running');
  fresh(look('', day(2026, 7, 9), 0, [over('first-snow', july)]), day(2026, 7, 9), 'winter', 'a week later');
});
test('on another day that is a day of an event, the season of the event begins, and the one that was there does not count', () => {
  const night = day(2026, 12, 25, 0, 1);
  for (const [when, entry, now] of [
    ['running since yesterday', running('thaw', night, 2 * MINUTE), night], ['over since yesterday', over('thaw', night, 2 * MINUTE), night],
    ['a year ago on the same day', over('thaw', day(2025, 12, 25)), christmas], ['on the first day of the event', over('thaw', day(2026, 12, 19)), day(2026, 12, 20)],
  ]) fresh(look('', now, 0, [entry]), now, 'winter', when);
  fresh(look('', day(2027, 3, 1), 0, [running('winter', day(2027, 2, 28))]), day(2027, 3, 1), 'thaw', 'Thaw begins, from a season of the day before');
});
test('a return on the same day of an event goes on from where the visitor left', () => {
  goesOn(look('', christmas, 0, [running('first-snow', christmas)]), running('first-snow', christmas), 'still running');
  fresh(look('', christmas, 0, [over('first-snow', christmas)]), christmas, 'winter', 'over');
});
test('another day is another day of the calendar where the visitor is', () => {
  inZone('Pacific/Kiritimati', () => {
    // 00:01 there is 10:01 of the day before at Greenwich, where 23:59 there was the same day.
    const night = day(2026, 12, 25, 0, 1); fresh(look('', night, 0, [running('thaw', night, 2 * MINUTE)]), night, 'winter', 'past midnight, east of Greenwich');
    const noon = day(2026, 12, 25, 14, 1); goesOn(look('', noon, 0, [running('thaw', noon, 3 * MINUTE)]), running('thaw', noon, 3 * MINUTE), 'another day at Greenwich, the same one here');
  });
  inZone('Pacific/Pago_Pago', () => { const noon = day(2026, 12, 25, 13, 1); goesOn(look('', noon, 0, [running('thaw', noon, 3 * MINUTE)]), running('thaw', noon, 3 * MINUTE), 'west of Greenwich, the same day here'); });
});
test('after a clock that was set back a season still lasts no longer than 8 minutes', () => {
  for (const back of [60 * MINUTE, 24 * 60 * MINUTE, 400 * 24 * 60 * MINUTE]) {
    const one = look('', july, 1, [['thaw', july.getTime() + back, july.getTime() + back + 5 * MINUTE]]);
    assert.ok(IDS.includes(one.season), one.season); assert.ok(one.until > july.getTime() && one.until - july.getTime() <= 8 * MINUTE, `${back / MINUTE} minutes back: it goes on for ${(one.until - july.getTime()) / MINUTE} minutes`);
  }
});
test('a frost of 10 minutes, kept from an older page, does not go on, and one of 8 minutes does', () => {
  const kept = minutes => [['frost', july.getTime() - MINUTE, july.getTime() + (minutes - 1) * MINUTE]];
  const visit = minutes => load({ local: storage(JSON.stringify(kept(minutes))) }).look('', july, 0);
  const long = visit(10); assert.ok(long.until - july.getTime() <= 8 * MINUTE, `it goes on for ${(long.until - july.getTime()) / MINUTE} minutes`);
  const right = visit(8); assert.deepEqual([right.season, right.from, right.until], kept(8)[0]);
});

// Point 4: what the browser keeps
const GOOD = [['thaw', 1000, 2000], ['winter', 3000, 4000]];
test('the history is read from one key, the newest last, and look() goes by it without being told', () => {
  const local = storage(JSON.stringify([running('thaw')])), page = load({ local });
  assert.deepEqual(copy(page.kept()), [running('thaw')]);
  assert.equal(page.look('', july, 0).season, 'thaw');
  assert.deepEqual([...new Set(local.calls.map(([name, key]) => `${name} ${key}`))], [`getItem ${KEY}`]);
});
test('no history, broken JSON and a value that is no list give an empty one, and the season of the day', () => {
  for (const held of [undefined, '', '{', 'nonsense', 'null', '5', 'true', '"thaw"', '{"0":["thaw",1,2]}', '[]']) {
    const page = load({ local: storage(held) });
    assert.deepEqual(copy(page.kept()), [], String(held)); assert.equal(page.look('', july, 0).season, 'frost', String(held));
  }
});
test('entries that are not sound are left out, and the sound ones stay', () => {
  const foreign = [null, 5, 'thaw', {}, [], ['thaw'], ['thaw', 1], ['monsoon', 1, 2], ['constructor', 1, 2], ['__proto__', 1, 2], ['thaw', '1', '2'], ['thaw', null, null], ['thaw', 1, null], [1, 2, 3]];
  assert.deepEqual(copy(load({ local: storage(JSON.stringify([GOOD[0], ...foreign, GOOD[1]])) }).kept()), GOOD);
  assert.deepEqual(copy(load({ local: storage(JSON.stringify(foreign)) }).kept()), []);
});
test('an entry with a season that is gone is left out, and the sound one before it counts', () => {
  for (const gone of GONE) {
    assert.deepEqual(copy(load({ local: storage(JSON.stringify([GOOD[0], [gone, 1000, 2000], GOOD[1], [gone, 5000, 6000]])) }).kept()), GOOD, gone);
    goesOn(load({ local: storage(JSON.stringify([running('first-snow'), running(gone)])) }).look('', july, 0), running('first-snow'), `${gone} is the newest entry`);
    fresh(load({ local: storage(JSON.stringify([running(gone)])) }).look('', july, 0), july, 'frost', `only ${gone} in the history`);
  }
});
test('keep() writes the history under that one key and nothing anywhere else', () => {
  const page = load(); page.keep(GOOD);
  assert.deepEqual([...page.local.kept.keys()], [KEY]); assert.deepEqual(JSON.parse(page.local.kept.get(KEY)), GOOD); assert.deepEqual(copy(page.kept()), GOOD);
  assert.deepEqual([page.session.calls, page.cookies], [[], []]);
});
test('keep() writes only the newest 16', () => {
  const many = Array.from({ length: 40 }, (_, i) => [IDS[i % 4], i * 1000, i * 1000 + 500]), page = load(); page.keep(many);
  assert.deepEqual(JSON.parse(page.local.kept.get(KEY)), many.slice(-16));
  page.keep(many.slice(0, 16)); assert.equal(JSON.parse(page.local.kept.get(KEY)).length, 16);
});
test('storage that throws on read, on write or already when it is named costs nothing', () => {
  for (const [what, local] of [['on read', storage(JSON.stringify([running('thaw')]), 'getItem')], ['on write', storage(undefined, 'setItem')], ['on both', storage(undefined, 'getItem setItem')], ['blocked', 'blocked']]) {
    const page = load({ local });
    assert.doesNotThrow(() => page.keep(GOOD), `keep(), ${what}`);
    assert.deepEqual(copy(page.kept()), [], `kept(), ${what}`); assert.equal(page.look('', july, 0).season, 'frost', what);
    assert.equal(page.after(page.look('', july, 0), july, 0).season, 'first-snow', what);
  }
});

// Point 10: the address
const silent = (address, date = christmas) => {
  const page = load({ local: storage(JSON.stringify([running('thaw', date)])) }), one = page.look(address, date, 0);
  page.after(one, date, 0, address);
  assert.deepEqual([page.local.calls, page.session.calls, page.cookies], [[], [], []], `${address} reads or stores something`);
  return one;
};
const held = (address, wanted) => {
  for (const date of [july, christmas]) {
    const one = silent(address, date);
    assert.deepEqual([dress(one), one.stays, one.until, one.own], [wanted, true, Infinity, false], `${address} on ${date.toDateString()}`);
    assert.deepEqual(dress(look(address, date, 0, [running('thaw', date)])), wanted, `${address}, with a history it is given`);
  }
};
test('?season= shows that one on any day, it stays, and nothing is read or stored', () => {
  for (const id of IDS) held(`?season=${id}`, dressed(id));
});
test('?style= shows the first season of the ring with that style, it stays, and nothing is read or stored', () => {
  for (const [style, id] of [['ice', 'frost'], ['light-snow', 'first-snow'], ['snow', 'winter'], ['wet', 'thaw']]) held(`?style=${style}`, dressed(id));
});
test('?line= shows the usual ice season with that line and nothing on the ice, and it stays', () => {
  for (const line of CF.LINES) held(`?line=${line}`, { season: 'frost', style: 'ice', line });
  for (const style of ['light-snow', 'wet']) { const one = silent(`?style=${style}&line=fire`); assert.deepEqual([one.style, one.line, one.over, one.stays], [style, 'fire', undefined, true], style); }
});
test('?date= starts as a first visit on that day, reads and stores nothing, and still goes on by itself', () => {
  for (const [address, wanted] of [['?date=07-01', 'frost'], ['?date=12-25', 'winter'], ['?date=11-20', 'first-snow'], ['?date=2027-03-10', 'thaw']]) {
    const one = silent(address); fresh(one, christmas, wanted, address); assert.equal(one.own, false, `${address}: own`);
    assert.equal(look(address, july, 0, [running('thaw')]).season, wanted, `${address}, with a history it is given`);
  }
  withEvents([event('2027-03-01', '2027-03-05')], () => { assert.equal(season('?date=2027-03-02'), 'winter'); assert.equal(season('?date=2028-03-02'), 'frost'); });
});
test('?pace= makes each season last so many seconds, at any luck', () => {
  for (const luck of [0, 1]) for (const address of ['?pace=5', '?date=07-01&pace=5']) {
    const first = look(address, july, luck), then = CF.after(first, july, luck, address);
    assert.deepEqual([lasts(first), lasts(then), then.stays], [5000, 5000, false], `${address} with a luck of ${luck}`);
  }
});
test('?pace= does not make a season go on that stays', () => {
  for (const address of ['?season=winter&pace=5', '?style=wet&pace=5', '?line=fire&pace=5']) { const one = look(address); assert.deepEqual([one.stays, one.until], [true, Infinity], address); assert.equal(CF.after(one, july, 0, address).until, Infinity, `${address}, after a click`); }
});
test('nonsense in the address is ignored: the day and the history decide', () => {
  for (const address of [...GONE.map(id => `?season=${id}`), '?season=monsoon', '?season=Winter', '?season=', '?season=constructor', '?style=xmas', '?style=__proto__', '?style=', '?date=soon', '?date=13-01', '?date=02-30', '?date=', '?line=lava', '?line=constructor', '?x=%E0%A4']) {
    for (const past of [[], [running('thaw')]]) { const is = look(address, july, .5, past), wanted = look('', july, .5, past); assert.deepEqual([dress(is), is.until, is.stays, is.own], [dress(wanted), wanted.until, false, true], address); }
  }
});
test('a pace that is no number of seconds above zero is ignored', () => {
  const usual = look('', july, .5), then = CF.after(usual, july, .5);
  assert.ok(lasts(usual) >= 2 * MINUTE, `a plain address gives a season of ${lasts(usual)} ms`);
  for (const address of ['?pace=', '?pace=0', '?pace=-5', '?pace=soon', '?pace=5x']) {
    const one = look(address, july, .5);
    assert.equal(one.until, usual.until, address);
    assert.equal(CF.after(one, july, .5, address).until, then.until, `${address}, the next season`);
  }
});
test('?pace= has a lower limit of 1 second', () => {
  for (const [address, wanted] of [['?pace=0.01', 1000], ['?pace=0.999', 1000], ['?pace=1', 1000], ['?pace=2', 2000]]) {
    const one = look(address, july, .5); assert.equal(lasts(one), wanted, address); assert.equal(lasts(CF.after(one, july, .5, address)), wanted, `${address}, the next season`);
  }
});
test('a pace that never ends does not make a season longer than 8 minutes', () => {
  for (const address of ['?pace=Infinity', '?pace=1e99']) { const one = look(address, july, 1); assert.ok(lasts(one) > 0 && lasts(one) <= 8 * MINUTE, `${address}: ${lasts(one)} ms`); }
});

// Point 9: later.js on a page of its own, whose scripts come when the test says so.
function later(worn) {
  const SCRIPTS = [['fox', 'pup.js'], ['fox', 'ice-looks.js', 'ice light-snow wet'], ['fox', 'dust.js', 'light-snow'], ['fox', 'water.js', 'wet']];
  const asked = [], broken = new Set();
  const page = { setTimeout, document: {
    documentElement: { dataset: { ...worn } }, querySelectorAll: selector => SCRIPTS.filter(([group]) => new RegExp(`data-for=["']?${group}\\b`).test(selector)).map(([, src, only]) => ({ dataset: { src, ...only && { only } } })),
    createElement: () => ({ remove() {} }),
    body: { append: (...scripts) => { for (const script of scripts) { asked.push(script.src); setImmediate(() => broken.has(script.src) ? script.onerror(new Error('offline')) : script.onload()); } } },
  } };
  page.window = page; vm.createContext(page); vm.runInContext(read('later.js'), page);
  return { asked, broken, worn: page.document.documentElement.dataset, load: (...its) => page.CFLater.scripts('fox', ...its), take: () => asked.splice(0) };
}
const ICE = { style: 'ice', line: 'ice' }, WET = { style: 'wet', line: 'ice' }, LIGHT = { style: 'light-snow', line: 'ice' };
test('the scripts of a style load when the style comes, and each file is asked for once', async () => {
  const page = later(ICE);
  await page.load(); assert.deepEqual(page.take(), ['pup.js', 'ice-looks.js'], 'at first');
  await page.load(WET); assert.deepEqual(page.take(), ['water.js'], 'when it gets wet');
  await page.load(LIGHT); assert.deepEqual(page.take(), ['dust.js'], 'when snow comes');
  await page.load(WET); await page.load(ICE); await page.load(); assert.deepEqual(page.take(), [], 'a style that was there before');
});
test('without a style that it is told, later.js goes by what the page wears at that moment', async () => {
  const page = later(ICE); await page.load(); page.take();
  Object.assign(page.worn, WET); await page.load(); assert.deepEqual(page.take(), ['water.js']);
});
test('two calls side by side ask for a file once', async () => {
  const page = later(ICE); await Promise.all([page.load(WET), page.load(WET), page.load(ICE)]);
  assert.deepEqual([...page.asked].sort(), ['ice-looks.js', 'pup.js', 'water.js']);
});
test('a script that does not load is asked for again at the next call, and one that came is not', async () => {
  const page = later(ICE); await page.load(); page.take();
  page.broken.add('water.js'); await assert.rejects(page.load(WET), 'the call has to say that a script is missing');
  assert.deepEqual(page.take(), ['water.js']);
  page.broken.clear(); await page.load(WET); assert.deepEqual(page.take(), ['water.js'], 'again');
  await page.load(WET); assert.deepEqual(page.take(), [], 'once it is here');
});

// What index.html has to hold
const ONLY = () => [...read('index.html').matchAll(/<script type="text\/plain"[^>]*?\sdata-only="([^"]*)"[^>]*?\sdata-src="([^"]+)">/g)];
test('a script for one style names a style or a line that exists', () => {
  const only = ONLY();
  assert.ok(only.length, 'no script is for one style');
  for (const [, names, file] of only) { for (const name of names.split(' ')) assert.ok(Object.hasOwn(CF.STYLES, name) || CF.LINES.includes(name), `${file} is for ${name}`); assert.ok(existsSync(path.join(PAGE, file)), `${file} is missing`); }
});
test('each style loads the script for its ice and for what lies on it, and no style loads another one', () => {
  const only = Object.fromEntries(ONLY().map(([, names, file]) => [file, names.split(' ').sort()]));
  const styles = test => Object.keys(CF.STYLES).filter(name => test(CF.STYLES[name])).sort();
  assert.deepEqual(only['ice-looks.js'], styles(({ line }) => line === 'ice'), 'ice-looks.js');
  assert.deepEqual(only['dust.js'], styles(({ over }) => over === 'snow'), 'dust.js');
  assert.deepEqual(only['water.js'], styles(({ over }) => over === 'water'), 'water.js');
});
test('events.js stands before take.js in the page', () => {
  const html = read('index.html'), events = html.indexOf('<script src="events.js" defer>'), take = html.indexOf('<script src="take.js" defer>');
  assert.ok(events >= 0 && take >= 0 && events < take, `events.js at ${events}, take.js at ${take}`);
});
test('the page holds the hint of the season button, hidden from a screen reader', () => {
  const html = read('index.html'), box = html.match(/<div class="season"[^>]*>([\s\S]*?)<\/div>/)?.[1] ?? '';
  assert.match(box, /<span class="season-hint" aria-hidden="true">Change the season<\/span>/, `in .season there is: ${box}`);
});
test('the clock window is hidden in the page until its script comes, and its script is one of those that come later', () => {
  const html = read('index.html');
  assert.match(html, /<div class="season"[^>]*\shidden[\s>=]/, 'no hidden <div class="season">');
  assert.match(html, /<script type="text\/plain"[^>]*\sdata-src="seasons\.js"/, 'seasons.js is not among the later scripts');
  assert.doesNotMatch(html, /<script(?![^>]*text\/plain)[^>]*\ssrc="seasons\.js"/, 'seasons.js loads with the start of the page');
});
