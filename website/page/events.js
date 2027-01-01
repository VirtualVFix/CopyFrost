// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// What the page wears, and on which days. For a new event add a line to EVENTS. On all other days the page looks as usual.
// In the address: ?style=snow shows a style on any day, and ?date=12-25 the page as it is on that day.
window.CFEvents = (() => {
  'use strict';
  // from and to are days as month-day. Both belong to the event, and it may go over New Year. With a year, as in 2027-03-01, it comes
  // only once. What counts is the day where the visitor is. If two events fit, the first one wins.
  const EVENTS = [
    { name: 'Christmas', from: '12-20', to: '01-07', style: 'snow' },
  ];
  // line: what the small fox walks on, in the tour and on the rows of "How long a copy stays on ice", one of LINES.
  // over: what lies on the ice: a little snow (dust.js) or water (water.js). A script that only some styles need has their
  // names as data-only in index.html.
  const STYLES = {
    ice: { line: 'ice' },
    snow: { line: 'snow' },
    'light-snow': { line: 'ice', over: 'snow' },
    wet: { line: 'ice', over: 'water' },
  };
  const USUAL = 'ice';
  // ice is pale blue ice with fine cracks (ice-looks.js). fire has steps of light. plain is the line of frost from before the fox came,
  // and fox the same with her. ?line= in the address shows any of them.
  const LINES = ['ice', 'snow', 'fire', 'fox', 'plain'];

  const today = date => [date.getFullYear(), date.getMonth() + 1, date.getDate()].map(part => String(part).padStart(2, '0')).join('-');
  // A day that is in the calendar. 02-29 alone is one, because an event may come every year.
  const real = day => { if (!/^(\d{4}-)?\d\d-\d\d$/.test(day)) return false; const whole = day.length < 10 ? '2024-' + day : day, [year, month, date] = whole.split('-'); return today(new Date(year, month - 1, date)) === whole; };
  // An event with a wrong day or a style that isn't there is left out, so a slip here never costs the page its tour.
  const sound = ({ from, to, style }) => real(from) && real(to) && from.length === to.length && Object.hasOwn(STYLES, style);
  const fits = ({ from, to }, day) => { const now = day.slice(-from.length); return from <= to ? from <= now && now <= to : from <= now || now <= to; };
  function look(address, date = new Date()) {
    const asked = new URLSearchParams(address), day = real(asked.get('date')) ? asked.get('date') : today(date), line = asked.get('line');
    const own = LINES.includes(line), event = EVENTS.find(event => sound(event) && fits(event, day.length < 10 ? `${date.getFullYear()}-${day}` : day));
    // Whoever asks for a line wants to see that one, so no event dresses it up.
    const style = Object.hasOwn(STYLES, asked.get('style')) ? asked.get('style') : own ? USUAL : event?.style || USUAL;
    return { style, ...STYLES[style], ...own && { line, over: undefined } };
  }
  return { EVENTS, STYLES, LINES, USUAL, look };
})();
