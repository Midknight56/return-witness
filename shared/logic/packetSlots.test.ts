import { expect, it } from 'vitest';
import { checkF5 } from './packetSlots';
import packets from '../fixtures/ai/f5_facts.json';
import type { PacketFacts } from './cloudBody';

it.each([
  'Thank you for renting with us. Thank you.',
  'Thank you for renting with us!',
  'Thank you for renting with 8.',
  'Thank you from {{SHOP}}.',
  'Thank you [today].',
  'Thank you from Pine Camera.',
  'Thank you for renting with us from your return kit today today today.',
  '**Thank you for renting with us.**',
  'Thank you for renting with us\n today.',
  'Thankyou for renting with us.',
])('refuses an invalid closing sentence: %s', (body) => {
  expect(checkF5({ body }, packets.facts as PacketFacts, packets.slots)).toEqual({
    ...checkF5(null, packets.facts as PacketFacts, packets.slots),
    reason: 'wording',
  });
});

const oldDrafts = [
  { facts: packets.facts, slots: packets.slots, cases: packets.cases },
  ...packets.returnCases,
  ...packets.markCases,
];
it.each(oldDrafts.flatMap(({ facts, slots, cases }) => cases.map(({ name, answer }) => ({ name, answer, facts, slots }))))(
  'keeps the basic summary for the old draft: $name', ({ answer, facts, slots }) => {
    const basic = checkF5(null, facts as PacketFacts, slots).body;
    expect(checkF5(answer, facts as PacketFacts, slots)).toMatchObject({ body: basic, source: 'builtin' });
  },
);

it('keeps the basic summary for every recorded model body that claims counts', async () => {
  const recorded = await import('../fixtures/ai/recorded_device_answers.json');
  const facts = recorded.facts as PacketFacts;
  const summary = checkF5(null, facts, recorded.slots);
  expect(summary.body).toContain('Expected: 8. Out: 8. Back: 7.');
  expect(summary.body).toContain('Battery charger: 1 missing.');
  expect(summary.body).toContain('Mark (unsure): Small scratch by the grip');
  expect(recorded.bodies.map(body => checkF5({ body }, facts, recorded.slots).body))
    .toEqual(recorded.bodies.map(() => summary.body));
});

it('appends the accepted closing sentence to every fact', async () => {
  const recorded = await import('../fixtures/ai/recorded_device_answers.json');
  const facts = recorded.facts as PacketFacts;
  const basic = checkF5(null, facts, recorded.slots).body;
  const result = checkF5({ body: 'Thank you for renting with us.' }, facts, recorded.slots);
  expect(result).toMatchObject({ source: 'model', body: basic + '\nThank you for renting with us.' });
});
