import { expect, test } from '@playwright/test';

// The emulator walk (24 Nov 2026) saw "Present 1" break inside its chip at the largest text. On the web the chip must
// stay one line at every width from 320 px, with text at 100% and 200%.
for (const size of ['100%', '200%']) {
  test(`Present 1 stays on one line in its chip (text ${size})`, async ({ page }) => {
    await page.goto('/?fake=1#/home');
    const broke: string[] = [];
    for (let width = 320; width <= 900; width += 10) {
      await page.setViewportSize({ width, height: 900 });
      const lines = await page.evaluate((size) => {
        let host = document.getElementById('chip-check');
        if (!host) {
          host = document.createElement('div');
          host.id = 'chip-check';
          (document.querySelector('.content') ?? document.body).prepend(host);
        }
        const side = (h: string) => `<div class="card rw-slot"><h3>${h}</h3><span class="rw-present"><span class="icon" data-icon="check" style="width:1em;height:1em;display:inline-block"></span>Present 1</span></div>`;
        host.innerHTML = `<article class="card stack"><div class="rw-pairs">${side('Out')}${side('Back')}</div></article>`;
        // Text at 200% as Chrome on Android sets it: the app sizes in px, so each element's own size doubles.
        const scale = size === '200%' ? 2 : 1;
        const els = [host, ...host.querySelectorAll<HTMLElement>('*')];
        const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
        els.forEach((el, i) => el.style.setProperty('font-size', `${sizes[i] * scale}px`, 'important'));
        return [...host.querySelectorAll('.rw-present')].map((chip) => {
          const range = document.createRange();
          range.selectNodeContents(chip.lastChild!);
          return new Set([...range.getClientRects()].filter((r) => r.width > 0).map((r) => Math.round(r.top))).size;
        });
      }, size);
      if (lines.some((n) => n > 1)) broke.push(`${width}px: ${lines.join(',')} lines`);
    }
    expect(broke, broke.join('; ')).toEqual([]);
  });
}
