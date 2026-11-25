import { test, expect } from '@playwright/test';
import { readFileSync } from 'node:fs';

// What goes up shows the full text the app would send. Long kit references must wrap inside the box.
test('the text to be sent wraps a long word at 320 px and 200% text', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  const css = readFileSync(new URL('../../src/ui/tokens.css', import.meta.url), 'utf8');
  const reference = 'RW-' + 'a1b2c3d4e5'.repeat(12);
  await page.setContent(`<style>${css} html { font-size: 200%; }</style><main><pre class="quote payload" data-payload>Compare return notes for kit ${reference}.</pre></main>`);
  const box = page.locator('[data-payload]');
  const sizes = await box.evaluate((e) => ({ scroll: e.scrollWidth, client: e.clientWidth }));
  expect(sizes.scroll, `${sizes.scroll - sizes.client} px hidden sideways`).toBeLessThanOrEqual(sizes.client);
});
