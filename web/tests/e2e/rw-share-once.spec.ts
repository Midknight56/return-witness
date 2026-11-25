// The shared text holds the heading once: the code's heading and facts, then the model's summary without its own copy
// of the heading.
import { expect, test, type Page } from '@playwright/test';

const click = (page: Page, name: string) => page.getByRole('button', { name, exact: true }).click();

test('Share says the heading once, then the facts, then the model summary', async ({ page }) => {
  const answer = JSON.stringify({ body: 'Return summary for {{SHOP}} on {{DATE}}. Nothing else to note.' });
  await page.addInitScript(() => {
    Object.defineProperty(navigator, 'share', { configurable: true, value: async (data: { text: string }) => { (window as never as { __shared: string }).__shared = data.text; } });
  });
  await page.goto(`/?fake=1&device=available&answer=${encodeURIComponent(answer)}#/setup`);
  await page.getByRole('textbox', { name: 'Shop name' }).fill('Pine Camera');
  await click(page, 'Start');
  await click(page, 'New rental');
  await click(page, 'Open rental');
  await expect(page.getByRole('heading', { name: 'Check out' })).toBeVisible();
  const id = new URL(page.url()).hash.split('/').at(-1)!;
  await page.evaluate((path) => { location.hash = '#/' + path; }, 'packet/' + id);
  await click(page, 'Write summary');
  await click(page, 'Write on this device');
  await expect(page.locator('.rw-summary')).toContainText('Nothing else to note.');
  await click(page, 'Share');
  const shared = await page.waitForFunction(() => (window as never as { __shared?: string }).__shared).then((h) => h.jsonValue() as Promise<string>);
  expect(shared.split('Return summary for Pine Camera').length - 1).toBe(1);
  expect(shared.indexOf('Expected: ')).toBeGreaterThan(shared.indexOf('Return summary for'));
  expect(shared.indexOf('Nothing else to note.')).toBeGreaterThan(shared.indexOf('Expected: '));
});
