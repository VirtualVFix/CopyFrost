// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
const cfSymbols = (() => {
  const cfPresets = ['fox', 'paws', 'clipboard'];
  const cfCaptures = {
    fox: 'A green eye confirms a new capture.',
    paws: 'All four toes turn green on capture.',
    clipboard: 'A green dot confirms a new capture.'
  };
  const cfHints = {
    capture: cfCaptures,
    paste: 'The return arrow means CopyFrost sent the Paste command.',
    copy: 'Two sheets indicate a copy to the clipboard.',
    pin: 'The pin marks an item kept in History.',
    unpin: 'A crossed-out pin shows that the item was unpinned.',
    delete: 'The trash can confirms removal from History.',
    lock: 'The lock stays visible while History is locked.',
    unlock: 'An open lock confirms access to History.',
    pause: 'Pause bars stay visible while capture is paused.',
    resume: 'The play symbol confirms that capture resumed.',
    warning: 'An amber triangle flags a warning.'
  };
  const cfActions = Object.keys(cfHints);
  const cfPreset = value => cfPresets.includes(value) ? value : 'fox';
  const cfLabel = key => key[0].toUpperCase() + key.slice(1);
  const title = preset => cfLabel(cfPreset(preset));
  const cfHint = (preset, action) => action === 'capture' ? cfCaptures[preset] : cfHints[action];
  const cfDuration = action => action === 'capture' || action === 'copy' ? 350 : 520;

  // Keep the 24-unit artwork inside MenuIconFrame's fixed motion envelope.
  const cfCanvas = {
    fox: [-1.6, -2.85, 32.5],
    paws: [-1.6, -1.6, 27.2],
    clipboard: [-3, -4.5, 34]
  };
  const cfEye = 'M12.5 10c1.1 1.9 2.3 2.1 4.1 2.1-1.1-1.7-2.3-2.1-4.1-2.1z';
  function cfBase(preset, capture) {
    if (preset === 'fox') {
      return `<path fill-rule="evenodd" d="M1.5 15.8 5.2 9 7 1.1 12 6l3.2-2-.1 4.1 2.8 2.8 4.9 1.8c-.2 1.9-2.1 2.8-4.9 3.1l-5.8.4L3 20.5l2.7-5.6z M7.7 4.1l-.8 5.8 3.6-2.8z ${cfEye}"/>
        <path d="m3.3 22.9 8.6-4.2-1.3 2.1z"/>
        ${capture ? `<path d="${cfEye}" fill="#20ba5b" stroke="#20ba5b" stroke-width=".8"/>` : ''}`;
    }
    if (preset === 'paws') {
      return `<g fill="${capture ? '#20ba5b' : 'currentColor'}">
        <ellipse cx="4.3" cy="10" rx="2.1" ry="3" transform="rotate(-23 4.3 10)"/>
        <ellipse cx="9.3" cy="6" rx="2.2" ry="3.3"/><ellipse cx="14.7" cy="6" rx="2.2" ry="3.3"/>
        <ellipse cx="19.7" cy="10" rx="2.1" ry="3" transform="rotate(23 19.7 10)"/>
        </g><path d="M12 11c-2.5 0-7 4.7-7 7 0 4 4.3 2.7 7 2 2.7.7 7 2 7-2 0-2.3-4.5-7-7-7Z"/>`;
    }
    return `<rect x="6" y="4" width="12" height="17" rx="2.5" fill="none" stroke="currentColor" stroke-width="1.7"/>
      <rect x="9" y="2.5" width="6" height="3.2" rx="1.4"/>
      <path d="M9.5 11h5M9.5 14.5h5" stroke="currentColor" stroke-width="1.5"/>`;
  }

  const cfPin = '<path d="M14.5 3.5 20.5 9.5l-3 1-3.2 3.2.6 4.3-2 2-3.3-5.3-4.3 1.5L13 8.7l-1-3.2z" fill="currentColor" stroke="none"/>';
  const cfMarks = {
    paste: '<path d="M19 6v5a3 3 0 0 1-3 3H6M9 11l-3 3 3 3"/>',
    copy: '<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/>',
    pin: cfPin,
    unpin: cfPin + '<path d="M3 3l18 18" stroke-linecap="butt"/>',
    delete: '<path d="M5 7h14M9 7V5.5A1.5 1.5 0 0 1 10.5 4h3A1.5 1.5 0 0 1 15 5.5V7M7 7l1 12.5A1.5 1.5 0 0 0 9.5 21h5a1.5 1.5 0 0 0 1.5-1.5L17 7"/>',
    lock: '<rect x="5.5" y="10.5" width="13" height="9.5" rx="2.4"/><path d="M8 10.5V8a4 4 0 0 1 8 0v2.5" stroke-linecap="butt"/><circle cx="12" cy="15" r="1.3" fill="currentColor" stroke="none"/>',
    unlock: '<rect x="5.5" y="10.5" width="13" height="10" rx="2.4"/><path d="M8 11V7a4 4 0 0 1 8 0M12 14v3" stroke-linecap="butt"/>',
    pause: '<path d="M8 5v14m8-14v14" stroke-linecap="butt"/>',
    resume: '<path d="M6 4l14 8-14 8Z" fill="currentColor" stroke="none"/>',
    warning: '<path d="M12 4 21 19H3z"/><path d="M12 10v4.2" style="stroke-width:max(1.8px,var(--cf-stroke))"/><circle cx="12" cy="16.8" r="1.05" fill="currentColor" stroke="none"/>'
  };

  // CSS ease between consecutive keyframes, using the native renderer's bisection.
  function cfEase(progress) {
    if (progress <= 0) return 0;
    if (progress >= 1) return 1;
    let low = 0, high = 1;
    for (let i = 0; i < 16; i++) {
      const u = (low + high) / 2;
      if (.75 * u * (1 - u) + u ** 3 < progress) low = u;
      else high = u;
    }
    const u = (low + high) / 2;
    return .3 * u * (1 - u) ** 2 + u * u * (3 - 2 * u);
  }
  function cfPeak(preset, action) {
    if (preset === 'fox' && ['capture', 'copy', 'resume'].includes(action)) return .28;
    if (preset === 'paws' && ['capture', 'paste', 'pin'].includes(action)) return .45;
    return .4;
  }
  function cfFrame(preset, action, size, t, steady = false) {
    const peak = cfPeak(preset, action);
    const pulse = (a, b, c) => t < b ? cfEase((t - a) / (b - a)) : 1 - cfEase((t - b) / (c - b));
    let scale = 1, angle = 0, shift = 0;
    if (peak === .28) {
      const down = pulse(0, .28, .64), up = pulse(.28, .64, 1);
      angle = 9 * down - 5 * up;
      shift = .04 * down - .06 * up;
    } else if (peak === .45) {
      const start = 1 - cfEase(t / .45), press = pulse(0, .45, .72), rebound = pulse(.45, .72, 1);
      scale += .12 * start - .1 * press + .04 * rebound;
      shift = -.12 * start + .05 * press - .02 * rebound;
    } else if (action === 'unlock' || action === 'unpin') {
      shift = -.14 * pulse(0, .4, 1);
    } else {
      scale += .22 * pulse(0, .4, 1);
    }
    const [x, y] = preset === 'fox' ? [9.6, 17.28] : [12, 12];
    const motion = `translate(${x} ${y + 24 * shift}) rotate(${angle}) scale(${scale}) translate(${-x} ${-y})`;
    if (!action || (action === 'capture' && preset !== 'clipboard')) return { motion };

    const [cx, cy, diameter] = preset === 'fox' ? [.82, .83, .52]
      : preset === 'paws' ? [.5, .67, .28]
      : action === 'capture' ? [.8, .18, .42] : [.81, .75, .58];
    const appear = cfEase(t / .45);
    const growth = t < .45 ? .5 + .6 * appear : 1.1 - .1 * cfEase((t - .45) / .55);
    const badge = `translate(${24 * cx} ${24 * cy}) scale(${diameter * growth})`;
    const unit = size / cfCanvas[preset][2] * scale * diameter * growth * .95;
    const weight = { paste:1.7, unpin:2.5, unlock:2, pause:4, warning:1.7 }[action] || 1.6;
    return { motion, badge, opacity:.75 + .25 * appear, weight, minimum:steady ? 0 : .65 / unit };
  }
  function cfBadge(action, frame, steady) {
    if (!frame.badge) return '';
    const tint = steady ? 'steady' : action === 'unpin' ? 'pin' : action;
    const mark = action === 'capture' ? '<circle r="8.64" fill="#20ba5b"/>'
      : `<g transform="scale(.95) translate(-12 -12)" fill="none" stroke="currentColor">${cfMarks[action]}</g>`;
    return `<g class="cf-badge cf-badge-${tint}" transform="${frame.badge}" opacity="${frame.opacity}"
      style="--cf-weight:${steady ? Math.max(frame.weight, 2.5) : frame.weight}px;--cf-min:${frame.minimum}px">
      <circle class="cf-disc" r="12"/>${mark}</g>`;
  }
  function cfRender(preset, action, size, phase, steady = false) {
    const [left, top, side] = cfCanvas[preset];
    const frame = cfFrame(preset, action, size, phase, steady);
    return `<svg class="cf-glyph" aria-hidden="true" focusable="false" viewBox="${left} ${top} ${side} ${side}"
      width="${size}" height="${size}" style="width:${size}px;height:${size}px"
      fill="currentColor" stroke-linecap="round" stroke-linejoin="round">
      <g class="cf-motion" transform="${frame.motion}">${cfBase(preset, action === 'capture')}${cfBadge(action, frame, steady)}</g></svg>`;
  }
  function glyph(preset, action = '', size = 22, phase = 1) {
    const key = cfActions.includes(action) ? action : '';
    const points = Number.isFinite(size) && size > 0 ? size : 22;
    const t = key && Number.isFinite(phase) ? Math.min(1, Math.max(0, phase)) : 1;
    return cfRender(cfPreset(preset), key, points, t);
  }
  function cfRest(preset, action) {
    return action === 'lock' || action === 'pause' ? cfRender(preset, action, 22, 1, true) : glyph(preset);
  }

  // Draw the same steady privacy badges that the live status item uses between pulses.
  function status(preset, state = '') {
    const key = cfPreset(preset);
    if (state === 'lock' || state === 'pause') return cfRest(key, state);
    const marks = {
      mask:'<path d="M2 12Q12 -1 22 12Q12 25 2 12ZM4 4L20 20" fill="none" stroke="currentColor" stroke-width="2.4"/><circle cx="12" cy="12" r="3"/>',
      record:'<circle cx="12" cy="12" r="8" fill="var(--cf-red)"/>',
      warning:'<circle cx="12" cy="12" r="9" fill="var(--cf-amber)"/>',
      permission:'<path fill="var(--cf-red)" d="M12 2L23 22H1Z"/>',
      update:'<path fill="#7975eb" d="M12 1L15 9L23 12L15 15L12 23L9 15L1 12L9 9Z"/>'
    };
    if (!Object.hasOwn(marks,state)) return glyph(key);
    const upper = key === 'clipboard' && state !== 'mask';
    const alert = state === 'permission' || state === 'warning';
    const [x,y,size] = key === 'paws' ? [.50,.67,.28] : key === 'fox' ? [.82,.83,.52] : [.81,upper ? .25 : .75,.58];
    const face = alert ? '<path d="M12 9V13" stroke="var(--cf-paper)" stroke-width="2.5"/><circle cx="12" cy="17" r="1.3" fill="var(--cf-paper)"/>' : '';
    const badge = `<g transform="translate(${24*x} ${24*y}) scale(${size}) translate(-12 -12)" fill="currentColor"><circle class="cf-disc" cx="12" cy="12" r="12"/>${marks[state]}${face}</g>`;
    return glyph(key).replace('</svg>',badge+'</svg>');
  }

  function picker(preset, scope, enabled = true) {
    const key = cfPreset(preset), name = title(key);
    const group = scope === 'setup' ? 'setup' : 'general';
    const choices = cfPresets.map(option => `
      <button type="button" class="cf-control cf-choice" data-do="cf-choose" data-v="${option}"
        data-cf-scope="${group}" data-cf-id="${group}.symbol.${option}" aria-pressed="${option === key}"
        aria-description="${cfCaptures[option]}">${glyph(option)}${title(option)}
        <svg class="cf-check" aria-hidden="true" viewBox="0 0 12 12" style="width:11px;height:11px">
          <path d="M1.5 6.4 4.7 9.5 10.5 2.5" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>
        </svg>
      </button>`).join('');
    return `<section class="cf-picker" lang="en" aria-label="Menu bar symbol" data-cf-scope="${group}"
      data-cf-preset="${key}" data-cf-enabled="${!!enabled}">
      <h3 class="cf-picker-title">Menu bar symbol</h3>
      <div class="cf-picker-body">
        <div class="cf-choices" role="group" aria-label="Menu bar symbol">${choices}</div>
        <div class="cf-hints">
          <div class="cf-hints-text">${name}<span class="cf-note">${cfCaptures[key]}</span></div>
          <button type="button" class="cf-control cf-open" data-do="cf-open" data-v="${key}"
            data-cf-scope="${group}" data-cf-id="${group}.animation.preview" aria-haspopup="dialog"
            aria-label="Preview ${name} animations"
            aria-description="Shows sample actions with ${name} without changing your settings or clipboard."
            title="Hover or focus to preview a capture with ${name}. Click to see all animations.">
            <span class="cf-small">${glyph(key)}</span>Preview animations
          </button>
        </div>
      </div>
    </section>`;
  }

  function preview(preset, action = 'capture', enabled = true) {
    const key = cfPreset(preset), name = title(key);
    const selected = cfActions.includes(action) ? action : 'capture';
    const examples = cfActions.map(id => `
      <button type="button" class="cf-control cf-example" data-do="cf-play" data-v="${id}"
        data-cf-id="animation.example.${id}" aria-pressed="${id === selected}"
        aria-label="Preview ${cfLabel(id)} with ${name}" aria-description="${cfHint(key, id)}">
        ${glyph(key, id)}${cfLabel(id)}
      </button>`).join('');
    return `<section class="cf-preview" role="dialog" lang="en" aria-label="${name} animations"
      data-cf-preset="${key}" data-cf-action="${selected}" data-cf-enabled="${!!enabled}">
      <div class="cf-preview-head">
        <div class="cf-preview-title" role="heading" aria-level="2">${name} animations</div>
        <button type="button" class="cf-control cf-replay" data-do="cf-play" data-v="${selected}"
          data-cf-id="animation.replay" aria-label="Replay ${cfLabel(selected)} with ${name}">
          <span class="cf-small">${cfRest(key, selected)}</span>Replay
        </button>
        <button type="button" class="cf-control cf-close" data-do="cf-close" data-cf-id="animation.close" aria-label="Close preview">
          <svg aria-hidden="true" viewBox="0 0 16 16" style="width:14px;height:14px">
            <path d="M3 3l10 10M13 3 3 13" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>
          </svg>
        </button>
      </div>
      <div class="cf-detail" data-cf-id="animation.preview">
        <div class="cf-large">${glyph(key, selected, 82)}</div>
        <div class="cf-detail-text" aria-live="polite" aria-atomic="true">
          <span class="cf-action-title">${cfLabel(selected)}</span>
          <span class="cf-note">${cfHint(key, selected)}</span>
        </div>
      </div>
      <div class="cf-examples" role="group" aria-label="Replay an action">${examples}</div>
      <div class="cf-note">Choose an action to replay it here. Your menu bar stays unchanged.</div>
    </section>`;
  }

  function matrix(preset) {
    const key = cfPreset(preset);
    const rows = cfActions.map(action => {
      const pairs = [cfPeak(key, action), .72, null].map(phase => {
        const small = phase === null ? cfRest(key, action) : glyph(key, action, 22, phase);
        const large = glyph(key, action, 46, phase ?? 1);
        const resting = phase === null && action !== 'lock' && action !== 'pause';
        const description = resting ? 'Menu bar at rest. Enlarged preview shows ' + cfLabel(action) + '.'
          : cfHint(key, action);
        return `<td aria-label="${description}"><div class="cf-pair">${small}${large}</div></td>`;
      }).join('');
      return `<tr data-cf-action="${action}"><th scope="row">${cfLabel(action)}</th>${pairs}<td>${cfDuration(action)} ms</td></tr>`;
    }).join('');
    return `<section class="cf-matrix" lang="en" aria-label="${title(key)} menu bar symbols">
      <div class="cf-matrix-head"><span class="cf-matrix-title" role="heading" aria-level="2">${title(key)}</span>Menu bar symbols</div>
      <div class="cf-caption">Each pair shows the menu bar and the enlarged preview.</div>
      <table class="cf-table" aria-label="${title(key)} animations">
        <thead><tr>${['Action', 'Peak', 'Return', 'At rest', 'Duration'].map(label => `<th scope="col">${label}</th>`).join('')}</tr></thead>
        <tbody>${rows}</tbody>
      </table>
      <div class="cf-matrix-note">Lock and Pause stay visible while active. The enlarged example holds the selected mark.</div>
    </section>`;
  }

  const cfPlaying = new WeakMap();
  function cfPlay(panel) {
    const small = panel.querySelector('.cf-small');
    const large = panel.querySelector('.cf-large');
    if (!small) return;
    const preset = cfPreset(panel.dataset.cfPreset);
    const action = cfActions.includes(panel.dataset.cfAction) ? panel.dataset.cfAction : 'capture';
    const duration = cfDuration(action);
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
    const stationary = () => panel.dataset.cfEnabled === 'false' || reduced.matches;
    const previous = cfPlaying.get(panel);
    if (previous) {
      if (previous.frame != null) cancelAnimationFrame(previous.frame);
      clearTimeout(previous.end);
    }
    const run = {};
    cfPlaying.set(panel, run);
    const players = [small, large].filter(Boolean).map(slot => {
      const size = slot === small ? 22 : 82;
      slot.innerHTML = glyph(preset, action, size, stationary() ? 1 : 0);
      return { size, motion:slot.querySelector('.cf-motion'), badge:slot.querySelector('.cf-badge') };
    });
    const start = performance.now();
    function draw(t) {
      for (const { size, motion, badge } of players) {
        const frame = cfFrame(preset, action, size, t);
        motion.setAttribute('transform', frame.motion);
        if (badge) {
          badge.setAttribute('transform', frame.badge);
          badge.setAttribute('opacity', frame.opacity);
          badge.style.setProperty('--cf-min', frame.minimum + 'px');
        }
      }
    }
    function tick(now) {
      if (cfPlaying.get(panel) !== run || !panel.isConnected) return;
      const t = stationary() ? 1 : Math.max(0, Math.min(1, (now - start) / duration));
      draw(t);
      if (t < 1) run.frame = requestAnimationFrame(tick);
    }
    if (!stationary()) run.frame = requestAnimationFrame(tick);
    // Reduced motion still shows the selected feedback for its normal duration.
    run.end = setTimeout(() => {
      if (cfPlaying.get(panel) !== run) return;
      cfPlaying.delete(panel);
      if (run.frame != null) cancelAnimationFrame(run.frame);
      if (!panel.isConnected || !panel.contains(small) || !small.contains(players[0].motion)) return;
      draw(1);
      small.innerHTML = cfRest(preset, action);
    }, duration);
  }

  function replay(container) {
    const panel = container.matches?.('.cf-preview') ? container : container.querySelector('.cf-preview');
    if (panel) cfPlay(panel);
  }

  function cfMoveFocus(event) {
    if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;
    if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
    const button = event.currentTarget;
    const choices = Array.from(button.closest('.cf-choices').querySelectorAll('.cf-choice:enabled'));
    const offset = event.key === 'ArrowLeft' ? -1 : 1;
    event.preventDefault();
    event.stopPropagation();
    choices[(choices.indexOf(button) + offset + choices.length) % choices.length].focus();
  }

  function cfSample(event) {
    const button = event.currentTarget;
    if (button.matches(':disabled') || button.closest('[inert]')) return;
    if (button.matches('.cf-open')) {
      cfPlay(button.closest('.cf-picker'));
    } else if (button.getAttribute('aria-pressed') === 'true') {
      cfPlay(button.closest('.cf-preview'));
    } else {
      // The host owns selection and updates the preview, including its Replay button.
      const container = cfBound.get(button);
      button.click();
      // A synchronous redraw can remove the focused button while tabbing through actions.
      if (event.type === 'focus' && !button.isConnected && document.activeElement === document.body) {
        container.querySelector('.cf-example[aria-pressed=true]')?.focus({ preventScroll:true });
      }
    }
  }

  const cfBound = new WeakMap();
  function bind(container) {
    for (const button of container.querySelectorAll('.cf-choice,.cf-open,.cf-example')) {
      if (cfBound.has(button)) continue;
      cfBound.set(button, container);
      if (button.matches('.cf-choice')) {
        button.addEventListener('keydown', cfMoveFocus);
      } else {
        button.addEventListener('mouseenter', cfSample);
        button.addEventListener('focus', cfSample);
      }
    }
  }

  return { picker, glyph, preview, matrix, bind, replay, title, status };
})();
