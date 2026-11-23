import { expect, it } from 'vitest';
import fixture from '@shared/fixtures/returns/r02.json';
import type { Observation } from '@shared/logic/records';
import { PairRows } from '../../src/screens/S08Pair';

it('shows an empty back side and uses the newest confirmed out view', () => {
  const row = fixture.observations.find((row) => row.phase === 'out') as Observation;
  const out = { ...row, confirmed: { ...row.confirmed, note: 'Original evidence' } };
  const newest = { ...out, id: 'latest', at: '2026-11-23T12:00:00.000Z', confirmed: { ...out.confirmed, note: 'Latest evidence' } };
  const screen = PairRows({ rentalId: fixture.rental.id, observations: [newest, out], index: 0 });
  const text = JSON.stringify(screen, (key, field) => key.startsWith('__') ? undefined : field);
  expect(text).toContain('Latest evidence');
  expect(text).toContain('No back view.');
  expect(text).not.toContain(JSON.stringify(out.confirmed.note));
});
