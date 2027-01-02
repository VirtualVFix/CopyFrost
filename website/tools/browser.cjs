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
// The page wears the season of the day, or goes on with the one from the history of the browser, and after some minutes the next one comes
// (page/events.js). A check has to see the same page each time, and nothing may change while it runs. So after this all pages of the context
// start in the season of the day, whatever the browser keeps, and stay in it for a day. With pace= in the address the seasons pass as it says.
// A check of the history or of the times makes its context without this. look is changed in its place, because events.js writes to its own object.
exports.steady = async context => {
  await context.addInitScript(() => {
    let events;
    Object.defineProperty(window, 'CFEvents', { configurable: true, get: () => events, set(given) {
      const { look } = events = given;
      given.look = (address, date = new Date(), luck = 0) => {
        const shows = look(address, date, luck, []);
        return new URLSearchParams(address).has('pace') || shows.stays ? shows : { ...shows, until: +date + 864e5 };
      };
    } });
  });
  // Chrome leaves the old picture under the first drawing that follows a reading of a canvas the graphics chip draws. The page never reads
  // such a canvas, only a check does, and then it sees snow that isn't there. So whoever reads a canvas that is in the page reads a copy.
  await context.addInitScript(() => {
    const own = CanvasRenderingContext2D.prototype.getImageData;
    CanvasRenderingContext2D.prototype.getImageData = function (x, y, width, height, ...more) {
      if (!this.canvas.isConnected) return own.call(this, x, y, width, height, ...more);
      const copy = Object.assign(document.createElement('canvas'), { width, height }).getContext('2d', { willReadFrequently: true });
      if (width > 0 && height > 0) copy.drawImage(this.canvas, -x, -y);
      return own.call(copy, 0, 0, width, height, ...more);
    };
  });
  return context;
};
