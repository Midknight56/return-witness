// A phone model answered "1. **Circle**" and the screen showed the asterisks (Pixel, 25 Nov 2026). Every screen that
// shows a model's own words shows them as plain text: the marks go, the words stay.
import { expect, test, type Page } from '@playwright/test';

const click = (page: Page, name: string) => page.getByRole('button', { name, exact: true }).click();
const fake = (answer: string, hash: string) => `/?fake=1&seed=workspace&device=available&answer=${encodeURIComponent(answer)}#/${hash}`;

async function openRental(page: Page, answer: string) {
  await page.goto(`/?fake=1&device=available&answer=${encodeURIComponent(answer)}#/setup`);
  await page.getByRole('textbox', { name: 'Shop name' }).fill('Pine Camera');
  await click(page, 'Start');
  await click(page, 'New rental');
  await click(page, 'Open rental');
  await expect(page.getByRole('heading', { name: 'Check out' })).toBeVisible();
}

test('Try it shows the model answer without markdown marks', async ({ page }) => {
  await page.goto(fake('1. **Circle**\n2. *Square*', 'model'));
  await click(page, 'Try it');
  const shown = page.locator('[data-try] .pre-line');
  await expect(shown).toBeVisible();
  expect(await shown.textContent()).toBe('1. Circle\n2. Square');
});

test('a picture reading shows the model words without markdown marks', async ({ page }) => {
  await openRental(page, JSON.stringify({ object: '**Camera body**', label_text: '`AC-12`', marks: [{ text: '*Scratch on the grip*', kind: 'scratch' }] }));
  const picture = await page.screenshot();
  await page.locator('input[type="file"]').setInputFiles({ name: 'part.png', mimeType: 'image/png', buffer: picture });
  await expect(page.getByRole('textbox', { name: 'Words on the label' })).toHaveValue('AC-12');
  const screen = page.locator('[data-screen="S6"]');
  await expect(screen).toContainText('Camera body');
  await expect(screen).not.toContainText('Scratch on the grip');
  await expect(screen).not.toContainText(/[*`]/);
});

test('a closing with markdown leaves the basic summary', async ({ page }) => {
  await openRental(page, JSON.stringify({ body: '**Thank you for renting with us.**' }));
  const id = new URL(page.url()).hash.split('/').at(-1)!;
  await page.evaluate((path) => { location.hash = '#/' + path; }, 'packet/' + id);
  await click(page, 'Write summary');
  await click(page, 'Write on this device');
  const summary = page.locator('.rw-summary');
  await expect(summary).toContainText('Return summary for');
  await expect(page.getByText('The draft used words outside the return check. The packet has a basic summary.')).toBeVisible();
  await expect(summary).not.toContainText('Thank you for renting with us.');
});
