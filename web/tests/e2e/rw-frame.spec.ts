import { expect, test } from '@playwright/test';

test.use({ serviceWorkers: 'block' });

// A screen opened straight from its link (a reload, a saved link) still shows its Back in the header, not the app name.
// The rental screens draw after the saved data loads, so their head comes after the header has drawn.
test('a fresh load of a rental screen shows its Back in the header', async ({ page }) => {
  await page.goto('/?fake=1#/setup');
  await page.getByRole('textbox', { name: 'Shop name' }).fill('Pine Camera');
  await page.getByRole('button', { name: 'Start', exact: true }).click();
  await page.getByRole('button', { name: 'New rental', exact: true }).click();
  await page.getByRole('button', { name: 'Open rental', exact: true }).click();
  await expect(page.locator('header.topbar [data-head-back]')).toHaveText('Home');
  await page.reload();
  await expect(page.locator('[data-screen="S6"]')).toBeVisible();
  await expect(page.locator('header.topbar [data-head-back]')).toHaveText('Home');
});
