import { expect, it } from 'vitest';
import { checkF2, checkF3 } from './aiChecks';

function compare(note: string, quote: string, kind = 'other', device = true) {
  return checkF3({ same: false, changes: [{ quote, kind }] }, note, '', device)?.changes;
}

function noteMarks(note: string, text: string, kind = 'other', device = true) {
  return checkF2({ marks: [{ part_label: 'Ring', text, kind }] }, note, ['Ring'], device)?.marks;
}

it('drops a leading and from a device comparison and names the damage', () => {
  const answer = { same: false, changes: [{ quote: 'and dent', kind: 'other' }] };
  expect(checkF3(answer, 'scratch and dent', 'scratch', true)).toEqual({
    same: false, changes: [{ quote: 'dent', kind: 'dent', status: 'unsure' }],
  });
  expect(compare('scratch AnD Dent', 'AnD Dent')).toEqual([
    { quote: 'Dent', kind: 'dent', status: 'unsure' },
  ]);
});

it('drops a leading and from a device note mark', () => {
  expect(noteMarks('Ring has a scratch AND Dented rim', 'AND Dented rim')).toEqual([
    { part_label: 'Ring', text: 'Dented rim', kind: 'dent', needs_pick: false },
  ]);
});

it.each([
  ['dent', 'dent'], ['dents', 'dent'], ['dented', 'dent'],
  ['crack', 'crack'], ['cracks', 'crack'], ['cracked', 'crack'],
  ['scratch', 'scratch'], ['scratches', 'scratch'], ['scratched', 'scratch'],
  ['missing', 'missing_piece'],
  ['dirt', 'dirt'], ['dirty', 'dirt'], ['stain', 'dirt'], ['stained', 'dirt'], ['sand', 'dirt'],
  ['scratch and dent', 'other'],
  ['it was a smudge', 'other'], ['chip 8 mm on filter ring', 'other'], ['❌ broken', 'other'],
  ['brandy and sandstone', 'other'],
])('checks the kind of a device quote %s', (quote, kind) => {
  expect(compare(quote, quote)).toEqual([{ quote, kind, status: 'unsure' }]);
  expect(noteMarks(`Ring: ${quote}`, quote)).toEqual([
    { part_label: 'Ring', text: quote, kind, needs_pick: false },
  ]);
});

it('keeps explicit device kinds and still rejects a scratch kind without a scratch word', () => {
  expect(compare('and dent', 'and dent', 'crack')).toEqual([
    { quote: 'dent', kind: 'crack', status: 'unsure' },
  ]);
  expect(compare('dented rim', 'dented rim', 'scratch')).toEqual([
    { quote: 'dented rim', kind: 'other', status: 'unsure' },
  ]);
  expect(noteMarks('Ring has a dented rim', 'dented rim', 'scratch')).toEqual([
    { part_label: 'Ring', text: 'dented rim', kind: 'other', needs_pick: false },
  ]);
});

it('still requires the original quote in the note and leaves cloud quotes alone', () => {
  expect(compare('dent', 'and dent')).toEqual([]);
  expect(noteMarks('Ring has a dent', 'and dent')).toEqual([]);
  expect(compare('and dent', 'and dent', 'other', false)).toEqual([
    { quote: 'and dent', kind: 'other', status: 'unsure' },
  ]);
  expect(noteMarks('Ring has a scratch and dent', 'and dent', 'other', false)).toEqual([
    { part_label: 'Ring', text: 'and dent', kind: 'other', needs_pick: false },
  ]);
});
