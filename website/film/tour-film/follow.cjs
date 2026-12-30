// SPDX-License-Identifier: GPL-3.0-or-later
// Do the films still follow the page? timeline.cjs repeats moments of the tour (take.js) and of the opening, and its
// headlines. This finds what was changed there and not here.
//   node tour-film/follow.cjs             says what is behind, and ends with 1 if something is
//   node tour-film/follow.cjs --accept    PAGE, LOOP and FILMS in timeline.cjs fit the page again: remember its moments
const { createHash } = require('node:crypto'), { readFileSync, writeFileSync } = require('node:fs'), path = require('node:path');
const root = path.join(__dirname, '../..'), read = file => readFileSync(path.join(root, file), 'utf8');
const NOTES = path.join(__dirname, 'followed.json');

// The whole statement `const NAME = ...;`, without comments and spaces
function statement(text, name) {
  const start = text.search(new RegExp(`^\\s*const (?:[^;]*?, )?${name} = `, 'm'));
  if (start < 0) return 'missing';
  let depth = 0, end = start;
  for (; end < text.length; end++) {
    const c = text[end];
    if ('[{('.includes(c)) depth++; else if (']})'.includes(c)) depth--; else if (c === ';' && !depth) break;
  }
  return text.slice(start, end).replace(/\/\/.*$/gm, '').replace(/\s+/g, '');
}
const mark = text => createHash('sha1').update(text).digest('hex').slice(0, 6);
function moments(tour = read('page/take.js'), opening = read('film/opening/index.html')) {
  const found = {};
  for (const name of ['TIME', 'VIEW_AT', 'ASK', 'STEP_AT', 'FINISH', 'FLIP', 'PACE', 'SAVED', 'SCRIPT', 'HANDS', 'CAPS']) {
    // The second number in TIME is the rest at the end of a scene. The films hold a scene as long as the music wants.
    const text = statement(tour, name); found[name] = mark(name === 'TIME' ? text.replace(/\[([^,\]]+),[^\]]+\]/g, '$1') : text);
  }
  found.opening = mark(statement(opening, 'STEPS'));
  return found;
}
function behind({ tour, opening, page = read('page/index.html') } = {}) {
  const known = JSON.parse(readFileSync(NOTES, 'utf8')), now = moments(tour, opening), { WORDS } = require('./timeline.cjs');
  const heads = [...page.matchAll(/<h[12][^>]*>(.*?)<\/h[12]>/gs)].map(match => match[1].replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ')).join(' | ');
  const said = Object.keys(now).filter(name => now[name] !== known[name]).map(name => name === 'opening' ? 'the times of the opening (STEPS)' : `${name} in take.js`);
  for (const [id, words] of Object.entries(WORDS)) if (id !== 'look' && !heads.includes(words.replace(/\n/g, ' '))) said.push(`the headline of ${id}: the films say "${words.replace(/\n/g, ' ')}"`);
  return said;
}
module.exports = { behind, moments };

if (require.main === module) {
  if (process.argv[2] === '--accept') writeFileSync(NOTES, JSON.stringify(moments(), null, 1) + '\n');
  const said = behind();
  console.log(said.length ? 'The films are behind the page. Changed there and not in timeline.cjs:\n  ' + said.join('\n  ') : 'The films follow the page.');
  process.exitCode = said.length ? 1 : 0;
}
