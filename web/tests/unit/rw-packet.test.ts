import { expect, it } from 'vitest';
import fixture from '@shared/fixtures/returns/r02.json';
import type { Kit, Mark, Observation, Rental } from '@shared/logic/records';
import { PacketPreview, plainDraft } from '../../src/screens/S12Packet';

it('keeps unresolved items visible and replaces a draft with an invented number', () => {
  const text = JSON.stringify(PacketPreview({
    kit: fixture.kit as Kit, rental: fixture.rental as Rental, observations: fixture.observations as Observation[],
    marks: fixture.marks as Mark[], revisions: [], shop: 'Sample shop', draft: { body: 'Return for {{SHOP}} on {{DATE}}. 7654321 parts.' },
  }));
  expect(text).toContain('Open items');
  expect(text).toContain('Small clamp');
  expect(text).toContain('1 missing');
  expect(text).toContain('Unsure');
  expect(text).toContain('Return summary for Sample shop');
  expect(text).not.toContain('7654321 parts');
  expect(text).not.toMatch(/\b(?:charge|fee|blame)\b/i);
});

// A real answer of Chrome's model (25 Nov 2026, seen in a film take): its bold marks have no partner against the words,
// so plainAnswer keeps them, and the summary showed them.
it('drops the bold marks a model left without a partner', () => {
  const real = 'Expected 8** items were present, but **7 were back. 1 battery charger was missing. A small scratch was noted by the grip, status unsure.';
  expect((plainDraft({ body: real }) as { body: string }).body).toBe(
    'Expected 8 items were present, but 7 were back. 1 battery charger was missing. A small scratch was noted by the grip, status unsure.');
  expect((plainDraft({ body: 'Keep 2 * 3 and {{SHOP}}.' }) as { body: string }).body).toBe('Keep 2 * 3 and {{SHOP}}.');
});

// A real answer (25 Nov 2026): plainAnswer paired a bold mark around one character with a later one, and the summary
// showed "*7 items were returned. 1* Battery charger".
it('takes off bold marks around one character whole', () => {
  const real = 'The return included **8** items expected. **7** items were returned. **1** Battery charger was missing. A **small scratch by the grip** was noted, status uncertain. The return was processed on {{DATE}} at {{SHOP}}.';
  expect((plainDraft({ body: real }) as { body: string }).body).toBe('The return included 8 items expected. 7 items were returned. 1 Battery charger was missing. A small scratch by the grip was noted, status uncertain. The return was processed on {{DATE}} at {{SHOP}}.');
});
