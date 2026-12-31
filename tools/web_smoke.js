// Headless Chromium smoke for the web build (tools/publish_web.sh runs it before and after every deploy).
// Phone landscape 915x412 @2.625, touch. Title -> New character (Randomize, Confirm) -> Play > -> Tuning (step) -> World -> Create & Play ->
// in game -> tap MENU (pause opens) -> Resume -> tap BOOK (spellbook opens) -> tab hidden autosaves -> reload
// -> the character and world are still there. Taps real buttons by label using the
// game's ?smoke=1 hook (scripts/autoload/web_smoke.gd). Fails on any console error / page error / SCRIPT ERROR line,
// or when a step times out. Usage: node tools/web_smoke.js <url> [shot_dir]
const path = require('path');
const NM = process.env.RIVEN_NODE_MODULES || '/workspace/riven-webcheck/node_modules';
const { chromium } = require(path.join(NM, 'playwright-core'));
const fs = require('fs');
// Chromium: RIVEN_CHROME if set, else the build this playwright-core expects, else the newest one installed.
const findChrome = () => {
  if (process.env.RIVEN_CHROME) return process.env.RIVEN_CHROME;
  try { const own = chromium.executablePath(); if (own && fs.existsSync(own)) return own; } catch (e) { /* fall through */ }
  const root = process.env.PLAYWRIGHT_BROWSERS_PATH || path.join(process.env.HOME, '.cache/ms-playwright');
  const dirs = fs.existsSync(root) ? fs.readdirSync(root).filter(d => /^chromium-\d+$/.test(d)) : [];
  dirs.sort((a, b) => Number(b.split('-')[1]) - Number(a.split('-')[1]));
  for (const d of dirs) for (const sub of ['chrome-linux64', 'chrome-linux']) {
    const c = path.join(root, d, sub, 'chrome');
    if (fs.existsSync(c)) return c;
  }
  console.error('SMOKE FAIL: no Chromium found; run `node ' + NM + '/playwright-core/cli.js install chromium` or set RIVEN_CHROME');
  process.exit(2);
};
const CHROME = findChrome();
const url0 = process.argv[2];
const shots = process.argv[3] || '';
const sameLabel = (a, b) => a.trim().toLowerCase() === b.trim().toLowerCase();
const STEP_MS = +(process.env.SMOKE_STEP_MS || 60000);
if (!url0) { console.error('usage: web_smoke.js <url> [shot_dir]'); process.exit(2); }
const url = url0 + (url0.includes('?') ? '&' : '?') + 'smoke=1&t=' + Date.now();

(async () => {
  const b = await chromium.launch({ executablePath: CHROME,
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const ctx = await b.newContext({ viewport: { width: 915, height: 412 }, deviceScaleFactor: 2.625, isMobile: true, hasTouch: true,
    userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36' });
  const p = await ctx.newPage();
  const errors = [];
  const log = [];
  p.on('console', m => {
    const t = m.text();
    log.push(`[${m.type()}] ${t}`);
    if (m.type() === 'error' || /SCRIPT ERROR|^ERROR:|Parse Error/.test(t)) errors.push(t);
  });
  p.on('pageerror', e => errors.push('pageerror: ' + e.message));
  p.on('requestfailed', r => { if (!/favicon/.test(r.url())) errors.push('requestfailed: ' + r.url()); });
  let n = 0;
  const shot = async (name) => { if (shots) await p.screenshot({ path: `${shots}/${String(n++).padStart(2, '0')}_${name}.png` }); };
  const fail = async (why) => {
    await shot('FAIL');
    console.log(log.slice(-30).join('\n'));
    console.log('SMOKE FAIL: ' + why);
    await b.close();
    process.exit(1);
  };
  const state = () => p.evaluate(() => window.rivenSmoke || null);
  // window pixels -> CSS pixels (canvas may be scaled by devicePixelRatio)
  const toCss = (x, y) => p.evaluate(([x, y]) => {
    const c = document.querySelector('canvas'); const r = c.getBoundingClientRect();
    return [r.left + x * r.width / c.width, r.top + y * r.height / c.height];
  }, [x, y]);
  const waitFor = async (desc, pred) => {
    const t0 = Date.now();
    while (Date.now() - t0 < STEP_MS) {
      if (errors.length) await fail('console error while waiting for ' + desc + ': ' + errors[0]);
      const s = await state();
      if (s) { const r = pred(s); if (r) return r; }
      await p.waitForTimeout(250);
    }
    await fail('timeout waiting for ' + desc + ' (' + JSON.stringify(await state()).slice(0, 400) + ')');
  };
  const tapButton = async (label) => {
    const btn = await waitFor('button "' + label + '"', s => s.buttons.find(x => sameLabel(x.text, label)));
    const [cx, cy] = await toCss(btn.x, btn.y);
    await p.touchscreen.tap(cx, cy);
    await p.waitForTimeout(600);
  };
  const tapTouch = async (action) => {
    const t = await waitFor('touch button ' + action, s => s.touch.find(x => x.action === action));
    const [cx, cy] = await toCss(t.x, t.y);
    await p.touchscreen.tap(cx, cy);
    await p.waitForTimeout(600);
  };
  const t0 = Date.now();
  await p.goto(url, { waitUntil: 'load' });
  await waitFor('title', s => s.buttons.some(x => sameLabel(x.text, 'Play')));
  await shot('title');
  await tapButton('Play');
  await tapButton('New');
  await tapButton('Randomize');
  await shot('creator');
  await tapButton('Confirm');
  await tapButton('Play  >');
  await shot('worlds');
  await tapButton('Tuning');                              // World Creation: 40 px step buttons on two tabs
  await tapButton('step_biome_density_frost_plus');
  await shot('tuning');
  await tapButton('World');
  await tapButton('Create & Play');
  await waitFor('in game', s => s.ingame);
  await p.waitForTimeout(2000);
  await shot('ingame');
  await tapTouch('pause');
  await waitFor('pause menu open', s => s.menu_open);
  await shot('menu');
  await tapButton('Resume');
  await waitFor('pause menu closed', s => !s.menu_open);
  await tapTouch('pause');                                // step 6: the spellbook lives in the pause menu on touch
  await waitFor('pause menu open', s => s.menu_open);
  await tapButton('Spellbook (B)');
  await waitFor('spellbook open', s => s.book_open);
  await shot('spellbook');
  // Redesigned menu: change Comfort and tint through touch, verify instant cuts, then check persistence after reload.
  await tapButton('_close_btn');
  await waitFor('spellbook closed', s => !s.book_open);
  await tapTouch('pause');
  const normalMenu = await waitFor('pause menu for settings', s => (s.menu_open && s.ui) ? s : null);
  if (normalMenu.ui.comfort || !(normalMenu.ui.menu_anim_sec > 0)) await fail('expected default animated menu: ' + JSON.stringify(normalMenu.ui));
  await tapButton('SETTINGS & COMFORT');
  await tapButton('Reduced Motion / Comfort');
  await waitFor('Comfort enabled', s => s.ui && s.ui.comfort);
  await tapButton('THEME TINT');
  await tapButton('Aether Cyan');
  await waitFor('cyan tint', s => s.ui && s.ui.tint_preset === 'aether_cyan' && s.ui.accent === '6cc4f0');
  await tapButton('APPLY');
  await shot('theme_cyan');
  await tapButton('_close_btn');
  const cutClose = await waitFor('Comfort menu closed', s => (!s.menu_open && s.ui) ? s : null);
  if (cutClose.ui.menu_anim_sec !== 0) await fail('Comfort close was not instant: ' + JSON.stringify(cutClose.ui));
  await tapTouch('pause');
  const cutOpen = await waitFor('Comfort menu reopened', s => (s.menu_open && s.ui) ? s : null);
  if (cutOpen.ui.menu_anim_sec !== 0 || cutOpen.ui.menu_alpha !== 1) await fail('Comfort open was not instant: ' + JSON.stringify(cutOpen.ui));
  console.log('COMFORT PASS ' + JSON.stringify({normal: normalMenu.ui, close: cutClose.ui, open: cutOpen.ui}));
  await tapButton('RESUME');
  await waitFor('Comfort menu closed again', s => !s.menu_open);

  // beta: hiding the tab (phone app switch / tab close) autosaves, and the save survives a page reload
  await p.evaluate(() => {
    Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => 'hidden' });
    document.dispatchEvent(new Event('visibilitychange'));
  });
  await waitFor('autosave on tab hidden', s => s.last_save === 'hidden' && s.autosaves >= 1);
  await p.evaluate(() => { Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => 'visible' }); });
  await p.waitForTimeout(Number(process.env.SMOKE_SYNC_MS || 8000));   // let the IndexedDB sync land (the 2x build runs slower on software GL)
  if (errors.length) await fail('console error: ' + errors[0]);
  await p.reload({ waitUntil: 'load' });
  await waitFor('title after reload', s => s.buttons.some(x => sameLabel(x.text, 'Play')));
  const restored = await state();
  if (!restored.ui || restored.ui.tint_preset !== 'aether_cyan' || restored.ui.accent !== '6cc4f0' || !restored.ui.comfort) await fail('UI settings lost after reload: ' + JSON.stringify(restored.ui));
  console.log('PERSISTENCE PASS ' + JSON.stringify(restored.ui));
  await shot('title_after_reload');
  await tapButton('Play');
  await waitFor('saved character after reload', s => s.buttons.some(x => x.text.trim() === 'Rename'));
  await tapButton('Play  >');
  await waitFor('saved world after reload', s => s.buttons.some(x => x.text.includes('\n') && x.text.includes(' · ')));
  await shot('reload_saved');
  await p.waitForTimeout(1000);
  if (errors.length) await fail('console error: ' + errors[0]);
  console.log(`SMOKE PASS ${url0} in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
  await b.close();
})().catch(e => { console.log('SMOKE FAIL: ' + e.message); process.exit(1); });
