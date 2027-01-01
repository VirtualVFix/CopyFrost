// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
window.CFEvents = (() => {
  'use strict';
  const EVENTS = [
    { name: 'Christmas', from: '12-20', to: '01-07', style: 'snow' },
  ];
  const STYLES = {
    ice: { line: 'ice' },
    snow: { line: 'snow' },
    'light-snow': { line: 'ice', over: 'snow' },
    wet: { line: 'ice', over: 'water' },
  };
  const USUAL = 'ice';
  const LINES = ['ice', 'snow', 'fire', 'fox', 'plain'];

  const today = date => [date.getFullYear(), date.getMonth() + 1, date.getDate()].map(part => String(part).padStart(2, '0')).join('-');
  const real = day => { if (!/^(\d{4}-)?\d\d-\d\d$/.test(day)) return false; const whole = day.length < 10 ? '2024-' + day : day, [year, month, date] = whole.split('-'); return today(new Date(year, month - 1, date)) === whole; };
  const sound = ({ from, to, style }) => real(from) && real(to) && from.length === to.length && Object.hasOwn(STYLES, style);
  const fits = ({ from, to }, day) => { const now = day.slice(-from.length); return from <= to ? from <= now && now <= to : from <= now || now <= to; };
  function look(address, date = new Date()) {
    const asked = new URLSearchParams(address), day = real(asked.get('date')) ? asked.get('date') : today(date), line = asked.get('line');
    const own = LINES.includes(line), event = EVENTS.find(event => sound(event) && fits(event, day.length < 10 ? `${date.getFullYear()}-${day}` : day));
    const style = Object.hasOwn(STYLES, asked.get('style')) ? asked.get('style') : own ? USUAL : event?.style || USUAL;
    return { style, ...STYLES[style], ...own && { line, over: undefined } };
  }
  return { EVENTS, STYLES, LINES, USUAL, look };
})();
