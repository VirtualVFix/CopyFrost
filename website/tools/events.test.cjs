// SPDX-License-Identifier: GPL-3.0-or-later
// What the page wears on which day, and what its address may ask for (page/events.js). tools/test.cjs runs this, too.
const test = require('node:test'), assert = require('node:assert/strict'), { readFileSync, existsSync } = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const read = file => readFileSync(path.join(__dirname, '../page', file), 'utf8');

// events.js on a page of its own. today: the date of the visitor, when no other one is given to look(). chance: what Math.random() gives there.
function load(today, chance) {
  const page = { URLSearchParams, Date: today ? class extends Date { constructor(...is) { super(...is.length ? is : [today.getTime()]); } } : Date };
  page.window = page; vm.createContext(page);
  if (chance !== undefined) vm.runInContext(`Math.random = () => ${chance}`, page);
  vm.runInContext(read('events.js'), page);
  return page.CFEvents;
}

const CF = load(), USUAL = { style: 'ice', line: 'ice' }, SNOW = { style: 'snow', line: 'snow' };
const LIGHT_SNOW = { style: 'light-snow', line: 'ice', over: 'snow' }, WET = { style: 'wet', line: 'ice', over: 'water' };
const day = (year, month, date, hour = 12, minute = 0) => new Date(year, month - 1, date, hour, minute);
// The page's objects are of another world than the test's, so they're copied before they're compared. luck: 0 gets the main style of the day.
const copy = value => JSON.parse(JSON.stringify(value));
const look = (address, date, luck = 0) => copy(CF.look(address, date, luck));
const july = day(2026, 7, 1), christmas = day(2026, 12, 25), november = day(2026, 11, 20), march = day(2027, 3, 10);
const ALL = ['ice', 'light-snow', 'wet', 'snow'], LOOKS = { ice: USUAL, snow: SNOW, 'light-snow': LIGHT_SNOW, wet: WET };
// Places all over the walk, the first and the last one too.
const LUCKS = [0, .1, .3, .5, .65, .8, .95, .999];
const wears = (address, cases, luck) => { for (const [date, wanted] of cases) assert.deepEqual(look(address, date, luck), wanted, `${address || 'a plain address'} on ${date.toDateString()} at ${date.toTimeString().slice(0, 5)}`); };
const on = (...days) => days.map(([wanted, ...date]) => [day(...date), wanted]);
// check runs with these events alone, so that a day of the real ones can't get in the way.
function withEvents(events, check) {
  const real = CF.EVENTS.splice(0, CF.EVENTS.length, ...events);
  try { check(); } finally { CF.EVENTS.splice(0, CF.EVENTS.length, ...real); }
}
// An event of all four styles whose main one is style.
const chancesOf = style => Object.fromEntries([style, ...ALL.filter(one => one !== style)].map((one, i) => [one, i ? 1 : 97]));
const event = (from, to, style = 'snow') => ({ name: `${from} to ${to}`, from, to, chances: chancesOf(style) });
// How often each style comes when luck walks from 0 to .999.
const shares = date => { const count = {}; for (let i = 0; i < 1000; i++) { const { style } = CF.look('', date, i / 1000); count[style] = (count[style] || 0) + 1; } return count; };
// wanted: the parts of 1000, in the order of the list. The styles come in that order, each in one piece.
function walks(date, wanted, when) {
  const got = shares(date);
  for (const [style, part] of Object.entries(wanted)) assert.ok(Math.abs((got[style] || 0) - part) <= 1, `${when}: ${style} comes ${got[style] || 0} times of 1000, not ${part}`);
  assert.deepEqual(Object.keys(got), Object.keys(wanted), `${when}: the order`);
}

test('on a day without an event, a plain address gives the usual ice and its line', () => wears('', [[july, USUAL]]));
test('a plain address goes by the date of today', () => {
  assert.equal(load(day(2026, 7, 1)).look('', undefined, 0).style, 'ice'); assert.equal(load(day(2026, 12, 25)).look('', undefined, 0).style, 'snow');
});
test('in every year each day has the main style of its event: Christmas snow, First snow light snow, Thaw water, and ice on all other days', () => {
  const wrong = [];
  for (let date = day(2025, 1, 1); date.getFullYear() < 2041; date = day(date.getFullYear(), date.getMonth() + 1, date.getDate() + 1)) {
    const now = (date.getMonth() + 1) * 100 + date.getDate();
    const wanted = now >= 1220 || now <= 107 ? 'snow' : now >= 1115 && now <= 1219 ? 'light-snow' : now >= 301 && now <= 415 ? 'wet' : 'ice';
    if (CF.look('', date, 0).style !== wanted) wrong.push(`${date.toDateString()} isn't ${wanted}`);
  }
  assert.deepEqual(wrong.slice(0, 5), [], `${wrong.length} days are wrong`);
});
test('the day where the visitor is counts, from its first minute to its last', () => {
  const zone = process.env.TZ;
  try {
    // Far east and far west of Greenwich, where the day of UTC is another one for half of the day.
    for (const there of ['Pacific/Kiritimati', 'Pacific/Pago_Pago']) {
      process.env.TZ = there;
      for (const [wanted, ...date] of [[LIGHT_SNOW, 2026, 12, 19, 23, 59], [SNOW, 2026, 12, 20, 0, 1], [SNOW, 2027, 1, 7, 23, 59], [USUAL, 2027, 1, 8, 0, 1]]) assert.deepEqual(look('', day(...date)), wanted, `${there}, ${date}`);
    }
  } finally { if (zone === undefined) delete process.env.TZ; else process.env.TZ = zone; }
});

test('an event inside one year holds from its first day to its last, in every year', () => withEvents([event('10-25', '11-02')], () => {
  for (const year of [2026, 2031]) wears('', on([USUAL, year, 10, 24], [SNOW, year, 10, 25], [SNOW, year, 11, 2], [USUAL, year, 11, 3]));
}));
test('an event over New Year holds on both sides of it', () => withEvents([event('11-30', '02-03')], () => {
  wears('', on([USUAL, 2026, 11, 29], [SNOW, 2026, 11, 30], [SNOW, 2027, 1, 20], [SNOW, 2027, 2, 3], [USUAL, 2027, 2, 4], [USUAL, 2027, 6, 15]));
}));
test('an event with a year comes only once', () => withEvents([event('2027-03-01', '2027-03-05')], () => {
  wears('', on([USUAL, 2027, 2, 28], [SNOW, 2027, 3, 1], [SNOW, 2027, 3, 5], [USUAL, 2027, 3, 6], [USUAL, 2026, 3, 3], [USUAL, 2028, 3, 3]));
}));
test('an event with a year may go over New Year, and comes only once, too', () => withEvents([event('2027-11-29', '2028-02-02')], () => {
  wears('', on([USUAL, 2027, 11, 28], [SNOW, 2027, 11, 29], [SNOW, 2028, 2, 2], [USUAL, 2028, 2, 3], [USUAL, 2026, 12, 1], [USUAL, 2029, 1, 20]));
}));
test('when two events fit, the first one wins', () => {
  const ice = event('05-01', '05-10', 'ice'), snow = event('05-05', '05-15');
  withEvents([ice, snow], () => { wears('', on([USUAL, 2026, 5, 7], [SNOW, 2026, 5, 12])); wears('', on([SNOW, 2026, 5, 7]), .999); });
  withEvents([snow, ice], () => { wears('', on([SNOW, 2026, 5, 7], [USUAL, 2026, 5, 2])); wears('', on([WET, 2026, 5, 7]), .999); });
});

test('an event with a fault is left out: the day has the usual chances, and the next event that fits still comes', () => {
  const name = 'x', from = '07-01', to = '07-03', good = chancesOf('wet'), chances = list => ({ name, from, to, chances: list });
  const faulty = {
    'no first day': { name, to, chances: good }, 'no last day': { name, from, chances: good }, 'a day of one digit': { name, from: '7-1', to, chances: good },
    'day and month swapped': { name, from: '20-06', to: '07-15', chances: good }, 'two forms': { name, from: '2026-07-01', to, chances: good },
    'no chances': { name, from, to }, 'the old form, with a style': { name, from, to, style: 'snow' }, 'chances that are null': chances(null), 'an empty list': chances({}),
    'no such style': chances({ wet: 60, snwo: 40 }), 'the name of something else': chances({ wet: 60, constructor: 40 }),
    'a weight of zero': chances({ wet: 60, ice: 0 }), 'a weight below zero': chances({ wet: 60, ice: -5 }), 'a weight that is text': chances({ wet: 60, ice: '40' }),
    'a weight that is no number': chances({ wet: 60, ice: NaN }), 'a weight that is null': chances({ wet: 60, ice: null }),
  };
  // A usual day: ice, then light snow from .6, water from .75 and snow from .9.
  const usual = [[0, USUAL], [.65, LIGHT_SNOW], [.8, WET], [.95, SNOW]];
  for (const [fault, one] of Object.entries(faulty)) {
    withEvents([one, event('07-20', '07-21')], () => {
      for (const [luck, wanted] of usual) assert.deepEqual(look('', july, luck), wanted, `${fault}, luck ${luck}`);
      assert.deepEqual(look('', day(2026, 7, 20)), SNOW, `${fault}: the next event`);
    });
    withEvents([one, event('07-01', '07-03')], () => assert.deepEqual(look('', july), SNOW, `${fault}: the next event on the same days`));
  }
});

test('the usual day has ice 60, light snow 15, water 15 and snow 10, and the list begins with ice', () => {
  assert.deepEqual(Object.entries(copy(CF.CHANCES ?? {})), [['ice', 60], ['light-snow', 15], ['wet', 15], ['snow', 10]]);
});
test('the events are Christmas, First snow and Thaw, each with its days and its chances, the main style first', () => {
  assert.deepEqual(copy(CF.EVENTS).map(({ name, from, to, style, chances }) => [name, from, to, style, Object.entries(chances ?? {})]), [
    ['Christmas', '12-20', '01-07', undefined, [['snow', 60], ['light-snow', 20], ['ice', 15], ['wet', 5]]],
    ['First snow', '11-15', '12-19', undefined, [['light-snow', 60], ['ice', 25], ['snow', 10], ['wet', 5]]],
    ['Thaw', '03-01', '04-15', undefined, [['wet', 60], ['ice', 25], ['light-snow', 10], ['snow', 5]]],
  ]);
});
test('over many visits each style comes as often as its share, on a usual day and on the days of each event', () => {
  walks(july, { ice: 600, 'light-snow': 150, wet: 150, snow: 100 }, 'July');
  walks(christmas, { snow: 600, 'light-snow': 200, ice: 150, wet: 50 }, 'Christmas');
  walks(november, { 'light-snow': 600, ice: 250, snow: 100, wet: 50 }, 'First snow');
  walks(march, { wet: 600, ice: 250, 'light-snow': 100, snow: 50 }, 'Thaw');
});
test('weights that do not add up to 100 count by their share', () => {
  const chances = list => [{ name: 'x', from: '07-01', to: '07-03', chances: list }];
  withEvents(chances({ snow: 5, ice: 1, 'light-snow': 1, wet: 1 }), () => walks(july, { snow: 625, ice: 125, 'light-snow': 125, wet: 125 }, 'a sum of 8'));
  withEvents(chances({ wet: 100, ice: 60, snow: 30, 'light-snow': 10 }), () => walks(july, { wet: 500, ice: 300, snow: 150, 'light-snow': 50 }, 'a sum of 200'));
  withEvents(chances({ ice: .3, snow: .1, wet: .5, 'light-snow': .1 }), () => walks(july, { ice: 300, snow: 100, wet: 500, 'light-snow': 100 }, 'a sum of 1'));
});
test('a luck of 0 is the main style and .999 the last one, and a luck of 1 still gets a style', () => {
  for (const [date, first, last] of [[july, 'ice', 'snow'], [christmas, 'snow', 'wet'], [november, 'light-snow', 'wet'], [march, 'wet', 'snow']]) {
    assert.deepEqual([CF.look('', date, 0).style, CF.look('', date, .999).style], [first, last], date.toDateString());
    assert.ok(ALL.includes(CF.look('', date, 1).style), `${date.toDateString()} with a luck of 1: ${CF.look('', date, 1).style}`);
  }
});
test('without a luck the page draws one by chance', () => {
  for (const [chance, wanted] of [[0, 'ice'], [.65, 'light-snow'], [.8, 'wet'], [.999, 'snow']]) assert.equal(load(undefined, chance).look('', july).style, wanted, `Math.random() gives ${chance}`);
});
test('each style has a name for the visitor, which look() does not hand on', () => {
  assert.deepEqual(Object.entries(CF.STYLES).map(([style, { name }]) => [style, name]).sort(), [['ice', 'Ice'], ['light-snow', 'Light snow'], ['snow', 'Snow'], ['wet', 'Thaw']]);
  for (const style of ALL) assert.deepEqual(look(`?style=${style}`, july, .5), LOOKS[style], style);
});

test('?style= wears that style on any day and with any luck', () => {
  for (const style of ALL) for (const luck of LUCKS) wears(`?style=${style}`, [july, christmas, november, march].map(date => [date, LOOKS[style]]), luck);
});
test('?line= without a style wears the usual one with that line, on any day and with any luck', () => {
  for (const luck of LUCKS) for (const date of [july, christmas, march]) assert.deepEqual(look('?line=fire', date, luck), { style: 'ice', line: 'fire' }, `${date.toDateString()}, luck ${luck}`);
});
test('?style= and ?line= together show that style with that line', () => { for (const luck of LUCKS) wears('?style=snow&line=fire', [[july, { style: 'snow', line: 'fire' }], [christmas, { style: 'snow', line: 'fire' }]], luck); });
test('?line= drops what lies on the ice, also when it asks for the ice', () => {
  for (const style of ['light-snow', 'wet']) for (const line of CF.LINES) assert.deepEqual(look(`?style=${style}&line=${line}`, july), { style, line }, `${style} with the line ${line}`);
  // An event with such a style, and somebody who asks for a line: they see the usual style.
  withEvents([event('07-01', '07-03', 'wet')], () => { wears('', [[july, WET]]); wears('?line=ice', [[july, USUAL]]); });
});
test('nothing lies on the usual ice or on the snow', () => {
  for (const [address, luck] of [['', 0], ['', .95], ['?style=ice', .8], ['?style=snow', .8], ['?line=ice', .8]]) assert.equal(CF.look(address, july, luck).over, undefined, `${address || 'a plain address'} with a luck of ${luck}`);
});
test('a line that was asked for stays with that visit', () => { CF.look('?style=snow&line=fire', july, 0); wears('?style=snow', [[july, SNOW]]); });
test('?date= changes the chances and not the luck', () => {
  for (const [date, asked, luck, wanted] of [[july, '12-25', 0, SNOW], [july, '12-25', .7, LIGHT_SNOW], [july, '12-25', .999, WET], [christmas, '07-01', 0, USUAL], [christmas, '07-01', .95, SNOW], [july, '03-10', .999, SNOW], [july, '11-20', 0, LIGHT_SNOW]]) {
    assert.deepEqual(look(`?date=${asked}`, date, luck), wanted, `?date=${asked} on ${date.toDateString()} with a luck of ${luck}`);
  }
});
test('?date= with a year shows an event that comes only once', () => withEvents([event('2027-03-01', '2027-03-05')], () => {
  wears('?date=2027-03-02', [[july, SNOW], [day(2029, 7, 1), SNOW]]); wears('?date=2028-03-02', [[july, USUAL]]);
}));
// With each nonsense the visit is the same as without it, at every luck.
const ignored = addresses => { for (const address of addresses) for (const date of [july, christmas]) for (const luck of LUCKS) assert.deepEqual(look(address, date, luck), look('', date, luck), `${address} on ${date.toDateString()} with a luck of ${luck}`); };
test('nonsense in the address is ignored: the day and the luck decide', () => {
  ignored(['?style=xmas', '?style=Snow', '?style=constructor', '?style=__proto__', '?style=', '?date=soon', '?date=', '?date=12-25x', '?line=lava', '?line=constructor', '?luck=.999', '?chances=snow', '?x=%E0%A4']);
  assert.deepEqual([look('?style=xmas', july, 0), look('?style=xmas', christmas, 0), look('?style=xmas', july, .95)], [USUAL, SNOW, SNOW]);
});
test('a date that no calendar has is nonsense, too', () => ignored(['?date=99-99', '?date=13-01', '?date=00-00', '?date=02-30']));

const exists = text => {
  // 2028 is a leap year, so 02-29 is a day for an event that comes every year.
  const [, year = '2028', month, date] = /^(?:(\d{4})-)?(\d\d)-(\d\d)$/.exec(text) || [], is = new Date(Date.UTC(+year, month - 1, +date));
  return is.getUTCMonth() === month - 1 && is.getUTCDate() === +date;
};
test('every event has a name, days that exist, both of the same form, and chances of all four styles with weights above zero', () => {
  assert.ok(CF.EVENTS.length, 'no event');
  for (const { name, from, to, chances, style } of CF.EVENTS) {
    assert.ok(name, `an event from ${from} has no name`);
    for (const text of [from, to]) assert.ok(exists(text), `${name}: ${text} is no day as MM-DD or YYYY-MM-DD`);
    assert.equal(from.length, to.length, `${name}: ${from} and ${to} have different forms`);
    if (from.length > 5) assert.ok(from <= to, `${name} ends before it begins`);
    assert.equal(style, undefined, `${name} still has a style`);
    assert.deepEqual(Object.keys(chances ?? {}).sort(), Object.keys(CF.STYLES).sort(), `${name}: the styles of its chances`);
    for (const [one, weight] of Object.entries(chances)) assert.ok(Number.isFinite(weight) && weight > 0, `${name}: ${one} has the weight ${weight}`);
  }
});
test('the usual style exists, and the line of every style is one of the lines', () => {
  assert.ok(Object.hasOwn(CF.STYLES, CF.USUAL), CF.USUAL);
  for (const [name, { line }] of Object.entries(CF.STYLES)) assert.ok(CF.LINES.includes(line), `${name} has the line ${line}`);
});
test('a script for one style names a style or a line that exists', () => {
  const only = [...read('index.html').matchAll(/<script type="text\/plain"[^>]*?\sdata-only="([^"]*)"[^>]*?\sdata-src="([^"]+)">/g)];
  assert.ok(only.length, 'no script is for one style');
  for (const [, names, file] of only) { for (const name of names.split(' ')) assert.ok(Object.hasOwn(CF.STYLES, name) || CF.LINES.includes(name), `${file} is for ${name}`); assert.ok(existsSync(path.join(__dirname, '../page', file)), `${file} is missing`); }
});
test('each style loads the script for its ice and for what lies on it, and no style loads another one', () => {
  const only = Object.fromEntries([...read('index.html').matchAll(/<script type="text\/plain"[^>]*?\sdata-only="([^"]*)"[^>]*?\sdata-src="([^"]+)">/g)].map(([, names, file]) => [file, names.split(' ').sort()]));
  const styles = test => Object.keys(CF.STYLES).filter(name => test(CF.STYLES[name])).sort();
  assert.ok(styles(({ over }) => over).length, 'no style has anything on the ice');
  for (const [name, { over }] of Object.entries(CF.STYLES)) assert.ok([undefined, 'snow', 'water'].includes(over), `${name} has ${over} on the ice`);
  assert.deepEqual(only['ice-looks.js'], styles(({ line }) => line === 'ice'), 'ice-looks.js');
  assert.deepEqual(only['dust.js'], styles(({ over }) => over === 'snow'), 'dust.js');
  assert.deepEqual(only['water.js'], styles(({ over }) => over === 'water'), 'water.js');
});
test('events.js stands before take.js in the page', () => {
  const html = read('index.html'), events = html.indexOf('<script src="events.js" defer>'), take = html.indexOf('<script src="take.js" defer>');
  assert.ok(events >= 0 && take >= 0 && events < take, `events.js at ${events}, take.js at ${take}`);
});
test('the button is hidden in the page until its script comes, and its script is one of those that come later', () => {
  const html = read('index.html');
  assert.match(html, /<div class="season"[^>]*\shidden[\s>=]/, 'no hidden <div class="season">');
  assert.match(html, /<script type="text\/plain"[^>]*\sdata-src="seasons\.js"/, 'seasons.js is not among the later scripts');
  assert.doesNotMatch(html, /<script(?![^>]*text\/plain)[^>]*\ssrc="seasons\.js"/, 'seasons.js loads with the start of the page');
});
