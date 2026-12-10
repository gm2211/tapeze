// Tapeze App Store story screenshots: a headline, real app captures cropped and
// enlarged, and drawn annotations (gesture marks, arrows, labels) that tell how the
// keyboard works, one idea per shot.
//
// Sources: AppStore/Screenshots/raw-v3 (iPhone 17 Pro Max simulator, 1320x2868).
// Output:  AppStore/Screenshots/story/iphone-6.9 (1320x2868) and iphone-6.5 (1242x2688).
//
// Run (Playwright from any checkout that has it, through safe-run):
//   NODE_PATH=<dir with playwright> [CHROME_PATH=<chromium binary>] node scripts/store-shots/make.js [shot-id|all]
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '../..');
const RAW = path.join(ROOT, 'AppStore/Screenshots/raw-v3');
const OUT = path.join(ROOT, 'AppStore/Screenshots/story');
const ONLY = process.argv[2]; // optional: render one shot id, 6.9" only

const uri = f => `data:image/png;base64,${fs.readFileSync(path.join(RAW, f)).toString('base64')}`;
const SIZE = { portrait: [1320, 2868], landscape: [2868, 1320] };
const srcCache = {};
const src = f => (srcCache[f] ||= uri(f));
const FONT = process.env.ROUNDED_FONT || '/System/Library/Fonts/SFNSRounded.ttf';
const rounded = fs.existsSync(FONT) ? `data:font/ttf;base64,${fs.readFileSync(FONT).toString('base64')}` : '';  // falls back to the system sans

// Raw-capture geometry (portrait app shots): the keyboard preview and its parts.
const KB = [48, 1864, 1224, 884];        // whole keyboard
const GRID = [332, 1864, 704, 660];      // the nine letter keys
const COLUMN = [48, 1864, 272, 884];     // left tool column
const O_KEY = [548, 2068, 268, 256];     // centre key with its eight small letters
const T_KEY = [300, 2280, 290, 270];     // bottom-left key, with the capital loop in 02

// A crop of a capture, scaled by s, as an absolutely placed box.
function crop(file, [x, y, w, h], s, { left = 0, top = 0, radius = 0, cls = '', style = '' } = {}) {
  const [W] = SIZE[file.startsWith('10') ? 'landscape' : 'portrait'];
  return `<div class="crop ${cls}" style="left:${left}px;top:${top}px;width:${w * s}px;height:${h * s}px;border-radius:${radius}px;${style}">` +
    `<img src="${src(file)}" style="width:${W * s}px;left:${-x * s}px;top:${-y * s}px"></div>`;
}

const THEMES = {
  navy:  { bg: 'radial-gradient(130% 70% at 50% 0%,#21414b 0%,#11222c 55%,#0a141b 100%)', hc: '#ffffff', ac: '#74e3d6', sc: '#a9c4c7', card: 'rgba(255,255,255,.07)', line: 'rgba(116,227,214,.9)' },
  mint:  { bg: 'linear-gradient(180deg,#f1fbf8 0%,#dff2ee 60%,#c9e7e1 100%)', hc: '#0f2e2b', ac: '#12877b', sc: '#47625e', card: '#ffffff', line: '#12877b' },
  sky:   { bg: 'linear-gradient(180deg,#f2f5fd 0%,#dde4f5 60%,#c9d4ee 100%)', hc: '#15203c', ac: '#2f62e8', sc: '#4b5878', card: '#ffffff', line: '#2f62e8' },
  sand:  { bg: 'linear-gradient(180deg,#fcf6ee 0%,#f2e4d0 60%,#e8d3b6 100%)', hc: '#3a2513', ac: '#c4612a', sc: '#6c5541', card: '#ffffff', line: '#c4612a' },
  dusk:  { bg: 'radial-gradient(130% 70% at 50% 0%,#2b3a8f 0%,#141a3d 55%,#0a0d1f 100%)', hc: '#ffffff', ac: '#9fc1ff', sc: '#c7cdf0', card: 'rgba(255,255,255,.08)', line: '#9fc1ff' },
  ember: { bg: 'radial-gradient(130% 70% at 50% 0%,#3a2c1a 0%,#1a1510 55%,#0c0b09 100%)', hc: '#fbe7c6', ac: '#f3b45e', sc: '#c8b597', card: 'rgba(255,255,255,.07)', line: '#f3b45e' },
};

function header(th, kick, title, sub) {
  const t = title.split('|').map(l => l.replace(/\*(.+?)\*/g, `<span style="color:${th.ac}">$1</span>`)).join('<br>');
  return `<div class="kick" style="color:${th.ac}">${kick}</div>` +
    `<div class="title" style="color:${th.hc}">${t}</div>` +
    `<div class="sub" style="color:${th.sc}">${sub.replace(/\|/g, '<br>')}</div>`;
}

// Body content sits from y≈880 down; the header takes 200..~840.
const pill = (th, text, x, y, { size = 44, solid = false, center = false, style = '' } = {}) =>
  `<div class="pill${center ? ' c' : ''}" style="left:${x}px;top:${y}px;font-size:${size}px;z-index:5;` +
  (solid ? `background:${th.ac};color:${th.card === '#ffffff' ? '#fff' : '#0b1418'}` : `background:${th.card};color:${th.hc}`) + `;${style}">${text}</div>`;

const arrowDefs = (id, color) => `<defs><marker id="${id}" viewBox="0 0 10 10" refX="6" refY="5" markerWidth="4.2" markerHeight="4.2" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="${color}"/></marker></defs>`;
const svg = inner => `<svg class="ov" width="1320" height="2868" viewBox="0 0 1320 2868">${inner}</svg>`;

const SHOTS = {
  // 1. The promise: one key under a loupe, tap vs swipe.
  '01-nine-keys': () => {
    const th = THEMES.navy;
    const s = 1, L = 48, T = 2868 - 110 - KB[3];               // keyboard at native size, at the bottom
    const P = (x, y) => [L + (x - KB[0]) * s, T + (y - KB[1]) * s];
    const O = [682, 2196], Pk = [745, 2136], R = 140, D = 520, LX = 730, LY = 920;
    const z = D / (2 * R), Z = (x, y) => [LX + (x - O[0] + R) * z, LY + (y - O[1] + R) * z];
    const [ox, oy] = P(...O), [cx, cy] = Z(...O), [px, py] = Z(...Pk);
    const loupe = `<div class="crop" style="left:${LX}px;top:${LY}px;width:${D}px;height:${D}px;border-radius:50%;box-shadow:0 0 0 10px ${th.ac},0 50px 120px rgba(0,0,0,.5);z-index:3">` +
      `<img src="${src('01-messages-light.png')}" style="width:${1320 * z}px;left:${-(O[0] - R) * z}px;top:${-(O[1] - R) * z}px"></div>`;
    const lead = (x1, y1, x2, y2, c) => `<path d="M ${x1} ${y1} C ${(x1 + x2) / 2} ${y1}, ${(x1 + x2) / 2} ${y2}, ${x2} ${y2}" stroke="${c}" stroke-width="7" fill="none"/><circle cx="${x2}" cy="${y2}" r="16" fill="${c}"/>`;
    const gold = '#ffd166';
    return { th, body:
      svg(`<path d="M ${ox - 66} ${oy} L ${LX + 40} ${LY + D / 2 + 90} L ${LX + D - 40} ${LY + D / 2 + 90} L ${ox + 66} ${oy} Z" fill="${th.ac}" opacity=".18"/>`) +
      crop('01-messages-light.png', KB, s, { left: L, top: T, radius: 54, cls: 'glow' }) +
      svg(`<circle cx="${ox}" cy="${oy}" r="66" fill="none" stroke="${th.ac}" stroke-width="8"/>`) + loupe +
      `<svg class="ov" style="z-index:4" width="1320" height="2868">${arrowDefs('a1', gold)}` +
      `<line x1="${cx + 10}" y1="${cy - 10}" x2="${cx + (px - cx) * .74}" y2="${cy + (py - cy) * .74}" stroke="${gold}" stroke-width="14" stroke-linecap="round" marker-end="url(#a1)"/>` +
      lead(400, LY + 120, px, py - 4, gold) + lead(420, LY + 400, cx - 40, cy + 34, th.ac) + `</svg>` +
      pill(th, 'Swipe ↗ <span style="opacity:.65">p</span>', 90, LY + 72, { solid: true, style: `background:${gold}` }) +
      pill(th, 'Tap <span style="opacity:.65">o</span>', 220, LY + 352, { solid: true }) +
      `<div class="bubble" style="top:${T - 170}px">Hey! Are we still on for tonight?</div>`,
      head: header(th, 'TAPEZE KEYBOARD', 'Nine keys.|*Every letter.*', 'Tap a big letter.|Swipe toward a small one.') };
  },

  // 2. How a key holds nine characters.
  '02-swipe': () => {
    const th = THEMES.mint;
    const s = 4.0, w = O_KEY[2] * s, L = (1320 - w) / 2, T = 990;
    const cx = L + (682 - O_KEY[0]) * s, cy = T + (2196 - O_KEY[1]) * s;
    const dirs = [[-66, -60], [0, -72], [64, -60], [-80, 0], [78, 0], [-66, 60], [0, 72], [64, 60]];
    const arrows = dirs.map(([dx, dy]) => {
      const d = Math.hypot(dx, dy), ux = dx / d, uy = dy / d;
      return `<line x1="${cx + ux * 26 * s}" y1="${cy + uy * 26 * s}" x2="${cx + ux * (d - 30) * s}" y2="${cy + uy * (d - 30) * s}" stroke="#ffffff" stroke-opacity=".9" stroke-width="10" stroke-linecap="round" marker-end="url(#a2)"/>`;
    }).join('');
    const chip = (a, b, x) => `<div class="ex" style="left:${x}px;top:2200px;background:${th.card}"><span style="color:${th.sc}">${a}</span><b style="color:${th.ac}">${b}</b></div>`;
    return { th, body:
      crop('01-messages-light.png', O_KEY, s, { left: L, top: T, radius: 110, cls: 'shadow' }) +
      svg(arrowDefs('a2', '#ffffff') + arrows) +
      chip('tap', 'o', 70) + chip('↖', 'q', 380) + chip('↓', 'd', 690) + chip('→', 'b', 1000) +
      `<div class="foot" style="top:2480px;color:${th.sc}">No long-press. No hunting for tiny keys.</div>`,
      head: header(th, 'HOW IT WORKS', 'Swipe toward|*the letter.*', 'Each key holds a big letter and up to|eight small ones. Flick toward the one you want.') };
  },

  // 3. Capitals by drawing a loop.
  '03-capitals': () => {
    const th = THEMES.sky;
    const s = 3.7, w = T_KEY[2] * s, L = (1320 - w) / 2, T = 960;
    return { th, body:
      crop('02-trail.png', T_KEY, s, { left: L, top: T, radius: 110, cls: 'shadow' }) +
      `<div class="glyphs" style="top:2080px;color:${th.hc}">t<svg width="260" height="120" viewBox="0 0 260 120" style="margin:0 40px"><defs><marker id="a3" viewBox="0 0 10 10" refX="6" refY="5" markerWidth="4" markerHeight="4" orient="auto"><path d="M0,0 L10,5 L0,10 z" fill="${th.ac}"/></marker></defs><path d="M10 70 C 70 70, 90 10, 130 14 C 175 18, 170 92, 128 92 C 92 92, 100 40, 160 56 L 240 62" fill="none" stroke="${th.ac}" stroke-width="10" stroke-linecap="round" marker-end="url(#a3)"/></svg><span style="color:${th.ac}">T</span></div>` +
      `<div class="foot" style="top:2500px;color:${th.sc}">The trail shows each stroke as you draw it.</div>`,
      head: header(th, 'CAPITALS', 'Draw a loop|*for a capital.*', 'Circle any key and its letter|comes out upper case.') };
  },

  // 4. The numbers layer on the same nine keys.
  '04-numbers': () => {
    const th = THEMES.sand;
    const s1 = 0.74, L1 = 70, T1 = 1020, s2 = 1.2, L2 = 400, T2 = 1450;
    const [dx, dy] = [L1 + (800 - GRID[0]) * s1, T1 + (2084 - GRID[1]) * s1];   // the 123 key
    const sym = (t, x) => `<div class="ex" style="left:${x}px;top:2440px;background:${th.card}"><b style="color:${th.hc}">${t}</b></div>`;
    return { th, body:
      crop('01-messages-light.png', GRID, s1, { left: L1, top: T1, radius: 40, cls: 'shadow', style: 'transform:rotate(-4deg)' }) +
      crop('05-numbers.png', GRID, s2, { left: L2, top: T2, radius: 56, cls: 'shadow', style: 'transform:rotate(2.5deg)' }) +
      svg(arrowDefs('a4', th.line) +
        `<circle cx="${dx}" cy="${dy}" r="54" fill="none" stroke="${th.line}" stroke-width="7"/>` +
        `<path d="M ${dx + 58} ${dy - 10} C ${dx + 300} ${dy - 60}, ${dx + 420} ${dy + 70}, ${dx + 330} ${dy + 250}" fill="none" stroke="${th.line}" stroke-width="9" stroke-linecap="round" marker-end="url(#a4)"/>`) +
      pill(th, 'tap 123', dx + 250, dy - 150, { solid: true }) +
      sym('1 2 3', 70) + sym('€ £ $', 380) + sym('@ # %', 690) + sym('( ) [ ]', 1000),
      head: header(th, 'NUMBERS & SYMBOLS', 'Numbers in|*one tap.*', 'Tap 123 and the same nine keys|hold digits and symbols.') };
  },

  // 5. The tool column, each tool labelled.
  '05-tools': () => {
    const th = THEMES.navy;
    const box = [48, 1864, 560, 884], s = 1.42, L = 500, T = 940;
    const P = (x, y) => [L + (x - box[0]) * s, T + (y - box[1]) * s];
    const items = [['Undo', 2065], ['Redo', 2280], ['Paste', 2510], ['Copy', 2700]];
    const lines = items.map(([, y]) => { const [x2, y2] = P(186, y); return `<path d="M 430 ${y2} L ${x2 - 60} ${y2}" stroke="${th.ac}" stroke-width="7"/><circle cx="${x2 - 60}" cy="${y2}" r="16" fill="${th.ac}"/>`; }).join('');
    const tags = items.map(([t, y]) => pill(th, t, 440, P(186, y)[1] - 46, { solid: true, style: 'transform:translateX(-100%)' })).join('');
    const chips = ['😂 ❤️ 👍 Your top emoji', 'Pinned emoji', 'Hide keyboard', 'Drag to reorder'];
    return { th, body:
      crop('01-messages-light.png', box, s, { left: L, top: T, radius: 60, cls: 'glow' }) +
      `<svg class="ov" style="z-index:4" width="1320" height="2868">${lines}</svg>` + tags +
      `<div class="chips" style="top:2330px">${chips.map(c => `<span style="background:${th.card};color:${th.hc}">${c}</span>`).join('')}</div>`,
      head: header(th, 'TOOL COLUMN', 'Undo, paste,|*emoji.*', 'Your tools sit right beside the keys.|You choose what goes in the column.') };
  },

  // 6. The space bar as a trackpad.
  '06-trackpad': () => {
    const th = THEMES.dusk;
    const box = [48, 1730, 1224, 1018], s = 0.98, L = (1320 - box[2] * s) / 2, T = 2868 - 100 - box[3] * s;
    const [sx, sy] = [L + (682 - box[0]) * s, T + (2640 - box[1]) * s];
    const caret = `<i style="display:inline-block;width:6px;height:56px;background:${th.ac};vertical-align:-10px;margin:0 3px;border-radius:3px"></i>`;
    const rows = [['Flick', 'one letter', 'M 0 0 h 110', 'see|you at 7'], ['Back & forth', 'one word', 'M 0 0 h 120 M 120 0 h -90', 'see you|at 7'],
      ['Hold & slide', 'anywhere', 'M 0 0 c 60 -40 120 40 180 0 s 120 -30 180 0', 'see you at 7|']];
    const html = rows.map(([t, d, path, txt], i) => `<div class="row" style="top:${900 + i * 230}px;background:${th.card}">
      <div style="position:absolute;left:44px;top:34px;font:800 56px R;color:${th.hc}">${t}</div><div style="position:absolute;left:44px;top:108px;font:500 40px R;color:${th.sc}">${d}</div>
      <svg style="position:absolute;left:410px;top:56px" width="400" height="90" viewBox="-20 -45 400 90"><path d="${path}" stroke="${th.ac}" stroke-width="12" fill="none" stroke-linecap="round"/><circle r="22" fill="${th.ac}"/></svg>
      <div style="position:absolute;right:36px;top:60px;font:600 46px R;color:${th.hc};background:rgba(0,0,0,.35);padding:12px 26px;border-radius:22px;white-space:nowrap">${txt.replace('|', caret)}</div></div>`).join('');
    const gold = '#ffd166';
    return { th, body: html +
      crop('01-messages-light.png', box, s, { left: L, top: T, radius: 54, cls: 'glow' }) +
      `<svg class="ov" style="z-index:4" width="1320" height="2868">${arrowDefs('a6', gold)}<line x1="${sx - 250}" y1="${sy - 10}" x2="${sx + 250}" y2="${sy - 10}" stroke="${gold}" stroke-width="16" stroke-linecap="round" marker-start="url(#a6)" marker-end="url(#a6)"/><circle cx="${sx}" cy="${sy - 10}" r="44" fill="${gold}" fill-opacity=".35" stroke="${gold}" stroke-width="8"/></svg>`,
      head: header(th, 'SPACE BAR', 'A trackpad|*under your thumb.*', 'Slide the space bar to move the cursor.|No more poking at text.') };
  },

  // 7. Themes and fonts.
  '07-themes': () => {
    const th = THEMES.ember;
    const KEYS = [332, 1864, 940, 884];   // letter keys plus backspace and return
    const lay = (f, name, i) => crop(f, KEYS, 1, { left: 40 + i * 130, top: 930 + i * 300, radius: 48, cls: 'shadow' }) +
      pill(th, name, 40 + i * 130 + 690, 930 + i * 300 + 36, { size: 36 });
    return { th, body:
      lay('07-graphite.png', 'Graphite', 0) + lay('06-dark-ember.png', 'Ember', 1) + lay('01-messages-light.png', 'Tapeze', 2) +
      crop('06-dark-ember.png', [40, 980, 1170, 210], 1.04, { left: (1320 - 1170 * 1.04) / 2, top: 2490, radius: 40, cls: 'shadow' }),
      head: header(th, 'THEMES & FONTS', 'Make it|*yours.*', 'Three color themes, six fonts,|light or dark.') };
  },

  // 8. The layout editor.
  '08-layout': () => {
    const th = THEMES.sky;
    const w = 1060, s = (w - 52) / 1320, L = 130, T = 860;
    const at = (x, y) => [L + 26 + x * s, T + 26 + y * s];
    const [kx, ky] = at(625, 875);
    return { th, body:
      `<div class="dev" style="left:${L}px;top:${T}px;width:${w}px">${crop('09-layout-editor.png', [0, 0, 1320, 2868], s, { cls: 'scr' })}</div>` +
      svg(arrowDefs('a7', th.line) + arrowDefs('a7w', '#ffffff') +
        `<path d="M 900 1770 C 860 1680, 820 1600, ${kx + 70} ${ky + 20}" fill="none" stroke="${th.line}" stroke-width="8" stroke-linecap="round" marker-end="url(#a7)"/>` +
        `<path d="M 400 2330 C 450 2190, 630 2190, 670 2310" fill="none" stroke="#ffffff" stroke-width="9" stroke-linecap="round" marker-start="url(#a7w)" marker-end="url(#a7w)"/>`) +
      pill(th, 'Tap a key to edit it', 800, 1760, { solid: true }) +
      pill(th, 'Drag a slot to swap', 60, 2590, { solid: true }),
      head: header(th, 'LAYOUT EDITOR', 'Move any|*letter.*', 'Put every letter, symbol and number|where your thumb expects it.') };
  },

  // 9. The split keyboard in landscape.
  '09-split': () => {
    const th = THEMES.navy;
    const cr = [236, 360, 2396, 880], s = 0.53, L = (1320 - cr[2] * s) / 2, T = 1480;
    const X = x => L + (x - cr[0]) * s;
    const top = T + cr[3] * s + 50;
    const lab = (t, a, b) => `<div class="zone" style="left:${X(a) + 10}px;width:${X(b) - X(a) - 20}px;top:${top}px;border-color:${th.ac};color:${th.hc}">${t}</div>`;
    return { th, body:
      `<svg class="ov" width="1320" height="2868"><g transform="translate(550 1020)" fill="none" stroke="${th.ac}" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"><rect x="40" y="0" width="90" height="160" rx="20" opacity=".4"/><rect x="0" y="60" width="220" height="120" rx="22"/><path d="M 150 -10 A 80 80 0 0 1 236 50"/><path d="M 218 40 L 236 50 L 246 30"/></g></svg>` +
      `<div class="bubble" style="top:1310px">Hello from both thumbs</div>` +
      crop('10-split-landscape.png', cr, s, { left: L, top: T, radius: 50, cls: 'glow' }) +
      lab('Left thumb', 236, 1190) + lab('Tools', 1196, 1666) + lab('Right thumb', 1680, 2632) +
      `<div class="foot" style="top:2260px;color:${th.sc}">Turn your phone sideways and<br>both thumbs share the work.</div>`,
      head: header(th, 'SPLIT KEYBOARD', 'One half|*per thumb.*', 'On wide screens the keys split in two,|with your tools in between.') };
  },
};

function html(id, H) {
  const { th, body, head } = SHOTS[id]();
  return `<html><head><style>
${rounded ? `@font-face{font-family:R;src:url(${rounded})}` : ''}
*{margin:0;box-sizing:border-box}
body{width:1320px;height:${H}px;overflow:hidden;position:relative;background:${th.bg};font-family:R,-apple-system,sans-serif}
.kick{position:absolute;top:190px;left:0;right:0;text-align:center;font:700 46px R;letter-spacing:9px}
.title{position:absolute;top:262px;left:0;right:0;text-align:center;font:800 150px/1.02 R;letter-spacing:-3px}
.sub{position:absolute;top:600px;left:60px;right:60px;text-align:center;font:500 52px/1.32 R}
.crop{position:absolute;overflow:hidden}.crop img{position:absolute;max-width:none}
.shadow{box-shadow:0 50px 120px rgba(10,20,30,.35)}
.glow{box-shadow:0 0 0 3px rgba(116,227,214,.35),0 60px 140px rgba(0,0,0,.55)}
.ov{position:absolute;left:0;top:0;overflow:visible}
.bn{font:800 42px R;fill:#0b1418}
.bubble{position:absolute;right:70px;max-width:900px;padding:30px 46px;border-radius:56px 56px 14px 56px;background:#74e3d6;color:#0b1f22;font:600 50px R}
.step{position:absolute;width:380px;height:300px;border-radius:44px;padding:36px 30px;text-align:center}
.sn{width:64px;height:64px;border-radius:32px;margin:0 auto 14px;font:800 40px/64px R;color:#0b1418}
.sb{font:800 76px R}.ss{font:500 38px/1.25 R;margin-top:6px}
.foot{position:absolute;left:60px;right:60px;text-align:center;font:500 46px/1.35 R}
.ex{position:absolute;width:250px;height:170px;border-radius:40px;display:flex;align-items:center;justify-content:center;gap:22px;font:600 52px R;box-shadow:0 20px 50px rgba(0,0,0,.08)}
.ex b{font:800 84px R}
.pill{position:absolute;padding:20px 40px;border-radius:60px;font-weight:700;white-space:nowrap;box-shadow:0 20px 50px rgba(0,0,0,.18)}
.glyphs{position:absolute;left:0;right:0;display:flex;align-items:center;justify-content:center;font:800 260px/1 R}
.dev{position:absolute;padding:26px;border-radius:130px;background:#0b0b0c;box-shadow:0 60px 140px rgba(0,0,0,.45),0 0 0 5px #3a3a3e inset}
.dev .scr{position:relative;border-radius:104px}
.dev.land{border-radius:110px}.dev.land .scr{border-radius:86px}
.row{position:absolute;left:80px;width:1160px;height:200px;border-radius:48px;border:2px solid rgba(255,255,255,.12)}
.chips{position:absolute;left:60px;right:60px;text-align:center}.chips span{display:inline-block;margin:12px;padding:22px 38px;border-radius:60px;font:600 42px R}
.zone{position:absolute;text-align:center;padding-top:26px;border-top:6px solid;font:700 44px R}
</style></head><body>${head}${body}</body></html>`;
}

(async () => {
  const b = await chromium.launch(process.env.CHROME_PATH ? { executablePath: process.env.CHROME_PATH } : {});
  try {
    const sets = ONLY && ONLY !== 'all' ? [['iphone-6.9', 1320, 2868]] : [['iphone-6.9', 1320, 2868], ['iphone-6.5', 1242, 2688]];
    for (const [dir, w, h] of sets) {
      fs.mkdirSync(path.join(OUT, dir), { recursive: true });
      const H = Math.round(h * 1320 / w);
      const p = await b.newPage({ viewport: { width: 1320, height: H }, deviceScaleFactor: w / 1320 });
      for (const id of Object.keys(SHOTS)) {
        if (ONLY && id !== ONLY && ONLY !== 'all') continue;
        await p.setContent(html(id, H), { waitUntil: 'load' });
        await p.evaluate(() => document.fonts.ready);
        await p.screenshot({ path: path.join(OUT, dir, `${id}.png`) });
      }
      await p.close();
    }
  } finally {
    await b.close();
  }
})();
