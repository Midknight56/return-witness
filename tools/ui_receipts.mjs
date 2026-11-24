// Pictures for the redesign (24 Nov 2026): each board screen beside the same screen of the real web app.
// Rows: 390 light, 390 dark, 320 with text at 200% light and dark (the text is doubled as reach-320.mjs does).
// Usage: node tools/ui_receipts.mjs <board file>   writes docs/receipts/ui-overhaul/<nn>-<screen>-<row>.png
// Headless and muted. Builds the e2e build (fake model), starts its own preview server on a free port, and stops it.
import { execSync, spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const root = resolve(import.meta.dirname, '..');
const web = join(root, 'web');
const { chromium } = createRequire(join(web, 'package.json'))('@playwright/test');
const board = process.argv[2];
if (!board) { console.error('usage: node tools/ui_receipts.mjs <board file>'); process.exit(2); }
const out = join(root, 'docs/receipts/ui-overhaul');
mkdirSync(out, { recursive: true });

const ROWS = [
  { id: '390-light', scheme: 'light', w: 390, h: 844, text: 1, board: 'light1' },
  { id: '390-dark', scheme: 'dark', w: 390, h: 844, text: 1, board: 'dark1' },
  { id: '320-200-light', scheme: 'light', w: 320, h: 568, text: 2, board: 'light2' },
  { id: '320-200-dark', scheme: 'dark', w: 320, h: 568, text: 2, board: 'dark2' },
];
const SCREENS = [
  { n: '01', slug: 'check-out', label: '01 Check out' },
  { n: '02', slug: 'pair-board', label: '02 Pair board' },
  { n: '03', slug: 'missing-parts', label: '03 Missing parts' },
  { n: '04', slug: 'return-packet', label: '04 Return packet' },
];

function freePort() {
  return new Promise((done) => { const s = createServer(); s.listen(0, '127.0.0.1', () => { const { port } = s.address(); s.close(() => done(port)); }); });
}

function bigText(scale) {
  const els = [...document.querySelectorAll('body *')];
  const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
  els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i] * scale}px`, 'important'); });
}

execSync('npx vite build --mode e2e --outDir dist-e2e', { cwd: web, stdio: 'inherit' });
const port = await freePort();
const server = spawn(process.execPath, [join(web, 'node_modules/vite/bin/vite.js'), 'preview', '--mode', 'e2e', '--outDir', 'dist-e2e', '--strictPort', '--host', '127.0.0.1', '--port', String(port)], { cwd: web, stdio: 'ignore', windowsHide: true });
const base = `http://127.0.0.1:${port}`;
const browser = await chromium.launch({ headless: true, args: ['--mute-audio'] });
try {
  for (let i = 0; i < 50; i++) { try { await fetch(base); break; } catch { await new Promise((r) => setTimeout(r, 200)); } }

  // Board pictures: each row is a section named light1, dark1 (390) and light2, dark2 (320, text at 200%).
  const boardShots = {};
  const bp = await browser.newPage({ viewport: { width: 1800, height: 1200 } });
  await bp.goto(pathToFileURL(resolve(board)).href, { waitUntil: 'networkidle' });
  await bp.waitForTimeout(1500);
  for (const s of SCREENS) {
    for (const row of ROWS) {
      boardShots[`${s.slug}-${row.id}`] = await bp.locator(`[data-fit-row="${row.board}"] [data-screen-label="${s.label}"]`).screenshot();
    }
  }
  await bp.close();

  // A part photo for the check out screen: a grey plate on a bench, drawn here.
  const photoPage = await browser.newPage({ viewport: { width: 640, height: 400 } });
  await photoPage.setContent('<body style="margin:0"><div style="width:640px;height:400px;background:linear-gradient(160deg,#c9b89a,#8f7d63);display:flex;align-items:center;justify-content:center"><div style="width:360px;height:220px;border-radius:18px;background:linear-gradient(135deg,#d7dcdf,#7f888d);box-shadow:0 18px 30px rgba(0,0,0,.35)"></div></div></body>');
  const PHOTO = await photoPage.screenshot();
  await photoPage.close();

  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 1, serviceWorkers: 'block' });
  const page = await ctx.newPage();
  // The fixture reading for the mount plate, added to the test build's model before the app imports it (as judge-walk.spec.ts does).
  const reading = { object: 'Flat plate', label_text: '', marks: [] };
  await page.route(/\/assets\/demoBackend-[^/]+\.js$/, async (route) => {
    const original = new URL(route.request().url());
    original.searchParams.set('original', '1');
    const script = { match: JSON.stringify({ part_label: 'Mount plate' }), steps: [{ text: JSON.stringify(reading) }] };
    await route.fulfill({ contentType: 'text/javascript', body: `
      import { createDemoBackend as originalFactory } from ${JSON.stringify(original.href)};
      export { demoLanguageModel } from ${JSON.stringify(original.href)};
      export function createDemoBackend(options) { const demo = originalFactory(options); demo.scripts.push(${JSON.stringify(script)}); return demo; }` });
  });
  const click = (name) => page.getByRole('button', { name, exact: true }).click();
  async function sign(party) {
    const section = page.getByRole('group', { name: party, exact: true });
    await section.getByRole('button', { name: 'Draw signature' }).click();
    const canvas = section.locator('canvas');
    await canvas.scrollIntoViewIfNeeded();
    const b = await canvas.boundingBox();
    await page.mouse.move(b.x + 20, b.y + 20); await page.mouse.down();
    await page.mouse.move(b.x + 60, b.y + 45, { steps: 4 }); await page.mouse.up();
    await section.getByRole('button', { name: 'Done', exact: true }).click();
    await section.getByRole('img', { name: party, exact: true }).waitFor();
  }
  async function shoot(s, prepare = async () => {}) {
    for (const row of ROWS) {
      await page.setViewportSize({ width: row.w, height: row.h });
      await page.emulateMedia({ colorScheme: row.scheme });
      if (row.text !== 1) await page.evaluate(bigText, row.text);
      await page.evaluate(() => window.scrollTo(0, 0));
      await page.waitForTimeout(300);
      // The whole screen in one picture, as the board draws it: the window grows to the page, so the pinned bar sits at its foot.
      const tall = await page.evaluate(() => document.documentElement.scrollHeight);
      if (tall > row.h) { await page.setViewportSize({ width: row.w, height: tall }); await page.waitForTimeout(300); }
      const app = await page.screenshot();
      await compose(`${s.n}-${s.slug}-${row.id}`, boardShots[`${s.slug}-${row.id}`], app, row);
      if (row.text !== 1) { await page.setViewportSize({ width: 390, height: 844 }); await page.reload(); await page.waitForTimeout(800); await prepare(); }
    }
    await page.setViewportSize({ width: 390, height: 844 });
    await page.emulateMedia({ colorScheme: 'light' });
  }

  await page.goto(base + '/?fake=1&device=available#/setup');
  await page.getByRole('textbox', { name: 'Shop name' }).fill('Pine Camera');
  await click('Start');
  await click('New rental');
  await click('Open rental');
  // 01: the board shows Mount plate (part 7 of 8) with the picture read.
  const plate = async () => {
    await page.getByText('Camera body', { exact: true }).first().waitFor();
    for (let i = 0; i < 6; i++) await click('Next');
    await page.locator('input[type="file"]').first().setInputFiles({ name: 'plate.png', mimeType: 'image/png', buffer: PHOTO });
    await page.getByText('Flat plate', { exact: true }).waitFor();
  };
  await plate();
  await shoot(SCREENS[0], plate);
  await page.reload();
  for (let i = 0; i < 8; i++) {
    await click('Type');
    await click('Confirm');
  }
  await sign('Staff');
  await sign('Renter');
  await click('Done');
  await click('Check back in');
  const labels = ['Camera body', 'Short lens', 'Battery charger', 'Lens cap', 'Carry strap', 'Lens hood', 'Mount plate', 'Foam case'];
  for (const label of labels) {
    await page.getByText(label, { exact: true }).first().waitFor();
    await click('Type');
    if (label === 'Battery charger') await click('Missing');
    if (label === 'Camera body') await page.getByRole('textbox', { name: 'Note', exact: true }).fill('Small scratch by the grip');
    await click('Confirm');
  }
  await page.locator('[data-screen="S8"]').waitFor();
  // The board shows Camera body, the part with the note: step back to it.
  const prev = page.getByRole('button', { name: 'Previous', exact: true });
  for (let i = 0; i < 8 && await prev.isEnabled(); i++) await prev.click();
  await page.getByText('Camera body', { exact: true }).first().waitFor();
  await shoot(SCREENS[1]);
  await click('Missing parts');
  await page.locator('[data-screen="S9"]').waitFor();
  await shoot(SCREENS[2]);
  await click('Next');
  await click('Next');
  await sign('Staff');
  await sign('Renter');
  await click('Close rental');
  await page.locator('[data-screen="S12"]').waitFor();
  await shoot(SCREENS[3]);
} catch (error) {
  const pages = browser.contexts().flatMap((c) => c.pages());
  if (pages.at(-1) && process.env.RW_DEBUG_SHOT) await pages.at(-1).screenshot({ path: process.env.RW_DEBUG_SHOT, fullPage: true });
  throw error;
} finally {
  await browser.close();
  server.kill();
}

async function compose(name, boardPng, appPng, row) {
  const p = await browser.newPage({ viewport: { width: 1000, height: 1000 } });
  const img = (b) => `data:image/png;base64,${b.toString('base64')}`;
  await p.setContent(`<body style="margin:0;padding:16px;background:#fff;font:14px system-ui;display:flex;gap:40px;align-items:flex-start;width:max-content">
    <div><div style="margin:0 0 8px">Board</div><img src="${img(boardPng)}" style="width:${row.w}px"></div>
    <div><div style="margin:0 0 8px">App (Return Witness web, ${row.w} pt${row.text === 2 ? ', text 200%' : ''}, ${row.scheme})</div><img src="${img(appPng)}" style="width:${row.w}px"></div></body>`);
  // Wait for both pictures, then grow the window to the page so the whole screen, pinned bar included, is in the file.
  await p.waitForFunction(() => [...document.images].every((i) => i.complete && i.naturalHeight > 0));
  const tall = await p.evaluate(() => document.documentElement.scrollHeight);
  await p.setViewportSize({ width: 1000, height: tall });
  const file = join(out, `${name}.png`);
  writeFileSync(file, await p.screenshot({ fullPage: true }));
  await p.close();
  console.log(file);
}
