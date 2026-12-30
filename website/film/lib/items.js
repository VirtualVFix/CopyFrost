// SPDX-License-Identifier: GPL-3.0-or-later
// The made-up items of the real pictures, as data for drawn rows. `src` and `y` say where the real row is.
'use strict';
const SHOTS = '../../shared/app/';
// The sail picture of the preview in photo-dark (682,354, 726x408), as the small picture of its row.
const SAIL_THUMB = `url(${SHOTS}photo-dark.webp); background-size: 197.600px 153.700px; background-position: -110.900px -48.600px`;
const ITEMS = {
  team: { tile: 'text', title: 'Hey team. Pushed the fix for the rate-limiter retry storm.…', meta: 'Slack · 2 min ago', pin: true, h: 148 },
  sail: { tile: 'image', thumb: SAIL_THUMB, title: 'Evening sail.jpg', one: true, meta: 'Preview · 4 min ago', pin: true, h: 118 },
  json: { tile: 'data', mono: true, one: true, title: '<span class="p">{</span><span class="k">"region"</span>:<span class="s">"west"</span>,<span class="k">"timeou</span>…', meta: 'Xcode · 7 min ago', size: '82 B', h: 118 },
  prompt: { tile: 'text', title: 'Prompt: Turn these field notes into a short release summary. #…', meta: 'Notes · 9 min ago', size: '142 B', h: 148 },
};
const CHECK_ROWS = [
  { src: 'photo-dark', y: 202, row: Object.assign({ n: 1 }, ITEMS.team) },
  { src: 'history-dark', y: 350, row: Object.assign({ n: 2 }, ITEMS.sail) },
  { src: 'photo-dark', y: 468, row: Object.assign({ n: 3 }, ITEMS.json) },
  { src: 'photo-dark', y: 586, row: Object.assign({ n: 4 }, ITEMS.prompt) },
];
