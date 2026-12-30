// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The previews Video and Audio of "What else it does" play once when they are picked, without sound, and a click on them
// plays and pauses. The picture of the window stays. Over it lie the clip and a canvas with the parts that change, drawn
// as the app draws them: the blue part of the waveform, the knob, the clock and the sign in the button.
// All numbers are pixels of the pictures video-dark and music-dark, 1440 x 1120.
window.CFPlaying = pane => {
  'use strict';
  const [X, Y, W, H] = [682, 354, 726, 488], CLIP = '../shared/video/sail.mp4', BLUE = '#0a84ff', TURN = Math.PI * 2;
  // How high each of the 96 bars of the waveform is, in pairs of pixels
  const BARS = [...'vrkk6eeiplwwhmhcd7nnrwpoo7ebiliwvoqhee8jitvmsqcf8hhjusttghfagcssouqii5fekrnvvfkfce8pprwpmm6ebknj'].map(one => parseInt(one, 36) * 2);
  const KIND = {
    video: { long: 6, name: 'the video', knob: [778, 1238, 796, 'rgb(141,142,146)'], track: [762, 1254, 'rgb(47,48,57)'], digit: [1312.5, 804, '500 22px', 'system-ui', '#fff', 'rgb(24,25,34)'], sign: [708, 782, 32, 28, 'rgb(24,25,34)', '#fff', 717, 727, 789, 5, 14] },
    audio: { long: 8, name: 'the recording', knob: [728, 1360, 700, 'rgb(143,151,153)'], track: [712, 1376, 'rgb(52,62,68)'], digit: [754.5, 740, '400 20px', 'ui-monospace,Menlo,monospace', 'rgb(161,167,171)'], sign: [1033, 768, 26, 26, 'rgb(221,223,224)', 'rgb(50,52,51)', 1037, 1048, 773, 6, 17] },
  };
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
  const make = (tag, props) => Object.assign(document.createElement(tag), props);
  const live = make('div', { className: 'player', hidden: true }), button = make('button', { type: 'button' });
  const clip = make('video', { muted: true, playsInline: true, preload: 'none' }), face = make('canvas', { width: W, height: H }), g = face.getContext('2d');
  clip.setAttribute('aria-hidden', true); face.setAttribute('aria-hidden', true);
  live.append(clip, face, button);
  pane.prepend(live);
  let kind = null, picture, at = 0, wants = false, seen = false, stamp = 0, timer = 0, frame = 0;

  const box = (color, ...rect) => { g.fillStyle = color; g.fillRect(...rect); };
  const bar = (color, x, y, w, h, r) => { g.fillStyle = color; g.beginPath(); g.roundRect(x, y, w, h, r); g.fill(); };
  const disc = (color, x, y, r) => { g.fillStyle = color; g.beginPath(); g.arc(x, y, r, 0, TURN); g.fill(); };
  // The ground of the sound runs from one color to another, so a part of it is covered with the ground beside it.
  const cover = (from, x, y, w, h) => g.drawImage(picture, from, y, 2, h, x, y, w, h);

  function draw() {
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.clearRect(0, 0, W, H);
    live.classList.toggle('rolls', kind === KIND.video && at > 0);
    if (!at && !wants) return;
    g.translate(-X, -Y);
    const part = Math.min(1, at / kind.long), [from, to, y, color] = kind.knob, [left, right, rest] = kind.track, knob = from + (to - from) * part;
    if (kind === KIND.audio) {
      BARS.forEach((h, i) => { if (i / BARS.length < part) bar(BLUE, 712 + i * 6.937, 648 - h / 2, 4, h, 2); });
      cover(706, 709, 681, 38, 39);
      // It plays without sound, so the speaker is crossed out.
      g.lineCap = 'round';
      for (const [ink, wide] of [['rgb(27,33,40)', 7], ['rgb(176,182,186)', 2.6]]) { g.strokeStyle = ink; g.lineWidth = wide; g.beginPath(); g.moveTo(1130, 769); g.lineTo(1158, 795); g.stroke(); }
    } else box('rgb(24,25,34)', 758, 776, 42, 40);
    bar(rest, left, y - 4, right - left, 8, 4);
    bar(BLUE, left, y - 4, knob - left, 8, 4);
    disc(color, knob, y, 16);
    const [dx, dy, size, family, ink, ground] = kind.digit;
    ground ? box(ground, dx - 7, dy - 18, 14, 21) : cover(764, dx - 7, dy - 17, 14, 20);
    g.font = `${size} ${family}`; g.textAlign = 'center'; g.fillStyle = ink; g.fillText(Math.floor(at), dx, dy);
    if (wants) {
      const [sx, sy, sw, sh, under, over, a, b, top, w, h] = kind.sign;
      box(under, sx, sy, sw, sh); box(over, a, top, w, h); box(over, b, top, w, h);
    } else if (kind === KIND.video) {
      // Paused: the button in the middle of the picture is back.
      disc('rgba(0,0,0,.6)', 1045, 558, 43); g.strokeStyle = 'rgba(255,255,255,.6)'; g.lineWidth = 2; g.stroke();
      g.fillStyle = '#fff'; g.beginPath(); g.moveTo(1036, 545); g.lineTo(1059, 558); g.lineTo(1036, 571); g.fill();
    }
  }
  function tick(now) {
    if (kind === KIND.video) at = clip.currentTime;
    else { at += stamp ? (now - stamp) / 1000 : 0; stamp = now; }
    if (at >= kind.long || clip.ended) {
      wants = false; at = kind.long; draw(); label();
      timer = setTimeout(back, 1200);
      return;
    }
    draw();
    frame = requestAnimationFrame(tick);
  }
  function back() { at = 0; if (clip.src) clip.currentTime = 0; draw(); }
  function label() { button.setAttribute('aria-label', `${wants ? 'Pause' : 'Play'} ${kind.name}`); }
  // It runs only while it's wanted and in sight.
  function run() {
    const goes = wants && seen && !document.hidden;
    cancelAnimationFrame(frame); clearTimeout(timer); stamp = 0;
    if (!kind) return;
    if (kind === KIND.video) goes ? clip.play().catch(error => { if (error.name !== 'AbortError') { wants = false; draw(); label(); } }) : clip.pause();
    if (goes) frame = requestAnimationFrame(tick);
    draw(); label();
  }
  button.addEventListener('click', () => { if (at >= kind.long) back(); wants = !wants; run(); });
  document.addEventListener('visibilitychange', run);
  new IntersectionObserver(all => { seen = all.at(-1).isIntersecting; run(); }, { threshold: .4 }).observe(pane);

  // Shows what `name` plays over the image, or nothing.
  return (name, image) => {
    wants = false; run();
    kind = KIND[name] || null; at = 0; live.hidden = !kind;
    if (!kind) return;
    picture = image; live.style.cssText = image.style.cssText;
    if (kind === KIND.video) { if (!clip.src) { clip.src = CLIP; clip.preload = 'auto'; } else clip.currentTime = 0; }
    draw(); label();
    if (!calm.matches) timer = setTimeout(() => { wants = true; run(); }, 700);
  };
};
