import { describe, expect, it } from 'vitest';
import { checkF1, checkF2, checkF3, checkF4 } from './aiChecks';
import pictures from '../fixtures/ai/f1_pictures.json';
import notes from '../fixtures/ai/f2_notes.json';
import pairs from '../fixtures/ai/f3_pairs.json';
import kits from '../fixtures/ai/f4_kits.json';

const mark = { text: 'Small dent', kind: 'dent' } as const;
const change = { quote: mark.text, kind: mark.kind } as const;
const pair = { out: 'Clean', back: 'Small dent on the rim.' };

describe('Return Witness answer checks', () => {
  it('returns only a valid picture proposal', () => {
    const proposal = { object: 'Flat plate', label_text: '', marks: [mark] };
    expect(checkF1(proposal)).toEqual({ proposal });
    expect(checkF1({ ...proposal, marks: [mark, mark, mark, mark] })).toBeNull();
    expect(checkF1({ ...proposal, marks: [{ ...mark, kind: 'wear' }] })).toBeNull();
    expect(checkF1({ ...proposal, object: 'one two three four five six seven' })).toBeNull();
  });

  it('drops typed marks whose text was not copied from the note', () => {
    const answer = { marks: [
      { ...mark, part_label: 'Plate' },
      { ...mark, part_label: 'Plate', text: 'small dent' },
    ] };
    expect(checkF2(answer, 'Plate: ' + pair.back, ['Plate'])).toEqual({
      marks: [{ ...answer.marks[0], needs_pick: false }],
    });
  });

  it('sends an unmatched label from a non-device read to the person for a pick', () => {
    const answer = { marks: [{ ...mark, part_label: 'plate' }] };
    expect(checkF2(answer, pair.back, ['Plate'])).toEqual({
      marks: [{ ...answer.marks[0], needs_pick: true }],
    });
  });

  it.each([
    { name: 'uses the only part', labels: ['Camera body'], card: 'Camera body',
      quote: 'Small scratch', part: 'Camera body', pick: false },
    { name: 'uses the capture card for an unnamed part', labels: ['Camera body', 'Lens'], card: 'Lens',
      quote: 'Small scratch', part: 'Lens', pick: false },
    { name: 'asks with several parts and no capture card', labels: ['Camera body', 'Lens'],
      quote: 'Small scratch', part: 'Grip', pick: true },
    { name: 'asks when the quote names a different part', labels: ['Camera body', 'Lens'], card: 'Lens',
      quote: 'Small scratch on the Camera body', part: 'Grip', pick: true },
  ])('device note with an unknown label $name', ({ labels, card, quote, part, pick }) => {
    const reported = { part_label: 'Grip', text: quote, kind: 'scratch' };
    expect(checkF2({ marks: [reported] }, quote, labels, true, card)).toEqual({
      marks: [{ ...reported, part_label: part, needs_pick: pick }],
    });
  });

  it('drops quotes absent from the back note and starts accepted changes unsure', () => {
    const answer = { same: false, changes: [change, { quote: 'Clean', kind: 'other' }, { quote: '', kind: 'dent' }] };
    expect(checkF3(answer, pair.back)).toEqual({
      same: false,
      changes: [{ ...change, status: 'unsure' }],
    });
  });

  it('drops unknown parts and quotes from the wrong part in a kit comparison', () => {
    const outside = { part_id: 'unknown part', same: false, changes: [change] };
    const plate = { part_id: 'plate', same: false, changes: [change, { quote: 'Dusty', kind: 'dirt' }] };
    const kit = [
      { part_id: 'plate', out: [pair.out], back: [pair.back] },
      { part_id: 'cap', out: ['Clean'], back: ['Dusty'] },
    ];
    expect(checkF4({ parts: [outside, plate] }, kit, { parts: [] })).toEqual({
      parts: [{ part_id: 'plate', same: false, changes: [{ ...change, status: 'unsure' }] }],
    });
  });

  it('keeps the checked part answers when the cloud answer fails', () => {
    const fallback = { parts: [{
      part_id: 'plate',
      same: false,
      changes: [{ ...change, status: 'unsure' as const }],
    }] };
    expect(checkF4(null, [], fallback)).toBe(fallback);
  });

  it('keeps F3 changes for an omitted part and returns parts in kit order', () => {
    const kit = [
      { part_id: 'plate', out: ['Clean'], back: ['Small dent'] },
      { part_id: 'cap', out: ['Clean'], back: ['Dusty'] },
      { part_id: 'clip', out: ['Clean'], back: ['Clean'] },
    ];
    const cap = {
      part_id: 'cap',
      same: false,
      changes: [{ quote: 'Dusty', kind: 'dirt' as const, status: 'unsure' as const }],
    };
    const plate = { part_id: 'plate', same: false, changes: [change] };
    const clip = { part_id: 'clip', same: true, changes: [] };
    expect(checkF4({ parts: [clip, plate] }, kit, { parts: [cap] })).toEqual({
      parts: [{ ...plate, changes: [{ ...change, status: 'unsure' }] }, cap, clip],
    });
  });
});

describe('invented AI examples', () => {
  it.each(pictures.cases)('checks picture proposal: $name', ({ answer, valid }) => {
    expect(checkF1(answer)).toEqual(valid ? { proposal: answer } : null);
  });

  it.each(notes.cases)('checks typed note: $note', ({ answer, note, labels, expected }) => {
    expect(checkF2(answer, note, labels)).toEqual(expected);
  });

  it.each(pairs.cases)('checks part comparison: $back', ({ answer, out, back, expected }) => {
    expect(checkF3(answer, back, out)).toEqual(expected);
  });

  it.each(kits.cases)('checks kit comparison: $name', ({ answer, kit, fallback, expected }) => {
    expect(checkF4(answer, kit, fallback as Parameters<typeof checkF4>[2])).toEqual(expected);
  });
});

it('a recorded part comparison with a checked change is different', async () => {
  const { compare } = await import('../fixtures/ai/recorded_device_answers.json');
  expect(checkF3(compare, 'Small scratch by the grip')).toEqual({
    same: false, changes: [{ ...compare.changes[0], status: 'unsure' }],
  });
});
