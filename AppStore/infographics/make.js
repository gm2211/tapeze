// Tapeze App Store screenshots as infographics: a headline, a story graphic, and real
// simulator captures (whole screens in a device frame, plus enlarged crops of the keyboard).
//
//   node AppStore/infographics/make.js [raw dir] [out dir] [--only id,id]
//   defaults: AppStore/Screenshots/raw-v3  AppStore/Screenshots/v3
// Writes iphone-6.9 (1320x2868) and iphone-6.5 (1242x2688) folders, plus a contact sheet.
// Needs Playwright (chromium) and the Inter / Inter Display fonts.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '../..');
const args = process.argv.slice(2);
const onlyIdx = args.indexOf('--only');
const ONLY = onlyIdx >= 0 ? args.splice(onlyIdx, 2)[1].split(',') : null;
const RAW = path.resolve(args[0] || path.join(ROOT, 'AppStore/Screenshots/raw-v3'));
const OUT = path.resolve(args[1] || path.join(ROOT, 'AppStore/Screenshots/v3'));
const CFG = require('./captures.js');          // which raw file and which pixel boxes each slide uses

const W = 1320, H = 2868;                       // design canvas; other sizes are scaled from it

// ---------- raw captures ----------
const cache = {};
function raw(name) {
  if (cache[name]) return cache[name];
  const file = path.join(RAW, name);
  const buf = fs.readFileSync(file);
  const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20);
  return (cache[name] = { url: `data:image/png;base64,${buf.toString('base64')}`, w, h });
}

// ---------- building blocks ----------
// A phone: the whole capture inside a dark bezel. Returns html and a mapper from raw px to canvas px.
function phone(name, { x, y, w, rot = 0, z = 2, shadow = true }) {
  const r = raw(name), pad = Math.round(w * 0.022), sw = w - 2 * pad, sh = Math.round(sw * r.h / r.w);
  const landscape = r.w > r.h;
  const rad = Math.round((landscape ? sh : sw) * 0.13);
  const html = `<div class="dev${shadow ? '' : ' flat'}" style="left:${x}px;top:${y}px;width:${w}px;padding:${pad}px;border-radius:${rad + pad}px;transform:rotate(${rot}deg);z-index:${z}">
    <img src="${r.url}" style="width:${sw}px;height:${sh}px;border-radius:${rad}px"></div>`;
  const s = sw / r.w;
  return { html, h: sh + 2 * pad, map: (px, py) => [x + pad + px * s, y + pad + py * s], s };
}

// An enlarged crop of a capture (box = [x, y, w, h] in raw px), as a floating card.
function zoom(name, box, { x, y, w, rot = 0, r = 48, z = 3, ring = 'rgba(255,255,255,.9)', shape = 'rect' }) {
  const c = raw(name), s = w / box[2], h = Math.round(box[3] * s);
  const round = shape === 'circle' ? '50%' : `${r}px`;
  const html = `<div class="zoom" style="left:${x}px;top:${y}px;width:${w}px;height:${h}px;border-radius:${round};z-index:${z};transform:rotate(${rot}deg);
      background:url(${c.url}) ${-box[0] * s}px ${-box[1] * s}px / ${c.w * s}px ${c.h * s}px no-repeat;box-shadow:0 0 0 8px ${ring},0 50px 120px rgba(0,0,0,.45)"></div>`;
  return { html, h, s, map: (px, py) => [x + (px - box[0]) * s, y + (py - box[1]) * s] };
}

// A label with a leader line to a point. side: where the label sits relative to its anchor.
function callout(at, label, text, { color = '#fff', ink = '#0d2a29', side = 'left', z = 6, dot = true } = {}) {
  const [ax, ay] = at, [lx, ly] = label;
  const id = 'c' + Math.random().toString(36).slice(2, 8);
  const line = `<svg class="ov" style="z-index:${z}" width="${W}" height="${H}"><defs><filter id="${id}" filterUnits="userSpaceOnUse" x="0" y="0" width="${W}" height="${H}"><feDropShadow dx="0" dy="6" stdDeviation="8" flood-opacity=".35"/></filter></defs>
    <path d="M${lx} ${ly} C ${(lx + ax) / 2} ${ly}, ${(lx + ax) / 2} ${ay}, ${ax} ${ay}" stroke="${color}" stroke-width="6" fill="none" stroke-linecap="round" filter="url(#${id})"/>
    ${dot ? `<circle cx="${ax}" cy="${ay}" r="18" fill="${color}" filter="url(#${id})"/><circle cx="${ax}" cy="${ay}" r="8" fill="${ink}"/>` : ''}</svg>`;
  const anchor = side === 'left' ? 'translate(-100%,-50%)' : side === 'right' ? 'translate(0,-50%)' : side === 'top' ? 'translate(-50%,-100%)' : 'translate(-50%,0)';
  return line + `<div class="tag" style="left:${lx}px;top:${ly}px;transform:${anchor};background:${color};color:${ink};z-index:${z + 1}">${text}</div>`;
}

const chip = (t, extra = '') => `<span class="chip" style="${extra}">${t}</span>`;

// A drawn key (vector), used for the gesture guide. dir: 'tap' | angle in degrees | 'back' | 'loop'.
function keyDiagram(gesture, c) {
  const S = 380, m = S / 2;
  const small = { 315: 'q', 270: 'u', 225: 'p', 0: 'c', 180: 'b', 45: 'g', 90: 'd', 135: 'j' };
  // angles: 0 = left, 90 = down (screen); letters placed around the centre like the real 'o' key
  const pos = a => [m - Math.cos(a * Math.PI / 180) * 128, m + Math.sin(a * Math.PI / 180) * 128];
  let letters = '';
  for (const [a, l] of Object.entries(small)) {
    const [px, py] = pos(+a);
    const hot = gesture.angle == a;
    letters += `<text x="${px}" y="${py + 14}" text-anchor="middle" font-size="${hot ? 54 : 40}" font-weight="${hot ? 800 : 500}" fill="${hot ? c.hot : c.dim}">${l}</text>`;
  }
  let stroke = '';
  const arrow = `marker-end="url(#ah)"`;
  if (gesture.kind === 'swipe') {
    const [ex, ey] = pos(gesture.angle).map((v, i) => m + (v - m) * 0.62);
    stroke = `<path d="M${m} ${m} L${ex} ${ey}" stroke="${c.hot}" stroke-width="16" stroke-linecap="round" ${arrow}/>`;
  } else if (gesture.kind === 'back') {
    const [ex, ey] = pos(gesture.angle).map(v => m + (v - m) * 0.62);
    stroke = `<path d="M${m - 14} ${m + 10} L${ex - 14} ${ey + 10}" stroke="${c.hot}" stroke-width="14" stroke-linecap="round" opacity=".55"/>
              <path d="M${ex + 14} ${ey - 10} L${m + 14} ${m - 10}" stroke="${c.hot}" stroke-width="14" stroke-linecap="round" ${arrow}/>`;
  } else if (gesture.kind === 'loop') {
    stroke = `<path d="M${m + 70} ${m - 10} A 74 74 0 1 1 ${m + 40} ${m - 66}" stroke="${c.hot}" stroke-width="14" fill="none" stroke-linecap="round" ${arrow}/>`;
  } else {
    stroke = `<circle cx="${m}" cy="${m}" r="92" fill="none" stroke="${c.hot}" stroke-width="10" opacity=".5"/><circle cx="${m}" cy="${m}" r="128" fill="none" stroke="${c.hot}" stroke-width="6" opacity=".22"/>`;
  }
  const big = gesture.big || 'o';
  return `<svg width="${S}" height="${S}" viewBox="0 0 ${S} ${S}"><defs><marker id="ah" viewBox="0 0 10 10" refX="5" refY="5" markerWidth="3.2" markerHeight="3.2" orient="auto-start-reverse"><path d="M0 0 L10 5 L0 10 z" fill="${c.hot}"/></marker></defs>
    <rect x="14" y="14" width="${S - 28}" height="${S - 28}" rx="64" fill="${c.key}" stroke="${c.edge}" stroke-width="4"/>
    ${letters}<text x="${m}" y="${m + 36}" text-anchor="middle" font-size="108" font-weight="800" fill="${gesture.kind === 'tap' ? c.hot : c.big}">${big}</text>${stroke}</svg>`;
}

// ---------- themes ----------
const THEMES = {
  night: { bg: 'radial-gradient(130% 70% at 50% 0%,#1f4a4a 0%,#10262b 50%,#081416 100%)', hc: '#fff', sc: '#b7d3d0', kc: '#7ee8d8', em: 'linear-gradient(90deg,#7ee8d8,#b9f3a8)' },
  mist: { bg: 'linear-gradient(180deg,#f1f8f6 0%,#e2efec 55%,#c9e0dc 100%)', hc: '#0f2b29', sc: '#3e5d5a', kc: '#138a7d', em: 'linear-gradient(90deg,#0f9c8c,#2f6bff)' },
  ember: { bg: 'radial-gradient(120% 70% at 50% 0%,#3a2516 0%,#1a120c 55%,#0b0806 100%)', hc: '#fff3e2', sc: '#d6bfa3', kc: '#ffb066', em: 'linear-gradient(90deg,#ffb066,#ff7a59)' },
  dusk: { bg: 'radial-gradient(120% 70% at 50% 0%,#2b3a8f 0%,#141a3d 55%,#0a0d1f 100%)', hc: '#fff', sc: '#c7cdf0', kc: '#9fc1ff', em: 'linear-gradient(90deg,#7fb2ff,#b69cff)' },
  sand: { bg: 'linear-gradient(180deg,#f8f1e6 0%,#efe3cf 55%,#dfcaa8 100%)', hc: '#2c1d10', sc: '#6b5440', kc: '#b0602a', em: 'linear-gradient(90deg,#c8642a,#9a3d8a)' },
};

// ---------- slides ----------
// Each slide: id, theme, kicker, title ('|' = line break, *word* = accent), sub, art(ctx) -> html
const SLIDES = require('./slides.js')({ phone, zoom, callout, chip, keyDiagram, raw, CFG, W, H });

function page(s) {
  const th = THEMES[s.theme];
  const title = s.title.split('|').map(l => l.replace(/\*(.+?)\*/g, '<em>$1</em>')).join('<br>');
  const top = 190, kickH = s.kicker ? 120 : 0;
  const lines = s.title.split('|').length, hs = s.titleSize || 150;
  const subTop = top + kickH + hs * 1.0 * lines + 34;
  const artTop = subTop + (s.sub.split('|').length) * 58 * 1.32 + 80;
  const art = s.art({ top: artTop, th });
  return `<!doctype html><html><head><meta charset="utf-8"><style>
*{margin:0;padding:0;box-sizing:border-box}
body{width:${W}px;height:${H}px;overflow:hidden;position:relative;background:${th.bg};font-family:Inter,-apple-system,sans-serif;-webkit-font-smoothing:antialiased}
.h{position:absolute;left:60px;right:60px;text-align:center}
.kick{top:${top}px;display:flex;justify-content:center}
.kick span{font:700 44px Inter;letter-spacing:8px;color:${th.kc};text-transform:uppercase;padding:14px 34px;border-radius:60px;border:3px solid ${th.kc}55}
.t{top:${top + kickH}px;font:800 ${hs}px/1.0 'Inter Display',Inter;color:${th.hc};letter-spacing:-4px}
.t em{font-style:normal;background:${th.em};-webkit-background-clip:text;background-clip:text;color:transparent}
.s{top:${subTop}px;font:500 56px/1.32 Inter;color:${th.sc}}
.dev{position:absolute;background:#0b0b0c;box-shadow:0 70px 140px rgba(0,0,0,.5),0 0 0 5px #3a3a3e inset}
.dev.flat{box-shadow:0 0 0 5px #3a3a3e inset}
.dev img{display:block}
.zoom{position:absolute}
.ov{position:absolute;left:0;top:0;pointer-events:none}
.tag{position:absolute;white-space:nowrap;font:700 46px Inter;padding:18px 34px;border-radius:999px;box-shadow:0 14px 40px rgba(0,0,0,.3)}
.tag small{font:500 36px Inter;opacity:.75;margin-left:10px}
.chip{display:inline-block;font:600 42px Inter;padding:18px 34px;border-radius:999px;margin:10px;background:rgba(255,255,255,.12);color:${th.hc};border:2px solid rgba(255,255,255,.18)}
.card{position:absolute;border-radius:56px;padding:34px;text-align:center}
.card b{display:block;font:800 52px 'Inter Display',Inter;margin-top:18px}
.card i{display:block;font:500 38px/1.25 Inter;font-style:normal;opacity:.8;margin-top:6px}
.step{position:absolute;text-align:center}
.step .n{width:96px;height:96px;border-radius:50%;margin:0 auto 18px;display:flex;align-items:center;justify-content:center;font:800 48px Inter}
.step p{font:600 40px/1.25 Inter}
</style></head><body>
${s.kicker ? `<div class="h kick"><span>${s.kicker}</span></div>` : ''}
<div class="h t">${title}</div><div class="h s">${s.sub.replace(/\|/g, '<br>')}</div>
${art}</body></html>`;
}

(async () => {
  const b = await chromium.launch();
  const sizes = [['iphone-6.9', 1320, 2868], ['iphone-6.5', 1242, 2688]];
  const slides = SLIDES.filter(s => !ONLY || ONLY.includes(s.id));
  for (const [dir, w, h] of sizes) {
    const out = path.join(OUT, dir);
    fs.mkdirSync(out, { recursive: true });
    const p = await b.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: w / W });
    for (const s of slides) {
      await p.setContent(page(s), { waitUntil: 'load' });
      await p.evaluate(() => document.fonts.ready);
      const file = path.join(out, `${s.id}.png`);
      await p.screenshot({ path: file, clip: { x: 0, y: 0, width: W, height: Math.floor(h * W / w) } });
      console.log('wrote', path.relative(ROOT, file));
    }
    await p.close();
  }
  // contact sheet of the 6.9" set, for review
  const files = slides.map(s => path.join(OUT, 'iphone-6.9', `${s.id}.png`));
  const sheet = `<html><body style="margin:0;background:#e9e9ec;display:flex;gap:24px;padding:24px">${files.map(f =>
    `<img style="width:330px;border-radius:18px" src="data:image/png;base64,${fs.readFileSync(f).toString('base64')}">`).join('')}</body></html>`;
  const p = await b.newPage({ viewport: { width: 24 + files.length * 354, height: 765 }, deviceScaleFactor: 2 });
  await p.setContent(sheet, { waitUntil: 'load' });
  await p.screenshot({ path: path.join(OUT, 'contact-sheet.png') });
  await b.close();
})();
