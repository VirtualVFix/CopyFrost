// SPDX-License-Identifier: GPL-3.0-or-later
// What the page wears on which day, and what its address may ask for (page/events.js). tools/test.cjs runs this, too.
const test = require('node:test'), assert = require('node:assert/strict'), { readFileSync, existsSync } = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const read = file => readFileSync(path.join(__dirname, '../page', file), 'utf8');

// events.js on a page of its own. today: the date of the visitor, when no other one is given to look().
function load(today) {
  const page = { URLSearchParams, Date: today ? class extends Date { constructor(...is) { super(...is.length ? is : [today.getTime()]); } } : Date };
  page.window = page; vm.createContext(page); vm.runInContext(read('events.js'), page);
  return page.CFEvents;
}

const CF = load(), USUAL = { style: 'ice', line: 'ice' }, SNOW = { style: 'snow', line: 'snow' };
const LIGHT_SNOW = { style: 'light-snow', line: 'ice', over: 'snow' }, WET = { style: 'wet', line: 'ice', over: 'water' };
const day = (year, month, date, hour = 12, minute = 0) => new Date(year, month - 1, date, hour, minute);
// The page's objects are of another world than the test's, so they're copied before they're compared.
const look = (address, date) => JSON.parse(JSON.stringify(CF.look(address, date)));
const july = day(2026, 7, 1), christmas = day(2026, 12, 25);
const wears = (address, cases) => { for (const [date, wanted] of cases) assert.deepEqual(look(address, date), wanted, `${address || 'a plain address'} on ${date.toDateString()} at ${date.toTimeString().slice(0, 5)}`); };
const on = (...days) => days.map(([wanted, ...date]) => [day(...date), wanted]);
function withEvents(events, check) {
  const at = CF.EVENTS.length; CF.EVENTS.push(...events);
  try { check(); } finally { CF.EVENTS.splice(at); }
}
const event = (from, to, style = 'snow') => ({ name: `${from} to ${to}`, from, to, style });

test('on a day without an event, a plain address gives the usual ice and its line', () => wears('', [[july, USUAL]]));
test('a plain address goes by the date of today', () => {
  assert.equal(load(day(2026, 7, 1)).look('').style, 'ice'); assert.equal(load(day(2026, 12, 25)).look('').style, 'snow');
});
test('in every year it snows from 20 December to 7 January, both days included, and on no other day', () => {
  const wrong = [];
  for (let date = day(2025, 1, 1); date.getFullYear() < 2041; date = day(date.getFullYear(), date.getMonth() + 1, date.getDate() + 1)) {
    const wanted = date.getMonth() === 11 && date.getDate() >= 20 || date.getMonth() === 0 && date.getDate() <= 7 ? 'snow' : 'ice';
    if (CF.look('', date).style !== wanted) wrong.push(`${date.toDateString()} isn't ${wanted}`);
  }
  assert.deepEqual(wrong.slice(0, 5), [], `${wrong.length} days are wrong`);
});
test('the day where the visitor is counts, from its first minute to its last', () => {
  const zone = process.env.TZ;
  try {
    // Far east and far west of Greenwich, where the day of UTC is another one for half of the day.
    for (const there of ['Pacific/Kiritimati', 'Pacific/Pago_Pago']) {
      process.env.TZ = there;
      for (const [wanted, ...date] of [[USUAL, 2026, 12, 19, 23, 59], [SNOW, 2026, 12, 20, 0, 1], [SNOW, 2027, 1, 7, 23, 59], [USUAL, 2027, 1, 8, 0, 1]]) assert.deepEqual(look('', day(...date)), wanted, `${there}, ${date}`);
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
  withEvents([ice, snow], () => wears('', on([USUAL, 2026, 5, 7], [SNOW, 2026, 5, 12])));
  withEvents([snow, ice], () => wears('', on([SNOW, 2026, 5, 7], [USUAL, 2026, 5, 2])));
});

test('an event with a fault is left out: the page looks as usual, and the other events still come', () => {
  const faulty = { 'no first day': { name: 'x', to: '07-03', style: 'snow' }, 'no last day': { name: 'x', from: '07-01', style: 'snow' }, 'a day of one digit': event('7-1', '07-03'), 'day and month swapped': event('20-06', '07-15'), 'two forms': event('2026-07-01', '07-03'), 'no such style': event('07-01', '07-03', 'snwo'), 'the name of something else': event('07-01', '07-03', 'constructor') };
  for (const [fault, one] of Object.entries(faulty)) withEvents([one, event('07-20', '07-21')], () => {
    assert.deepEqual(look('', july), USUAL, fault); assert.deepEqual(look('', day(2026, 7, 20)), SNOW, `${fault}: the next event`); assert.deepEqual(look('', christmas), SNOW, `${fault}: Christmas`);
  });
});

test('?style=snow shows the snow on any day', () => wears('?style=snow', [[july, SNOW], [christmas, SNOW], [day(2027, 1, 8), SNOW]]));
test('?style=ice shows the usual ice on an event day', () => wears('?style=ice', [[christmas, USUAL]]));
test('?line= on an event day shows the usual style with that line', () => wears('?line=fire', [[christmas, { style: 'ice', line: 'fire' }]]));
test('?style= and ?line= together show that style with that line', () => wears('?style=snow&line=fire', [[july, { style: 'snow', line: 'fire' }], [christmas, { style: 'snow', line: 'fire' }]]));
test('?style=light-snow shows the usual ice with a little snow on it, and ?style=wet with water, on any day', () => {
  wears('?style=light-snow', [[july, LIGHT_SNOW], [christmas, LIGHT_SNOW]]); wears('?style=wet', [[july, WET], [christmas, WET]]);
});
test('?line= drops what lies on the ice, also when it asks for the ice', () => {
  for (const style of ['light-snow', 'wet']) for (const line of CF.LINES) assert.deepEqual(look(`?style=${style}&line=${line}`, july), { style, line }, `${style} with the line ${line}`);
  // An event with such a style, and somebody who asks for a line: they see the usual style.
  withEvents([event('07-01', '07-03', 'wet')], () => { wears('', [[july, WET]]); wears('?line=ice', [[july, USUAL]]); });
});
test('nothing lies on the usual ice or on the snow', () => {
  for (const address of ['', '?style=ice', '?style=snow', '?line=ice']) for (const date of [july, christmas]) assert.equal(CF.look(address, date).over, undefined, `${address || 'a plain address'} on ${date.toDateString()}`);
});
test('a line that was asked for stays with that visit', () => { CF.look('?style=snow&line=fire', july); wears('?style=snow', [[july, SNOW]]); });
test('?date=12-25 shows Christmas in July, and ?date=07-01 the usual page at Christmas', () => { wears('?date=12-25', [[july, SNOW]]); wears('?date=07-01', [[christmas, USUAL]]); });
test('?date= with a year shows an event that comes only once', () => withEvents([event('2027-03-01', '2027-03-05')], () => {
  wears('?date=2027-03-02', [[july, SNOW], [day(2029, 7, 1), SNOW]]); wears('?date=2028-03-02', [[july, USUAL]]);
}));
test('nonsense in the address looks as the day wants it', () => {
  for (const address of ['?style=xmas', '?style=constructor', '?style=__proto__', '?style=', '?date=soon', '?date=', '?date=12-25x', '?line=lava', '?line=constructor']) wears(address, [[july, USUAL], [christmas, SNOW]]);
});
test('a date that no calendar has is nonsense, too', () => {
  for (const address of ['?date=99-99', '?date=13-01', '?date=00-00']) wears(address, [[july, USUAL], [christmas, SNOW]]);
});

const exists = text => {
  // 2028 is a leap year, so 02-29 is a day for an event that comes every year.
  const [, year = '2028', month, date] = /^(?:(\d{4})-)?(\d\d)-(\d\d)$/.exec(text) || [], is = new Date(Date.UTC(+year, month - 1, +date));
  return is.getUTCMonth() === month - 1 && is.getUTCDate() === +date;
};
test('every event has a name, days that exist, both of the same form, and a style that exists', () => {
  assert.ok(CF.EVENTS.length, 'no event');
  for (const { name, from, to, style } of CF.EVENTS) {
    assert.ok(name, `an event from ${from} has no name`);
    for (const text of [from, to]) assert.ok(exists(text), `${name}: ${text} is no day as MM-DD or YYYY-MM-DD`);
    assert.equal(from.length, to.length, `${name}: ${from} and ${to} have different forms`);
    if (from.length > 5) assert.ok(from <= to, `${name} ends before it begins`);
    assert.ok(Object.hasOwn(CF.STYLES, style), `${name}: there is no style ${style}`);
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
