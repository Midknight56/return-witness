import { expect, it } from 'vitest';
import fixture from '@shared/fixtures/returns/r02.json';
import type { Kit, Mark, Observation, Rental } from '@shared/logic/records';
import { PacketPreview } from '../../src/screens/S12Packet';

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

it('shows the app summary first and the closing sentence with its source', () => {
  const text = JSON.stringify(PacketPreview({
    kit: fixture.kit as Kit, rental: fixture.rental as Rental, observations: fixture.observations as Observation[],
    marks: fixture.marks as Mark[], revisions: [], shop: 'Sample shop', source: 'device',
    draft: { body: 'Thank you for renting with us.' },
  }));
  expect(text).toContain('Thank you for renting with us.');
  expect(text.indexOf('Thank you for renting with us.')).toBeGreaterThan(text.indexOf('Expected:'));
  expect(text).toContain('"source":"device"');
});
