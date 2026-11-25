import { test, expect } from '@playwright/test';

test('a wrapped sheet header keeps 12 px between rows at 320 px and 200% text', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  await page.goto('/?fake=1&seed=workspace#/more');
  await page.getByRole('button', { name: 'Workspace details', exact: true }).click();

  const sheet = page.getByRole('dialog', { name: 'Workspace details' });
  const row = sheet.locator('.sheet-row');
  const close = row.getByRole('button', { name: 'Close', exact: true });
  const chips = row.locator('.strip');
  await expect(close).toBeVisible();
  await expect(chips.getByText('Online', { exact: true })).toBeVisible();
  await expect(chips.getByText('Saved here', { exact: true })).toBeVisible();
  await row.evaluate(async (el) => {
    await document.fonts.ready;
    const elements = [...el.querySelectorAll<HTMLElement>('*')];
    const sizes = elements.map((item) => parseFloat(getComputedStyle(item).fontSize));
    elements.forEach((item, i) => {
      if (sizes[i]) item.style.setProperty('font-size', `${sizes[i] * 2}px`, 'important');
    });
  });

  const button = (await close.boundingBox())!;
  const strip = (await chips.boundingBox())!;
  expect(strip.y, 'status chips should wrap below Close').toBeGreaterThan(button.y);
  const gap = strip.y - (button.y + button.height);
  expect(gap, `wrapped row gap was ${gap}px`).toBeGreaterThanOrEqual(12);
});
