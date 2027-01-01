// SPDX-License-Identifier: GPL-3.0-or-later
// What all kinds of ice beside this file have in common: they're dark, so the words on them and her steps are light. The ice of the webpage is
// pale, and its words and steps are dark (website/page/below.css, trail.js). stage.js loads this after trail.js.
{
  const { ease, sheet, glow } = CFSnow;
  /* The steps of light. A hot one and a cold one are drawn once, and the first turns into the second. Each step shines down into the ice.
     edge: where the front begins. The ice is dark around a step, as if it had melted in a little, so it's seen among the cracks, too. */
  CFIce.lamps = (big, sharp) => {
    const done = {}, R = 10 * big, pit = sheet(2 * R, 2 * R, sharp, c => { c.translate(R, R); c.scale(1, .62); const g = c.createRadialGradient(0, 0, 0, 0, 0, 6.6 * big); g.addColorStop(0, 'rgb(2 14 46/.8)'); g.addColorStop(.6, 'rgb(2 14 46/.55)'); g.addColorStop(1, 'rgb(2 14 46/0)'); c.fillStyle = g; c.fillRect(-R, -2 * R, 2 * R, 4 * R); });
    return (c, x, y, t, a, to = 1, edge) => {
      const [hot, cold] = done[to] ||= [.2, 9].map(t => sheet(2 * R, 2 * R, sharp, c => glow(c, R, R, big * 1.16, big * .8, t, 1, to))), put = (one, a, y, high) => { c.globalAlpha = a; c.drawImage(one, x - R, y, 2 * R, high); };
      put(pit, a, y - R, 2 * R); c.globalCompositeOperation = 'lighter'; put(cold, a * .5, edge + 3 - R / 2, R); put(cold, a, y - R, 2 * R); if (t < 2.8) put(hot, a * (1 - ease(t / 2.8)), y - R, 2 * R);
      c.globalCompositeOperation = 'source-over'; c.globalAlpha = 1;
    };
  };
  document.head.append(Object.assign(document.createElement('style'), { textContent: '.ice.bare>div{color:#f2f8ff;text-shadow:0 0 5px rgb(4 24 70/.8),0 1px 1px rgb(4 24 70/.7)}' }));
}
