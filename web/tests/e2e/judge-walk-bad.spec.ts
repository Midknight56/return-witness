import { expect, test } from '@playwright/test';
import example from '../../../shared/fixtures/returns/r01.json' with { type: 'json' };

test('a judge can keep a typed note offline and close with a reason', async ({ page }) => {
  // Back is in the header of the redesign frame, outside main.
  const click = (name: string) => (name === 'Back' ? page.locator('header.topbar') : page.getByRole('main')).getByRole('button', { name, exact: true }).click();
  const field = (name: string) => page.getByRole('textbox', { name, exact: true });
  const words = (value: string) => page.getByText(value, { exact: true });
  const note = 'Label unreadable in picture';
  const reason = 'Renter declined to sign';
  const signStaff = async () => {
    const staff = page.getByRole('group', { name: 'Staff', exact: true });
    await staff.getByRole('button', { name: 'Draw signature', exact: true }).click();
    const pad = staff.getByRole('img', { name: 'Draw signature', exact: true });
    await pad.press('Space');
    await pad.press('ArrowRight');
    await pad.press('ArrowDown');
    await pad.press('Space');
    await staff.getByRole('button', { name: 'Done', exact: true }).click();
    await expect(words('Waiting for the other signature')).toBeVisible();
  };
  const { kit, expected } = example;
  const charger = expected.missing[0]!;
  await page.goto('/?fake=1&device=unavailable&offline=1');
  await expect(page.getByRole('heading', { name: 'Every part has its slot.', exact: true })).toBeVisible();
  await page.context().setOffline(true);
  await click('Skip');
  await page.getByRole('textbox', { name: /^Shop name\b/ }).fill('Pine Camera');
  await page.getByLabel('Starter kit', { exact: true }).selectOption({ label: kit.name });
  await click('Start');
  await click('New rental');
  await click('Open rental');
  await expect(page.getByRole('banner').getByText('Offline', { exact: true })).toBeVisible();

  const [chooser] = await Promise.all([page.waitForEvent('filechooser'), click('Camera')]);
  await chooser.setFiles({
    name: 'blur.png',
    mimeType: 'image/png',
    buffer: Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aAgwAAAAASUVORK5CYII=', 'base64'),
  });
  // Nothing here can read a picture, so nothing tried: the card says so, with typing offered.
  await expect(words('The on device model is not ready.').first()).toBeVisible();
  await expect(words('Could not read the picture. Type a note instead.')).toHaveCount(0);
  await expect(words('Check the details before you confirm.')).toHaveCount(0);
  await expect(field('Words on the label')).toHaveValue('');
  await click('Type');
  await field('Note').fill(note);
  await click('Confirm');
  await click('Sign at checkout');
  await signStaff();
  await click('Done');
  await click('Check back in');
  await expect(page.getByRole('img', { name: 'Out picture', exact: true })).toBeVisible();
  await click('Pair board');
  await expect(words(note)).toBeVisible();
  await click('Back');
  await click('Sign at return');
  await signStaff();

  await click('Close rental');
  await expect(words('Get both signatures at each check or enter a reason.')).toBeVisible();
  await field('Why are you closing without all signatures?').fill(reason);
  await click('Close rental');
  await expect(page.getByRole('heading', { name: 'Return packet', exact: true })).toBeVisible();
  await expect(words(reason)).toBeVisible();
  const openItems = page.locator('article section').filter({
    has: page.getByRole('heading', { name: 'Open items', exact: true }),
  });
  await expect(openItems).toContainText(charger.label);
  await expect(openItems).toContainText(`${charger.missing} missing`);
});
