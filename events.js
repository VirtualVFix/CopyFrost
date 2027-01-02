// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
window.CFEvents = (() => {
  'use strict';
  const SEASONS = [
    { id: 'frost', name: 'Frost', style: 'ice', stays: [5, 8] },
    { id: 'first-snow', name: 'First snow', style: 'light-snow', stays: [2, 3] },
    { id: 'winter', name: 'Winter', style: 'snow', stays: [2, 3] },
    { id: 'thaw', name: 'Thaw', style: 'wet', stays: [2, 3] },
  ];
  const EVENTS = [
    { name: 'Christmas', from: '12-20', to: '01-07', season: 'winter' },
    { name: 'First snow', from: '11-15', to: '12-19', season: 'first-snow' },
    { name: 'Thaw', from: '03-01', to: '04-15', season: 'thaw' },
  ];
  const USUAL = 'frost';
  const STYLES = { ice: { line: 'ice' }, 'light-snow': { line: 'ice', over: 'snow' }, wet: { line: 'ice', over: 'water' }, snow: { line: 'snow' } };
  const LINES = ['ice', 'snow', 'fire', 'fox', 'plain'];
  const KEY = 'copyfrost-seasons', MANY = 16, MINUTE = 60000, LONGEST = 8 * MINUTE;

  const today = date => [date.getFullYear(), date.getMonth() + 1, date.getDate()].map(part => String(part).padStart(2, '0')).join('-');
  const real = day => { if (!/^(\d{4}-)?\d\d-\d\d$/.test(day)) return false; const whole = day.length < 10 ? '2024-' + day : day, [year, month, date] = whole.split('-'); return today(new Date(year, month - 1, date)) === whole; };
  const find = id => SEASONS.find(season => season.id === id);
  const sound = ({ from, to, season }) => real(from) && real(to) && from.length === to.length && find(season);
  const fits = ({ from, to }, day) => { const now = day.slice(-from.length); return from <= to ? from <= now && now <= to : from <= now || now <= to; };

  const fair = entry => Array.isArray(entry) && find(entry[0]) && entry.slice(1, 3).every(Number.isFinite) && entry[2] >= entry[1] && entry[2] - entry[1] <= LONGEST;
  const kept = () => { try { const past = JSON.parse(localStorage.getItem(KEY)); return Array.isArray(past) ? past.filter(fair) : []; } catch { return []; } };
  const keep = past => { try { localStorage.setItem(KEY, JSON.stringify(past.slice(-MANY))); } catch { /* as above */ } };

  function begin({ id, style, stays: [least, most] }, now, luck, asked, more) {
    const pace = +asked.get('pace') * 1000;
    return { season: id, style, ...STYLES[style], from: now, until: now + Math.round(pace > 0 ? Math.min(Math.max(pace, 1000), LONGEST) : (least + (most - least) * luck) * MINUTE), stays: false, own: true, ...more };
  }
  function look(address, date = new Date(), luck = Math.random(), past) {
    const asked = new URLSearchParams(address), now = +date, line = asked.get('line'), own = LINES.includes(line), dated = real(asked.get('date'));
    const named = find(asked.get('season')) || SEASONS.find(season => season.style === asked.get('style')) || own && find(USUAL);
    if (named) return begin(named, now, luck, asked, { until: Infinity, stays: true, own: false, ...own && { line, over: undefined } });
    const day = dated ? asked.get('date') : today(date), event = EVENTS.find(event => sound(event) && fits(event, day.length < 10 ? `${date.getFullYear()}-${day}` : day));
    const [last, from, until] = dated ? [] : (past || kept()).at(-1) || [];
    if (!last || event && today(new Date(from)) !== day) return begin(find(event?.season || USUAL), now, luck, asked, { own: !dated });
    return from <= now && now < until ? begin(find(last), now, luck, asked, { from, until }) : after({ season: last }, date, luck, address);
  }
  const after = ({ season, stays = false, own = true }, date = new Date(), luck = Math.random(), address = '') =>
    begin(SEASONS[(SEASONS.indexOf(find(season)) + 1) % SEASONS.length], +date, luck, new URLSearchParams(address), { stays, own, ...stays && { until: Infinity } });

  function wear(look) {
    const { dataset } = document.documentElement, { season, style, line, over = '' } = look;
    Object.assign(dataset, { season, style, line, over }); this.now = look;
    if (!/plain|fox|snow/.test(line) || new URLSearchParams(location.search).get('cursor') === 'chase') dataset.chase = 'yes'; else delete dataset.chase;
    document.querySelector('.ice')?.classList.toggle('pale', line !== 'ice');
  }
  return { SEASONS, EVENTS, STYLES, LINES, USUAL, KEY, kept, keep, look, after, wear };
})();
