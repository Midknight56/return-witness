import { readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join, relative } from 'node:path';
import { expect, it } from 'vitest';
import fixture from '@shared/fixtures/returns/r02.json';
import type { Mark } from '@shared/logic/records';
import { createMark } from '@shared/logic/marks';
import { MarkRow } from '../../src/screens/S10Marks';

it('starts unsure and changes only when a review button is pressed', () => {
  const { status: _ignored, ...fields } = fixture.marks[0]! as Mark;
  const mark = createMark(fields);
  let next = mark;
  const row = MarkRow({ mark, onSet: (value) => { next = value; } });
  expect(mark.status).toBe('unsure');
  expect(JSON.stringify(row)).toContain('Unsure');
  const findButton = (node: unknown, label: string): { onClick: () => void } | undefined => {
    if (Array.isArray(node)) return node.map((child) => findButton(child, label)).find(Boolean);
    const props = (node as { props?: { onClick?: () => void; children?: unknown } } | null)?.props;
    if (!props) return;
    if (props.children === label && props.onClick) return { onClick: props.onClick };
    return findButton(props.children, label);
  };
  expect(next.status).toBe('unsure');
  findButton(row, 'Known')!.onClick();
  expect(next.status).toBe('known');
  findButton(row, 'New')!.onClick();
  expect(next.status).toBe('new');
});

it('has one status setter, in the review screen', () => {
  const src = fileURLToPath(new URL('../../src', import.meta.url));
  const hits = readdirSync(src, { recursive: true }).map(String)
    .filter((path) => /\.tsx?$/.test(path))
    .filter((path) => /\bsetMarkStatus\b|\bstatus\s*:\s*['"](?:new|known)['"]/.test(readFileSync(join(src, path), 'utf8')))
    .map((path) => relative(src, join(src, path)).replaceAll('\\', '/'));
  expect(hits).toEqual(['screens/S10Marks.tsx']);
});
