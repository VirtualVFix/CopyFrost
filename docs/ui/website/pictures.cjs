#!/usr/bin/env node
// SPDX-License-Identifier: GPL-3.0-or-later
// The pictures of the gallery that show a part of the webpage. It needs the set-up of website/README.md, and cwebp.
//   node docs/ui/website/pictures.cjs ice [NAME...]     a card of each kind of ice, or only of these: ice/NAME.webp
//   node docs/ui/website/pictures.cjs block             the picture of the webpage's block: ../assets/gallery/webpage.webp
const path = require('node:path'), fs = require('node:fs'), os = require('node:os'), { execFileSync } = require('node:child_process'), { pathToFileURL } = require('node:url');
const web = path.resolve(__dirname, '../../../website'), { chromium } = require(web + '/node_modules/playwright-core'), { exe, gpu } = require(web + '/tools/browser.cjs');
const [what, ...asked] = process.argv.slice(2), stage = query => `${pathToFileURL(__dirname + '/stage.html')}?${query}`, wait = ms => new Promise(done => setTimeout(done, ms)), folder = fs.mkdtempSync(path.join(os.tmpdir(), 'pictures-'));
const save = (png, to) => { const file = path.join(folder, path.basename(to) + '.png'); fs.writeFileSync(file, png); execFileSync('cwebp', ['-quiet', '-q', '84', file, '-o', to]); console.log(path.relative(process.cwd(), to)); };

// All five rows in the usual style, without the fox and her steps
async function ice(browser, name) {
  const page = await browser.newPage({ viewport: { width: 700, height: 420 }, deviceScaleFactor: 720 / 700, reducedMotion: 'reduce' }); page.on('pageerror', fault => { throw new Error(`${name}: ${fault.message}`); });
  await page.goto(stage(`show=rows&style=ice&ice=${name}`)); await page.waitForSelector('html.ready', { state: 'attached' }); await page.addStyleTag({ content: '.pup{visibility:hidden!important}' }); await wait(1200);
  const [top, bottom] = await page.evaluate(() => { const all = [...document.querySelectorAll('.ice>div')].map(row => row.getBoundingClientRect()); return [all[0].top, all.at(-1).bottom]; });
  save(await page.screenshot({ clip: { x: 0, y: top - 14, width: 700, height: bottom - top + 28 } }), `${__dirname}/ice/${name}.webp`);
}
// The rows in the style wet, the buttons with a little snow, and the line of the tour with the fox. All of it is live, so each picture is a little different.
async function block(browser) {
  const page = await browser.newPage({ viewport: { width: 960, height: 540 }, colorScheme: 'dark' }); page.on('pageerror', fault => { throw new Error(fault.message); }); await page.goto(pathToFileURL(path.resolve(__dirname, '../website.html')).href);
  // Where a stage stands, how large its window is, and how far it's moved in there
  const part = (query, [x, y, w, h], [wide, high], [left, top], zoom) => `<div style="position:absolute;left:${x}px;top:${y}px;width:${w}px;height:${h}px;overflow:hidden"><iframe src="${stage(query)}" style="position:absolute;border:0;left:${left}px;top:${top}px;width:${wide}px;height:${high}px;zoom:${zoom}"></iframe></div>`;
  await page.setContent(`<!doctype html><html style="color-scheme:dark"><body style="margin:0;height:540px;background:radial-gradient(120% 90% at 78% 0,#0b2a5e,#04173a 55%,#020c22);overflow:hidden">${part('show=rows&style=wet', [10, 24, 570, 330], [620, 380], [0, -14], .95)}${part('show=buttons&style=light-snow', [575, 24, 385, 330], [540, 430], [-8, 34], .74)}${part('show=line&style=ice', [0, 346, 960, 194], [640, 180], [0, -6], 1.5)}`);
  await wait(2500); const frame = name => page.frames().find(one => one.url().includes('show=' + name));
  for (const name of ['rows', 'buttons', 'line']) await frame(name).addStyleTag({ content: `html,body,.night,.big,.all-buttons,.bits{background:none!important}[data-do]{visibility:hidden!important}${name === 'line' ? '' : '.pup{visibility:hidden!important}'}` });
  await frame('line').evaluate(() => { const play = document.querySelector('[data-do=play]'); if (play.textContent === 'Play') play.click(); });
  await wait(13000); save(await page.screenshot(), path.resolve(__dirname, '../assets/gallery/webpage.webp'));
}
(async () => {
  const browser = await chromium.launch({ executablePath: exe, args: gpu });
  if (what === 'ice') await Promise.all((asked[0] ? asked : fs.readdirSync(__dirname + '/ice').map(file => path.parse(file).name)).map(name => ice(browser, name)));
  else if (what === 'block') await block(browser); else console.log('ice [NAME...] or block');
  await browser.close(); fs.rmSync(folder, { recursive: true });
})().catch(fault => { console.error(fault.message); process.exit(1); });
