// SPDX-License-Identifier: GPL-3.0-or-later
// The checks of the website with one command, side by side. It shows this copy of the website on a port of its own, so it never looks
// at another copy by mistake, and its last lines are the receipt for the handoff.
//   node tools/check.cjs                 the quick ones, after each change
//   node tools/check.cjs full            all of them, before the review of a larger change and before a merge
//   node tools/check.cjs swap-phone,fit  only these, by name (the list is below)
// The pictures of press and fit go to a new folder, or to the one in OUT=.
const { spawn, execFileSync } = require('node:child_process'), { createServer } = require('node:net'), { mkdtempSync } = require('node:fs'), os = require('node:os'), path = require('node:path');
const ROOT = path.join(__dirname, '../..'), OUT = process.env.OUT || mkdtempSync(path.join(os.tmpdir(), 'site-check-')), DESK = '1440x900', PHONE = '390x844t';
const python = (...words) => ['python3', '-B', ...words], tool = (name, ...words) => ['node', `website/tools/${name}.cjs`, ...words];
// [name, command, quick, browsers, read]: what doesn't need a browser runs at once. Of the others only two run side by side, because on a busy
// Mac they report faults that aren't there. read: this one measures, and a person has to judge what it says.
const JOBS = [
  ['page', python('scripts/site.py', 'check', 'website/page'), true],
  ['logic', tool('test'), true],
  ['tool', python('scripts/test_site.py'), true],
  ['pictures', python('scripts/test_site_pictures.py'), true],
  ['docs', python('scripts/test_docs.py'), true],
  ['publish', python('scripts/site.py', 'publish', 'website/page', path.join(OUT, 'site')), true],
  ['fox', tool('fox'), true, true],
  ['visit', tool('visit', 'chromium', `${DESK},390x664t`), true, true],
  ['styles', tool('swap', 'chromium', `${DESK},${PHONE}`, 'simple,style,calm,ice'), true, true],
  ['swap-desk', tool('swap', 'chromium', DESK), false, true],
  ['swap-phone', tool('swap', 'chromium', PHONE), false, true],
  ['swap-tablet', tool('swap', 'chromium', '744x1133t,820x1180t', 'store'), false, true],
  ['play', tool('play'), false, true],
  ['press', tool('press', path.join(OUT, 'press')), false, true],
  ['swipe', tool('swipe', 'chromium', '390x664t'), false, true],
  ['slow', tool('slow'), false, true, true],
  ['fit', tool('fit', path.join(OUT, 'fit'), 'chrome', '1440x790,390x664t'), false, true, true],
  ['safari', tool('visit', 'webkit', `${DESK},390x664t`), false, true],
  ['swap-safari', tool('swap', 'webkit', PHONE, 'top,middle,turn,simple,season'), false, true],
  ['firefox', tool('visit', 'firefox', DESK), false, true],
];
const [wish = 'quick'] = process.argv.slice(2), names = wish.split(','), jobs = JOBS.filter(([name, , quick]) => wish === 'full' || (wish === 'quick' ? quick : names.includes(name)));
const unknown = wish === 'full' || wish === 'quick' ? [] : names.filter(name => !JOBS.some(job => job[0] === name));
if (unknown.length) { console.error(`There's no check ${unknown.join(', ')}. The names: ${JOBS.map(job => job[0]).join(', ')}`); process.exit(2); }

// A new clone or worktree has no node_modules. Without this each browser check would say FAULTS, as if the page were broken.
if (jobs.some(job => job[3])) try { require.resolve('playwright-core'); } catch { console.error('The browser checks need playwright-core, and this copy has none. See "Set up a new clone" in website/README.md.\nWithout a browser: node website/tools/check.cjs ' + JOBS.filter(job => !job[3]).map(job => job[0]).join(',')); process.exit(2); }

const git = (...words) => execFileSync('git', words, { cwd: ROOT, encoding: 'utf8' }).trim();
const free = () => new Promise(done => { const socket = createServer().listen(0, '127.0.0.1', () => { const { port } = socket.address(); socket.close(() => done(port)); }); });
const run = ([name, [program, ...words], , , read], address) => new Promise(done => {
  const from = Date.now(), child = spawn(program, words, { cwd: ROOT, env: { ...process.env, ADDRESS: address } }); let text = '';
  for (const stream of [child.stdout, child.stderr]) stream.on('data', part => { text += part; });
  child.on('close', code => { const fine = code === 0; console.log(`${fine ? read ? 'read  ' : 'ok    ' : 'FAULTS'} ${name}, ${Math.round((Date.now() - from) / 1000)} s`); done({ name, fine, read, text }); });
});
// swap.cjs begins the line of a fault with the engine, the size and the case. Only those cases have to be looked at again, which takes
// minutes instead of a quarter of an hour.
const lost = (job, text) => {
  const [name, [node, file, engine, sizes], ...rest] = job; if (!file.endsWith('swap.cjs')) return job;
  const found = text.trim().split('\n').map(line => line.match(/^(\w+) (\S+) ([a-z]+): /)).filter(Boolean);
  return found.length ? [name, [node, file, engine, sizes.split(',').filter(size => found.some(([, , one]) => one === size)).join(','), [...new Set(found.map(([, , , what]) => what))].join(',')], ...rest] : job;
};
(async () => {
  const before = git('status', '--porcelain'), port = await free(), address = `http://127.0.0.1:${port}/page/`, server = spawn('python3', ['-B', 'scripts/site.py', 'serve', 'website', String(port)], { cwd: ROOT, stdio: 'ignore' });
  process.on('exit', () => server.kill()); for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => process.exit(1));
  for (let i = 0; !await fetch(address).then(answer => answer.ok, () => false); i++) { if (i > 50) { console.error('The website could not be shown.'); process.exit(1); } await new Promise(done => setTimeout(done, 100)); }
  const heavy = jobs.filter(job => job[3]), lane = async () => { const all = []; while (heavy.length) all.push(await run(heavy.shift(), address)); return all; };
  const results = (await Promise.all([...jobs.filter(job => !job[3]).map(job => run(job, address).then(result => [result])), lane(), lane()])).flat(), again = [];
  const say = (name, text) => console.log(`\n${name}:\n${text.trim().split('\n').slice(-40).join('\n')}`);
  // Two browsers side by side can be late, and that looks like a fault. So whoever found one looks once more, alone.
  for (const job of jobs.filter(job => job[3])) {
    const at = results.findIndex(result => result.name === job[0] && !result.fine); if (at < 0) continue;
    const { text } = results[at], less = lost(job, text); say(`${job[0]}, beside another browser`, text); console.log(`\nagain  ${job[0]}, alone${less === job ? '' : `, only ${less[1].at(-1)}`}`);
    results[at] = await run(less, address); if (results[at].fine) again.push(job[0]);
  }
  const bad = results.filter(result => !result.fine);
  for (const { name, text, fine, read } of results) if (read || !fine) say(name, text);
  // Whoever changes a file while the checks run has checked something that never existed.
  const after = git('status', '--porcelain'), files = after ? after.split('\n').length : 0;
  console.log(`\n${results.length - bad.length} of ${results.length} checks found no fault${again.length ? ` (${again.join(', ')} only when it ran alone)` : ''}. Tree ${git('rev-parse', '--short', 'HEAD^{tree}')}${files ? ` and ${files} files that aren't committed` : ''}${before === after ? '' : ', and files CHANGED while the checks ran'}. Pictures: ${OUT}`);
  process.exit(bad.length ? 1 : 0);
})();
