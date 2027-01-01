// SPDX-License-Identifier: GPL-3.0-or-later
// Where the browser without a window is, for all tools of this folder. CHROME=<path> names another one.
//   PLAYWRIGHT_SKIP_BROWSER_GC=1 npx playwright-core install chromium-headless-shell      fetches it once, about 100 MB
// Without the first word Playwright deletes the browsers of other projects.
const { existsSync, readdirSync } = require('node:fs'), path = require('node:path'), os = require('node:os');
function find() {
  if (process.env.CHROME) return process.env.CHROME;
  const cache = process.env.PLAYWRIGHT_BROWSERS_PATH || path.join(os.homedir(), process.platform === 'darwin' ? 'Library/Caches/ms-playwright' : '.cache/ms-playwright');
  const versions = existsSync(cache) ? readdirSync(cache).filter(name => name.startsWith('chromium_headless_shell-')) : [];
  for (const name of versions.sort((a, b) => b.split('-')[1] - a.split('-')[1])) {
    for (const system of readdirSync(path.join(cache, name))) {
      const file = path.join(cache, name, system, 'chrome-headless-shell');
      if (existsSync(file)) return file;
    }
  }
  console.error('No browser found. Run this in website/ first: npx playwright-core install chromium-headless-shell');
  process.exit(1);
}
exports.exe = find();
// The night and the ice are drawn by the graphics chip, as in the browser of a visitor. Without this the processor draws them, and
// every check takes many times as long.
exports.gpu = process.platform === 'darwin' ? ['--use-angle=metal', '--ignore-gpu-blocklist', '--enable-webgl'] : [];
// Without a style in its address the page wears one by chance (page/events.js), and a check has to see the same page each time. After this all
// pages of the context get the main style of the day. With another luck, from 0 to 1, they get another one.
exports.steady = async (context, luck = 0) => {
  await context.addInitScript(luck => {
    let events;
    Object.defineProperty(window, 'CFEvents', { configurable: true, get: () => events, set({ look, ...rest }) { events = { ...rest, look: (address, date = new Date(), by = luck) => look(address, date, by) }; } });
  }, luck);
  return context;
};
