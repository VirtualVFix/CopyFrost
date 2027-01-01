// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// What the page wears. Each visit gets one of the styles by chance, and on the days of an event the chances are others. For a new event
// add a line to EVENTS. In the address: ?style=snow shows a style on any day, and ?date=12-25 goes by the chances of that day.
window.CFEvents = (() => {
  'use strict';
  // from and to are days as month-day. Both belong to the event, and it may go over New Year. With a year, as in 2027-03-01, it comes
  // only once. What counts is the day where the visitor is. If two events fit, the first one wins.
  // chances: how often each style comes, beside the others. The first one is the main style of these days.
  const CHANCES = { ice: 60, 'light-snow': 15, wet: 15, snow: 10 };
  const EVENTS = [
    { name: 'Christmas', from: '12-20', to: '01-07', chances: { snow: 60, 'light-snow': 20, ice: 15, wet: 5 } },
    { name: 'First snow', from: '11-15', to: '12-19', chances: { 'light-snow': 60, ice: 25, snow: 10, wet: 5 } },
    { name: 'Thaw', from: '03-01', to: '04-15', chances: { wet: 60, ice: 25, 'light-snow': 10, snow: 5 } },
  ];
  // name: what the visitor reads in the list of the styles (seasons.js), which has them in this order.
  // line: what the small fox walks on, in the tour and on the rows of "How long a copy stays on ice", one of LINES.
  // over: what lies on the ice: a little snow (dust.js) or water (water.js). A script that only some styles need has their
  // names as data-only in index.html.
  const STYLES = {
    ice: { name: 'Ice', line: 'ice' },
    'light-snow': { name: 'Light snow', line: 'ice', over: 'snow' },
    wet: { name: 'Thaw', line: 'ice', over: 'water' },
    snow: { name: 'Snow', line: 'snow' },
  };
  // For whoever asks for a line, and for a page that has lost this script.
  const USUAL = 'ice';
  // ice is pale blue ice with fine cracks (ice-looks.js). fire has steps of light. plain is the line of frost from before the fox came,
  // and fox the same with her. ?line= in the address shows any of them.
  const LINES = ['ice', 'snow', 'fire', 'fox', 'plain'];

  const today = date => [date.getFullYear(), date.getMonth() + 1, date.getDate()].map(part => String(part).padStart(2, '0')).join('-');
  // A day that is in the calendar. 02-29 alone is one, because an event may come every year.
  const real = day => { if (!/^(\d{4}-)?\d\d-\d\d$/.test(day)) return false; const whole = day.length < 10 ? '2024-' + day : day, [year, month, date] = whole.split('-'); return today(new Date(year, month - 1, date)) === whole; };
  // An event with a wrong day or with chances for a style that isn't there is left out, so a slip here never costs the page its tour.
  const fair = chances => chances.length && chances.every(([style, chance]) => Object.hasOwn(STYLES, style) && Number.isFinite(chance) && chance > 0);
  const sound = ({ from, to, chances }) => real(from) && real(to) && from.length === to.length && fair(Object.entries(chances || {}));
  const fits = ({ from, to }, day) => { const now = day.slice(-from.length); return from <= to ? from <= now && now <= to : from <= now || now <= to; };
  // luck goes from 0 to 1 and walks over the chances in their order, so 0 is the main style.
  function draw(chances, luck) {
    const all = Object.entries(chances); let left = luck * all.reduce((sum, [, chance]) => sum + chance, 0);
    return (all.find(([, chance]) => (left -= chance) < 0) || all.at(-1))[0];
  }
  function look(address, date = new Date(), luck = Math.random()) {
    const asked = new URLSearchParams(address), day = real(asked.get('date')) ? asked.get('date') : today(date), line = asked.get('line');
    const own = LINES.includes(line), event = EVENTS.find(event => sound(event) && fits(event, day.length < 10 ? `${date.getFullYear()}-${day}` : day));
    // Whoever asks for a line wants to see that one, so no event dresses it up.
    const style = Object.hasOwn(STYLES, asked.get('style')) ? asked.get('style') : own ? USUAL : draw(event?.chances || CHANCES, luck), { name, ...wears } = STYLES[style];
    return { style, ...wears, ...own && { line, over: undefined } };
  }
  return { EVENTS, STYLES, LINES, USUAL, CHANCES, look };
})();
