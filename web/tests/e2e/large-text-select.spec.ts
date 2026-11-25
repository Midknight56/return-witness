// At 200% text the chosen value of a drop down list reads whole (a person's walk of the live site, 25 Nov): at 320 px
// "Pick a country" and the kit's name ran under the arrow. A list too narrow for its value shows it in full under it.
import { expect, test, type Page } from '@playwright/test';

/** Each element's own text size doubled, as Android's largest text does to px sizes (as reach-320). */
async function largest(page: Page) {
  await page.evaluate(() => {
    const els = [...document.querySelectorAll('body *')] as HTMLElement[];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(250);
}

/** Each drop down on screen whose chosen words show whole nowhere: not in its box and not under it. */
const unread = (page: Page) => page.locator('select').evaluateAll((all) => (all as HTMLSelectElement[]).flatMap((el) => {
  if (!el.getClientRects().length) return [];
  const words = el.selectedOptions[0]?.text.trim() ?? '';
  const cs = getComputedStyle(el);
  const ctx = document.createElement('canvas').getContext('2d')!;
  ctx.font = `${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`;
  const room = el.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight);
  if (ctx.measureText(words).width <= room + 1) return [];
  const under = el.closest('.select-wrap')?.parentElement?.querySelector('[data-select-whole]') as HTMLElement | null;
  if (under && under.textContent === words && under.getClientRects().length && under.scrollWidth <= under.clientWidth + 1
    && under.getBoundingClientRect().right <= document.documentElement.clientWidth + 1) return [];
  return [`"${words}": ${Math.round(ctx.measureText(words).width)} px in ${Math.round(room)}`];
}));

for (const width of [320, 390]) {
  test(`the country list reads whole at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    await page.goto('/?fake=1&seed=workspace#/up?ask=1');
    const list = page.getByRole('combobox').first();
    await expect(list).toBeVisible();
    await largest(page);
    expect(await unread(page)).toEqual([]);
    // A long name too, and the line under the list goes when the words fit the box again.
    await list.selectOption({ label: 'United Kingdom' });
    await page.waitForTimeout(150);
    expect(await unread(page)).toEqual([]);
  });

  for (const screen of ['set up', 'new rental'] as const) {
    test(`the kit list on ${screen} reads whole at ${width} px`, async ({ page }) => {
      await page.setViewportSize({ width, height: 700 });
      await page.goto('/?fake=1');
      const main = (name: string) => page.getByRole('main').getByRole('button', { name, exact: true });
      await main('Next').click(); await main('Next').click(); await main('Start').click();
      if (screen === 'new rental') {
        await page.getByRole('textbox', { name: /^Shop name/ }).fill('Pine Camera');
        await main('Start').click();
        await main('New rental').click();
      }
      await expect(page.getByRole('combobox').first()).toBeVisible();
      await largest(page);
      expect(await unread(page)).toEqual([]);
    });
  }
}

test('a list that fits shows its words once', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 700 });
  await page.goto('/?fake=1&seed=workspace#/up?ask=1');
  await expect(page.getByRole('combobox').first()).toBeVisible();
  await expect(page.locator('[data-select-whole]')).toHaveCount(0);
});
