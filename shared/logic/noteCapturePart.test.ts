import { expect, it } from 'vitest';
import fixture from '../fixtures/ai/note_capture_part.json';
import { checkF2 } from './aiChecks';

it.each(fixture.cases)('checks "$note" for $marks.0.part_label on the Camera body card', ({ note, marks, picks }) => {
  expect(checkF2({ marks }, note, fixture.labels, true, fixture.onScreen)?.marks).toEqual(
    marks.map((mark, index) => ({ ...mark, needs_pick: picks[index] })),
  );
});
