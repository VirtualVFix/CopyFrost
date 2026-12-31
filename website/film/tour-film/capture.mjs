// SPDX-License-Identifier: GPL-3.0-or-later
// Films the tour of the page with the headless Chromium of Playwright, frame by frame.
// The page gets its time from clock.js, which this script moves by the table in timeline.cjs. Each frame goes
// straight into ffmpeg as a PNG, so no folder of pictures is written.
//
//   node tour-film/capture.mjs <tour|short> <out.mkv>                    the whole film, lossless
//   node tour-film/capture.mjs <tour|short> <dir> --stills 0.5           one PNG every 0.5 s, for a look
//   node tour-film/capture.mjs <tour|short> <dir> --stills 1 --from 12 --to 14      every frame from 12 to 14 s
//   --page <folder>   another copy of the page (default ../page)
// With the whole film it also writes <out>.words.json: which words stood on the screen from when to when, read off
// the page while it was filmed. vtt.mjs makes the caption track from it.
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import { spawn } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const T = createRequire(import.meta.url)('./timeline.cjs');
const [name, out, ...rest] = process.argv.slice(2);
const opt = { from: 0, to: 0, stills: 0, page: path.join(here, '../../page'), threads: 3, words: '' };
for (let i = 0; i < rest.length; i += 2) opt[rest[i].replace(/^--/, '')] = rest[i + 1];
for (const key of ['from', 'to', 'stills', 'threads']) opt[key] = Number(opt[key]);
const film = T[name];
const late = createRequire(import.meta.url)('./follow.cjs').behind();
if (late.length) console.error('The films are behind the page. Look at timeline.cjs before you film the whole of it:\n  ' + late.join('\n  '));
if (!film || !out) { console.error('usage: node tour-film/capture.mjs <tour|short> <out.mkv | dir --stills seconds>'); process.exit(2); }
const { FPS } = T, W = 1920, H = 1080;
const first = Math.round(opt.from * FPS), end = opt.to ? Math.min(film.frames, Math.round(opt.to * FPS)) : film.frames;
// With --from and --to every frame of that part is written, otherwise one every --stills seconds.
const every = opt.stills ? (opt.to ? 1 : Math.max(1, Math.round(opt.stills * FPS))) : 1;

const browser = await chromium.launch({
  executablePath: exe,
  args: ['--allow-file-access-from-files', '--ignore-gpu-blocklist', '--enable-webgl', '--use-angle=metal',
    '--force-color-profile=srgb', '--disable-lcd-text', '--hide-scrollbars', '--autoplay-policy=no-user-gesture-required'],
});
const page = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1, reducedMotion: 'no-preference', colorScheme: 'dark',
  // The clock in the menu bar shows the time of the visitor. In the film it's always the same one: clock.js begins at 21:08 in Berlin.
  locale: 'en-GB', timezoneId: 'Europe/Berlin' });
const said = [];
page.on('console', m => { if (m.type() === 'error' || m.type() === 'warning') { said.push(m.text()); console.error('[page]', m.text()); } });
page.on('pageerror', e => { said.push(e.message); console.error('[pageerror]', e.message); });
await page.addInitScript({ path: path.join(here, 'clock.js') });
// The loop behind the first words is moved by hand, too.
await page.addInitScript(() => { HTMLMediaElement.prototype.play = () => Promise.resolve(); });
await page.goto(pathToFileURL(path.resolve(opt.page, 'index.html')).href);
await page.addStyleTag({ content: readFileSync(path.join(here, 'film.css'), 'utf8') });
await page.addScriptTag({ content: readFileSync(path.join(here, 'film.js'), 'utf8') });

// Everything the page loads by itself gets its time, with the clock going on. On the first screen that changes nothing.
const ready = await page.evaluate(async plan => {
  const loop = document.querySelector('.loop video');
  await document.fonts.ready;
  await Promise.all(['600 68px "Red Hat Display"', '700 104px "Red Hat Display"', '500 42px "Red Hat Display"'].map(font => document.fonts.load(font)));
  tourFilm.setup(plan);
  // The page loads in steps: the opening, the tour, then the fox, the frost, the night and the ice. Until then its scenes stand still.
  const all = () => document.documentElement.classList.contains('loaded') && document.querySelector('.loop').classList.contains('rolls') && loop.readyState > 3;
  for (let i = 0; i < 900 && !(all() && i > 60); i++) { tourClock.advance(0.04); await tourClock.wait(50); }
  await Promise.all([...document.querySelectorAll('.stage img, .sheets img, #film-card img')].map(image => image.decode?.().catch(() => {})));
  tourClock.advance(0.04);
  return { all: all(), clock: document.querySelector('.tray time').textContent, video: loop.readyState, src: loop.currentSrc.split('/').pop(), flat: document.querySelector('.stage').classList.contains('flat'),
    scenes: [...document.querySelectorAll('.line a')].map(a => a.hash.slice(1)), col: getComputedStyle(document.querySelector('.take')).getPropertyValue('--col') };
}, { words: T.WORDS, notes: T.NOTES, card: T.CARD, look: { ...film.look, words: T.LOOK.words, scene: T.LOOK.scene } });
console.error('page ready:', JSON.stringify(ready));
if (!ready.all || ready.flat) { console.error('the page did not get everything'); await browser.close(); process.exit(1); }
// The scene of the page that a shot is filmed in, and the second of its clock.
const sceneOf = id => id === 'look' ? T.LOOK.scene : id, secOf = (id, sec) => id === 'look' ? T.LOOK.page(sec) : sec;
for (const { id } of film.shots) if (id !== 'top' && !ready.scenes.includes(sceneOf(id))) { console.error('the page has no scene ' + id); await browser.close(); process.exit(1); }

const cdp = await page.context().newCDPSession(page);
let pipe = null, done = null;
if (opt.stills) mkdirSync(out, { recursive: true });
else {
  pipe = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-c:v', 'png', '-framerate', String(FPS), '-i', '-',
    '-c:v', 'libx264rgb', '-preset', 'veryfast', '-crf', '0', '-threads', String(opt.threads), '-r', String(FPS), out], { stdio: ['pipe', 'inherit', 'inherit'] });
  done = new Promise((yes, no) => pipe.on('close', code => code ? no(new Error('ffmpeg ended with ' + code)) : yes()));
}
const write = data => new Promise(yes => { if (pipe.stdin.write(data)) yes(); else pipe.stdin.once('drain', yes); });

// One frame: enter the scene if it's a new one, move the clock, seek the loop, set the film look.
const step = given => page.evaluate(async ({ enter, id, sec, last, by, loop, card }) => {
  if (enter) {
    document.querySelector(`.line a[href="#${enter}"]`).click();
    // The browser tells the page that it has scrolled.
    await tourClock.drawn();
  }
  tourClock.advance(by);
  const video = document.querySelector('.loop video.on');
  if (loop !== null && Math.abs(video.currentTime - loop) > 0.001) {
    await new Promise(seeked => { video.addEventListener('seeked', seeked, { once: true }); video.currentTime = loop; });
  }
  // The page takes the second of the opening for the light in the night, so it has to know that the film is shown.
  if (loop !== null && !document.querySelector('.loop').classList.contains('rolls')) console.error('the opening fell back to its still pictures');
  tourFilm.frame(id, card, sec, last);
  await tourClock.drawn();
  return tourFilm.words(id, card);
}, given);

const t0 = Date.now();
let now = { i: 0, sec: 0 }, written = 0;
// The words on screen, as the page shows them: [from, to, text]. A line counts while it's more than half there.
const lines = [];
for (let f = 0; f < end; f++) {
  const t = f / FPS, at = T.where(film, t), entered = at.i !== now.i;
  if (entered) now = { i: at.i, sec: 0 };
  // The loop is seen on the first screen and while the first scene comes over it. A frame of it lasts 1/60 s.
  const seen = at.id === 'top' || (at.i === 1 && at.sec < 1.3);
  const shot = film.shots[at.i], sec = secOf(at.id, at.sec);
  const words = await step({ enter: entered ? sceneOf(at.id) : '', id: at.id, sec: at.sec, last: shot.to - t, by: sec - now.sec, loop: seen ? Math.floor(T.loopAt(film, t) * 60 + 0.5) / 60 + 1 / 240 : null, card: t - film.card });
  now.sec = sec;
  const line = lines[lines.length - 1];
  if (line && line[2] === words && Math.abs(line[1] - t) < 1e-6) line[1] = t + 1 / FPS;
  else if (words) lines.push([t, t + 1 / FPS, words]);
  if (f < first || (f - first) % every) continue;
  const { data } = await cdp.send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true });
  const png = Buffer.from(data, 'base64');
  if (pipe) await write(png); else writeFileSync(path.join(out, `t${t.toFixed(3).padStart(7, '0')}.png`), png);
  if (++written % 150 === 0) console.error(`${written} frames, film second ${t.toFixed(1)}, ${((Date.now() - t0) / 1000).toFixed(0)} s`);
}
if (pipe) { pipe.stdin.end(); await done; }
await browser.close();
if (end === film.frames && (pipe || opt.words)) {
  const round = t => Math.round(t * 1000) / 1000, list = lines.map(([from, to, text]) => ({ from: round(from), to: round(to), text }));
  writeFileSync(opt.words || out.replace(/\.[a-z0-9]+$/, '') + '.words.json', JSON.stringify({ film: name, total: round(film.total), words: list }, null, 1) + '\n');
  for (const { from, to, text } of list) console.error(`${from.toFixed(2).padStart(6)} to ${to.toFixed(2).padStart(6)}  ${(to - from).toFixed(2)} s  ${text.replace(/\n/g, ' / ')}`);
}
console.log(`${name}: ${written} frames in ${((Date.now() - t0) / 1000).toFixed(0)} s${said.length ? `, the page said ${said.length} things` : ''}`);
