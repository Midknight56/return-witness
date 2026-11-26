import { expect, it } from 'vitest';
import { checkF5 } from './packetSlots';
import packets from '../fixtures/ai/f5_facts.json';
import type { PacketFacts } from './cloudBody';

const facts = {
  counts: { expected: 12, out: 12, back: 11 },
  missing: [{ label: 'Cap', missing: 1 }],
  marks: [{ text: 'Rim dent', status: 'unsure' as const }],
};
const values = { SHOP: 'Desk 9', DATE: '2026-11-23' };

it('fills both slots locally and permits numbers from the facts', () => {
  expect(checkF5({ body: '{{SHOP}} on {{DATE}}. Back: 11.' }, facts, values)).toEqual({
    body: 'Desk 9 on 2026-11-23. Back: 11.',
    source: 'model',
  });
});

it('uses the built in packet when the answer contains a stray number', () => {
  const result = checkF5({ body: '{{SHOP}} on {{DATE}}. Back: 13.' }, facts, values);
  expect(result).toMatchObject({ source: 'builtin', reason: 'number' });
  expect(result.body).toContain('11');
  expect(result.body).not.toContain('13');
});

it('uses the built in packet when a slot cannot be filled', () => {
  const result = checkF5({ body: '{{SHOP}} on {{DATE}}. {{EXTRA}}' }, facts, values);
  expect(result).toMatchObject({ source: 'builtin', reason: 'slots' });
  expect(result.body).toContain(values.SHOP);
  expect(result.body).toContain(values.DATE);
  expect(result.body).not.toContain('{{');
});

it('fills repeated slots and refuses a slot with no local value', () => {
  const answer = { body: '{{SHOP}} on {{DATE}}. Checked at {{SHOP}}.' };
  expect(checkF5(answer, facts, values)).toMatchObject({ source: 'model' });
  expect(checkF5(answer, facts, { SHOP: values.SHOP })).toMatchObject({ source: 'builtin', reason: 'slots' });
});

it.each(packets.cases)('checks packet draft: $name', ({ answer, source, reason, body }) => {
  const result = checkF5(answer, packets.facts as PacketFacts, packets.slots);
  expect(result).toMatchObject(reason ? { source, reason } : { source, body });
});

it.each(packets.returnCases.flatMap(({ facts, slots, cases }) =>
  // Only the rows that expect a body have one.
  cases.map(row => ({ ...row, facts, slots, body: 'body' in row ? row.body : undefined })),
))('checks starter kit draft: $name', ({ answer, facts, slots, source, reason, body }) => {
  const result = checkF5(answer, facts as PacketFacts, slots);
  const details = JSON.stringify({ facts, slots, draft: answer.body, result });
  if (source === 'model' && result.source !== 'model') console.error(details);
  expect(result, details).toMatchObject(reason ? { source, reason } : body ? { source, body } : { source });
});

// A sentence that repeats a mark may name only the mark's own part: the model put a mark on the missing part.
it.each(packets.markCases.flatMap(({ facts, slots, cases }) => cases.map((row) => ({ ...row, facts, slots }))))(
  'keeps a mark with its own part: $name', ({ answer, facts, slots, source, ...row }) => {
    const reason = 'reason' in row ? row.reason : undefined;
    expect(checkF5(answer, facts as PacketFacts, slots)).toMatchObject(reason ? { source, reason } : { source });
  },
);
