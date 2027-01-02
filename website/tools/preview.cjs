// SPDX-License-Identifier: GPL-3.0-or-later
// The picture that chats and social networks show for a link to the page: the first view without its controls, 2400 x 1260.
//   node tools/preview.cjs OUT.png [SECONDS] [ADDRESS]       SECONDS is the moment of the opening, 5.2 if it isn't given
// Then: ffmpeg -nostdin -y -i OUT.png -vf scale=1200:630:flags=lanczos -q:v 3 page/img/preview.jpg
const { chromium } = require('playwright-core'), { exe, gpu, steady } = require('./browser.cjs');
const [out, seconds = '5.2', address = process.env.ADDRESS || 'http://127.0.0.1:8791/page/'] = process.argv.slice(2);
if (!out) { console.error('node tools/preview.cjs OUT.png [SECONDS] [ADDRESS]'); process.exit(1); }
(async () => {
  const browser = await chromium.launch({ executablePath: exe, args: gpu }), page = await (await steady(await browser.newContext({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 2 }))).newPage();
  await page.goto(address);
  await page.addStyleTag({ content: 'header nav,.skip,.to-down,.onward,button{visibility:hidden!important}.doors{display:none!important}.hero .fine{margin-top:14px!important}.brand{transform:scale(1.35);transform-origin:0 50%}' });
  await page.waitForTimeout(seconds * 1000); await page.screenshot({ path: out }); await browser.close();
})();
