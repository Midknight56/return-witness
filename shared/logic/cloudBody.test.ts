import { expect, it } from 'vitest';
import fields from '../tables/device_only.json';
import { cloudBody } from './cloudBody';

const privateFields = Object.fromEntries([...fields, 'signature_extra', 'photo', 'image_data']
  .map(field => [field, `private-${field}`]));

it('sends only part ids and confirmed notes for a whole kit', () => {
  const part = { part_id: 'plate', out: ['Clean'], back: ['Small dent'] };
  const input = { ...privateFields, parts: [{ ...privateFields, ...part }] };
  const sent = cloudBody('F4', input);
  expect(sent).toEqual({ parts: [part] });
  for (const field of Object.keys(privateFields)) {
    expect(JSON.stringify(sent)).not.toContain(field);
  }
});

it('sends only packet facts, even when local fields are nested in facts', () => {
  const counts = { expected: 3, out: 3, back: 2 };
  const missing = { label: 'Cap', missing: 1 };
  const mark = { text: 'Rim dent', status: 'unsure' as const };
  const input = {
    ...privateFields,
    counts: { ...privateFields, ...counts },
    missing: [{ ...privateFields, ...missing }],
    marks: [{ ...privateFields, ...mark }],
  };
  const sent = cloudBody('F5', input);
  expect(sent).toEqual({ counts, missing: [missing], marks: [mark] });
  for (const field of Object.keys(privateFields)) {
    expect(JSON.stringify(sent)).not.toContain(field);
  }
});

it('requires explicit yes before including the iPhone picture', () => {
  const input = { ...privateFields, part_label: 'Plate', image: 'sample-image' };
  expect(() => cloudBody('F1', input)).toThrow();
  expect(() => cloudBody('F1', { ...input, consent: false })).toThrow();
  expect(cloudBody('F1', { ...input, consent: true })).toEqual({
    part_label: input.part_label,
    image: input.image,
  });
});
