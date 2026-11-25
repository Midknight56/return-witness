// With the app's condensed font, Workspace fits the full sheet at 200%.
// Narrow its title area so the app's own title exercises word fitting.
import { expect, test } from '@playwright/test';

test('a sheet title never splits a word at 320 px and 200% text', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1&seed=workspace#/more');
  await page.getByRole('button', { name: 'Workspace details', exact: true }).click();

  const title = page.locator('[role="dialog"] h2.head-title');
  await expect(title).toBeVisible();
  await expect(title).toHaveText('Workspace details');
  await title.evaluate(async (el) => {
    await document.fonts.ready;
    el.style.maxWidth = '190px';
    const size = parseFloat(getComputedStyle(el).fontSize);
    el.style.setProperty('font-size', `${size * 2}px`, 'important');
    window.dispatchEvent(new Event('resize'));
  });

  const splitWords = await title.evaluate((el) => {
    const node = el.firstChild!;
    const text = node.textContent ?? '';
    const split: string[] = [];
    for (const match of text.matchAll(/\S+/gu)) {
      const range = document.createRange();
      range.setStart(node, match.index!);
      range.setEnd(node, match.index! + match[0].length);
      if (new Set([...range.getClientRects()].map((rect) => Math.round(rect.top))).size > 1) split.push(match[0]);
    }
    return split;
  });

  expect(splitWords).toEqual([]);
});
