// After both checkout signatures the next step is Check back in, so it is the one filled button.
import { expect, test, type Page } from '@playwright/test';

const click = (page: Page, name: string) => page.getByRole('button', { name, exact: true }).click();

async function sign(page: Page, party: string) {
  const section = page.getByRole('group', { name: party, exact: true });
  await section.getByRole('button', { name: 'Draw signature' }).click();
  const canvas = section.locator('canvas');
  await canvas.scrollIntoViewIfNeeded();
  const bounds = (await canvas.boundingBox())!;
  await page.mouse.move(bounds.x + 20, bounds.y + 20);
  await page.mouse.down();
  await page.mouse.move(bounds.x + 60, bounds.y + 45, { steps: 4 });
  await page.mouse.up();
  await section.getByRole('button', { name: 'Done', exact: true }).click();
  await expect(section.getByRole('img', { name: party, exact: true })).toBeVisible();
}

test('the filled button is the next step: Sign before both signatures, Check back in after', async ({ page }) => {
  await page.goto('/?fake=1&device=unavailable#/setup');
  await page.getByRole('textbox', { name: 'Shop name' }).fill('Pine Camera');
  await click(page, 'Start');
  await click(page, 'New rental');
  await click(page, 'Open rental');
  const next = page.getByRole('button', { name: 'Check back in', exact: true });
  const signing = page.getByRole('button', { name: 'Sign at checkout', exact: true });
  await expect(signing).toHaveClass(/\bmain\b/);
  await expect(next).not.toHaveClass(/\bmain\b/);
  await signing.click();
  await sign(page, 'Staff');
  await sign(page, 'Renter');
  await click(page, 'Done');
  await expect(next).toHaveClass(/\bmain\b/);
  await expect(signing).not.toHaveClass(/\bmain\b/);
});
