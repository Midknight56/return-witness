import { test, expect } from '@playwright/test';
import { completeSetup } from './app-setup';

test('first open and the model screen work while Chrome is still checking', async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, 'LanguageModel', {
      value: {
        availability: () => new Promise(() => {}),
        create: () => new Promise(() => {}),
      },
    });
  });

  await page.goto('/', { waitUntil: 'domcontentloaded' });
  await expect(page.getByRole('heading', { name: 'Every part has its slot.', exact: true })).toBeVisible({ timeout: 1_500 });
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await completeSetup(page);
  await page.getByRole('button', { name: 'More', exact: true }).click();
  await page.getByText('On device model', { exact: true }).click();

  const screen = page.locator('[data-screen="S20"]');
  await expect(screen.getByText('Checking the on device model.', { exact: true })).toBeVisible();
  await expect(screen.getByRole('button', { name: 'Try it', exact: true })).toHaveCount(0);
  await expect(screen.getByRole('button', { name: 'Get the model', exact: true })).toHaveCount(0);
});

test('Check again shows checking until the new status arrives', async ({ page }) => {
  await page.addInitScript(() => {
    let first = true;
    Object.defineProperty(globalThis, 'LanguageModel', {
      value: {
        availability: () => {
          if (first) {
            first = false;
            return Promise.resolve('unavailable');
          }
          return new Promise(resolve => {
            window.addEventListener('model-ready', () => resolve('available'), { once: true });
          });
        },
      },
    });
  });
  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await completeSetup(page);
  await page.getByRole('button', { name: 'More', exact: true }).click();
  await page.getByText('On device model', { exact: true }).click();

  const screen = page.locator('[data-screen="S20"]');
  const tryIt = screen.getByRole('button', { name: 'Try it', exact: true });
  await screen.getByRole('button', { name: 'Check again', exact: true }).click();
  await expect(screen.getByText('Checking the on device model.', { exact: true })).toBeVisible();
  await expect(tryIt).toHaveCount(0);
  await page.evaluate(() => window.dispatchEvent(new Event('model-ready')));
  await expect(tryIt).toBeVisible();
});

test('the unavailable model shows its reason and status', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=unavailable#/model');
  const screen = page.locator('[data-screen="S20"]');
  await expect(screen).toContainText('No on device model here.');
  await expect(screen.locator('[data-state="model-missing"]')).toBeInViewport();
});

test('the available model can be checked on this device', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=available#/model');
  const screen = page.locator('[data-screen="S20"]');
  await expect(screen.locator('[data-state="model-missing"]')).toHaveCount(0);
  await screen.getByRole('button', { name: 'Try it' }).click();
  await expect(screen).toContainText('On this device');
});

// With no model, "Check again" checks again and then says so by the button, and a screen reader reads it out; before,
// the press showed nothing.
test('Check again with no model says it is still missing, read out to screen readers', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=unavailable#/model');
  const screen = page.locator('[data-screen="S20"]');
  const live = screen.locator('[data-live="gate-check"]');
  await expect(live).toHaveAttribute('role', 'status');
  await expect(live).toHaveText('');
  await screen.getByRole('button', { name: 'Check again', exact: true }).click();
  await expect(live).toHaveText('Still no on device model here. Type your notes yourself, or turn on Cloud help in More.');
  await expect(screen.locator('[data-line="still-none"]')).toBeVisible();
  await expect(screen.locator('[data-line="still-none"]')).toHaveText('Still no on device model here. Type your notes yourself, or turn on Cloud help in More.');
});
