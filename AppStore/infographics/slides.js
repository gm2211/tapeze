// The story, one slide per App Store screenshot. Positions are on the 1320x2868 design canvas.
module.exports = ({ phone, zoom, callout, chip, keyDiagram, CFG, W, H }) => {
  const KEY = { key: '#1f3a44', edge: '#3d6470', big: '#7ee8d8', dim: '#8fb3b8', hot: '#ffd166' };
  const center = w => (W - w) / 2;
  const slides = [];
  const marker = (id, color) => `<defs><marker id="${id}" viewBox="0 0 10 10" refX="5" refY="5" markerWidth="3" markerHeight="3" orient="auto-start-reverse"><path d="M0 0 L10 5 L0 10 z" fill="${color}"/></marker></defs>`;

  // A keyboard crop pinned near the bottom of the canvas.
  const bottomCrop = (file, box, { w = 1220, bottom = 100, ring = 'rgba(255,255,255,.9)' } = {}) =>
    zoom(file, box, { x: center(w), y: H - bottom - Math.round(box[3] * w / box[2]), w, r: 56, ring });

  // A round loupe on one key of a crop, with a beam from the key to the loupe.
  function loupe(file, pt, crop, { x, y, d = 480, R = 150, color = '#ffd166' }) {
    const lp = zoom(file, [pt[0] - R, pt[1] - R, 2 * R, 2 * R], { x, y, w: d, shape: 'circle', ring: color, z: 5 });
    const [kx, ky] = crop.map(...pt), r = 70, cx = x + d / 2, cy = y + d / 2;
    const beam = `<svg class="ov" style="z-index:4" width="${W}" height="${H}">
      <path d="M${kx - r} ${ky} L${cx - d / 2 + 20} ${cy + 60} L${cx + d / 2 - 20} ${cy + 60} L${kx + r} ${ky} Z" fill="${color}" opacity=".22"/>
      <circle cx="${kx}" cy="${ky}" r="${r}" fill="none" stroke="${color}" stroke-width="8"/></svg>`;
    return { html: lp.html + beam, map: lp.map };
  }
  const stat = (n, l, th) => `<div style="flex:1;text-align:center"><div style="font:800 100px/1.05 'Inter Display';color:${th.hc}">${n}</div><div style="font:600 34px Inter;color:${th.sc};letter-spacing:4px;text-transform:uppercase;margin-top:6px">${l}</div></div>`;
  const statBar = (y, items, th, bg = 'rgba(255,255,255,.06)', border = 'rgba(126,232,216,.28)') =>
    `<div style="position:absolute;left:90px;right:90px;top:${y}px;z-index:8;display:flex;padding:34px 10px;border-radius:56px;background:${bg};border:2px solid ${border}">${items.map(([n, l]) => stat(n, l, th)).join('')}</div>`;

  // 1. Hero: the idea in one picture.
  slides.push({
    id: '01-nine-keys', theme: 'night', kicker: 'Tapeze keyboard',
    title: 'Nine keys.|*Every letter.*', sub: 'Tap a big letter.|Swipe toward a small one.',
    art: ({ top, th }) => {
      const c = CFG.hero;
      const kb = bottomCrop(c.file, c.kb);
      const lpY = top + 40, lpX = 700;
      const lp = loupe(c.file, c.o, kb, { x: lpX, y: lpY, d: 500, R: 140 });
      const [cx, cy] = lp.map(...c.o), [px, py] = lp.map(...c.p);
      const arrow = `<svg class="ov" style="z-index:6" width="${W}" height="${H}">${marker('h1', '#ffd166')}
        <path d="M${cx + 8} ${cy - 8} L${cx + (px - cx) * 0.7} ${cy + (py - cy) * 0.7}" stroke="#ffd166" stroke-width="14" stroke-linecap="round" marker-end="url(#h1)"/></svg>`;
      return kb.html + lp.html + arrow +
        callout([cx - 40, cy + 30], [560, lpY + 370], 'Tap <small>→ o</small>', { color: '#7ee8d8', side: 'left' }) +
        callout([px + 6, py - 6], [560, lpY + 130], 'Swipe ↗ <small>→ p</small>', { color: '#ffd166', side: 'left' });
    },
  });

  // 2. The gesture guide: four strokes, drawn, over a real capture with the gesture trail.
  slides.push({
    id: '02-gestures', theme: 'mist', kicker: 'How it works',
    title: 'One stroke|per *letter*', sub: 'No hunting for tiny keys.|Trails show every stroke.',
    art: ({ top }) => {
      const cards = [
        [{ kind: 'tap' }, 'Tap', 'the big letter', 'o'],
        [{ kind: 'swipe', angle: 225 }, 'Swipe', 'toward a small one', 'p'],
        [{ kind: 'back', angle: 225 }, 'Out & back', 'for its capital', 'P'],
        [{ kind: 'loop' }, 'Circle', 'for the big capital', 'O'],
      ];
      const cw = 284, gap = 18, x0 = center(4 * cw + 3 * gap);
      const html = cards.map(([g, t, d, out], i) => `<div class="card" style="left:${x0 + i * (cw + gap)}px;top:${top}px;width:${cw}px;padding:22px 12px 26px;background:#fff;box-shadow:0 24px 60px rgba(15,43,41,.15);color:#0f2b29">
        <div style="width:236px;height:236px;margin:0 auto">${keyDiagram(g, KEY).replace('<svg width="380" height="380"', '<svg width="236" height="236"')}</div>
        <b>${t}</b><i>${d}</i><div style="margin-top:12px;font:800 70px 'Inter Display';color:#138a7d">${out}</div></div>`).join('');
      const c = CFG.trail;
      const kb = bottomCrop(c.file, c.kb, { w: 1180, bottom: 110, ring: '#fff' });
      const [lx, ly] = kb.map(...c.loop);
      return html + kb.html + callout([lx + 40, ly - 110], [lx + 360, top + 700], 'Loop <small>→ T</small>', { color: '#0f2b29', ink: '#fff', side: 'right' });
    },
  });

  // 3. Dictation in the keyboard (needs a capture of the keyboard inside a host app).
  if (CFG.dictation) slides.push({
    id: '03-dictation', theme: 'ember', kicker: 'Dictation',
    title: 'Talk, and|*it types*', sub: 'Dictate without leaving the keyboard.|Words stream in as you speak.',
    art: ({ top }) => {
      const c = CFG.dictation;
      const kb = bottomCrop(c.file, c.kb, { ring: '#ffb066' });
      const steps = [['🎙', 'Tap the mic'], ['〰', 'Speak'], ['✓', 'Done, or keep typing']];
      const sw = 360, s0 = center(3 * sw);
      return kb.html + steps.map(([i, t], k) => `<div class="step" style="left:${s0 + k * sw}px;top:${top + 40}px;width:${sw}px;color:#fff3e2">
        <div class="n" style="background:${k === 1 ? '#ffb066' : 'rgba(255,176,102,.18)'};color:${k === 1 ? '#2a1708' : '#ffb066'}">${i}</div><p>${t}</p></div>`).join('');
    },
  });

  // 4. The tool column.
  slides.push({
    id: '04-tools', theme: 'night', kicker: 'Tool column',
    title: 'Everything|*one thumb away*', sub: 'Undo, redo, paste, copy and your|favorite emoji, beside the letters.',
    art: ({ top }) => {
      const c = CFG.tools;
      const zw = 780, z = zoom(c.file, c.kb, { x: 500, y: top + 40, w: zw, r: 56 });
      const labels = c.items.map(([label, pt]) => { const [ax, ay] = z.map(...pt); return callout([ax, ay], [400, ay], label, { color: '#7ee8d8', side: 'left' }); }).join('');
      const chips = ['😂 ❤️ 👍 Your top emoji', 'Pinned emoji', 'Hide keyboard', 'Drag to reorder']
        .map(t => chip(t, 'font-size:40px')).join('');
      return z.html + labels + `<div style="position:absolute;left:60px;right:60px;bottom:110px;text-align:center;z-index:8">${chips}</div>`;
    },
  });

  // 5. Space bar trackpad.
  slides.push({
    id: '05-trackpad', theme: 'dusk', kicker: 'Space bar',
    title: 'A trackpad|*under your thumb*', sub: 'Slide the space bar to move the cursor.|No more poking at text.',
    art: ({ top }) => {
      const rows = [
        ['Flick', 'one letter', 'M 0 0 h 110', 'see|you at 7'],
        ['Back & forth', 'one word', 'M 0 0 h 120 M 120 0 h -90', 'see you|at 7'],
        ['Hold & slide', 'anywhere', 'M 0 0 c 60 -40 120 40 180 0 s 120 -30 180 0', 'see you at 7|'],
      ];
      const caret = '<span style="display:inline-block;width:6px;height:56px;background:#9fc1ff;vertical-align:-10px;margin:0 3px;border-radius:3px"></span>';
      const rowsHtml = rows.map(([t, d, path, txt], i) => `<div style="position:absolute;left:80px;top:${top + i * 230}px;width:1160px;height:200px;border-radius:48px;background:rgba(255,255,255,.07);border:2px solid rgba(159,193,255,.2)">
          <div style="position:absolute;left:44px;top:36px;font:800 54px 'Inter Display';color:#fff">${t}</div>
          <div style="position:absolute;left:44px;top:108px;font:500 40px Inter;color:#c7cdf0">${d}</div>
          <svg style="position:absolute;left:420px;top:56px" width="400" height="90" viewBox="-20 -45 400 90"><path d="${path}" stroke="#9fc1ff" stroke-width="12" fill="none" stroke-linecap="round"/><circle r="22" fill="#9fc1ff"/></svg>
          <div style="position:absolute;right:36px;top:62px;font:500 44px Inter;color:#e5e9ff;background:#0b0f26;padding:12px 26px;border-radius:20px;white-space:nowrap">${txt.replace('|', caret)}</div></div>`).join('');
      const c = CFG.trackpad;
      const kb = bottomCrop(c.file, c.kb, { w: 1180 });
      const [sx, sy] = kb.map(...c.space);
      const swipe = `<svg class="ov" style="z-index:6" width="${W}" height="${H}">${marker('h5', '#ffd166')}
        <path d="M${sx - 250} ${sy - 10} H${sx + 250}" stroke="#ffd166" stroke-width="16" stroke-linecap="round" marker-start="url(#h5)" marker-end="url(#h5)"/><circle cx="${sx}" cy="${sy - 10}" r="44" fill="#ffd16655" stroke="#ffd166" stroke-width="8"/></svg>`;
      return rowsHtml + kb.html + swipe;
    },
  });

  // 6. Themes and fonts: a fan of real captures.
  slides.push({
    id: '06-make-it-yours', theme: 'night', kicker: 'Personalize',
    title: 'Make it *yours*', sub: 'Color themes, key fonts,|edge softness and gesture trails.',
    art: ({ top }) => {
      const [a, b, c] = CFG.themes;
      const w = 740;
      const p1 = phone(a, { x: -70, y: top + 230, w, rot: -9, z: 1 });
      const p3 = phone(c, { x: W - w + 70, y: top + 230, w, rot: 9, z: 1 });
      const p2 = phone(b, { x: center(w + 60), y: top + 60, w: w + 60, z: 3 });
      const names = [['Tapeze', '#1f3a44', '#7ee8d8'], ['Ember', '#3a2516', '#ffb066'], ['Graphite', '#2b2d31', '#e6e8ec'], ['6 key fonts', 'rgba(255,255,255,.1)', '#fff']]
        .map(([n, bg, fg]) => chip(n, `background:${bg};border-color:${fg};color:${fg}`)).join('');
      return p1.html + p3.html + p2.html + `<div style="position:absolute;left:0;right:0;bottom:70px;z-index:9;text-align:center">${names}</div>`;
    },
  });

  // 7. Layout editor.
  slides.push({
    id: '07-layout-editor', theme: 'mist', kicker: 'Layout editor',
    title: 'Move *any* letter', sub: 'Rearrange letters, symbols and|numbers on every key.',
    art: ({ top }) => {
      const c = CFG.layout;
      const ph = phone(c.file, { x: center(1060), y: top + 40, w: 1060 });
      const [fx, fy] = ph.map(...c.from), [tx, ty] = ph.map(...c.to);
      const arc = `<svg class="ov" style="z-index:6" width="${W}" height="${H}">${marker('h7', '#ff6b4a')}
        <path d="M${fx} ${fy - 90} C ${fx + 80} ${fy - 260}, ${tx - 80} ${ty - 260}, ${tx} ${ty - 90}" stroke="#ff6b4a" stroke-width="14" fill="none" stroke-linecap="round" marker-start="url(#h7)" marker-end="url(#h7)"/></svg>`;
      return ph.html + arc + `<div class="tag" style="left:${(fx + tx) / 2}px;top:${fy - 215}px;transform:translate(-50%,-100%);background:#ff6b4a;color:#fff;z-index:7">Drag to swap</div>`;
    },
  });

  // 8. Split keyboard.
  slides.push({
    id: '08-split', theme: 'dusk', kicker: 'Big screens', titleSize: 136,
    title: 'A keyboard|under *each thumb*', sub: 'Split in landscape and on iPad,|with your tools in the middle.',
    art: ({ top, th }) => {
      const c = CFG.split;
      const zw = 1240, zh = Math.round(c.kb[3] * zw / c.kb[2]);
      const y = top + 120;
      const z = zoom(c.file, c.kb, { x: center(zw), y, w: zw, r: 44 });
      const L = z.map(...c.left), R = z.map(...c.right), M = z.map(...c.tools);
      const below = y + zh + 230;
      return z.html +
        callout(L, [L[0], below], 'Left thumb', { color: '#9fc1ff', side: 'bottom' }) +
        callout(M, [M[0], below + 170], 'Tools', { color: '#ffd166', side: 'bottom' }) +
        callout(R, [R[0], below], 'Right thumb', { color: '#9fc1ff', side: 'bottom' }) +
        statBar(H - 420, [['2', 'halves'], ['1', 'tool column'], ['123', 'per half']], th, 'rgba(255,255,255,.06)', 'rgba(159,193,255,.3)');
    },
  });

  // 9. Numbers.
  slides.push({
    id: '09-numbers', theme: 'sand', kicker: 'Numbers & symbols',
    title: 'Numbers on the|*same nine keys*', sub: 'Tap 123 for digits and punctuation.|Swipe for the rest.',
    art: ({ top }) => {
      const c = CFG.numbers;
      const kb = bottomCrop(c.file, c.kb, { ring: '#fff' });
      const lp = loupe(c.file, [682, 2200], kb, { x: center(500), y: top + 60, d: 500, R: 140, color: '#c8642a' });
      return kb.html + lp.html;
    },
  });

  return slides;
};
