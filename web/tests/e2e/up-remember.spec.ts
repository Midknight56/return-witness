import { test, expect } from '@playwright/test';
import type { app } from '../../src/app/core';

type TestWindow = Window & { __shell: typeof app };

// Return Witness asks each time before sending kit notes.
test('the sheet shows no Do not ask again for a feature the app does not allow', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&consent=yes#/home');
  await expect(page.locator('[data-screen="S3"]')).toBeVisible();
  await page.waitForFunction(() => {
    const { state } = (window as TestWindow).__shell;
    return state.freshFetch && state.consent.cloud_help_on;
  });
  await page.evaluate(() => {
    const a = (window as TestWindow).__shell;
    const desc = a.hybrid.router.describe('f4_compare_kit', { prompt: 'Compare the return notes for this kit.' });
    void a.hybrid.preview.confirm(desc);
  });
  const sheet = page.locator('[data-preview]');
  await expect(sheet).toBeVisible();
  await expect(sheet.getByText('Compare kit notes', { exact: true })).toBeVisible();
  await expect(sheet.locator('[data-payload]')).toHaveText('Compare the return notes for this kit.');
  await expect(sheet.getByRole('checkbox', { name: 'Do not ask again for this kind of text' })).toHaveCount(0);
});
