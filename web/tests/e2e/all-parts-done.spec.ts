// With every part of a check recorded, the check screen says so. Before, after both signatures and Done, Check out
// showed only Previous above the pinned buttons.
import { expect, test } from '@playwright/test';
import kit from '../../../shared/fixtures/returns/r01.json' with { type: 'json' };

test('a check with every part recorded says Confirmed', async ({ page }) => {
  await page.goto('/?fake=1');
  const main = (name: string) => page.getByRole('main').getByRole('button', { name, exact: true });
  const done = page.locator('[data-screen] [data-all-confirmed]');
  await main('Next').click(); await main('Next').click(); await main('Start').click();
  await page.getByRole('textbox', { name: /^Shop name/ }).fill('Pine Camera');
  await page.getByLabel('Starter kit', { exact: true }).selectOption({ label: kit.kit.name });
  await main('Start').click();
  await main('New rental').click();
  await main('Open rental').click();
  for (const [i, part] of kit.kit.parts.entries()) {
    await expect(page.getByRole('heading', { name: part.label, exact: true })).toBeVisible();
    // Nothing says it while a part is still open.
    if (i === kit.kit.parts.length - 1) await expect(done).toHaveCount(0);
    await main('Type').click(); await main('Confirm').click();
  }
  for (const party of ['Staff', 'Renter']) {
    const group = page.getByRole('group', { name: party, exact: true });
    await group.getByRole('button', { name: 'Draw signature', exact: true }).click();
    const pad = group.getByRole('img', { name: 'Draw signature', exact: true });
    await pad.scrollIntoViewIfNeeded();
    const b = (await pad.boundingBox())!;
    await page.mouse.move(b.x + b.width * 0.2, b.y + b.height * 0.6); await page.mouse.down();
    for (let k = 1; k <= 30; k++) await page.mouse.move(b.x + b.width * (0.2 + 0.6 * k / 30), b.y + b.height * (0.5 + 0.2 * Math.sin(k / 3)));
    await page.mouse.up();
    await group.getByRole('button', { name: 'Done', exact: true }).click();
    await expect(group.getByRole('img', { name: party, exact: true })).toBeVisible();
  }
  await main('Done').click();
  await expect(page.getByRole('heading', { name: 'Check out', exact: true })).toBeVisible();
  await expect(done).toHaveText('Confirmed');
  // Previous still opens the last part, and the words go with the open part.
  await main('Previous').click();
  await expect(page.getByRole('heading', { name: kit.kit.parts.at(-1)!.label, exact: true })).toBeVisible();
  await expect(done).toHaveCount(0);
});
