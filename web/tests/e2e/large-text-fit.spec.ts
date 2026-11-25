// Faults seen on an app's live site with text at 200% (25 Nov 2026): on a 390 px phone the counts in a two column grid
// lay on their words and column labels ran into each other; on a 320 px phone the cloud model names on More were cut off
// to the side. Model names stay whole and their type steps down until the longest fits; a two column grid goes to one
// column when its words need the room.
import { expect, test, type Page } from '@playwright/test';

async function bigText(page: Page) {
  await page.evaluate(() => {
    const els = [...document.querySelectorAll<HTMLElement>('body *')];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(300);
}

/** Cells of a two column grid whose words run past the cell, or lie on another part of it. */
const crowded = (page: Page) => page.evaluate(() => {
  const out: string[] = [];
  for (const cell of document.querySelectorAll<HTMLElement>('main .two > *')) {
    const box = cell.getBoundingClientRect();
    const words: Array<{ text: string; rect: DOMRect; node: Node }> = [];
    const walker = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode() as Text | null; node; node = walker.nextNode() as Text | null) {
      for (const m of node.data.matchAll(/\S+/gu)) {
        const range = document.createRange();
        range.setStart(node, m.index!); range.setEnd(node, m.index! + m[0].length);
        for (const rect of range.getClientRects()) words.push({ text: m[0], rect, node });
      }
    }
    for (const w of words) if (w.rect.right > box.right + 0.5) out.push(`"${w.text}" runs past its cell`);
    for (const a of words) for (const b of words) if (a.node !== b.node && a.text < b.text
      && a.rect.left < b.rect.right - 1 && b.rect.left < a.rect.right - 1 && a.rect.top < b.rect.bottom - 4 && b.rect.top < a.rect.bottom - 4) out.push(`"${a.text}" lies on "${b.text}"`);
  }
  return [...new Set(out)];
});

test.beforeEach(({}, info) => test.skip(info.project.name !== 'phone', 'Phone sizes are set here.'));

for (const width of [320, 390]) {
  test(`at ${width} px with large text the cloud model names show whole`, async ({ page }) => {
    await page.setViewportSize({ width, height: 700 });
    await page.goto('/?fake=1&seed=workspace#/more');
    const models = page.locator('.model-list');
    await expect(models).toBeVisible();
    await bigText(page);
    // A name's own span has no size of its own in the styles, so it follows the list, as with a phone's large text.
    await models.evaluate((el) => {
      el.querySelectorAll<HTMLElement>('.whole-word').forEach((w) => w.style.removeProperty('font-size'));
      window.dispatchEvent(new Event('resize'));
    });
    await page.waitForTimeout(200);
    const hidden = await models.evaluate((el) => {
      const range = document.createRange();
      range.selectNodeContents(el);
      const card = el.closest('.card')!.getBoundingClientRect();
      return Math.max(el.scrollWidth - el.clientWidth, Math.round(range.getBoundingClientRect().right - card.right));
    });
    expect(hidden, 'px of the model names out of sight').toBeLessThanOrEqual(1);
    // And no name is broken in two.
    // The lines of the letters, not of the name's box: a name in a box of its own can break inside it.
    expect(await models.evaluate((el) => [...el.querySelectorAll('.whole-word')].filter((w) => {
      const range = document.createRange();
      range.selectNodeContents(w);
      return new Set([...range.getClientRects()].filter((r) => r.width > 0).map((r) => Math.round(r.top))).size > 1;
    }).map((w) => w.textContent))).toEqual([]);
    await expect(models.locator('.whole-word')).not.toHaveCount(0);
    await models.evaluate((el) => el.scrollIntoView({ block: 'center' }));
    await models.locator('xpath=ancestor::*[contains(@class, "card")][1]').screenshot({ path: `test-results/large-text-fit/models-${width}.png` });
  });
}

// The shell draws no two column grid of its own; an app's Home counts and Import labels do. This plants one the way
// they are built (a count over its label in each cell) on a shell page.
test('at 390 px with large text a two column grid keeps its words apart', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/?fake=1&seed=workspace#/home');
  await expect(page.locator('main')).toBeVisible();
  await page.evaluate(() => {
    const grid = document.createElement('div');
    grid.className = 'two';
    for (const [count, label] of [['128', 'Reimbursements'], ['3', 'Unknowns']]) {
      const cell = document.createElement('div');
      cell.className = 'card';
      cell.innerHTML = `<strong>${count}</strong><div>${label}</div>`;
      grid.append(cell);
    }
    document.querySelector('main')!.prepend(grid);
  });
  await bigText(page);
  expect(await crowded(page)).toEqual([]);
  await page.locator('main .two').screenshot({ path: 'test-results/large-text-fit/two-390.png' });
});
