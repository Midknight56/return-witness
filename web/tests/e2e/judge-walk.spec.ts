import { expect, test, type Page } from '@playwright/test';
import { resolve } from 'node:path';
import example from '../../../shared/fixtures/returns/r01.json' with { type: 'json' };
import pictures from '../../../shared/fixtures/ai/f1_pictures.json' with { type: 'json' };

const { kit, expected } = example;
const scratch = 'Small scratch by the grip';
const pictureReading = pictures.cases.find(({ name }) => name === 'Plain plate')!.answer;
// Small sample image of a mount plate for the file picker.
const platePicture = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAJAAAABgCAIAAAB9tmz2AAACrklEQVR42u2cv2rCQBzHz5CxrnUvYii6dBPBBxC0S3Dp5At0Ln2E' +
  'vkOHLnUpXWyhDyBIHqBFLMXd2T5Ah4NQjIl/cpfcnZ/P4JBAOO6T3903F3OV58cHAfbg0QUIA4QBwhAGCAOEIQwQBghDGCAME' +
  'IYwQBggDGFgCr6qC40nEb2Z5Oa6bZwwVO3sHIXafFW2vhcL9CRpBIHsJVXOKnn+hCNtbaiq1Wp4Wq1WSW1KnHnY0sFGP8he' +
  'UjJ3ePpaiTODYn2yvLCV7UxVkXnUll11xoOzYKUDhAUrHXaNMxuxG2Hid73OeYWzajXNVjSb5rx4u9NNc5az5WnNjpkvlpf' +
  'BxakMiUpsCSGi2bTEoDRfLI2rsJ03Wom2Ymdb60xHywkd1nN0kfku9cLry9PGkXA4IiWaa+vz6yd50DFn9qXEtMJK2pIH5d' +
  'n9telOicxhIs3WzlNUWAlZa+tIGPP2/jHo92Sd7VlkpMQybcW/8dhIhZmIlCQZ9HsMiXbYckyVOylRrS1SIrVFStQ5aZES' +
  'NRIOR61m/X9hpdlqNetuLHlYPySGw9H93W12YTljy505TDpLs8UcZlZKlNWz9SH6iNoyPCW68xwWDke8XrEsaynRQ0oEh' +
  'CEMSIlrS+cS1hKBlKgTUiIgDGHCki+9252uqqtlfA+BMOOcWWrLyrVEJc74PqzMXTCYw8B1Yad8yxfcMx7DlF1Dt8fUYt' +
  'dE6xEH7IpF/tH7No4nUSMIkrvu4Uyk78N3FZyTEkmJh2yOKm8cKKa88lZY7AxtGaoU2lKw0iEnM0otG1W21CxNyTpjq+' +
  'aDVB29e5Fv4E0ERaTEPBtenRqmbA6GswJ6yTOqNdgq4cEZZ1p7xtfXsjy7AqKqhDfOlBpvnAFhCAOEAcIQBggDhCEMEAY' +
  'IQxggDBCGMEAYHMYfaNgYHSPvCi4AAAAASUVORK5CYII=',
  'base64',
);
// Back and Close sit in the header of the redesign frame (a Back that goes Home reads Home), outside main.
const inHeader = new Set(['Back', 'Close', 'Home']);
const button = (page: Page, name: string) => (inHeader.has(name)
  ? page.locator('header.topbar').getByRole('button', { name, exact: true })
  : page.getByRole('main').getByRole('button', { name, exact: true }));
const heading = (page: Page, name: string) => page.getByRole('heading', { name, exact: true });
const field = (page: Page, name: string) => page.getByRole('textbox', { name, exact: true });
const words = (page: Page, text: string) => page.getByText(text, { exact: true });

async function sign(page: Page, party: string) {
  const group = page.getByRole('group', { name: party, exact: true });
  await group.getByRole('button', { name: 'Draw signature', exact: true }).click();
  const pad = group.getByRole('img', { name: 'Draw signature', exact: true });
  await pad.scrollIntoViewIfNeeded();
  const bounds = (await pad.boundingBox())!;
  // A looping stroke, so the saved picture reads as a signature; each party's is a little different.
  const loops = party === 'Staff' ? 5.5 : 4.5;
  const at = (t: number) => ({
    x: bounds.x + bounds.width * (0.18 + 0.64 * t + 0.05 * Math.sin(2 * Math.PI * loops * t)),
    y: bounds.y + bounds.height * (0.52 - (0.26 - 0.16 * t) * Math.cos(2 * Math.PI * loops * t)),
  });
  await page.mouse.move(at(0).x, at(0).y);
  await page.mouse.down();
  for (let i = 1; i <= 90; i++) await page.mouse.move(at(i / 90).x, at(i / 90).y);
  await page.mouse.up();
  await group.getByRole('button', { name: 'Done', exact: true }).click();
  await expect(group.getByRole('img', { name: party, exact: true })).toBeVisible();
}

test('a judge can follow the web walk from the tour to More', async ({ page }, info) => {
  test.setTimeout(120_000);
  // JUDGE_WALK_OFFLINE=1 walks with the network cut after setup, for the offline gallery pictures (phone only).
  const offline = process.env.JUDGE_WALK_OFFLINE === '1';
  test.skip(offline && info.project.name !== 'phone', 'offline pictures are phone only');
  const step = (n: number, title: string, action: (picture: () => Promise<Buffer>) => Promise<void>) =>
    test.step(`${n}. ${title}`, () => action(() => page.screenshot({
      path: resolve('..', 'docs', 'judge-walk', offline ? 'offline' : info.project.name, `step-${n}.png`),
      fullPage: false,
      animations: 'disabled',
    })));
  const press = (name: string) => button(page, name).click();
  const check = (name: string) => expect(heading(page, name)).toBeVisible();
  const plate = kit.parts.find(({ part_id }) => part_id === 'plate')!;
  const charger = expected.missing[0]!;
  const missing = `${charger.missing} missing`;

  // Add the fixture answer to the test build's model factory before the app imports it.
  await page.route(/\/assets\/demoBackend-[^/]+\.js$/, async route => {
    const original = new URL(route.request().url());
    original.searchParams.set('original', '1');
    // The phone's picture prompt names no part, so the answer is matched on its first words.
    const script = { match: 'Describe what is in the picture', steps: [{ text: JSON.stringify(pictureReading) }] };
    await route.fulfill({
      contentType: 'text/javascript',
      body: `
        import { createDemoBackend as originalFactory } from ${JSON.stringify(original.href)};
        export { demoLanguageModel } from ${JSON.stringify(original.href)};
        export function createDemoBackend(options) {
          const demo = originalFactory(options);
          demo.scripts.push(${JSON.stringify(script)});
          return demo;
        }
      `,
    });
  });
  await page.goto('/?fake=1&device=available');

  await step(1, 'Take the tour', async picture => {
    await check('Every part has its slot.');
    await press('Next');
    await check('Works with poor signal.');
    await press('Next');
    await check('One packet you both sign.');
    await picture();
  });
  await step(2, 'Set up your shop', async picture => {
    await press('Start');
    await check('Set up your shop');
    await page.getByRole('textbox', { name: /^Shop name\b/ }).fill('Pine Camera');
    await page.getByLabel('Starter kit', { exact: true }).selectOption({ label: kit.name });
    await picture();
    await press('Start');
    await check('Desk');
    if (offline) {
      await page.context().setOffline(true);
      await expect(page.getByText('Offline', { exact: true }).first()).toBeVisible();
    }
  });
  await step(3, 'Check the eight parts', async picture => {
    await press('Kits');
    await press(kit.name);
    await check('Edit kit');
    const parts = page.getByLabel('Part label', { exact: true });
    await expect(parts).toHaveCount(expected.counts.expected);
    for (const [i, part] of kit.parts.entries()) await expect(parts.nth(i)).toHaveValue(part.label);
    await picture();
    await press('Cancel');
    await check('Kits');
    await press('Back');
  });
  await step(4, 'Open a rental and check out the kit', async picture => {
    await press('New rental');
    await press('Open rental');
    await check('Check out');
    for (const part of kit.parts) {
      await check(part.label);
      if (part === plate) {
        const [chooser] = await Promise.all([page.waitForEvent('filechooser'), press('Camera')]);
        await chooser.setFiles({
          name: 'plate.png',
          mimeType: 'image/png',
          buffer: platePicture,
        });
        await expect(words(page, 'Check the details before you confirm.')).toBeVisible();
        await expect(words(page, `Part ${pictureReading.object}`)).toBeVisible();
        await expect(words(page, 'On this device')).toBeVisible();
      }
      await press('Type');
      if (part === plate) {
        await field(page, 'Note').fill(pictureReading.object);
        await heading(page, 'Check out').scrollIntoViewIfNeeded();
        await picture();
      }
      await press('Confirm');
    }
  });
  await step(5, 'Sign at checkout', async picture => {
    await check('Sign at checkout');
    await sign(page, 'Staff');
    await sign(page, 'Renter');
    await expect(words(page, 'Both signed')).toBeVisible();
    await heading(page, 'Sign off').scrollIntoViewIfNeeded();
    await picture();
    await press('Done');
  });
  await step(6, 'Check back in', async picture => {
    await press('Check back in');
    await check('Check back in');
    for (const part of kit.parts) {
      await check(part.label);
      if (part === plate) await expect(page.getByRole('img', { name: 'Out picture', exact: true })).toBeVisible();
      await press('Type');
      if (part.part_id === charger.part_id) await press('Missing');
      if (part.part_id === example.marks[0]!.part_id) {
        await field(page, 'Note').fill(scratch);
        await field(page, 'Marks').fill(scratch);
        await field(page, 'Marks').scrollIntoViewIfNeeded();
        await picture();
      }
      await press('Confirm');
    }
  });
  await step(7, 'See the pair board', async picture => {
    await check('Pair board');
    const pair = page.getByRole('article').filter({ has: heading(page, kit.parts[0]!.label) });
    await expect(pair).toBeVisible();
    await expect(button(page, 'Previous')).toBeDisabled();
    await expect(pair.getByRole('heading', { name: 'Out', exact: true })).toBeVisible();
    await expect(pair.getByRole('heading', { name: 'Back', exact: true })).toBeVisible();
    await expect(pair.getByText(scratch, { exact: true })).toBeVisible();
    await heading(page, 'Pair board').scrollIntoViewIfNeeded();
    await picture();
    for (const part of kit.parts.slice(1)) {
      await press('Next');
      await check(part.label);
    }
    await expect(button(page, 'Next')).toBeDisabled();
  });
  await step(8, 'Check the missing list', async picture => {
    await press('Missing parts');
    await check('Missing parts');
    await expect(words(page, charger.label)).toBeVisible();
    await expect(words(page, missing)).toBeVisible();
    await words(page, missing).scrollIntoViewIfNeeded();
    await picture();
  });
  await step(9, 'Review the unsure mark', async picture => {
    await press('Next');
    await check('Review marks');
    await expect(words(page, scratch)).toBeVisible();
    await expect(page.getByRole('button', { name: 'Unsure', exact: true, pressed: true })).toHaveCount(expected.unsure_mark_ids.length);
    await picture();
  });
  await step(10, 'Sign at return', async picture => {
    await press('Next');
    await check('Sign at return');
    await sign(page, 'Staff');
    await sign(page, 'Renter');
    await expect(words(page, 'Both signed')).toBeVisible();
    await heading(page, 'Sign off').scrollIntoViewIfNeeded();
    await picture();
  });
  await step(11, 'Close and read the packet', async picture => {
    await press('Close rental');
    await check('Return packet');
    await expect(page.locator('article .rw-cardhead h3')).toHaveText(kit.parts.map(({ label }) => label));
    const openItems = page.locator('article section').filter({ has: heading(page, 'Open items') });
    await expect(openItems).toContainText(charger.label);
    await expect(openItems).toContainText(scratch);
    await openItems.scrollIntoViewIfNeeded();
    await picture();
  });
  await step(12, 'Find the rental in History', async picture => {
    await press('Home');
    await press('History');
    await check('History');
    await check('Closed rentals');
    await expect(words(page, kit.name)).toBeVisible();
    await picture();
  });
  await step(13, 'Look through More', async picture => {
    await page.getByRole('button', { name: 'More', exact: true }).click();
    await expect(page.getByRole('switch', { name: 'Cloud help', exact: true })).not.toBeChecked();
    await press('What goes up');
    await check('What goes up');
    await press('Back');
    await press('Ledger');
    await check('Ledger');
    await press('Back');
    await press('Delete my data');
    await expect(page.getByRole('dialog', { name: 'Delete your data', exact: true })).toBeVisible();
    await picture();
  });
});
