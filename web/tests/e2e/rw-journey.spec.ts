import { expect, test, type Page } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { measure } from './phone-layout.mjs';
import type fixture from '../../../shared/fixtures/returns/r01.json';

const { kit: { parts } } = JSON.parse(readFileSync(new URL('../../../shared/fixtures/returns/r01.json', import.meta.url), 'utf8')) as typeof fixture;
const click = (page: Page, name: string) => page.getByRole('button', { name, exact: true }).click();

async function setup(page: Page, query: string) {
  await page.goto('/?fake=1' + query + '#/setup');
  await expect(page.getByRole('heading', { name: 'Set up your shop' })).toBeVisible();
  await page.getByRole('textbox', { name: 'Shop name' }).fill('Pine Camera');
  await click(page, 'Start');
  await expect(page.getByText('Desk', { exact: true })).toBeVisible();
  await click(page, 'New rental');
  await click(page, 'Open rental');
  await expect(page.getByRole('heading', { name: 'Check out' })).toBeVisible();
}

async function capture(page: Page, back: boolean) {
  for (const part of parts) {
    await expect(page.getByText(part.label, { exact: true }).first()).toBeVisible();
    await click(page, 'Type');
    if (back && part.part_id === 'charger') await click(page, 'Missing');
    if (back && part.part_id === 'body') {
      await page.getByRole('textbox', { name: 'Note', exact: true }).fill('Small scratch by the grip');
      await page.getByRole('textbox', { name: 'Marks', exact: true }).fill('Small scratch by the grip');
    }
    await click(page, 'Confirm');
  }
}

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

test('checks out and returns eight parts with a missing charger and one unsure mark', async ({ page }, info) => {
  await setup(page, '&device=available');
  if (info.project.name === 'phone') expect(await measure(page)).toEqual([]);
  await capture(page, false);
  await sign(page, 'Staff');
  await sign(page, 'Renter');
  await click(page, 'Done');
  await click(page, 'Check back in');
  await capture(page, true);
  const pair = page.locator('[data-screen="S8"] .rw-pairs');
  await expect(pair).toBeVisible();
  const [out, back] = await pair.locator(':scope > .card').all();
  const outBounds = (await out!.boundingBox())!;
  const backBounds = (await back!.boundingBox())!;
  // The redesign sets Out and Back side by side as two slots (the README's Pair board), on the phone too.
  expect(backBounds.x).toBeGreaterThan(outBounds.x);
  expect(Math.abs(backBounds.y - outBounds.y)).toBeLessThan(2);
  // They stack at 320 wide with text at 200%, as the board draws it (the text is doubled as reach-320.mjs does).
  await page.setViewportSize({ width: 320, height: 568 });
  await page.evaluate(() => {
    const els = [...document.querySelectorAll('body *')];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) (el as HTMLElement).style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
  });
  const outBig = (await out!.boundingBox())!;
  const backBig = (await back!.boundingBox())!;
  expect(backBig.y).toBeGreaterThan(outBig.y + outBig.height - 1);
  await page.evaluate(() => document.querySelectorAll<HTMLElement>('body *').forEach((el) => el.style.removeProperty('font-size')));
  await page.setViewportSize({ width: 393, height: 851 });
  await click(page, 'Missing parts');
  await expect(page.getByText('Battery charger', { exact: true })).toBeVisible();
  await expect(page.getByText('1 missing', { exact: true })).toBeVisible();
  await click(page, 'Next');
  await expect(page.locator('[data-mark-status="unsure"]')).toHaveCount(1);
  await click(page, 'Next');
  await sign(page, 'Staff');
  await sign(page, 'Renter');
  await click(page, 'Close rental');
  await expect(page.getByRole('heading', { name: 'Return packet' })).toBeVisible();
  await expect(page.getByText('Open items', { exact: true })).toBeVisible();
  await expect(page.getByText('Small scratch by the grip').first()).toBeVisible();
  const rentalId = new URL(page.url()).hash.split('/').at(-1)!;
  const screens = ['home', 'kits', 'kit', 'out', 'back', 'pair', 'missing', 'marks', 'sign', 'packet', 'history'];
  for (const [index, screen] of screens.entries()) {
    const route = index >= 3 && index <= 9 ? screen + '/' + rentalId : screen;
    await page.evaluate((path) => { location.hash = '#/' + path; }, route);
    const rendered = page.locator(`main [data-screen="S${index + 3}"]`);
    await expect(rendered).toBeVisible();
    await expect(rendered).not.toContainText(/\b(?:charge|fee|blame)\b/i);
  }
});

test('keeps a blurred image offline and closes after the renter declines to sign', async ({ page }) => {
  await setup(page, '&device=unavailable&offline=1');
  await page.context().setOffline(true);
  await page.locator('input[type="file"]').first().setInputFiles({
    name: 'blur.png',
    mimeType: 'image/png',
    buffer: Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aAgwAAAAASUVORK5CYII=', 'base64'),
  });
  // Nothing here can read a picture, so nothing tried: the card says so, with typing offered.
  await expect(page.getByText('The on device model is not ready.').first()).toBeVisible();
  await expect(page.getByText('Could not read the picture. Type a note instead.')).toHaveCount(0);
  await click(page, 'Type');
  await page.getByRole('textbox', { name: 'Note', exact: true }).fill('Label unreadable in picture');
  await click(page, 'Confirm');
  await click(page, 'Sign at checkout');
  await sign(page, 'Staff');
  await click(page, 'Done');
  await click(page, 'Check back in');
  await expect(page.getByRole('img', { name: 'Out picture' })).toBeVisible();
  await click(page, 'Pair board');
  await click(page, 'Zoom');
  await expect(page.getByRole('dialog', { name: 'Zoom' }).getByRole('img', { name: 'Out' })).toBeVisible();
  await page.keyboard.press('Escape');
  await click(page, 'Back');
  await click(page, 'Sign at return');
  await sign(page, 'Staff');
  await click(page, 'Close rental');
  await expect(page.getByText('Get both signatures at each check or enter a reason.')).toBeVisible();
  await page.getByRole('textbox', { name: 'Why are you closing without all signatures?' }).fill('Renter declined to sign');
  await click(page, 'Close rental');
  await expect(page.getByText('Renter declined to sign', { exact: true })).toBeVisible();
  await expect(page.getByText('Open items', { exact: true })).toBeVisible();
});
