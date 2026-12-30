// SPDX-License-Identifier: GPL-3.0-or-later
// How heavy each second of a silent film is. opening.js needs it to know when a film that still loads plays to its end:
// the browser only says how much of the file is here, and some seconds weigh ten times as much as others.
//   node weight.cjs FILE.mp4 ...      writes data-weight for the <source> of index.html: up to the end of each second, the
//                                     thousandths of the file that are needed. `node tools/test.cjs` compares them.
const { readFileSync } = require('node:fs');

// The boxes of an mp4 between two places: [name, start of the content, end]
function* boxes(file, from, to) {
  while (from < to) { const size = file.readUInt32BE(from), large = size === 1, end = size ? from + (large ? Number(file.readBigUInt64BE(from + 8)) : size) : to; yield [file.toString('latin1', from + 4, from + 8), from + (large ? 16 : 8), end]; from = end; }
}
function find(file, path) {
  let place = [0, file.length];
  for (const name of path) { place = [...boxes(file, ...place)].filter(([is]) => is === name).map(([, ...at]) => at)[0]; if (!place) throw new Error('no ' + name); }
  return place[0];
}
// The pictures in the order of the file: the second each of them is decoded at, and the byte its data ends with. One track only.
function pictures(path) {
  const file = readFileSync(path), media = ['moov', 'trak', 'mdia'], table = [...media, 'minf', 'stbl'], head = find(file, [...media, 'mdhd']), scale = file.readUInt32BE(head + (file[head] ? 20 : 12));
  const sizes = find(file, [...table, 'stsz']), times = find(file, [...table, 'stts']), same = file.readUInt32BE(sizes + 4), out = [];
  let byte = find(file, ['mdat']), tick = 0, i = 0;
  if (byte < find(file, ['moov'])) throw new Error(path + ': the film has to begin with its table (-movflags +faststart)');
  for (let run = 0; run < file.readUInt32BE(times + 4); run++) for (let k = file.readUInt32BE(times + 8 + run * 8); k--; i++, tick += file.readUInt32BE(times + 12 + run * 8)) out.push([tick / scale, byte += same || file.readUInt32BE(sizes + 12 + i * 4)]);
  return { bytes: file.length, seconds: tick / scale, pictures: out };
}
function weight(path) {
  const film = pictures(path);
  return Array.from({ length: Math.ceil(film.seconds) }, (_, s) => Math.ceil((film.pictures.findLast(([at]) => at < s + 1) || [0, 0])[1] / film.bytes * 1000)).join(' ');
}
module.exports = { pictures, weight };
if (require.main === module) for (const path of process.argv.slice(2)) console.log(`${path}\ndata-weight="${weight(path)}"`);
