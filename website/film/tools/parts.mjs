// SPDX-License-Identifier: GPL-3.0-or-later
// Prints what the webpage has to know about the parts of the opening, as ../shared/video/opening/parts.json. part.sh writes it.
//   seconds: the length. at: the second of the still picture. back: the seconds in which the camera isn't at home.
//   green: the eye of the fox begins to turn green, is green, begins to fade, is white again.
//   home and away: where the window and the eye lie in the wide cut, 2560 x 1600: left, top, right, bottom. away is one step back.
//   node tools/parts.mjs
import { chromium } from 'playwright-core';
import { exe } from '../../tools/browser.cjs';
import path from 'node:path'; import { pathToFileURL } from 'node:url';
const b = await chromium.launch({ executablePath: exe, args: ['--allow-file-access-from-files', '--ignore-gpu-blocklist', '--enable-webgl', '--use-angle=metal'] });
const p = await b.newPage({ viewport: { width: 2560, height: 1600 } });
await p.goto(pathToFileURL(path.resolve('opening/index.html')).href); await p.evaluate(() => window.sceneReady);
const { parts, EYE, STEP } = await p.evaluate(() => window.sceneTimes), round = v => Math.round(v * 100) / 100;
const places = async t => { await p.evaluate(tt => window.renderAt(tt), t); return p.evaluate(() => Object.fromEntries([['window', '#win'], ['eye', '#eyeg']].map(([name, id]) => { const r = document.querySelector(id).getBoundingClientRect(); return [name, [r.left, r.top, r.right, r.bottom].map(Math.round).join(',')]; }))); };
const out = {}; let away;
for (const [name, part] of Object.entries(parts)) {
  const T = Object.fromEntries(part.times), one = out[name] = { seconds: part.seconds, at: part.at };
  if (T.out !== undefined) { one.back = [T.out, round(T.back + STEP)]; away ??= part.from + T.out + STEP; }
  if (T.land !== undefined) one.green = [T.land, T.land + EYE.up, T.land + EYE.up + EYE.hold, T.land + EYE.up + EYE.hold + EYE.back].map(round);
}
const text = JSON.stringify({ parts: out, home: await places(parts.find.from), away: await places(away) }, null, 1);
console.log(text.replace(/\[\s+([^\]]*?)\s+\]/g, (_, list) => `[${list.replace(/\s+/g, ' ')}]`).replace(/\{\s+("seconds"[^}]*?)\s+\}/g, (_, one) => `{ ${one.replace(/\s+/g, ' ')} }`));
await b.close();
