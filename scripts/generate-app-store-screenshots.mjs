// Draws the App Store screenshots (6.9" iPhone, 1320 × 2868): one long desk with
// the app's own papers on it, cut into pages. Papers, tape and notes run across
// the cuts, so the pages belong together when they are swiped through.
//
// The screens come from AppStoreScreenshotTests (ios-native.yml, checks
// `store`), published to the native-store-screenshots branch:
//   git fetch origin native-store-screenshots
//   node scripts/generate-app-store-screenshots.mjs        # zh-Hant and en-US
//   SHOTS=folder OUT=folder node scripts/…                 # drafts
// Writes exports/app-store/<locale>/NN-name.jpg (high-quality JPEG: the paper
// grain makes PNGs about five times bigger for no visible gain).
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { chromium } from 'playwright';

const W = 1320;
const H = 2868;
const OUT = process.env.OUT ?? 'exports/app-store';
const SHOTS = process.env.SHOTS ?? (() => {
  const files = execFileSync('git', ['ls-tree', '-r', '--name-only', 'origin/native-store-screenshots']).toString().split('\n');
  const first = files.find((f) => f.endsWith('/store-zh-1-today.png') || f.endsWith('/store-en-1-today.png'));
  if (!first) throw new Error('No App Store screens: git fetch origin native-store-screenshots');
  return `origin/native-store-screenshots:${path.dirname(first)}`;
})();
const ICON = 'ios/Word7000/Assets.xcassets/AppIcon.appiconset/icon-1024.png';

const C = { desk: '#EFE5D3', paper: '#FBF6EA', ink: '#2A1B12', soft: '#6B5140', pen: '#A9332A',
  clay: '#BE5535', kraft: '#A8683F', sage: '#4C6F4D', honey: '#DDAE48', peach: '#EFC7A8', night: '#241A14', cream: '#FFF6E6', gold: '#F5CF78' };

/**
 * Every word on the pages. `*word*` in a title is marked by pen, as a teacher
 * would. `note` says what needs Premium. `ink` is the colour family of the
 * paper under the words: dark words on light paper, or cream on a coloured one.
 */
const COPY = {
  'zh-Hant': {
    name: 'WordCat 單字貓',
    pages: [
      { file: '01-7000', ink: 'light', title: '7000 單字\n傻貓*陪你背完*', text: '學測・統測・會考・英檢', screen: 'store-zh-c1-today', says: '今天背了沒？' },
      { file: '02-cards', ink: 'dark', title: '翻一張\n*記一個*', text: '音標、例句、發音都在卡上，\n忘掉的字會自己回來。', screen: 'store-zh-2-card', second: 'store-zh-n3-write-solved' },
      { file: '03-listen', ink: 'light', title: '先聽*真人*\n怎麼說', text: '點餐、問路、看醫生，20 關生活對話。', screen: 'store-zh-n7-listen' },
      { file: '04-feedback', ink: 'light', title: '講錯沒差\nAI 幫你*改順*', text: '', note: 'AI 批改為 Premium 功能，可免費試一次', screen: 'store-zh-5-coach' },
      { file: '05-tape', ink: 'dark', title: '走路\n也能*背一輪*', text: '戴上耳機，鎖著螢幕也會一直念。', screen: 'store-zh-listen' },
      { file: '06-scan', ink: 'dark', title: '講義拍一下\n就是*單字卡*', text: '', note: 'AI 掃描為 Premium 功能', screen: 'store-zh-6-scan',
        rows: [['objectively', '客觀地'], ['objective', '目標'], ['carefully', '小心地'], ['considerable', '相當大的']] },
      { file: '07-ask', ink: 'light', title: '有問題\n*問傻貓*', text: '單字、文法、考前怎麼讀。', note: 'AI 家教為 Premium 功能', screen: 'store-zh-7-cat' },
      { file: '08-stamp', ink: 'light', title: '做完今天\n*蓋個章*', text: '', screen: 'store-zh-n11-stamp' },
    ],
  },
  'en-US': {
    name: 'WordCat',
    pages: [
      { file: '01-chinese', ink: 'light', title: 'Chinese,\n*a few words*\na day', text: 'Traditional, with pinyin', screen: 'store-en-c1-today', says: 'Studied yet?' },
      { file: '02-cards', ink: 'dark', title: 'Flip it,\nthen *write it*', text: 'The words you forget come back by themselves.', screen: 'store-en-2-card', second: 'store-en-n3-write-solved' },
      { file: '03-listen', ink: 'light', title: 'Hear it from\n*real voices*', text: '20 everyday conversations in Taiwan', screen: 'store-en-n7-listen' },
      { file: '04-feedback', ink: 'light', title: 'Say it.\nAI *smooths it*', text: '', note: 'AI feedback is part of Premium, with one free try', screen: 'store-en-5-coach' },
      { file: '05-tones', ink: 'dark', title: 'See\nyour *tones*', text: 'Every character lights up as you say it.', screen: 'store-en-n8-shadow' },
      { file: '06-scan', ink: 'dark', title: 'Snap a list,\n*get flashcards*', text: '', note: 'AI scanning is part of Premium', screen: 'store-en-6-scan',
        rows: [['醫院', 'hospital'], ['藥局', 'pharmacy'], ['發燒', 'fever'], ['掛號', 'register']] },
      { file: '07-ask', ink: 'light', title: 'Ask the cat\n*anything*', text: 'Words, grammar,\nwhat to study next', note: 'The AI tutor is part of Premium', screen: 'store-en-7-cat' },
      { file: '08-stamp', ink: 'light', title: 'Finish the day,\n*stamp it*', text: '', screen: 'store-en-n11-stamp' },
    ],
  },
};

/** The parts of screens shown larger, in screen pixels: the word written in its sentence, the coach's version, the cat's chat. */
const CLIPS = {
  written: { zh: { x: 30, y: 636, w: 1156, h: 566 }, en: { x: 30, y: 636, w: 1156, h: 566 } },
  smoother: { zh: { x: 150, y: 1000, w: 980, h: 838 }, en: { x: 150, y: 1082, w: 980, h: 664 } },
  chat: { zh: { x: 40, y: 1655, w: 1130, h: 830 }, en: { x: 40, y: 1655, w: 1130, h: 830 } },
};

const png = (buffer) => `data:image/png;base64,${buffer.toString('base64')}`;
// SHOTS is a git tree (branch:folder) or, for drafts, a folder on disk.
const shot = (name) => png(fs.existsSync(SHOTS) ? fs.readFileSync(path.join(SHOTS, `${name}.png`))
  : execFileSync('git', ['show', `${SHOTS}/${name}.png`], { maxBuffer: 64 << 20 }));
const maybeShot = (name) => { try { return shot(name); } catch { return null; } };
const icon = png(fs.readFileSync(ICON));

// ---- Paper ---------------------------------------------------------------------

/** The same edge every run: a small seeded generator. */
function random(seed) {
  let a = seed * 2654435761 >>> 0;
  return () => { a = (a + 0x6D2B79F5) >>> 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}

/** Points along one side, straight if cut, wandering if torn. */
function side(from, to, torn, next, outward) {
  if (!torn) return [from];
  const length = Math.hypot(to[0] - from[0], to[1] - from[1]);
  const steps = Math.max(2, Math.round(length / 26));
  const points = [];
  let drift = 0;
  for (let i = 0; i < steps; i++) {
    drift = drift * 0.86 + (next() - 0.5) * 13;
    const bite = drift + (next() - 0.5) * 9;
    const k = (i + (i ? (next() - 0.5) * 0.7 : 0)) / steps;
    points.push([from[0] + (to[0] - from[0]) * k + outward[0] * bite, from[1] + (to[1] - from[1]) * k + outward[1] * bite]);
  }
  return points;
}

/**
 * A sheet on the desk, in desk pixels. `torn` lists the torn sides (t r b l);
 * a torn side shows the paper's pale core. `pattern`: lines, grid or dots.
 */
function sheet({ x, y, w, h, fill, torn = '', turn = 0, pattern, seed = 1, z = 1, shadow = 1 }) {
  const outline = (s, grow) => {
    const next = random(s), g = (edge) => (torn.includes(edge) ? grow : 0);
    const a = [-g('l'), -g('t')], b = [w + g('r'), -g('t')], c = [w + g('r'), h + g('b')], d = [-g('l'), h + g('b')];
    return [...side(a, b, torn.includes('t'), next, [0, 1]), ...side(b, c, torn.includes('r'), next, [1, 0]),
      ...side(c, d, torn.includes('b'), next, [0, 1]), ...side(d, a, torn.includes('l'), next, [1, 0])]
      .map((p) => p.map((v) => v.toFixed(1)).join(',')).join(' ');
  };
  const id = `p${seed}`;
  const line = /^#(F|E)/i.test(fill) ? 'rgba(92,128,150,.30)' : 'rgba(255,246,230,.13)';
  const patterns = {
    lines: `<pattern id="${id}" width="100" height="92" patternUnits="userSpaceOnUse"><path d="M0 91H100" stroke="${line}" stroke-width="3"/></pattern>`,
    grid: `<pattern id="${id}" width="66" height="66" patternUnits="userSpaceOnUse"><path d="M65 0V66M0 65H66" stroke="${line}" stroke-width="2.5" fill="none"/></pattern>`,
    dots: `<pattern id="${id}" width="44" height="44" patternUnits="userSpaceOnUse"><circle cx="22" cy="22" r="4.5" fill="${line}"/></pattern>`,
  };
  const body = outline(seed, 0);
  return `<svg class="sheet" style="left:${x}px;top:${y}px;z-index:${z};transform:rotate(${turn}deg);
      filter:drop-shadow(0 3px 3px rgba(60,34,14,${0.22 * shadow})) drop-shadow(0 26px 38px rgba(60,34,14,${0.20 * shadow}))" width="${w}" height="${h}">
    <defs>${pattern ? patterns[pattern] : ''}</defs>
    ${torn ? `<polygon points="${outline(seed + 50, 13)}" fill="#FFFBF2"/>` : ''}
    <polygon points="${body}" fill="${fill}"/>${pattern ? `<polygon points="${body}" fill="url(#${id})"/>` : ''}
    <polygon points="${body}" fill="url(#grain)"/></svg>`;
}

const tape = (x, y, w = 250, turn = -4, z = 6, color = 'rgba(232,212,164,.86)') =>
  `<div class="tape" style="left:${x}px;top:${y}px;width:${w}px;transform:translate(-50%,-50%) rotate(${turn}deg);z-index:${z};background-color:${color}"></div>`;

// ---- Pen -----------------------------------------------------------------------

/** The marked words of a title, underlined twice in one go as the app's pen does. */
const penned = (title, color) => title.split('\n').map((l) => l.replace(/\*(.+?)\*/g, (_, words) =>
  `<span class="mark">${words}<svg viewBox="0 0 300 34" preserveAspectRatio="none"><path d="M4 17C70 7 190 4 295 10C210 13 120 17 52 27" fill="none" stroke="${color}"
    stroke-width="9" stroke-linecap="round" stroke-linejoin="round" vector-effect="non-scaling-stroke"/></svg></span>`)).join('<br>');

// ---- Phone ---------------------------------------------------------------------

/** An iPhone, its top left corner at x, y. */
function phone(screen, x, y, w, turn = 0, z = 3) {
  const edge = Math.round(w * 0.011), bezel = Math.round(w * 0.016), inner = w - 2 * (edge + bezel), pt = inner / 402;
  const h = Math.round(2 * (edge + bezel) + inner * 2622 / 1206), r = Math.round(w * 0.142);
  const key = (s, top, height) => `<span class="key" style="${s}:-6px;top:${Math.round(top * pt)}px;height:${Math.round(height * pt)}px"></span>`;
  return `<div class="phone" style="left:${x}px;top:${y}px;width:${w}px;height:${h}px;border-radius:${r}px;transform:rotate(${turn}deg);z-index:${z}">
    ${key('left', 176, 62)}${key('left', 252, 62)}${key('right', 196, 98)}
    <div class="glass" style="inset:${edge}px;border-radius:${r - edge}px"><img src="${screen}" style="inset:${bezel}px;width:${inner}px;border-radius:${r - edge - bezel}px">
    <span class="island" style="top:${Math.round(bezel + 11 * pt)}px;width:${Math.round(126 * pt)}px;height:${Math.round(37 * pt)}px"></span></div></div>`;
}

/** Part of a screen (x, y, w, h in its own pixels), cut out as a piece of paper `width` wide. */
function clipping(screen, r, x, y, width, turn = -2, z = 7) {
  const k = width / r.w;
  return `<div class="clipping" style="left:${x}px;top:${y}px;width:${width}px;height:${Math.round(r.h * k)}px;transform:rotate(${turn}deg);z-index:${z};
    background-image:url(${screen});background-size:${Math.round(1206 * k)}px auto;background-position:${-Math.round(r.x * k)}px ${-Math.round(r.y * k)}px"></div>`;
}

const cats = {};
const cat = (mood, x, y, w, turn = 0, z = 8) => (cats[mood]
  ? `<img class="cat" src="${cats[mood]}" style="left:${x}px;top:${y}px;width:${w}px;transform:translate(-50%,-50%) rotate(${turn}deg);z-index:${z}">` : '');
const says = (text, x, y, tail = 'r', z = 9) => `<div class="says ${tail}" style="left:${x}px;top:${y}px;z-index:${z}">${text}</div>`;

/** The words of page `i`: title, a line, and what needs Premium. */
function words(p, i, { top, bottom, size, left = 104 }) {
  const light = p.ink === 'light';
  return `<div class="words ${p.ink}" style="left:${i * W + left}px;width:${W - left - 80}px;${top != null ? `top:${top}px` : `bottom:${bottom}px`};z-index:10">
    <h1 style="${size ? `font-size:${size}px` : ''}">${penned(p.title, light ? C.gold : C.pen)}</h1>
    ${p.text ? `<p>${p.text.replaceAll('\n', '<br>')}</p>` : ''}${p.note ? `<small>${p.note}</small>` : ''}</div>`;
}

// ---- The desk ------------------------------------------------------------------

function desk({ name, pages }, lang) {
  const at = (i) => i * W, screens = pages.map((p) => shot(p.screen)), zh = lang === 'zh';
  const P = 990, X = (W - P) / 2;   // a phone's width, and where it stands on a page
  const parts = [];
  const add = (...html) => parts.push(...html);

  // Papers under everything, across the cuts.
  add(sheet({ x: -80, y: -80, w: W + 10, h: H + 160, fill: C.clay, torn: 'r', seed: 1, z: 1 }),
    sheet({ x: at(1) - 40, y: 1060, w: W + 60, h: H, fill: C.paper, torn: 't', pattern: 'lines', turn: -1.2, seed: 2, z: 0 }),
    sheet({ x: at(2) - 34, y: -80, w: 2 * W + 60, h: H + 160, fill: C.sage, torn: 'lr', pattern: 'dots', seed: 3, z: 1 }),
    sheet({ x: at(4) + 60, y: -60, w: W - 40, h: 1900, fill: C.honey, torn: 'b', turn: 1.2, seed: 4, z: 0 }),
    sheet({ x: at(5) - 60, y: 980, w: W + 60, h: H, fill: C.paper, torn: 't', pattern: 'grid', turn: 1, seed: 5, z: 0 }),
    sheet({ x: at(6) - 30, y: -80, w: W + 50, h: H + 160, fill: C.kraft, torn: 'l', pattern: 'dots', seed: 6, z: 1 }),
    sheet({ x: at(7) + 6, y: -80, w: W + 80, h: H + 160, fill: C.night, torn: 'l', seed: 7, z: 2 }));

  // 1 — home, with the cat on top of it.
  add(`<div class="brand" style="left:${104}px;top:150px"><img src="${icon}">${name}</div>`,
    words(pages[0], 0, { top: 300, size: zh ? 170 : 158 }),
    phone(screens[0], X, zh ? 1130 : 1200, P),
    cat('smug', 960, zh ? 1010 : 1085, 500), says(pages[0].says, 420, zh ? 1010 : 1090));

  // 2 — a card, and the same word written.
  add(words(pages[1], 1, { top: 190 }),
    phone(screens[1], at(1) + X - 30, 1010, P, -2, 4),
    clipping(shot(pages[1].second), CLIPS.written[lang], at(1) + 300, 2350, 960, 3), tape(at(1) + 790, 2356, 230, -3, 12),
    tape(at(1) + 14, 950, 210, -9, 12));

  // 3, 4 — speaking, on one long sheet. A clipping lies over the words it enlarges.
  const said = zh ? 1410 : 1490;
  add(words(pages[2], 2, { top: 190 }), phone(screens[2], at(2) + X, 930, P),
    words(pages[3], 3, { top: 190 }), phone(screens[3], at(3) + X, 930, P),
    clipping(screens[3], CLIPS.smoother[lang], at(3) + 60, said, 1200, -1.5), tape(at(3) + 250, said + 4, 230, -8, 12), tape(at(3) + 1080, said - 20, 230, 5, 12));

  // 5 — the words under the phone.
  add(zh ? phone(screens[4], at(4) + X, -330, P, 0) : phone(screens[4], at(4) + 70, -745, 1180, 0), words(pages[4], 4, { bottom: 170 }));

  // 6 — a photographed list, lying over the cut with page 5.
  add(words(pages[5], 5, { top: 190 }), phone(screens[5], at(5) + X, 1330, P),
    `<div class="list" style="left:${at(5) + 540}px;top:${zh ? 850 : 860}px;z-index:9"><div>${pages[5].rows.map(([a, b]) => `<p><b>${a}</b><span>${b}</span></p>`).join('')}</div></div>`,
    tape(at(5) + 890, 862, 230, 2, 10));

  // 7 — the cat's chat.
  add(words(pages[6], 6, { top: 190 }), phone(screens[6], at(6) + X, 1010, P),
    clipping(screens[6], CLIPS.chat[lang], at(6) + 60, 1900, 1200, 1.2), tape(at(6) + 240, 1896, 230, -6, 12), tape(at(6) + 1090, 1914, 230, 7, 12),
    cat('cheeky', at(6) + 1090, 640, 400, 6));

  // 8 — the stamp, and a last word.
  add(words(pages[7], 7, { top: 190 }), phone(screens[7], at(7) + X, 930, P),
    cat('happy', at(7) + 1000, 800, 380), tape(at(7) + 4, 420, 300, 82, 12));

  return `<!doctype html><html lang="${lang}"><head><meta charset="utf-8"><style>${css(pages.length)}</style></head><body>
    <svg width="0" height="0" style="position:absolute"><defs>
      <filter id="fibre"><feTurbulence type="fractalNoise" baseFrequency=".7" numOctaves="3" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 .25  0 0 0 0 .16  0 0 0 0 .09  0 0 0 .16 0"/></filter>
      <pattern id="grain" width="400" height="400" patternUnits="userSpaceOnUse"><rect width="400" height="400" filter="url(#fibre)"/></pattern></defs></svg>
    ${parts.join('\n')}</body></html>`;
}

const css = (count) => `
  @import url('https://fonts.googleapis.com/css2?family=Chiron+GoRound+TC:wght@900&family=Source+Serif+4:opsz,wght@8..60,700;8..60,900&family=Noto+Sans+TC:wght@500;700&family=Inter:wght@500;700&family=Caveat:wght@700&family=LXGW+WenKai+TC:wght@700&display=block');
  * { box-sizing: border-box; margin: 0; }
  html, body { width: ${count * W}px; height: ${H}px; overflow: hidden; }
  body { position: relative; background: ${C.desk}; color: ${C.ink}; font-family: Inter, 'Noto Sans TC', sans-serif; -webkit-font-smoothing: antialiased; }
  .sheet, .tape, .phone, .clipping, .cat, .says, .words, .brand, .list { position: absolute; }
  .sheet { overflow: visible; }
  .tape { height: 74px; box-shadow: 0 4px 10px rgba(60,34,14,.16);
    background-image: linear-gradient(90deg, rgba(255,255,255,.25), rgba(255,255,255,0) 12% 88%, rgba(255,255,255,.25)); }

  .brand { display: flex; align-items: center; gap: 24px; font-weight: 700; font-size: 46px; color: ${C.cream}; z-index: 10; }
  .brand img { width: 92px; height: 92px; border-radius: 22px; box-shadow: 0 8px 22px rgba(50,16,4,.35); }
  h1 { font-family: 'Source Serif 4', serif; font-weight: 900; font-size: 166px; line-height: 1.1; letter-spacing: -4px; }
  :lang(zh) h1 { font-family: 'Chiron GoRound TC', 'Noto Sans TC', sans-serif; font-size: 184px; line-height: 1.27; letter-spacing: 2px; white-space: nowrap; }
  .mark { position: relative; display: inline-block; white-space: nowrap; }
  .mark svg { position: absolute; left: -1%; bottom: -.13em; width: 102%; height: .24em; overflow: visible; }
  .words p { margin-top: 56px; font-weight: 500; font-size: 52px; line-height: 1.5; }
  .words small { display: block; margin-top: 44px; font-weight: 700; font-size: 38px; opacity: .8; }
  .words.dark p { color: ${C.soft}; } .words.light { color: ${C.cream}; } .words.light p { color: rgba(255,246,230,.88); }

  .phone { background: linear-gradient(145deg, #5a534d, #26221f 18%, #141210 50%, #2a2623 82%, #5c5650);
    box-shadow: 0 70px 110px rgba(50,26,8,.34), 0 20px 40px rgba(50,26,8,.24), inset 0 0 0 2px rgba(255,255,255,.12); }
  .phone .glass { position: absolute; background: #060606; } .phone img { position: absolute; display: block; }
  .phone .island { position: absolute; left: 50%; transform: translateX(-50%); background: #000; border-radius: 999px; }
  .phone .key { position: absolute; width: 7px; border-radius: 4px; background: #4a4540; }
  .clipping { background-repeat: no-repeat; box-shadow: 0 40px 70px rgba(50,26,8,.32), 0 6px 14px rgba(50,26,8,.2); }

  .cat { filter: drop-shadow(0 26px 26px rgba(50,22,6,.32)); }
  .says { transform: translate(-50%,-50%) rotate(-3deg); padding: 30px 50px; border-radius: 26px; background: ${C.paper}; color: ${C.ink}; white-space: nowrap;
    font: 700 66px/1.2 Caveat, 'LXGW WenKai TC', cursive; box-shadow: 0 20px 40px rgba(50,22,6,.28); }
  .says::after { content: ''; position: absolute; top: 50%; width: 36px; height: 36px; margin-top: -18px; background: ${C.paper}; transform: rotate(45deg); }
  .says.r::after { right: -14px; } .says.l::after { left: -14px; }

  .list { width: 700px; padding: 24px 24px 60px; background: #FFFEFA; transform: rotate(4deg); box-shadow: 0 40px 70px rgba(50,26,8,.34), 0 8px 16px rgba(50,26,8,.2); }
  .list div { padding: 36px 30px 22px 60px; background: #FAF1DC repeating-linear-gradient(transparent 0 95px, rgba(80,120,190,.30) 95px 98px) 0 26px; }
  .list p { display: flex; align-items: baseline; justify-content: space-between; height: 98px; color: #27408F; white-space: nowrap; }
  .list b, .list span { font: 700 74px/1 Caveat, 'LXGW WenKai TC', cursive; } .list span { font-size: 58px; }
`;

/**
 * Silly Cat on a clear background: the tests draw him still on black and on
 * white (AppStoreScreenshotTests.testStoreMascots); where the two differ is
 * how see-through he is there, which gives his exact edges and soft shadow.
 * Cropped to him. Null (no cat on the page) when the pair is missing.
 */
async function cutout(tab, mood) {
  const black = maybeShot(`store-cat-${mood}-black`);
  const white = maybeShot(`store-cat-${mood}-white`);
  if (!black || !white) { console.warn(`No store-cat-${mood} pair: pages leave the cat out`); return null; }
  await tab.setContent('<html><body></body></html>');
  return tab.evaluate(async ([b, w]) => {
    const load = (src) => new Promise((done) => { const image = new Image(); image.onload = () => done(image); image.src = src; });
    const [ib, iw] = await Promise.all([load(b), load(w)]);
    const width = ib.width, height = ib.height;
    const pixels = (image) => {
      const canvas = document.createElement('canvas'); canvas.width = width; canvas.height = height;
      const context = canvas.getContext('2d'); context.drawImage(image, 0, 0);
      return context.getImageData(0, 0, width, height).data;
    };
    const pb = pixels(ib), pw = pixels(iw);
    const out = new ImageData(width, height);
    let minX = width, minY = height, maxX = 0, maxY = 0;
    // The top and bottom edges hold the system's own marks (the home indicator).
    const top = Math.round(height * 0.06), bottom = Math.round(height * 0.94);
    for (let y = top; y < bottom; y++) {
      for (let x = 0; x < width; x++) {
        const i = (y * width + x) * 4;
        const spread = ((pw[i] - pb[i]) + (pw[i + 1] - pb[i + 1]) + (pw[i + 2] - pb[i + 2])) / 3;
        let alpha = 1 - spread / 255;
        if (alpha < 0.03) continue;
        alpha = Math.min(1, alpha);
        out.data[i] = Math.min(255, pb[i] / alpha);
        out.data[i + 1] = Math.min(255, pb[i + 1] / alpha);
        out.data[i + 2] = Math.min(255, pb[i + 2] / alpha);
        out.data[i + 3] = Math.round(alpha * 255);
        if (alpha > 0.2) { minX = Math.min(minX, x); maxX = Math.max(maxX, x); minY = Math.min(minY, y); maxY = Math.max(maxY, y); }
      }
    }
    const pad = 40;
    minX = Math.max(0, minX - pad); minY = Math.max(0, minY - pad); maxX = Math.min(width - 1, maxX + pad); maxY = Math.min(height - 1, maxY + pad);
    const full = document.createElement('canvas'); full.width = width; full.height = height;
    full.getContext('2d').putImageData(out, 0, 0);
    const crop = document.createElement('canvas'); crop.width = maxX - minX + 1; crop.height = maxY - minY + 1;
    crop.getContext('2d').drawImage(full, minX, minY, crop.width, crop.height, 0, 0, crop.width, crop.height);
    return crop.toDataURL('image/png');
  }, [black, white]);
}

const browser = await chromium.launch(process.env.CHROMIUM_PATH ? { executablePath: process.env.CHROMIUM_PATH } : {});
try {
  const tab = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
  for (const mood of ['smug', 'cheeky', 'happy']) cats[mood] = await cutout(tab, mood);
  for (const [locale, copy] of Object.entries(COPY)) {
    const lang = locale.startsWith('zh') ? 'zh' : 'en';
    const dir = path.join(OUT, locale);
    await tab.setViewportSize({ width: copy.pages.length * W, height: H });
    await tab.setContent(desk(copy, lang), { waitUntil: 'networkidle' });
    await tab.evaluate(() => document.fonts.ready);
    // A fresh folder, so a page that was dropped or renamed doesn't linger.
    fs.rmSync(dir, { recursive: true, force: true });
    fs.mkdirSync(dir, { recursive: true });
    for (const [i, p] of copy.pages.entries()) {
      const target = path.join(dir, `${p.file}.jpg`);
      await tab.screenshot({ path: target, type: 'jpeg', quality: 95, clip: { x: i * W, y: 0, width: W, height: H } });
      console.log(`Wrote ${target}`);
    }
  }
} finally {
  await browser.close();
}
