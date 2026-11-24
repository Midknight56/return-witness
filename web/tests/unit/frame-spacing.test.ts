/// <reference types="node" />
// Spacing of the shared frame, as the layout and a11y gates measure it in every app: content 8 px inside its control,
// controls 16 px from the screen's edge, 12 px between neighbours, and nothing that looks clickable without focus.
import { readFileSync } from 'node:fs';
import { expect, it } from 'vitest';

const css = readFileSync(new URL('../../src/ui/tokens.css', import.meta.url), 'utf8');
const escape = (text: string) => text.split('').map((c) => (/[\w-]/.test(c) ? c : '\\' + c)).join('');
const rule = (selector: string, from = css) => from.match(new RegExp('^\\s*' + escape(selector) + ' \\{([^}]*)\\}', 'm'))?.[1] ?? '';
const px = (decl: string) => decl.trim().split(/\s+/).map((v) => parseFloat(v));
const padding = (selector: string) => px(rule(selector).match(/padding:\s*([^;]+)/)?.[1] ?? '');
const desktop = css.slice(css.indexOf('@media (min-width: 900px) {'));

it('a chip keeps its icon 8 px from its left edge', () => {
  const p = padding('.chip');
  expect(p[3] ?? p[1] ?? p[0]).toBeGreaterThanOrEqual(8);
});

it('Back and Close keep their icon and word 8 px inside the button', () => {
  const p = padding('.head-back');
  expect(p[3] ?? p[1] ?? p[0]).toBeGreaterThanOrEqual(8);
  expect(p[1] ?? p[0]).toBeGreaterThanOrEqual(8);
});

it("a sheet's head row is not pulled toward the screen's top edge", () => {
  expect(rule('.sheet-row')).not.toMatch(/margin-top:\s*-/);
});

it('only the sync chip (a button) shows the hand pointer', () => {
  expect(rule('.chip-hit')).not.toMatch(/cursor:\s*pointer/);
  expect(rule('button.chip-hit')).toMatch(/cursor:\s*pointer/);
});

it('tabs in the desktop rail are 12 px apart', () => {
  expect(rule('.tabbar', desktop)).toMatch(/gap:\s*var\(--gap\)/);
});

it('rows in one list card keep their tap areas 12 px apart, the hairline in the gap', () => {
  const p = padding('.list-item');
  expect(p[0]).toBeGreaterThanOrEqual(6);
});

it('a row that is off has the off look of a button', () => {
  expect(rule('.list-row:disabled')).toMatch(/border-style:\s*dashed|outline:[^;]*dashed/);
  expect(rule('.list-row:disabled')).toMatch(/background:\s*var\(--raised\)/);
});

it('the pinned bar keeps 16 or more under its step, as the board pads it 12 16 34', () => {
  expect(rule('.bottom-action')).toMatch(/padding:\s*12px var\(--edge\) calc\(34px \+ env\(safe-area-inset-bottom\)\)/);
});
