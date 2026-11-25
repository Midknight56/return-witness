import { test, type Page } from '@playwright/test';
import type { app } from '../../src/app/core';

type TestWindow = Window & { __shell: typeof app };

async function doubleText(page: Page, narrowTitle = false) {
  await page.evaluate(async (narrowTitle) => {
    await document.fonts.ready;
    const elements = [...document.querySelectorAll<HTMLElement>('body, body *')];
    const sizes = elements.map((el) => parseFloat(getComputedStyle(el).fontSize));
    elements.forEach((el, i) => {
      if (Number.isFinite(sizes[i])) el.style.setProperty('font-size', `${sizes[i] * 2}px`, 'important');
    });
    if (narrowTitle) {
      // Match sheet-title-fit.spec.ts so the title has to fit a long word.
      document.querySelector<HTMLElement>('[role="dialog"] h2.head-title')?.style.setProperty('max-width', '190px');
    }
    window.dispatchEvent(new Event('resize'));
  }, narrowTitle);
}

test('What goes up sheet picture at 320 px and 200% text', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone');
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1&seed=workspace&consent=yes#/home');
  await page.locator('[data-screen="S3"]').waitFor();
  await page.waitForFunction(() => {
    const { state } = (window as TestWindow).__shell;
    return state.freshFetch && state.consent.cloud_help_on;
  });
  await page.evaluate(() => {
    const a = (window as TestWindow).__shell;
    const desc = a.hybrid.router.describe('f4_compare_kit', { prompt: 'Compare the return notes for this kit.' });
    void a.hybrid.preview.confirm(desc);
  });
  await page.locator('[data-preview] [data-payload]').waitFor({ state: 'attached' });
  await doubleText(page);
  await page.screenshot({
    path: '../docs/receipts/ui-overhaul/shell-port/web-what-goes-up-320-200.png',
    fullPage: true,
  });
});

test('Workspace details sheet picture at 320 px and 200% text', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone');
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1&seed=workspace#/more');
  await page.getByRole('button', { name: 'Workspace details', exact: true }).click();
  await page.getByRole('dialog', { name: 'Workspace details' }).locator('h2.head-title').waitFor();
  await doubleText(page, true);
  await page.screenshot({
    path: '../docs/receipts/ui-overhaul/shell-port/web-long-title-320-200.png',
    fullPage: true,
  });
});
