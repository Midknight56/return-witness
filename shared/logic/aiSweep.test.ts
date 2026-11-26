import { expect, it } from 'vitest';
import { checkF1, checkF2, checkF3, checkF4 } from './aiChecks';
import sweep from '../fixtures/ai/sweep_checks.json';

const labels = ['Camera body', 'Lens', 'Tripod', 'Bag'];

it.each(sweep.notes)('checks the part named in "$note"', ({ note, marks, picks }) => {
  expect(checkF2({ marks }, note, labels, true)?.marks).toEqual(
    marks.map((mark, index) => ({ ...mark, needs_pick: picks[index] })),
  );
});

it('requires exact part words for a non-device answer', () => {
  const { note, marks } = sweep.notes[5]!;
  expect(checkF2({ marks }, note, labels)?.marks[0]?.needs_pick).toBe(true);
});

it.each(sweep.comparisons)('compares "$out" with "$back" ($keep)', ({ out, back, answer, keep }) => {
  expect(checkF3(answer, back, out)).toEqual(keep === null ? null : {
    same: keep.length === 0,
    changes: keep.map(index => ({ ...answer.changes[index], status: 'unsure' })),
  });
});

it.each(sweep.pictures)('checks picture label "$answer.label_text"', ({ answer, object, label }) => {
  expect(checkF1(answer)?.proposal).toEqual({ ...answer, object, label_text: label });
});

it('does not show spelling corrections as damage in cloud kit comparisons', () => {
  const { out, back, answer } = sweep.comparisons[1]!;
  const part_id = 'stand';
  expect(checkF4({ parts: [{ part_id, ...answer }] }, [{ part_id, out: [out], back: [back] }], { parts: [] }))
    .toEqual({ parts: [{ part_id, same: true, changes: [] }] });
});
