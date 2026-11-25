// Three points the lead raised after looking at the web screens (24 Nov 2026):
// 1. Home puts New rental on its own full width row, then Kits and History as a pair, as the board and the iPhone do.
// 2. Kit editor and Setup are task screens: their next step is pinned (BottomAction) and the tab bar goes.
// 3. A long mono name (the cloud model list on More, the model in What goes up) wraps at 320 wide with text at 200%:
//    nothing cut at the card edge and no inner scroll box.
import { expect, test, type Page } from '@playwright/test';
import { completeSetup } from './app-setup';

test.use({ serviceWorkers: 'block' });

async function bigText(page: Page, scale: number) {
  await page.evaluate((k) => {
    const els = [...document.querySelectorAll('body *')];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) (el as HTMLElement).style.setProperty('font-size', `${sizes[i]! * k}px`, 'important'); });
  }, scale);
}

test('home: New rental has its own full width row, Kits and History share the next one', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/?fake=1#/setup');
  await completeSetup(page);
  const home = page.locator('[data-screen="S3"]');
  const box = async (name: string) => (await home.getByRole('button', { name, exact: true }).boundingBox())!;
  const [rental, kits, history] = [await box('New rental'), await box('Kits'), await box('History')];
  expect(rental.height).toBeLessThan(60); // one line, not two
  expect(rental.width).toBeGreaterThan(kits.width * 1.7);
  expect(kits.y).toBeGreaterThan(rental.y + rental.height - 1);
  expect(Math.abs(kits.y - history.y)).toBeLessThan(2);
  expect(history.x).toBeGreaterThan(kits.x);
});

test('kit editor and setup pin their next step and drop the tab bar', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/?fake=1#/setup');
  const bar = page.locator('[data-bottom-action]');
  await expect(bar.getByRole('button', { name: 'Start', exact: true })).toBeVisible();
  await expect(page.getByRole('navigation', { name: 'Tabs' })).toBeHidden();
  await completeSetup(page);
  await page.goto('/?fake=1#/kit');
  await expect(page.locator('[data-screen]').first()).toBeVisible();
  await expect(bar.getByRole('button', { name: 'Save kit', exact: true })).toBeVisible();
  await expect(bar.getByRole('button', { name: 'Cancel', exact: true })).toBeVisible();
  await expect(page.getByRole('navigation', { name: 'Tabs' })).toBeHidden();
});

// An element that scrolls inside the page, or whose words pass its own right edge.
const cut = (page: Page) => page.evaluate(() => {
  const out: string[] = [];
  for (const el of document.querySelectorAll<HTMLElement>('main *')) {
    const s = getComputedStyle(el);
    if (['auto', 'scroll'].includes(s.overflowX) && el.scrollWidth > el.clientWidth + 1) out.push(`scrolls: ${el.className} "${(el.textContent ?? '').slice(0, 40)}"`);
    if (el.matches('.mono, .mono *') && el.scrollWidth > el.clientWidth + 1) out.push(`cut: ${el.className} "${(el.textContent ?? '').slice(0, 40)}"`);
    // A parent can clip what its child pushes past the screen: no word may end beyond the screen's right edge.
    if (el.matches('.whole-word') && s.visibility !== 'hidden' && !el.closest('.table-measure') && el.getBoundingClientRect().right > window.innerWidth) out.push(`past the screen: "${(el.textContent ?? '').slice(0, 40)}"`);
  }
  return out;
});

// Kit fix 16: each model name stays whole and the list's type steps down until the longest fits (it used to wrap).
test('more: the cloud model names fit at 320 wide with text at 200%, no scroll box', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1#/setup');
  await completeSetup(page);
  await page.goto('/?fake=1#/more');
  await expect(page.locator('.model-list')).toBeVisible();
  await bigText(page, 2);
  // A name's own span has no size of its own in the styles, so it follows the list, as with a phone's large text.
  await page.locator('.model-list').evaluate((el) => {
    el.querySelectorAll<HTMLElement>('.whole-word').forEach((w) => w.style.removeProperty('font-size'));
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(200);
  expect(await cut(page)).toEqual([]);
});

test('what goes up: a long model name wraps at 320 wide with text at 200%', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1#/setup');
  await completeSetup(page);
  await page.evaluate(async () => {
    const shell = (window as unknown as { __shell: { hybrid: { ledger: { record(e: object): Promise<void> } } } }).__shell;
    await shell.hybrid.ledger.record({ feature: 'model_test', source: 'cloud', ok: true, modelName: 'preview-text-model-version', bytesUp: 123456789 });
    location.hash = '#/up';
  });
  await expect(page.locator('[data-up-log] :is(td, dd):has-text("preview-text-model-version"):visible').first()).toBeVisible();
  await bigText(page, 2);
  expect(await cut(page)).toEqual([]);
});
