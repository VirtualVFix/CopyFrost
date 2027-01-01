// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The seasons of the page. They go round in a ring, each one lasts a few minutes, and the next one comes while the page is open
// (seasons.js). The day says only in which of them a visitor begins. In the address: ?season=winter or ?style=snow shows one, and it
// stays. ?date=12-25 begins as on that day, and with ?pace=10 each season lasts ten seconds.
window.CFEvents = (() => {
  'use strict';
  // The ring. style: one of STYLES. stays: the shortest and the longest time in minutes. Over a whole round ice gets about 60 percent of it.
  // Last snow, Spring, Summer and Autumn have no look of their own yet.
  const SEASONS = [
    { id: 'frost', name: 'Frost', style: 'ice', stays: [5, 8] },
    { id: 'first-snow', name: 'First snow', style: 'light-snow', stays: [2, 3] },
    { id: 'winter', name: 'Winter', style: 'snow', stays: [3, 5] },
    { id: 'last-snow', name: 'Last snow', style: 'light-snow', stays: [2, 3] },
    { id: 'thaw', name: 'Thaw', style: 'wet', stays: [2, 4] },
    { id: 'spring', name: 'Spring', style: 'wet', stays: [2, 3] },
    { id: 'summer', name: 'Summer', style: 'ice', stays: [5, 10] },
    { id: 'autumn', name: 'Autumn', style: 'ice', stays: [5, 10] },
  ];
  // Where a visitor begins on some days. On all others it's USUAL.
  // from and to are days as month-day. Both belong to the event, and it may go over New Year. With a year, as in 2027-03-01, it comes
  // only once. What counts is the day where the visitor is. If two events fit, the first one wins.
  const EVENTS = [
    { name: 'Christmas', from: '12-20', to: '01-07', season: 'winter' },
    { name: 'First snow', from: '11-15', to: '12-19', season: 'first-snow' },
    { name: 'Thaw', from: '03-01', to: '04-15', season: 'thaw' },
  ];
  const USUAL = 'frost';
  // line: what the small fox walks on, in the tour and on the rows of "How long a copy stays on ice", one of LINES.
  // over: what lies on the ice: a little snow (dust.js) or water (water.js). A script that only some styles need has their
  // names as data-only in index.html.
  const STYLES = { ice: { line: 'ice' }, 'light-snow': { line: 'ice', over: 'snow' }, wet: { line: 'ice', over: 'water' }, snow: { line: 'snow' } };
  // ice is pale blue ice with fine cracks (ice-looks.js). fire has steps of light. plain is the line of frost from before the fox came,
  // and fox the same with her. ?line= in the address shows any of them.
  const LINES = ['ice', 'snow', 'fire', 'fox', 'plain'];
  // The seasons that a visitor has seen, in their own browser and nowhere else: [id, from, until], the newest one last.
  const KEY = 'copyfrost-seasons', MANY = 16, MINUTE = 60000, LONGEST = 10 * MINUTE;

  const today = date => [date.getFullYear(), date.getMonth() + 1, date.getDate()].map(part => String(part).padStart(2, '0')).join('-');
  // A day that is in the calendar. 02-29 alone is one, because an event may come every year.
  const real = day => { if (!/^(\d{4}-)?\d\d-\d\d$/.test(day)) return false; const whole = day.length < 10 ? '2024-' + day : day, [year, month, date] = whole.split('-'); return today(new Date(year, month - 1, date)) === whole; };
  const find = id => SEASONS.find(season => season.id === id);
  // An event with a wrong day or a season that isn't there is left out, so a slip here never costs the page its tour.
  const sound = ({ from, to, season }) => real(from) && real(to) && from.length === to.length && find(season);
  const fits = ({ from, to }, day) => { const now = day.slice(-from.length); return from <= to ? from <= now && now <= to : from <= now || now <= to; };

  const fair = entry => Array.isArray(entry) && find(entry[0]) && entry.slice(1, 3).every(Number.isFinite) && entry[2] >= entry[1] && entry[2] - entry[1] <= LONGEST;
  // A browser may have no storage, or not let the page have it. Then each visit is a first one.
  const kept = () => { try { const past = JSON.parse(localStorage.getItem(KEY)); return Array.isArray(past) ? past.filter(fair) : []; } catch { return []; } };
  const keep = past => { try { localStorage.setItem(KEY, JSON.stringify(past.slice(-MANY))); } catch { /* as above */ } };

  // luck goes from 0, the shortest time, to 1, the longest.
  function begin({ id, style, stays: [least, most] }, now, luck, asked, more) {
    const pace = +asked.get('pace') * 1000;
    return { season: id, style, ...STYLES[style], from: now, until: now + Math.round(pace > 0 ? Math.min(Math.max(pace, 1000), LONGEST) : (least + (most - least) * luck) * MINUTE), stays: false, own: true, ...more };
  }
  // What the page shows when it opens.
  function look(address, date = new Date(), luck = Math.random(), past) {
    const asked = new URLSearchParams(address), now = +date, line = asked.get('line'), own = LINES.includes(line), dated = real(asked.get('date'));
    const named = find(asked.get('season')) || SEASONS.find(season => season.style === asked.get('style')) || own && find(USUAL);
    // Whoever asks for a line wants to see that one, so nothing lies on it.
    if (named) return begin(named, now, luck, asked, { until: Infinity, stays: true, own: false, ...own && { line, over: undefined } });
    const day = dated ? asked.get('date') : today(date), event = EVENTS.find(event => sound(event) && fits(event, day.length < 10 ? `${date.getFullYear()}-${day}` : day));
    const [last, from, until] = dated ? [] : (past || kept()).at(-1) || [];
    // On the first visit, and on each new day of an event, it's the season of the day. Otherwise the ring goes on where the visitor left it.
    if (!last || event && today(new Date(from)) !== day) return begin(find(event?.season || USUAL), now, luck, asked, { own: !dated });
    return from <= now && now < until ? begin(find(last), now, luck, asked, { from, until }) : after({ season: last }, date, luck, address);
  }
  const after = ({ season, stays = false, own = true }, date = new Date(), luck = Math.random(), address = '') =>
    begin(SEASONS[(SEASONS.indexOf(find(season)) + 1) % SEASONS.length], +date, luck, new URLSearchParams(address), { stays, own, ...stays && { until: Infinity } });

  // Puts it on. On ice and fire, and with ?cursor=chase, the small fox runs to the pointer. Everywhere else she hunts it. The rows are plain
  // ice from the beginning, and on every other ground ferns of frost grow in them.
  function wear(look) {
    const { dataset } = document.documentElement, { season, style, line, over = '' } = look;
    Object.assign(dataset, { season, style, line, over }); this.now = look;
    if (!/plain|fox|snow/.test(line) || new URLSearchParams(location.search).get('cursor') === 'chase') dataset.chase = 'yes'; else delete dataset.chase;
    document.querySelector('.ice')?.classList.toggle('pale', line !== 'ice');
  }
  return { SEASONS, EVENTS, STYLES, LINES, USUAL, KEY, kept, keep, look, after, wear };
})();
