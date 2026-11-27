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

it.each(sweep.device_notes)('checks device mark "$note"', ({ note, keep, scratch_kind, device_kind }) => {
  const mark = { part_label: labels[0]!, text: note, kind: scratch_kind ? 'scratch' : 'other' };
  const answer = { marks: [mark] };
  expect(checkF2(answer, note, labels, true, mark.part_label)?.marks)
    .toEqual(keep ? [{ ...mark, kind: device_kind ?? scratch_kind ?? mark.kind, needs_pick: false }] : []);
  expect(checkF2(answer, note, labels)?.marks[0]?.kind).toBe(mark.kind);
});

it.each(sweep.device_comparisons)('checks device comparison "$out" to "$back" ($quote)', ({
  out, back, quote = back, kind, same = kind === null,
}) => {
  const change = { quote, kind: 'scratch' };
  const answer = { same: false, changes: [change] };
  expect(checkF3(answer, back, out, true)).toEqual({
    same, changes: kind === null ? [] : [{ quote, kind, status: 'unsure' }],
  });
  expect(checkF3(answer, back, out)).toEqual({ same: false, changes: [{ ...change, status: 'unsure' }] });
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
