// SPDX-License-Identifier: GPL-3.0-or-later
// Does the tour play as it should in a real browser? The first scroll from the top starts it, the next one stops it at that scene.
//   node tools/play.cjs [ENGINE] [notch,swipe,far,touch] [ADDRESS]      about a minute, one case after the other; touch needs chromium
const pw = require('playwright-core'), { exe, gpu, steady } = require('./browser.cjs');
const [engine = 'chromium', cases = engine === 'chromium' ? 'notch,swipe,far,touch' : 'notch,swipe,far', address = process.env.ADDRESS || 'http://127.0.0.1:8791/page/'] = process.argv.slice(2);
const wait = ms => new Promise(done => setTimeout(done, ms));

async function run(browser, name) {
  const touch = name === 'touch', faults = [];
  const context = await steady(await browser.newContext({ viewport: touch ? { width: 390, height: 844 } : { width: 1280, height: 800 }, hasTouch: touch, ...(engine === 'firefox' ? {} : { isMobile: touch }) })), page = await context.newPage();
  page.on('pageerror', error => faults.push('error: ' + error.message));
  await page.goto(address); await wait(1200);
  const state = () => page.evaluate(() => ({ at: location.hash.slice(1) || 'top', button: document.querySelector('.onward span').textContent }));
  // A busy Mac draws few pictures a second, and the page then takes longer for a glide and for a scene. So wait for the place, not for a time.
  const still = async () => { for (let last = -1, same = 0; same < 4;) { await wait(120); const y = await page.evaluate(() => Math.round(scrollY)); same = y === last ? same + 1 : 0; last = y; } };
  const wheel = async (moves, gap = 30) => { for (const px of moves) { page.mouse.wheel(0, px).catch(() => {}); await wait(gap); } await still(); };
  const goesOn = async from => { for (let i = 0; i < 120; i++) { if ((await state()).at !== from) { await still(); return; } await wait(250); } faults.push(`the tour did not go on from ${from} in 30 s`); };
  const expect = async (what, scene, playing) => {
    const { at, button } = await state(), plays = button.startsWith('Pause');
    if ((scene && !scene.split('|').includes(at)) || (playing !== undefined && plays !== playing)) faults.push(`${what}: at ${at}, ${plays ? 'plays' : 'stands'}, wanted ${scene || 'any scene'}${playing === undefined ? '' : playing ? ', playing' : ', standing'}`);
    return at;
  };
  if (!touch) await page.mouse.move(640, 500);
  const scenes = await page.evaluate(() => [...document.querySelectorAll('.scene')].map(scene => scene.id));
  if (name === 'notch') {
    await wheel([100]); await expect('one notch from the top', scenes[1], true);
    await goesOn(scenes[1]);
    await wheel([100]); const stop = await expect('the next notch', '', false);
    await wait(10000); await expect('10 s after it', stop, false);
  }
  if (name === 'swipe') {
    await wheel([40, 90, 120, 90, 60, 40, 25, 15, 8, 5, 3, 2, 1, 1]); await expect('a swipe from the top', scenes[1], true);
    await wheel([-120, -120, -120, -120, -120, -120, -120, -120], 25); await expect('back up', 'top');
    await wheel([100, 100], 550); // closer together the browser makes one glide of both
    await expect('two notches from the top', scenes[2], true);
    await wheel([-100]); await expect('one notch up', scenes[1], false);
  }
  if (name === 'far') {
    await wheel(Array(12).fill(700), 40); await expect('far down in one movement', '', false);
    await page.evaluate(() => scrollTo(0, 0)); await still(); await page.keyboard.press('PageDown'); await still(); await expect('Page Down', '', true);
    await page.click('.onward'); await wait(400); await expect('Pause pressed', '', false);
  }
  if (touch) {
    const session = await context.newCDPSession(page), send = (type, y) => session.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x: 200, y }] });
    const drag = async (from, to) => { await send('touchStart', from); for (let i = 1; i <= 10; i++) { await send('touchMove', from + (to - from) * i / 10); await wait(16); } await send('touchEnd'); await still(); };
    await drag(600, 420); await expect('a finger from the top', scenes[1], true);
    await goesOn(scenes[1]); await drag(600, 420); const stop = await expect('the finger again', '', false);
    await wait(6000); await expect('6 s after it', stop, false);
  }
  await context.close();
  console.log(`${engine} ${name}: ${faults.length ? faults.join(' | ') : 'as it should'}`); return faults.length;
}

(async () => {
  const browser = await pw[engine].launch(engine === 'chromium' ? { executablePath: exe, args: gpu } : {});
  const faults = []; for (const name of cases.split(',')) faults.push(await run(browser, name));
  await browser.close(); process.exitCode = faults.some(Boolean) ? 1 : 0;
})();
