// Pictures for the redesign (24 Nov 2026), Android: each board screen beside the same screen from the Android picture test.
// Usage: node tools/ui_receipts_android.mjs <board file> <folder of app pictures>
//   the folder holds <nn>-<screen>-<row>.png from UiOverhaulPicturesTest (android/build/captures/ui-overhaul)
//   writes docs/receipts/ui-overhaul/android-<nn>-<screen>-<row>.png. Headless and muted.
import { mkdirSync, readFileSync, existsSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const root = resolve(import.meta.dirname, '..');
const { chromium } = createRequire(join(root, 'web', 'package.json'))('@playwright/test');
const [board, appDir] = [process.argv[2], process.argv[3] && resolve(process.argv[3])];
if (!board || !appDir) { console.error('usage: node tools/ui_receipts_android.mjs <board file> <folder of app pictures>'); process.exit(2); }
const out = join(root, 'docs/receipts/ui-overhaul');
mkdirSync(out, { recursive: true });

const ROWS = [
  { id: '390-light', scheme: 'light', w: 390, text: 1, board: 'light1' },
  { id: '390-dark', scheme: 'dark', w: 390, text: 1, board: 'dark1' },
  { id: '320-200-light', scheme: 'light', w: 320, text: 2, board: 'light2' },
  { id: '320-200-dark', scheme: 'dark', w: 320, text: 2, board: 'dark2' },
];
const SCREENS = [
  { n: '01', slug: 'check-out', label: '01 Check out' },
  { n: '02', slug: 'pair-board', label: '02 Pair board' },
  { n: '03', slug: 'missing-parts', label: '03 Missing parts' },
  { n: '04', slug: 'return-packet', label: '04 Return packet' },
];

const browser = await chromium.launch({ headless: true, args: ['--mute-audio'] });
try {
  const bp = await browser.newPage({ viewport: { width: 1800, height: 1200 } });
  await bp.goto(pathToFileURL(resolve(board)).href, { waitUntil: 'networkidle' });
  await bp.waitForTimeout(1500);
  for (const s of SCREENS) for (const row of ROWS) {
    const file = join(appDir, `${s.n}-${s.slug}-${row.id}.png`);
    if (!existsSync(file)) { console.log(`missing app picture ${file}`); continue; }
    const boardPng = await bp.locator(`[data-fit-row="${row.board}"] [data-screen-label="${s.label}"]`).screenshot();
    const img = (b) => `data:image/png;base64,${b.toString('base64')}`;
    const p = await browser.newPage({ viewport: { width: 1000, height: 1000 } });
    await p.setContent(`<body style="margin:0;padding:16px;background:#fff;font:14px system-ui;display:flex;gap:40px;align-items:flex-start;width:max-content">
      <div><div style="margin:0 0 8px">Board</div><img src="${img(boardPng)}" style="width:${row.w}px"></div>
      <div><div style="margin:0 0 8px">App (Return Witness Android, ${row.w} dp${row.text === 2 ? ', text 200%' : ''}, ${row.scheme})</div><img src="${img(readFileSync(file))}" style="width:${row.w}px"></div></body>`);
    await p.waitForFunction(() => [...document.images].every((i) => i.complete && i.naturalHeight > 0));
    const tall = await p.evaluate(() => document.documentElement.scrollHeight);
    await p.setViewportSize({ width: 1000, height: tall });
    const dest = join(out, `android-${s.n}-${s.slug}-${row.id}.png`);
    writeFileSync(dest, await p.screenshot({ fullPage: true }));
    await p.close();
    console.log(dest);
  }
  await bp.close();
} finally {
  await browser.close();
}
